--!strict
-- Local Bigfoot body: idle, walking forward/back/sideways blended by move direction, and
-- turning in place by stepping (TurnLeft/TurnRight) when the camera looks far to the side.
-- The body faces the camera while walking; standing still it keeps its yaw until the camera
-- leaves TURN_TRIGGER_DEG, then plays a 90° turn while the root turns along the same curve.
-- Crouch (C or gamepad B) switches to the crouch set (CrouchIdle + crouch walks) at
-- Config.Bigfoot.CROUCH_SPEED; the server owns the state (Remotes.BigfootMovement, character
-- attribute Crouching) and keeps Bigfoot down while the ceiling is too low to stand.
-- Animations are KeyframeSequences in the character's AnimSaves (see assets/models/Bigfoot/anim).

local ContextActionService = game:GetService("ContextActionService")
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Movement = require(ReplicatedStorage.Shared.BigfootMovementConfig)
local Pose = require(script.Parent.Parent.BigfootPose)

local LOCOMOTION = {
	Forward = "Bigfoot_WalkForward",
	Backward = "Bigfoot_WalkBackward",
	Left = "Bigfoot_WalkLeft",
	Right = "Bigfoot_WalkRight",
}
local CROUCH_LOCOMOTION = {
	Forward = "Bigfoot_CrouchForward",
	Backward = "Bigfoot_CrouchBackward",
	Left = "Bigfoot_CrouchLeft",
	Right = "Bigfoot_CrouchRight",
}
local IDLE = "Bigfoot_Idle"
local CROUCH_IDLE = "Bigfoot_CrouchIdle"
local TURN_LEFT = "Bigfoot_TurnLeft"
local TURN_RIGHT = "Bigfoot_TurnRight"

local TURN_TRIGGER_DEG = 65 -- standing still: start a turn once the camera is this far off
local TURN_DEG = 90 -- one turn animation rotates the body this much
local TURN_TIME = 1.0 -- must match the turn animations' length
local BODY_FOLLOW_RATE = 8 -- 1/s, how fast the body faces the camera while walking
local BLEND_RATE = 14 -- 1/s, smoothing for animation weights
local CROUCH_BLEND_RATE = 6 -- 1/s, going down and getting up
local SPEED_RATE = 10 -- 1/s, smoothing for WalkSpeed changes by direction
local MOVE_FULL_FRACTION = 0.3 -- at this share of the speed the walk fully replaces idle
local MIN_WEIGHT = 0.001
local FREE_LOOK_ATTRIBUTE = "BigfootFreeLook" -- on LocalPlayer, set by BigfootCameraController
local CROUCH_ATTRIBUTE = "Crouching" -- on the character, set by the server
local CROUCH_ACTION = "BigfootCrouch"
local CROUCH_RETRY_INTERVAL = 0.5 -- seconds between asks while the server keeps Bigfoot down

local BigfootMotionController = {}

type Set = {
	idle: AnimationTrack,
	loco: { [string]: AnimationTrack },
	native: { [string]: number },
	weights: { [string]: number },
}

type Rig = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	align: AlignOrientation,
	stand: Set,
	crouch: Set,
	turnLeft: AnimationTrack,
	turnRight: AnimationTrack,
	move: number,
	crouchBlend: number,
	bodyYaw: number,
	turn: { track: AnimationTrack, startYaw: number, sign: number, t: number }?,
	connection: RBXScriptConnection?,
}

local current: Rig? = nil
local remote: RemoteEvent? = nil
local wantCrouch = false -- what the player asked for; the server may keep Bigfoot down
local lastCrouchAsk = 0

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function angleDiff(a: number, b: number): number
	return (a - b + math.pi) % (2 * math.pi) - math.pi
end

local function yawOf(look: Vector3): number
	return math.atan2(-look.X, -look.Z)
end

local function approach(value: number, target: number, rate: number, dt: number): number
	return value + (target - value) * (1 - math.exp(-rate * dt))
end

