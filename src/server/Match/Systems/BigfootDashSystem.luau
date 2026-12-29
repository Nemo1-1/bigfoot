--!strict
-- The client sends only the button press. Freeze facing from the start of the
-- windup, sweep the body against scenery and the left hand against survivors.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Dash = require(ReplicatedStorage.Shared.BigfootDash)
local Movement = require(script.Parent.BigfootMovementSystem)
local Status = require(script.Parent.BigfootStatusSystem)
local Items = require(script.Parent.ItemSystem)
local Targets = require(script.Parent.Parent.SurvivorTargets)

local DashSystem = {}
local remote: RemoteEvent
local attempts: { [Player]: number } = {}
local BODY = Vector3.new(2.55, 6.1, 2.25)
local DURATION = Dash.WINDUP + Dash.TRAVEL + Dash.RECOVERY
local SAMPLE = 1 / 60

type Attack = {
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	start: number,
	previous: number,
	distance: number,
	params: RaycastParams,
	stopped: boolean,
	struck: boolean,
}
local active: { [Player]: Attack } = {}

local function finish(player: Player, a: Attack)
	active[player] = nil
	a.character:SetAttribute("Dashing", false)
	-- A parry or trap now owns the anchor until the effect ends.
	if a.root.Parent and (a.humanoid.Health <= 0 or Status.canAct(a.character)) then
		a.root.Anchored = false
		a.root.AssemblyLinearVelocity = Vector3.zero
	end
end

local function request(player: Player)
	local now = workspace:GetServerTimeNow()
	if active[player] or now - (attempts[player] or 0) < 0.15 then
		return
	end
	attempts[player] = now
	local character = player.Character
	if
		not character
		or character:GetAttribute("Role") ~= "Bigfoot"
		or character:GetAttribute("Crouching")
		or character:GetAttribute("Grabbing")
		or now < (character:GetAttribute("DashReadyAt") or 0)
		or not Status.canAct(character)
	then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local hum = character:FindFirstChildOfClass("Humanoid")
	if
		not root
		or not root:IsA("BasePart")
		or root.Anchored
		or not hum
		or hum.Health <= 0
		or hum.FloorMaterial == Enum.Material.Air
		or not Movement.trySpend(player, Dash.COST)
	then
		return
	end
	local ignore: { Instance } = { character }
	for _, target in Targets.list() do
		table.insert(ignore, target)
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	params.IgnoreWater = true
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.Anchored = true
	local _, yaw = root.CFrame:ToOrientation()
	root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
	active[player] = {
		character = character,
		root = root,
		humanoid = hum,
		start = now,
		previous = 0,
		distance = 0,
		stopped = false,
		struck = false,
		params = params,
	}
	character:SetAttribute("DashStartedAt", now)
	character:SetAttribute("DashReadyAt", now + Dash.COOLDOWN)
	character:SetAttribute("Dashing", true)
end

local function advance(a: Attack, flight: number, targets: { Model })
	local root = a.root
	local forward = root.CFrame.LookVector
	-- Fast push-off then brake into the landing. Stop at walls and cliff edges.
	local distance = Dash.DISTANCE * (1 - (1 - flight) ^ 1.45)
	local delta = distance - a.distance
	if delta <= 0 or a.stopped then
		return
	end
	-- A nearby target should meet the forearm rather than pass through the
	-- chest during windup. The swing can still miss if they dodge sideways.
	for _, target in targets do
		local body = target:FindFirstChild("HumanoidRootPart") :: BasePart
		local point = root.CFrame:PointToObjectSpace(body.Position)
		if
			math.abs(point.X) < 2.15
			and math.abs(point.Y + 1.67) < 2.5
			and point.Z < 0
			and -point.Z <= delta + 3.1
		then
			delta = math.max(0, -point.Z - 3.1)
			a.stopped = true
		end
	end
	local block = workspace:Blockcast(root.CFrame, BODY, forward * (delta + 0.1), a.params)
	if block then
		delta = math.max(0, block.Distance - 0.1)
		a.stopped = true
	end
	local nextPos = root.Position + forward * delta
	local floor = workspace:Raycast(nextPos, -Vector3.yAxis * 6, a.params)
	if not floor or floor.Normal.Y < 0.62 then
		a.stopped = true
		return
	end
	local rise = a.humanoid.HipHeight + root.Size.Y * 0.5 - floor.Distance
	if math.abs(rise) > 1.15 then
		a.stopped = true
		return
	end
	root.CFrame += forward * delta + Vector3.yAxis * rise
	a.distance += delta
end

local function strike(a: Attack, flight: number, targets: { Model })
	local origin = a.root.Position
	local hand = a.root.CFrame * Dash.hand(flight)
	for _, target in targets do
		local root = target:FindFirstChild("HumanoidRootPart")
		local hum = target:FindFirstChildOfClass("Humanoid")
		if not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then
			continue
		end
		-- The torso and head form a vertical capsule around the survivor's root.
		local elbow = a.root.CFrame * Vector3.new(-1, 0.3, -1.5)
		local arm = hand - elbow
		local fraction = math.clamp((root.Position - elbow):Dot(arm) / arm:Dot(arm), 0, 1)
		local contact = elbow + arm * fraction
		local offset = contact - root.Position
		local closest = root.Position + Vector3.yAxis * math.clamp(offset.Y, -1.25, 1.9)
		if
			(closest - contact).Magnitude > 1.45 + 0.6 * fraction
			or (root.Position - origin):Dot(a.root.CFrame.LookVector) <= 0
			or workspace:Raycast(origin, closest - origin, a.params)
		then
			continue
		end
		a.struck, a.stopped = true, true
		local player = Players:GetPlayerFromCharacter(target)
		if player and Items.tryParry(player, a.character) then
			return
		end
		hum:TakeDamage(Dash.DAMAGE)
		a.character:SetAttribute("DashHitAt", workspace:GetServerTimeNow())
		return
	end
end

local function step()
	local now = workspace:GetServerTimeNow()
	for player, a in active do
		if
			player.Character ~= a.character
			or not a.root:IsDescendantOf(workspace)
			or a.humanoid.Health <= 0
			or not Status.canAct(a.character)
		then
			finish(player, a)
			continue
		end
		local elapsed = now - a.start
		local ending = math.clamp(elapsed - Dash.WINDUP, 0, Dash.TRAVEL)
		local targets = if a.previous < ending and not a.struck then Targets.list() else {}
		-- Substep through the entire arc even if a server frame spans impact.
		while a.previous < ending do
			a.previous = math.min(ending, a.previous + SAMPLE)
			local flight = a.previous / Dash.TRAVEL
			advance(a, flight, targets)
			if not a.struck and flight >= 0.14 and flight <= 0.92 then
				strike(a, flight, targets)
				if not Status.canAct(a.character) then
					break
				end
			end
		end
		if elapsed >= DURATION or not Status.canAct(a.character) then
			finish(player, a)
		end
	end
end

function DashSystem.init()
	local folder = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
	folder.Name = "Remotes"
	folder.Parent = ReplicatedStorage
	remote = Instance.new("RemoteEvent")
	remote.Name = "BigfootDash"
	remote.Parent = folder
end

function DashSystem.start()
	remote.OnServerEvent:Connect(request)
	RunService.Heartbeat:Connect(step)
	Players.PlayerRemoving:Connect(function(player)
		attempts[player] = nil
		if active[player] then
			finish(player, active[player])
		end
	end)
end

return DashSystem
