--!strict
-- Only the intent crosses the remote. Selection, restraint, the impact clock,
-- parries, interruption and rescue all live on the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Grab = require(ReplicatedStorage.Shared.BigfootGrab)
local Status = require(script.Parent.BigfootStatusSystem)
local Items = require(script.Parent.ItemSystem)
local Flashlight = require(script.Parent.FlashlightSystem)
local Targets = require(script.Parent.Parent.SurvivorTargets)
local startDummy = require(script.Parent.Parent.SurvivorDummy)

local GrabSystem = {}
local remote: RemoteEvent
local attempts: { [Player]: number } = {}
local LAIR_FLOOR = Vector3.new(526, 37.76, -514)
local FLAT = Vector3.new(1, 0, 1)

local function clearPath(a: BasePart, b: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { a.Parent :: Instance, b.Parent :: Instance }
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return workspace:Raycast(a.Position, b.Position - a.Position, params) == nil
end

local function choose(attacker: BasePart): Model?
	local nearest: Model? = nil
	local reach = Grab.REAR_REACH
	for _, character in Targets.list() do
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
		local delta = root.Position - attacker.Position
		local flat = delta * FLAT
		local distance = flat.Magnitude
		-- Bigfoot's root is about 1.67 studs higher than the survivor's.
		if
			math.abs(delta.Y + 1.67) > 2.5
			or distance > reach
			or character:FindFirstChildOfClass("ForceField")
		then
			continue
		end
		local direction = if distance > 0.01 then flat.Unit else attacker.CFrame.LookVector
		local behind = root.CFrame.LookVector:Dot(direction) > 0.45
		if
			attacker.CFrame.LookVector:Dot(direction) >= 0.4
			and (distance <= Grab.CLOSE_REACH or behind)
			and clearPath(attacker, root)
		then
			nearest, reach = character, distance
		end
	end
	return nearest
end

local function release(target: Model, root: BasePart, humanoid: Humanoid, where: CFrame)
	if not target.Parent or not root.Parent then
		return
	end
	root.CFrame = where
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.Anchored = target:GetAttribute("SurvivorDummy") == true
	humanoid.PlatformStand = false
	target:SetAttribute("LairUntil", nil)
	target:SetAttribute("InLair", nil)
	target:SetAttribute("Grabbed", nil)
end

local function capture(target: Model, root: BasePart, humanoid: Humanoid, original: CFrame)
	-- Keep a downed player alive so Roblox does not respawn them before a rescue.
	local dummy = target:GetAttribute("SurvivorDummy") == true
	local duration = if dummy then 3 else Config.Match.RESCUE_WINDOW_SECONDS
	local deadline = workspace:GetServerTimeNow() + duration
	local where = CFrame.new(LAIR_FLOOR + Vector3.yAxis * 3)
	target:SetAttribute("InLair", true)
	target:SetAttribute("LairUntil", deadline)
	root.CFrame = where
	humanoid.Health = if dummy then 0 else 1
	if dummy then
		task.delay(duration, function()
			if target.Parent and humanoid.Parent then
				humanoid.Health = humanoid.MaxHealth
				release(target, root, humanoid, target:GetAttribute("Home") or original)
			end
		end)
		return
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "FreeSurvivor"
	prompt.ActionText = "Rescue"
	prompt.ObjectText = target.Name
	prompt.MaxActivationDistance = 7
	prompt.HoldDuration = 1
	prompt.RequiresLineOfSight = false
	prompt.Parent = root
	local freed = false
	prompt.Triggered:Connect(function(helper)
		if freed or not Targets.available(helper) or workspace:GetServerTimeNow() >= deadline then
			return
		end
		local other = (helper.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
		if
			(root.Position - other.Position).Magnitude <= prompt.MaxActivationDistance
			and clearPath(other, root)
		then
			freed = true
		end
	end)
	for _, helper in Players:GetPlayers() do
		if Targets.available(helper) then
			remote:FireClient(helper, "Rescue " .. target.Name .. " in the waterfall cave")
		end
	end
	while
		target.Parent
		and root.Parent
		and humanoid.Health > 0
		and not freed
		and workspace:GetServerTimeNow() < deadline
	do
		task.wait(0.1)
	end
	prompt:Destroy()
	if target.Parent and root.Parent and humanoid.Parent then
		release(target, root, humanoid, where)
		if not freed then
			humanoid.Health = 0
		end
	end
end

local function request(player: Player)
	local now = workspace:GetServerTimeNow()
	if now - (attempts[player] or 0) < 0.2 then
		return
	end
	attempts[player] = now
	local beast = player.Character
	if
		not beast
		or beast:GetAttribute("Role") ~= "Bigfoot"
		or beast:GetAttribute("Crouching")
		or beast:GetAttribute("Dashing")
		or beast:GetAttribute("Grabbing")
		or not Status.canAct(beast)
		or now < (beast:GetAttribute("GrabReadyAt") or 0)
	then
		return
	end
	local body = beast:FindFirstChild("HumanoidRootPart")
	local health = beast:FindFirstChildOfClass("Humanoid")
	if
		not body
		or not body:IsA("BasePart")
		or body.Anchored
		or not health
		or health.Health <= 0
		or health.FloorMaterial == Enum.Material.Air
	then
		return
	end
	local target = choose(body)
	if not target then
		remote:FireClient(player, "Get closer or approach from behind")
		return
	end
	local victim = Players:GetPlayerFromCharacter(target)
	if victim and Items.tryParry(victim, beast) then
		return
	end
	local root = target:FindFirstChild("HumanoidRootPart") :: BasePart
	local humanoid = target:FindFirstChildOfClass("Humanoid") :: Humanoid
	local original = root.CFrame
	local last, damage = health.Health, 0
	local connection = health.HealthChanged:Connect(function(hp)
		-- Count damage even if the attacker regenerates during the hold.
		damage += math.max(0, last - hp)
		last = hp
	end)
	beast:SetAttribute("GrabStartedAt", now)
	beast:SetAttribute("GrabReadyAt", now + Grab.COOLDOWN)
	beast:SetAttribute("Grabbing", true)
	target:SetAttribute("Grabbed", true)
	Flashlight.forceOff(target)
	for _, part in { body, root } do
		part.AssemblyLinearVelocity = Vector3.zero
		part.AssemblyAngularVelocity = Vector3.zero
		part.Anchored = true
	end
	humanoid.PlatformStand = true
	local remaining = humanoid.Health
	local impacts = 0
	while
		player.Character == beast
		and body:IsDescendantOf(workspace)
		and root:IsDescendantOf(workspace)
		and (not victim or victim.Character == target)
		and health.Health > 0
		and humanoid.Health > 0
		and damage < Grab.BREAK_DAMAGE
		and Status.canAct(beast)
	do
		local elapsed = workspace:GetServerTimeNow() - now
		local frame = body.CFrame * Grab.victim(elapsed)
		root.CFrame = if elapsed < 0.32 then original:Lerp(frame, elapsed / 0.32) else frame
		local due = math.floor(elapsed / Grab.INTERVAL)
		if due > impacts then
			-- Do not let the avatar's default health script add an extra slam.
			beast:SetAttribute("GrabHitAt", workspace:GetServerTimeNow())
			remaining = math.min(remaining, humanoid.Health) - (due - impacts) * Grab.DAMAGE
			impacts = due
			if remaining <= 0 then
				break
			end
			humanoid.Health = remaining
		end
		RunService.Heartbeat:Wait()
	end
	connection:Disconnect()
	beast:SetAttribute("Grabbing", false)
	-- On a stun or trap BigfootStatusSystem takes over the anchor.
	if body.Parent and (health.Health <= 0 or Status.canAct(beast)) then
		body.Anchored = false
	end
	if remaining <= 0 then
		capture(target, root, humanoid, original)
	else
		release(target, root, humanoid, original)
	end
end

function GrabSystem.init()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
	remotes.Name = "Remotes"
	remotes.Parent = ReplicatedStorage
	remote = Instance.new("RemoteEvent")
	remote.Name = "BigfootGrab"
	remote.Parent = remotes
end

function GrabSystem.start()
	remote.OnServerEvent:Connect(request)
	Players.PlayerRemoving:Connect(function(player)
		attempts[player] = nil
	end)
	startDummy()
end

return GrabSystem