local function loadTrack(animator: Animator, saves: Instance, name: string): AnimationTrack
	local sequence = saves:WaitForChild(name) :: KeyframeSequence
	local id = sequence:GetAttribute("AnimationId")
	local animation = Instance.new("Animation")
	if typeof(id) == "string" and id ~= "" then
		animation.AnimationId = id
	else
		-- Not published yet: temporary id, works only in Studio playtests.
		animation.AnimationId = KeyframeSequenceProvider:RegisterKeyframeSequence(sequence)
	end
	animation.Name = name -- footstep sync looks tracks up by name in Studio
	return animator:LoadAnimation(animation)
end

local function loadSet(
	animator: Animator,
	saves: Instance,
	idleName: string,
	names: { [string]: string },
	fallbackSpeed: number
): Set
	local set: Set = {
		idle = loadTrack(animator, saves, idleName),
		loco = {},
		native = {},
		weights = {},
	}
	for key, name in names do
		set.loco[key] = loadTrack(animator, saves, name)
		local speed = (saves:FindFirstChild(name) :: Instance):GetAttribute("GroundSpeed")
		set.native[key] = if typeof(speed) == "number" then speed else fallbackSpeed
		set.weights[key] = 0
	end
	return set
end

local function isCrouching(rig: Rig): boolean
	return rig.character:GetAttribute(CROUCH_ATTRIBUTE) == true
end

-- Blends one animation set: idle against the walks, all scaled by the set's share.
local function blendSet(
	set: Set,
	share: number,
	target: { [string]: number },
	move: number,
	speed: number,
	dt: number,
	running: boolean
)
	local nativeSum, weightSum = 0, 0
	for name, track in set.loco do
		local w = approach(set.weights[name], target[name] * move, BLEND_RATE, dt)
		set.weights[name] = w
		track:AdjustWeight(math.max(w * share, MIN_WEIGHT), 0)
		nativeSum += w * set.native[name]
		weightSum += w
	end
	set.idle:AdjustWeight(math.max((1 - move) * share, MIN_WEIGHT), 0)
	-- One playback speed for every walk track keeps their step phases in sync.
	local nativeSpeed = if weightSum > 1e-3 then nativeSum / weightSum else set.native.Forward
	local playback = math.clamp(speed / nativeSpeed, 0.45, 2.35)
	if running then
		-- Preserve the contact clock for sounds and the procedural pose on every client.
		local strideSpeed = speed * set.loco.Forward.Length / Pose.STRIDE
		playback += (strideSpeed - playback) * smoothstep((speed - 9) / 6)
	end
	for _, track in set.loco do
		track:AdjustSpeed(playback)
	end
end

