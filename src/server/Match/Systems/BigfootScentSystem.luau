--!strict
-- Sample real grounded movement. The client can ask to smell, never supply a
-- position or a target. Only the activating hunter gets this historical snapshot.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Scent = require(ReplicatedStorage.Shared.BigfootScentConfig)
local Survivor = require(ReplicatedStorage.Shared.Config).Survivor
local Status = require(script.Parent.BigfootStatusSystem)
local Targets = require(script.Parent.Parent.SurvivorTargets)
local Smoke = require(script.Parent.Parent.Items.Smoke)

local BigfootScentSystem = {}
local STEP = 3.5 -- half the survivor camera's 7-stud stride
local SAMPLE = 0.1
local FLOOR_CAST = Vector3.new(0, -3.9, 0) -- R6 root about 3 studs above the floor

type Trail = {
	last: Vector3?,
	distance: number,
	side: number,
	prints: { Scent.Footprint },
}

local trails: { [Model]: Trail } = {}
local remote: RemoteEvent
local floor = RaycastParams.new()
floor.RespectCanCollide = true

local function sample(character: Model, trail: Trail, now: number)
	local prints = trail.prints
	while #prints > 0 and prints[1].time < now - Scent.HISTORY do
		table.remove(prints, 1)
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local dive = character:GetAttribute("DiveReadyAt") or 0
	if
		not root
		or not root:IsA("BasePart")
		or not humanoid
		or humanoid.Sit
		or humanoid.PlatformStand
		or now < dive - Survivor.DIVE_COOLDOWN + Survivor.DIVE_TIME
		or (
			not character:GetAttribute("SurvivorDummy")
			and humanoid.FloorMaterial == Enum.Material.Air
		)
	then
		trail.last, trail.distance = nil, 0
		return
	end

	local position = root.Position
	local last = trail.last
	trail.last = position
	if not last then
		return
	end
	local change = position - last
	local along = Vector3.new(change.X, 0, change.Z)
	local distance = along.Magnitude
	-- Do not join a teleport, respawn or a drop to the previous stretch of track.
	if distance > STEP * 2 or math.abs(change.Y) > 2.5 then
		trail.distance = 0
		return
	end
	if distance < 0.04 then
		return
	end

	trail.distance += distance
	while trail.distance >= STEP do
		trail.distance -= STEP
		local forward = along.Unit
		local right = forward:Cross(Vector3.yAxis)
		local at = position:Lerp(last, trail.distance / distance) + right * (trail.side * 0.39)
		local hit = workspace:Raycast(at, FLOOR_CAST, floor)
		if not hit or hit.Normal.Y < 0.55 or hit.Material == Enum.Material.Water then
			continue
		end
		local normal = hit.Normal
		local tangent = forward - normal * normal:Dot(forward)
		local frame = CFrame.lookAlong(hit.Position + normal * 0.065, tangent, normal)
		table.insert(prints, {
			frame = frame * CFrame.Angles(0, -trail.side * 0.09, 0),
			time = now,
			wounded = humanoid.Health < humanoid.MaxHealth,
		})
		trail.side *= -1
	end
end

local function record()
	local now = workspace:GetServerTimeNow()
	local targets = Targets.list()
	-- A passing avatar must never become the floor for another player's print.
	local ignore = table.clone(targets)
	for _, beast in Status.targets() do
		table.insert(ignore, beast)
	end
	floor.FilterDescendantsInstances = ignore
	for _, character in targets do
		local trail = trails[character]
		if not trail then
			trail = { last = nil, distance = 0, side = -1, prints = {} }
			trails[character] = trail
		end
		sample(character, trail, now)
	end
	for character in trails do
		if not table.find(targets, character) then
			trails[character] = nil
		end
	end
end

local function activate(player: Player)
	local character = player.Character
	if not character or character:GetAttribute("Role") ~= "Bigfoot" then
		return
	end
	local now = workspace:GetServerTimeNow()
	if
		now < (character:GetAttribute("ScentCooldownUntil") or 0)
		or character:GetAttribute("Grabbing")
		or character:GetAttribute("Dashing")
		or not Status.canAct(character)
	then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return
	end

	if now < (character:GetAttribute("ScentRetryAt") or 0) then
		return
	end
	character:SetAttribute("ScentRetryAt", now + 0.75)
	local snapshot: { Scent.Footprint } = {}
	for _, target in Targets.list() do
		local trail = trails[target]
		if trail then
			for _, stamp in trail.prints do
				if
					stamp.time >= now - Scent.HISTORY
					and not Smoke.blocks(root.Position, stamp.frame.Position)
				then
					table.insert(snapshot, stamp)
				end
			end
		end
	end
	if #snapshot > 0 then
		character:SetAttribute("ScentUntil", now + Scent.DURATION)
		character:SetAttribute("ScentCooldownUntil", now + Scent.COOLDOWN)
	end
	remote:FireClient(player, character, now, snapshot)
end

function BigfootScentSystem.init()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	remote = Instance.new("RemoteEvent")
	remote.Name = "BigfootScent"
	remote.Parent = remotes
end

function BigfootScentSystem.start()
	remote.OnServerEvent:Connect(activate)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= SAMPLE then
			elapsed %= SAMPLE
			record()
		end
	end)
end

return BigfootScentSystem
