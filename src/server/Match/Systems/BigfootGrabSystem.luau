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
type Contest = { attacker: Model, victim: Model, score: number, last: { [Player]: number } }
local contests: { [Player]: Contest } = {}

local function press(player: Player)
	local state = contests[player]
	local now = workspace:GetServerTimeNow()
	if
		not state
		or state.score >= Grab.ESCAPE
		or now - (state.last[player] or 0) < Grab.PRESS_INTERVAL
	then
		return
	end
	local change = if player.Character == state.victim
		then 1
		elseif player.Character == state.attacker then -1
		else 0
	if change == 0 then
		return
	end
	state.last[player] = now
	state.score = math.clamp(state.score + change, 0, Grab.ESCAPE)
	state.victim:SetAttribute("EscapeScore", state.score)
	state.attacker:SetAttribute("EscapeScore", state.score)
end

-- Only the torso follows the hand. Temporarily free the four R6 limbs at
-- their anatomical pivots. The same joints drive the practice dummy.
local function loosen(model: Model, root: BasePart): (() -> (), () -> ())
	local swing: { () -> () } = {}
	local torso = model:FindFirstChild("Torso")
	local restore: { () -> () } = {}
	if torso and torso:IsA("BasePart") then
		for _, name in { "Left Arm", "Right Arm", "Left Leg", "Right Leg" } do
			local limb = model:FindFirstChild(name)
			if not limb or not limb:IsA("BasePart") then
				continue
			end
			local motor = torso:FindFirstChild(
				name:sub(1, -5) .. (if name:find("Arm") then " Shoulder" else " Hip")
			)
			local joint = if motor and motor:IsA("Motor6D")
				then motor
				else limb:FindFirstChildOfClass("WeldConstraint")
			if not joint or not joint.Enabled then
				continue
			end
			local original = root.CFrame:ToObjectSpace(limb.CFrame)
			-- Simulate rotation separately. A free networked limb lags behind
			-- the animated torso during the slam, stretching the shoulder.
			local body = Instance.new("Part")
			body.Name = "Swing"
			body.Size = limb.Size
			body.CFrame = limb.CFrame
			body.Transparency = 1
			body.CanTouch, body.CanQuery = false, false
			body.Parent = model
			local arm = name:find("Arm") ~= nil
			local a, b = Instance.new("Attachment"), Instance.new("Attachment")
			a.Position = Vector3.new(
				(if name:find("Left") then -1 else 1) * (if arm then 1.46 else 0.5),
				if arm then 0.76 else -1,
				0
			)
			b.Position = Vector3.new(0, if arm then 0.76 else 1, 0)
			a.CFrame *= CFrame.Angles(0, 0, -math.pi / 2)
			b.CFrame *= CFrame.Angles(0, 0, -math.pi / 2)
			a.Parent, b.Parent = torso, body
			local socket = Instance.new("BallSocketConstraint")
			socket.Attachment0, socket.Attachment1 = a, b
			socket.LimitsEnabled = true
			socket.UpperAngle = if arm then 115 else 72
			socket.TwistLimitsEnabled = true
			socket.TwistLowerAngle, socket.TwistUpperAngle = -42, 42
			socket.MaxFrictionTorque = 0.65
			local collide = limb.CanCollide
			limb.CanCollide = false
			for _, other in { torso, root } do
				local ignore = Instance.new("NoCollisionConstraint")
				ignore.Part0, ignore.Part1 = body, other
				ignore.Parent = socket
			end
			socket.Parent = torso
			body:SetNetworkOwner(nil)
			local pivot = Instance.new("Weld")
			pivot.Name = "GripPivot"
			pivot.Part0, pivot.Part1 = torso, limb
			pivot.C0, pivot.C1 = CFrame.new(a.Position), CFrame.new(b.Position)
			joint.Enabled = false
			pivot.Parent = torso
			local follow = RunService.PostSimulation:Connect(function()
				if torso.Parent and body.Parent and pivot.Parent then
					pivot.C0 = CFrame.new(a.Position)
						* torso.CFrame:ToObjectSpace(body.CFrame).Rotation
				end
			end)
			table.insert(swing, function()
				if limb.Parent and socket.Parent then
					-- The torso is kinematic. Transfer its downswing to the free
					-- limbs just before contact, then let the sockets and floor react.
					local side = if name:find("Left") then -1 else 1
					local spin =
						Vector3.new(if arm then 19 else 23, 0, side * (if arm then 9 else 3))
					body:ApplyAngularImpulse(
						root.CFrame:VectorToWorldSpace(spin) * body.AssemblyMass
					)
				end
			end)
			table.insert(restore, function()
				follow:Disconnect()
				socket:Destroy()
				a:Destroy()
				body:Destroy()
				pivot:Destroy()
				if limb.Parent and root.Parent and joint.Parent then
					limb.CFrame = root.CFrame * original
					limb.CanCollide = collide
					joint.Enabled = true
				end
			end)
		end
	end
	return function()
		for _, reset in restore do
			reset()
		end
	end, function()
		for _, kick in swing do
			kick()
		end
	end
end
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

local function request(player: Player, command: unknown)
	if command == "Struggle" then
		press(player)
		return
	end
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
	local state: Contest = { attacker = beast, victim = target, score = Grab.INITIAL, last = {} }
	contests[player] = state
	if victim then
		contests[victim] = state
	end
	beast:SetAttribute("EscapeScore", state.score)
	target:SetAttribute("EscapeScore", state.score)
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
	local tighten, swing = loosen(target, root)
	local nextSwing = Grab.INTERVAL - 0.135
	local remaining = humanoid.Health
	local impacts = 0
	while
		player.Character == beast
		and body:IsDescendantOf(workspace)
		and root:IsDescendantOf(workspace)
		and (not victim or victim.Character == target)
		and health.Health > 0
		and humanoid.Health > 0
		and state.score < Grab.ESCAPE
		and damage < Grab.BREAK_DAMAGE
		and Status.canAct(beast)
	do
		local elapsed = workspace:GetServerTimeNow() - now
		local frame = body.CFrame * Grab.victim(elapsed)
		root.CFrame = if elapsed < 0.32 then original:Lerp(frame, elapsed / 0.32) else frame
		if elapsed >= nextSwing then
			swing()
			nextSwing += Grab.INTERVAL
		end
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
	tighten()
	contests[player] = nil
	if victim then
		contests[victim] = nil
	end
	beast:SetAttribute("EscapeScore", nil)
	target:SetAttribute("EscapeScore", nil)
	beast:SetAttribute("Grabbing", false)
	-- On a stun or trap BigfootStatusSystem takes over the anchor.
	if body.Parent and (health.Health <= 0 or Status.canAct(beast)) then
		body.Anchored = false
	end
	if remaining <= 0 then
		capture(target, root, humanoid, original)
	else
		release(target, root, humanoid, original)
		if state.score >= Grab.ESCAPE then
			remote:FireClient(player, "Grip broken")
			if victim then
				remote:FireClient(victim, "You broke free")
			end
		end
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