local function step(rig: Rig, dt: number)
	local camera = workspace.CurrentCamera
	local humanoid = rig.humanoid
	local cameraYaw = yawOf(camera.CFrame.LookVector)
	local moveInput = humanoid.MoveDirection
	local moving = moveInput.Magnitude > 0.1
	local crouching = isCrouching(rig)
	local busy = rig.character:GetAttribute("Dashing") or rig.character:GetAttribute("Grabbing")
	local running = not busy and not crouching and rig.character:GetAttribute("Sprinting") == true
	-- Free look (set by BigfootCameraController while Alt is held): the body keeps its yaw,
	-- so the camera can orbit around Bigfoot and watch it walk from any side.
	local freeLook = Players.LocalPlayer:GetAttribute(FREE_LOOK_ATTRIBUTE) == true

	-- Ask the server again if it has not caught up with what the player wants (it refuses to
	-- stand up under a low ceiling; this retries once there is room).
	if
		crouching ~= wantCrouch
		and remote
		and os.clock() - lastCrouchAsk > CROUCH_RETRY_INTERVAL
	then
		lastCrouchAsk = os.clock()
		remote:FireServer("Crouch", wantCrouch)
	end

	-- Body yaw -----------------------------------------------------------------------------
	local turn = rig.turn
	if turn and (moving or freeLook or crouching or busy) then
		turn.track:Stop(0.2)
		rig.turn = nil
		turn = nil
	end
	if busy then
		rig.bodyYaw = yawOf(rig.root.CFrame.LookVector)
	elseif turn then
		turn.t = if turn.track.IsPlaying then turn.track.TimePosition else turn.t + dt
		local done = not turn.track.IsPlaying or turn.t >= TURN_TIME
		local progress = if done then 1 else smoothstep(turn.t / TURN_TIME)
		rig.bodyYaw = turn.startYaw + turn.sign * math.rad(TURN_DEG) * progress
		if done then
			rig.turn = nil
		end
	elseif
		(moving or crouching or Players.LocalPlayer:GetAttribute("BeastFirstPerson"))
		and not freeLook
	then
		-- Crouched there is no stepping turn: the body just follows the camera.
		rig.bodyYaw += angleDiff(cameraYaw, rig.bodyYaw) * (1 - math.exp(-BODY_FOLLOW_RATE * dt))
	elseif not freeLook then
		local delta = angleDiff(cameraYaw, rig.bodyYaw)
		if math.abs(delta) > math.rad(TURN_TRIGGER_DEG) then
			local sign = if delta > 0 then 1 else -1
			local track = if sign > 0 then rig.turnLeft else rig.turnRight
			track:Play(0.15, 1, 1)
			rig.turn = { track = track, startYaw = rig.bodyYaw, sign = sign, t = 0 }
		end
	end
	rig.align.CFrame = CFrame.Angles(0, rig.bodyYaw, 0)

	-- Direction relative to the body (-Z forward, +X right) ---------------------------------
	local bodyFrame = CFrame.Angles(0, rig.bodyYaw, 0)
	local velocity = rig.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local speed = velocity.Magnitude
	local dir = if moving
		then moveInput.Unit
		elseif speed > 0.5 then velocity / speed
		else Vector3.zero
	local localDir = bodyFrame:VectorToObjectSpace(dir)
	local forward, side = -localDir.Z, localDir.X
	-- Squared components sum to 1, so they work as blend weights directly.
	local target = {
		Forward = if forward > 0 then forward * forward else 0,
		Backward = if forward < 0 then forward * forward else 0,
		Right = if side > 0 then side * side else 0,
		Left = if side < 0 then side * side else 0,
	}

	-- Slower backwards and sideways (input direction, so it reacts before velocity does).
	local inputLocal = bodyFrame:VectorToObjectSpace(moveInput)
	local f2, s2 = inputLocal.Z * inputLocal.Z, inputLocal.X * inputLocal.X
	local total = math.max(f2 + s2, 1e-6)
	local mult = if moving
		then (
			(if inputLocal.Z <= 0 then 1 else Config.Bigfoot.BACK_SPEED_MULT) * f2
			+ Config.Bigfoot.SIDE_SPEED_MULT * s2
		) / total
		else 1
	local baseSpeed = if crouching
		then Config.Bigfoot.CROUCH_SPEED
		elseif running then Movement.RUN_SPEED
		else Config.Bigfoot.WALK_SPEED
	-- The camera flash slows him down (BigfootStatusSystem).
	local slowUntil = rig.character:GetAttribute("SlowUntil")
	if typeof(slowUntil) == "number" and workspace:GetServerTimeNow() < slowUntil then
		mult *= rig.character:GetAttribute("SlowFactor") :: number
	end
	humanoid.WalkSpeed = if busy
		then 0
		else approach(humanoid.WalkSpeed, baseSpeed * mult, SPEED_RATE, dt)

	-- Weights and playback speed -----------------------------------------------------------
	local moveTarget = math.clamp(speed / (MOVE_FULL_FRACTION * baseSpeed), 0, 1)
	rig.move = approach(rig.move, moveTarget, BLEND_RATE, dt)
	rig.crouchBlend = approach(rig.crouchBlend, if crouching then 1 else 0, CROUCH_BLEND_RATE, dt)
	blendSet(rig.stand, 1 - rig.crouchBlend, target, rig.move, speed, dt, running)
	blendSet(rig.crouch, rig.crouchBlend, target, rig.move, speed, dt, false)
end

local function setup(character: Model)
	if character:GetAttribute("Role") ~= "Bigfoot" then
		return
	end
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	local animator = humanoid:WaitForChild("Animator") :: Animator
	local saves = character:WaitForChild("AnimSaves")

	humanoid.AutoRotate = false
	-- No jump animation yet; Bigfoot stays on the ground.
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	-- The river is only waist deep for Bigfoot: it wades instead of swimming (the swim
	-- system skips Bigfoot too).
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)

	local attachment = Instance.new("Attachment")
	attachment.Name = "BodyYaw"
	attachment.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.RigidityEnabled = true
	align.Parent = root

	local _, startYaw = root.CFrame:ToOrientation()
	local rig: Rig = {
		character = character,
		humanoid = humanoid,
		root = root,
		align = align,
		stand = loadSet(animator, saves, IDLE, LOCOMOTION, Config.Bigfoot.WALK_SPEED),
		crouch = loadSet(
			animator,
			saves,
			CROUCH_IDLE,
			CROUCH_LOCOMOTION,
			Config.Bigfoot.CROUCH_SPEED
		),
		turnLeft = loadTrack(animator, saves, TURN_LEFT),
		turnRight = loadTrack(animator, saves, TURN_RIGHT),
		move = 0,
		crouchBlend = 0,
		bodyYaw = startYaw,
		turn = nil,
		connection = nil,
	}
	wantCrouch = false

	rig.stand.idle:Play(0.2, 1, 1)
	rig.crouch.idle:Play(0, MIN_WEIGHT, 1)
	-- Start every walk track together so their steps stay in phase while blending (the crouch
	-- walks share one 23-frame cycle of their own).
	for _, set in { rig.stand, rig.crouch } do
		for _, track in set.loco do
			track:Play(0, MIN_WEIGHT, 1)
		end
	end

	rig.connection = RunService.PreAnimation:Connect(function(dt)
		step(rig, dt)
	end)
	current = rig
	humanoid.Died:Once(function()
		if current == rig and rig.connection then
			rig.connection:Disconnect()
			current = nil
		end
	end)
end

local function onCrouchInput(_: string, inputState: Enum.UserInputState): Enum.ContextActionResult
	if not current then
		return Enum.ContextActionResult.Pass
	end
	if inputState == Enum.UserInputState.Begin then
		wantCrouch = not wantCrouch
		if remote then
			lastCrouchAsk = os.clock()
			remote:FireServer("Crouch", wantCrouch)
		end
	end
	return Enum.ContextActionResult.Sink
end

function BigfootMotionController.start()
	local player = Players.LocalPlayer
	task.spawn(function()
		local found = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BigfootMovement")
		if found:IsA("RemoteEvent") then
			remote = found
			-- "Rejected" (no room to stand up): nothing to do, step() keeps asking.
			found.OnClientEvent:Connect(function() end)
		end
	end)
	player.CharacterAdded:Connect(function(character)
		setup(character)
		if current then
			ContextActionService:BindAction(
				CROUCH_ACTION,
				onCrouchInput,
				true,
				Enum.KeyCode.C,
				Enum.KeyCode.ButtonB
			)
			ContextActionService:SetTitle(CROUCH_ACTION, "Crouch")
		end
	end)
	player.CharacterRemoving:Connect(function()
		local rig = current
		if rig and rig.connection then
			rig.connection:Disconnect()
		end
		current = nil
		ContextActionService:UnbindAction(CROUCH_ACTION)
	end)
	if player.Character then
		task.spawn(function()
			setup(player.Character :: Model)
			if current then
				ContextActionService:BindAction(
					CROUCH_ACTION,
					onCrouchInput,
					true,
					Enum.KeyCode.C,
					Enum.KeyCode.ButtonB
				)
				ContextActionService:SetTitle(CROUCH_ACTION, "Crouch")
			end
		end)
	end
end

return BigfootMotionController
