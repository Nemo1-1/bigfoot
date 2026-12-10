--!strict
-- Survivor movement on the client (R6 characters, not Bigfoot).
--
-- Replaces the default Animate script with a layered system:
--   * locomotion: idle / walk (+ side steps) / run / crouch, blended every frame by real
--     speed, direction and the server's MoveMode, playback scaled to the ground speed;
--   * states: jump, fall, three landing strengths and a roll on hard landings, climbing;
--   * actions: dash (Q), dive while running (X), vault over low obstacles (Space);
--   * procedural layer: the body leans into acceleration and turns, the head follows the
--     camera (local only, Motor6D.C0 does not replicate).
-- The server (SurvivorMovementSystem) owns stamina, speed and cooldowns; this side predicts
-- from the replicated attributes and asks through Remotes.SurvivorMovement.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local VaultProbe = require(ReplicatedStorage.Shared.VaultProbe)
local Animations = require(script.Animations)

type MovementAction = Types.MovementAction
type Clip = Animations.Clip

local S = Config.Survivor
local BLEND_RATE = 5 -- 1/s (soft transitions between walk, run and crouch)
local LEAN_RATE = 3 -- 1/s
local RUN_LEAN = 0 -- extra degrees forward at full run (Run3 already leans ~53°)
local ACCEL_LEAN = 2 -- extra degrees from acceleration
-- Run3 tones: the share of the clip's torso pitch removed (legs keep their pose) and how
-- much of its arm swing is kept. Scaled by the run weight, so walking is untouched.
local RUN_PITCH_CUT = 0.4
local RUN_ARM_SWING = 0.8
-- Camera follow: how fast the camera catches up with the body (1/s), and the max lag.
local CAMERA_FOLLOW_RATE = 10
local CAMERA_FOLLOW_RATE_Y = 6 -- slower vertically: steps, vaults and landings stay soft
local CAMERA_MAX_LAG = 3
local TURN_LEAN = 6 -- max degrees of roll into a turn
local HEAD_YAW_LIMIT = 55
local HEAD_PITCH_LIMIT = 30
local HEAD_RATE = 4
local MIN_WEIGHT = 0.001
local MAX_PLAYBACK = 1.1 -- clips never play much faster than authored
local LANDING_SOFT = 30 -- fall speed for the light landing (a normal jump lands at ~53)
local LANDING_MEDIUM = 65 -- a drop of ~10 studs
local STOP_FROM_SPEED = 7 -- stopping from this speed plays the stop step

type Rig = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	animator: Animator,
	tracks: { [string]: AnimationTrack },
	weights: { [string]: number },
	rootJoint: Motor6D?,
	neck: Motor6D?,
	hips: { Motor6D },
	shoulders: { Motor6D },
	cameraFocus: Vector3,
	rootC0: CFrame,
	neckC0: CFrame,
	mover: LinearVelocity,
	lean: Vector2, -- x = pitch, y = roll (degrees)
	head: Vector2, -- x = pitch, y = yaw (degrees)
	lastVelocity: Vector3,
	lastYaw: number,
	busyUntil: number, -- an action owns the body until then
	fallSpeed: number,
	ignoreLandingUntil: number,
	lastSpeed: number,
	landedAt: number,
	connections: { RBXScriptConnection },
}

local SurvivorMovementController = {}

local player = Players.LocalPlayer
local remote: RemoteEvent? = nil
local rig: Rig? = nil
local wantRun = false
local crouch = false
local gui: ScreenGui? = nil
local bar: Frame? = nil
local fill: Frame? = nil

local LOCOMOTION = { "Idle", "Walk", "WalkLeft", "WalkRight", "Run", "CrouchIdle", "CrouchWalk" }

-- Helpers --------------------------------------------------------------------------------------

local function approach(value: number, target: number, rate: number, dt: number): number
	return value + (target - value) * (1 - math.exp(-rate * dt))
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function send(action: MovementAction, value: boolean?)
	if remote then
		remote:FireServer(action, value)
	end
end

local function attribute(name: string, fallback: any): any
	local current = rig
	if not current then
		return fallback
	end
	local value = current.character:GetAttribute(name)
	return if value == nil then fallback else value
end

local function ready(action: string, cost: number): boolean
	local readyAt = attribute(action .. "ReadyAt", 0)
	return workspace:GetServerTimeNow() >= readyAt and attribute("Stamina", S.MAX_STAMINA) >= cost
end

-- A large escape part in the hands (the inventory system sets "Carrying") blocks dash and dive.
local function carrying(): boolean
	local value = attribute("Carrying", false)
	return value ~= nil and value ~= false
end

local function grounded(current: Rig): boolean
	return current.humanoid.FloorMaterial ~= Enum.Material.Air
end

local function loadTrack(
	animator: Animator,
	name: string,
	clip: Clip,
	priority: Enum.AnimationPriority
): AnimationTrack
	local animation = Instance.new("Animation")
	animation.Name = name
	animation.AnimationId = "rbxassetid://" .. clip.id
	local track = animator:LoadAnimation(animation)
	track.Priority = priority
	track.Looped = clip.looped
	return track
end

local function playOnce(current: Rig, name: string, speed: number?, fade: number?)
	local track = current.tracks[name]
	if track then
		track:Play(fade or 0.1, 1, speed or 1)
	end
end

-- Push the character along the ground for a while (dash, dive, roll), then optionally hold it.
local function push(current: Rig, velocity: Vector3, pushTime: number, holdTime: number)
	local mover = current.mover
	mover.PlaneVelocity = Vector2.new(velocity.X, velocity.Z)
	mover.Enabled = true
	task.delay(pushTime, function()
		if mover.Parent then
			mover.PlaneVelocity = Vector2.zero
		end
		task.delay(holdTime, function()
			if mover.Parent then
				mover.Enabled = false
			end
		end)
	end)
end

-- Actions -------------------------------------------------------------------------------------

local function dash()
	local current = rig
	if not current or os.clock() < current.busyUntil or not grounded(current) then
		return
	end
	if crouch or carrying() or not ready("Dash", S.DASH_COST) then
		return
	end
	local root = current.root
	local input = current.humanoid.MoveDirection
	local direction = if input.Magnitude > 0.1
		then flat(input).Unit
		else -flat(root.CFrame.LookVector).Unit
	local localDir = root.CFrame:VectorToObjectSpace(direction)
	local name = if math.abs(localDir.X) > math.abs(localDir.Z)
		then (if localDir.X > 0 then "DashRight" else "DashLeft")
		else (if localDir.Z > 0 then "DashBack" else "DashForward")
	send("Dash")
	current.busyUntil = os.clock() + S.DASH_TIME + 0.15
	playOnce(current, name, 1, 0.2)
	push(current, direction * S.DASH_SPEED, S.DASH_TIME, 0.1)
end

local function dive()
	local current = rig
	if not current or os.clock() < current.busyUntil or not grounded(current) then
		return
	end
	if attribute("MoveMode", "Walk") ~= "Run" or carrying() or not ready("Dive", S.DIVE_COST) then
		return
	end
	local root = current.root
	local forward = flat(root.CFrame.LookVector).Unit
	local input = current.humanoid.MoveDirection
	local side = if input.Magnitude > 0.1 then root.CFrame:VectorToObjectSpace(input).X else 0
	local name, direction = "DiveForward", forward
	if side > 0.5 then
		name, direction = "DiveRight", (forward + root.CFrame.RightVector).Unit
	elseif side < -0.5 then
		name, direction = "DiveLeft", (forward - root.CFrame.RightVector).Unit
	end
	send("Dive")
	local length = current.tracks[name].Length
	local total = if length > 0 then length else 1
	current.busyUntil = os.clock() + total
	current.ignoreLandingUntil = os.clock() + total
	playOnce(current, name, 1, 0.2)
	push(current, direction * S.DIVE_SPEED, S.DIVE_TIME, math.max(total - S.DIVE_TIME - 0.15, 0))
end

local function vault(): boolean
	local current = rig
	if not current or os.clock() < current.busyUntil or not grounded(current) then
		return false
	end
	if not ready("Vault", S.VAULT_COST) then
		return false
	end
	local probe = VaultProbe.find(current.character)
	if not probe then
		return false
	end
	send("Vault")
	local root = current.root
	local humanoid = current.humanoid
	local name = if probe.duration > 0.8 then "VaultHigh" else "VaultLow"
	local track = current.tracks[name]
	local clipLength = if track.Length > 0 then track.Length else probe.duration
	playOnce(current, name, clipLength / probe.duration, 0.2)
	current.busyUntil = os.clock() + probe.duration
	current.ignoreLandingUntil = os.clock() + probe.duration + 0.3

	local rotation = root.CFrame.Rotation
	local started = os.clock()
	humanoid.PlatformStand = true
	local connection: RBXScriptConnection
	connection = RunService.PreSimulation:Connect(function()
		local t = math.clamp((os.clock() - started) / probe.duration, 0, 1)
		local e = t * t * (3 - 2 * t)
		-- Quadratic arc: start -> over the top -> landing.
		local a = probe.start:Lerp(probe.over, e)
		local b = probe.over:Lerp(probe.landing, e)
		root.CFrame = CFrame.new(a:Lerp(b, e)) * rotation
		root.AssemblyLinearVelocity = Vector3.zero
		if t >= 1 or not root.Parent then
			connection:Disconnect()
			humanoid.PlatformStand = false
			root.AssemblyLinearVelocity = flat(root.CFrame.LookVector) * S.WALK_SPEED * 0.5
		end
	end)
	return true
end

local function land(current: Rig, impact: number)
	if os.clock() < current.ignoreLandingUntil then
		return
	end
	local speed = flat(current.root.AssemblyLinearVelocity).Magnitude
	if impact >= S.HARD_LANDING_SPEED then
		if speed > 6 then
			local input = current.root.CFrame:VectorToObjectSpace(current.humanoid.MoveDirection)
			playOnce(current, if input.X > 0 then "RollRight" else "RollLeft", 1, 0.2)
			current.busyUntil = os.clock() + 0.4
			push(
				current,
				flat(current.root.CFrame.LookVector).Unit * math.max(speed, S.WALK_SPEED),
				0.35,
				0
			)
		else
			playOnce(current, "LandHeavy", 1, 0.2)
		end
	elseif impact >= LANDING_MEDIUM then
		playOnce(current, "LandMedium", 1, 0.2)
	elseif impact >= LANDING_SOFT then
		playOnce(current, "LandSoft", 1, 0.2)
	end
end

-- Per frame -----------------------------------------------------------------------------------

local function step(current: Rig, dt: number)
	local humanoid = current.humanoid
	local root = current.root
	local state = humanoid:GetState()
	local velocity = root.AssemblyLinearVelocity
	local planar = flat(velocity)
	local speed = planar.Magnitude
	local moveMode = attribute("MoveMode", "Walk")
	local onGround = state == Enum.HumanoidStateType.Running
		or state == Enum.HumanoidStateType.RunningNoPhysics
		or state == Enum.HumanoidStateType.Landed

	if state == Enum.HumanoidStateType.Freefall then
		current.fallSpeed = math.max(current.fallSpeed, -velocity.Y)
	end

	-- Locomotion weights.
	local target: { [string]: number } = {}
	for _, name in LOCOMOTION do
		target[name] = 0
	end
	local walkSign = 1
	if onGround and not humanoid.PlatformStand then
		local moving = math.clamp(speed / 3, 0, 1)
		if moveMode == "Crouch" then
			target.CrouchWalk = moving
			target.CrouchIdle = 1 - moving
		else
			local runBlend =
				math.clamp((speed - (S.WALK_SPEED + 1)) / (S.RUN_SPEED - S.WALK_SPEED - 3), 0, 1)
			local direction = if speed > 0.5
				then root.CFrame:VectorToObjectSpace(planar / speed)
				else Vector3.zero
			local forward, side = -direction.Z, direction.X
			local walk = moving * (1 - runBlend)
			target.Walk = walk * forward * forward
			target.WalkLeft = if side < 0 then walk * side * side else 0
			target.WalkRight = if side > 0 then walk * side * side else 0
			target.Run = moving * runBlend
			target.Idle = 1 - moving
			walkSign = if forward < -0.2 then -1 else 1
		end
	end
	for _, name in LOCOMOTION do
		local w = approach(current.weights[name], target[name], BLEND_RATE, dt)
		current.weights[name] = w
		current.tracks[name]:AdjustWeight(math.max(w, MIN_WEIGHT), 0)
	end
	local function scaled(name: string): number
		local native = Animations[name].native or S.WALK_SPEED
		return math.clamp(speed / native, 0.3, MAX_PLAYBACK)
	end
	current.tracks.Walk:AdjustSpeed(scaled("Walk") * walkSign)
	current.tracks.WalkLeft:AdjustSpeed(scaled("WalkLeft"))
	current.tracks.WalkRight:AdjustSpeed(scaled("WalkRight"))
	current.tracks.Run:AdjustSpeed(scaled("Run"))
	current.tracks.CrouchWalk:AdjustSpeed(scaled("CrouchWalk"))

	-- A short stop step when a plain walk or run ends (not after actions or landings).
	-- The Humanoid brakes in a couple of frames, so remember the recent top speed.
	local settled = os.clock() > current.busyUntil + 0.4 and os.clock() > current.landedAt + 0.5
	current.lastSpeed = math.max(speed, current.lastSpeed - 40 * dt)
	if
		onGround
		and settled
		and moveMode ~= "Crouch"
		and current.lastSpeed > STOP_FROM_SPEED
		and speed < 1
	then
		current.lastSpeed = 0
		playOnce(current, "WalkStop", 1, 0.1)
	elseif speed > 3 and current.tracks.WalkStop.IsPlaying then
		current.tracks.WalkStop:Stop(0.15)
	end

	-- Climbing.
	local climb = current.tracks.Climb
	if state == Enum.HumanoidStateType.Climbing then
		if not climb.IsPlaying then
			climb:Play(0.15)
		end
		climb:AdjustSpeed(velocity.Y / (Animations.Climb.native or 6))
	elseif climb.IsPlaying then
		climb:Stop(0.2)
	end

	-- Procedural lean: forward with speed and acceleration, sideways into turns.
	local accel = (planar - flat(current.lastVelocity)) / math.max(dt, 1e-3)
	current.lastVelocity = velocity
	local localAccel = root.CFrame:VectorToObjectSpace(accel)
	local _, yaw = root.CFrame:ToOrientation()
	local yawRate = ((yaw - current.lastYaw + math.pi) % (2 * math.pi) - math.pi)
		/ math.max(dt, 1e-3)
	current.lastYaw = yaw
	local runAmount = math.clamp(speed / S.RUN_SPEED, 0, 1)
	local pitch = 0
	local roll = 0
	if onGround and os.clock() >= current.busyUntil then
		pitch = -(
			RUN_LEAN * runAmount * runAmount
			+ math.clamp(-localAccel.Z / 60, -1, 1) * ACCEL_LEAN
		)
		roll = math.clamp(yawRate * speed * 0.05, -TURN_LEAN, TURN_LEAN)
	end
	current.lean = Vector2.new(
		approach(current.lean.X, pitch, LEAN_RATE, dt),
		approach(current.lean.Y, roll, LEAN_RATE, dt)
	)
	if current.rootJoint then
		current.rootJoint.C0 = CFrame.new(current.rootC0.Position)
			* CFrame.Angles(math.rad(current.lean.X), 0, math.rad(current.lean.Y))
			* current.rootC0.Rotation
	end

	-- Head follows the camera within limits.
	local camera = workspace.CurrentCamera
	local torso = current.character:FindFirstChild("Torso")
	if current.neck and camera and torso and torso:IsA("BasePart") then
		local look = torso.CFrame:VectorToObjectSpace(camera.CFrame.LookVector)
		local headYaw =
			math.clamp(math.deg(math.atan2(-look.X, -look.Z)), -HEAD_YAW_LIMIT, HEAD_YAW_LIMIT)
		local headPitch = math.clamp(
			math.deg(math.asin(math.clamp(look.Y, -1, 1))),
			-HEAD_PITCH_LIMIT,
			HEAD_PITCH_LIMIT
		)
		if math.abs(headYaw) >= HEAD_YAW_LIMIT then
			headYaw = 0 -- looking behind: face forward again instead of a twisted neck
		end
		current.head = Vector2.new(
			approach(current.head.X, headPitch, HEAD_RATE, dt),
			approach(current.head.Y, headYaw, HEAD_RATE, dt)
		)
		current.neck.C0 = CFrame.new(current.neckC0.Position)
			* CFrame.Angles(math.rad(current.head.X), math.rad(current.head.Y), 0)
			* current.neckC0.Rotation
	end
end

-- Runs after the Animator has posed the joints this frame (PreSimulation): softens the run
-- clip. The torso pitch is cut, and the hips get the opposite turn so the legs keep exactly
-- the pose and place the clip gives them; the arm swing is scaled down.
local function toneRun(current: Rig)
	local w = current.weights.Run
	local rootJoint = current.rootJoint
	if w < 0.01 or not rootJoint or current.tracks.Run.WeightCurrent < 0.01 then
		return
	end
	local posed = rootJoint.Transform
	local rx, ry, rz = posed:ToEulerAnglesXYZ()
	local toned = CFrame.new(posed.Position)
		* CFrame.fromEulerAnglesXYZ(rx * (1 - RUN_PITCH_CUT * w), ry, rz)
	rootJoint.Transform = toned
	-- Torso change seen from the root, moved into each hip's frame.
	local c1 = rootJoint.C1
	local delta = c1 * toned:Inverse() * posed * c1:Inverse()
	for _, hip in current.hips do
		hip.Transform = hip.C0:Inverse() * delta * hip.C0 * hip.Transform
	end
	local keep = 1 - (1 - RUN_ARM_SWING) * w
	-- The arm holding a lit flashlight is posed by FlashlightController, leave it alone.
	local flashlightOn = current.character:GetAttribute("FlashlightOn") == true
	for _, shoulder in current.shoulders do
		if flashlightOn and shoulder.Name == "Left Shoulder" then
			continue
		end
		shoulder.Transform = shoulder.Transform:Lerp(CFrame.identity, 1 - keep)
	end
end

-- Soft third-person follow: the camera trails the body a little instead of being bolted to it.
-- Done with Humanoid.CameraOffset, so the default camera (zoom, orbit, first person) still works.
local function followCamera(current: Rig, dt: number)
	local root = current.root
	local target = root.Position
	local focus = current.cameraFocus
	if (focus - target).Magnitude > 12 then
		focus = target -- teleport or respawn: snap
	end
	local a = 1 - math.exp(-CAMERA_FOLLOW_RATE * dt)
	local ay = 1 - math.exp(-CAMERA_FOLLOW_RATE_Y * dt)
	focus = Vector3.new(
		focus.X + (target.X - focus.X) * a,
		focus.Y + (target.Y - focus.Y) * ay,
		focus.Z + (target.Z - focus.Z) * a
	)
	local lag = focus - target
	if lag.Magnitude > CAMERA_MAX_LAG then
		lag = lag.Unit * CAMERA_MAX_LAG
		focus = target + lag
	end
	current.cameraFocus = focus
	current.humanoid.CameraOffset = root.CFrame:VectorToObjectSpace(lag)
end

-- Stamina bar ---------------------------------------------------------------------------------

local function buildBar()
	local screen = Instance.new("ScreenGui")
	screen.Name = "SurvivorStamina"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.Enabled = false
	local back = Instance.new("Frame")
	back.Name = "Bar"
	back.AnchorPoint = Vector2.new(0.5, 1)
	back.Position = UDim2.new(0.5, 0, 1, -42)
	back.Size = UDim2.fromOffset(220, 6)
	back.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	back.BackgroundTransparency = 0.4
	back.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = back
	local inner = Instance.new("Frame")
	inner.Name = "Fill"
	inner.Size = UDim2.fromScale(1, 1)
	inner.BackgroundColor3 = Color3.fromRGB(205, 205, 195)
	inner.BorderSizePixel = 0
	local innerCorner = Instance.new("UICorner")
	innerCorner.CornerRadius = UDim.new(1, 0)
	innerCorner.Parent = inner
	inner.Parent = back
	back.Parent = screen
	screen.Parent = player:WaitForChild("PlayerGui")
	gui, bar, fill = screen, back, inner
end

local function updateBar(character: Model)
	if not gui or not fill or not bar then
		return
	end
	local stamina = character:GetAttribute("Stamina")
	local value = if typeof(stamina) == "number" then stamina else S.MAX_STAMINA
	local exhausted = character:GetAttribute("Exhausted") == true
	local show = value < S.MAX_STAMINA - 0.5 or character:GetAttribute("MoveMode") == "Run"
	gui.Enabled = show
	TweenService
		:Create(fill, TweenInfo.new(0.12), { Size = UDim2.fromScale(value / S.MAX_STAMINA, 1) })
		:Play()
	fill.BackgroundColor3 = if exhausted
		then Color3.fromRGB(170, 70, 60)
		else Color3.fromRGB(205, 205, 195)
end

-- Input ---------------------------------------------------------------------------------------

local function setRun(on: boolean)
	if wantRun == on then
		return
	end
	wantRun = on
	if on and crouch then
		crouch = false
		send("Crouch", false)
	end
	send("Run", on)
end

local function setCrouch(on: boolean)
	if crouch == on then
		return
	end
	crouch = on
	if on and wantRun then
		wantRun = false
		send("Run", false)
	end
	send("Crouch", on)
end

local function bindInput()
	ContextActionService:BindAction("SurvivorRun", function(_, inputState, input)
		if input.UserInputType == Enum.UserInputType.Touch then
			if inputState == Enum.UserInputState.Begin then
				setRun(not wantRun)
			end
		elseif inputState == Enum.UserInputState.Begin then
			setRun(true)
		elseif
			inputState == Enum.UserInputState.End or inputState == Enum.UserInputState.Cancel
		then
			setRun(false)
		end
		return Enum.ContextActionResult.Sink
	end, true, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL3)
	ContextActionService:BindAction("SurvivorCrouch", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			setCrouch(not crouch)
		end
		return Enum.ContextActionResult.Sink
	end, true, Enum.KeyCode.C, Enum.KeyCode.ButtonB)
	ContextActionService:BindAction("SurvivorDash", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			dash()
		end
		return Enum.ContextActionResult.Sink
	end, true, Enum.KeyCode.Q, Enum.KeyCode.ButtonX)
	ContextActionService:BindAction("SurvivorDive", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			dive()
		end
		return Enum.ContextActionResult.Sink
	end, true, Enum.KeyCode.X, Enum.KeyCode.ButtonY) -- E is the interact key (pick up, install)
	-- Jump input on every device: vault when there is an obstacle, otherwise a normal jump.
	ContextActionService:BindActionAtPriority("SurvivorVault", function(_, inputState)
		if inputState == Enum.UserInputState.Begin and rig and vault() then
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value, Enum.PlayerActions.CharacterJump)
	ContextActionService:SetTitle("SurvivorRun", "Бег")
	ContextActionService:SetTitle("SurvivorCrouch", "Присед")
	ContextActionService:SetTitle("SurvivorDash", "Рывок")
	ContextActionService:SetTitle("SurvivorDive", "Нырок")
end

-- Setup ---------------------------------------------------------------------------------------

local function joints(torso: Instance?, names: { string }): { Motor6D }
	local found = {}
	for _, name in names do
		local joint = torso and torso:FindFirstChild(name)
		if joint and joint:IsA("Motor6D") then
			table.insert(found, joint)
		end
	end
	return found
end

local function cleanup()
	local current = rig
	if not current then
		return
	end
	for _, connection in current.connections do
		connection:Disconnect()
	end
	if current.humanoid.Parent then
		current.humanoid.CameraOffset = Vector3.zero
	end
	rig = nil
end

local function setup(character: Model)
	cleanup()
	wantRun, crouch = false, false
	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or not root or not root:IsA("BasePart") then
		return
	end
	if
		character:GetAttribute("Role") == "Bigfoot"
		or humanoid.RigType ~= Enum.HumanoidRigType.R6
	then
		return
	end
	local animator = humanoid:WaitForChild("Animator", 10)
	if not animator or not animator:IsA("Animator") then
		return
	end
	-- This controller replaces the default Animate script.
	local animate = character:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		track:Stop(0)
	end

	local tracks: { [string]: AnimationTrack } = {}
	local weights: { [string]: number } = {}
	for name, clip in Animations :: { [string]: Clip } do
		local isLocomotion = table.find(LOCOMOTION, name) ~= nil
		local priority = if isLocomotion
			then Enum.AnimationPriority.Movement
			elseif
				name:find("Dash")
				or name:find("Dive")
				or name:find("Vault")
				or name:find("Roll")
			then Enum.AnimationPriority.Action2
			else Enum.AnimationPriority.Action
		tracks[name] = loadTrack(animator, name, clip, priority)
		weights[name] = 0
	end
	for _, name in LOCOMOTION do
		tracks[name]:Play(0, MIN_WEIGHT, 1)
	end
	weights.Idle = 1
	tracks.Idle:AdjustWeight(1, 0)

	local torso = character:WaitForChild("Torso", 5)
	local rootJoint = root:FindFirstChild("RootJoint")
	local neck = torso and torso:FindFirstChild("Neck")
	local attachment = Instance.new("Attachment")
	attachment.Name = "MovementMover"
	attachment.Parent = root
	local mover = Instance.new("LinearVelocity")
	mover.Name = "MovementMover"
	mover.Attachment0 = attachment
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	mover.PrimaryTangentAxis = Vector3.xAxis
	mover.SecondaryTangentAxis = Vector3.zAxis
	-- No force limit: with one the Humanoid's own walk force adds on top and a dive ran at
	-- DIVE_SPEED + RUN_SPEED (measured 36 instead of 24).
	mover.ForceLimitsEnabled = false
	mover.Enabled = false
	mover.Parent = root

	local _, yaw = root.CFrame:ToOrientation()
	local current: Rig = {
		character = character,
		humanoid = humanoid,
		root = root,
		animator = animator,
		tracks = tracks,
		weights = weights,
		rootJoint = if rootJoint and rootJoint:IsA("Motor6D") then rootJoint else nil,
		neck = if neck and neck:IsA("Motor6D") then neck else nil,
		hips = joints(torso, { "Left Hip", "Right Hip" }),
		shoulders = joints(torso, { "Left Shoulder", "Right Shoulder" }),
		cameraFocus = root.Position,
		rootC0 = if rootJoint and rootJoint:IsA("Motor6D") then rootJoint.C0 else CFrame.identity,
		neckC0 = if neck and neck:IsA("Motor6D") then neck.C0 else CFrame.identity,
		mover = mover,
		lean = Vector2.zero,
		head = Vector2.zero,
		lastVelocity = Vector3.zero,
		lastYaw = yaw,
		busyUntil = 0,
		fallSpeed = 0,
		ignoreLandingUntil = 0,
		lastSpeed = 0,
		landedAt = 0,
		connections = {},
	}
	rig = current

	table.insert(
		current.connections,
		humanoid.StateChanged:Connect(function(_, new)
			if new == Enum.HumanoidStateType.Jumping then
				playOnce(current, "Jump", 1, 0.08)
			elseif new == Enum.HumanoidStateType.Freefall then
				current.fallSpeed = 0
				task.delay(if current.tracks.Jump.IsPlaying then 0.25 else 0.15, function()
					if
						humanoid:GetState() == Enum.HumanoidStateType.Freefall
						and rig == current
					then
						current.tracks.Fall:Play(0.25)
					end
				end)
			elseif new == Enum.HumanoidStateType.Landed then
				current.tracks.Fall:Stop(0.1)
				current.tracks.Jump:Stop(0.1)
				current.landedAt = os.clock()
				land(current, current.fallSpeed)
				current.fallSpeed = 0
			elseif
				new == Enum.HumanoidStateType.Running or new == Enum.HumanoidStateType.Climbing
			then
				current.tracks.Fall:Stop(0.15)
			end
		end)
	)
	table.insert(
		current.connections,
		RunService.PreAnimation:Connect(function(dt)
			step(current, dt)
		end)
	)
	table.insert(
		current.connections,
		RunService.PreSimulation:Connect(function()
			toneRun(current)
		end)
	)
	table.insert(
		current.connections,
		RunService.PreRender:Connect(function(dt)
			followCamera(current, dt)
		end)
	)
	local function onAttributes()
		updateBar(character)
		-- Keep the local flags in step with the server (e.g. exhausted while Shift is held).
		local mode = character:GetAttribute("MoveMode")
		if mode == "Crouch" ~= crouch and mode ~= nil then
			crouch = mode == "Crouch"
		end
	end
	for _, name in { "Stamina", "MoveMode", "Exhausted" } do
		table.insert(
			current.connections,
			character:GetAttributeChangedSignal(name):Connect(onAttributes)
		)
	end
	table.insert(
		current.connections,
		humanoid.Died:Connect(function()
			if gui then
				gui.Enabled = false
			end
			cleanup()
		end)
	)
	onAttributes()
end

function SurvivorMovementController.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local found = remotes:WaitForChild("SurvivorMovement")
	if found:IsA("RemoteEvent") then
		remote = found
		found.OnClientEvent:Connect(function(kind, action)
			-- The server refused a predicted action: nothing to undo, the cooldown and
			-- stamina attributes are already authoritative.
			if kind == "Rejected" and typeof(action) == "string" then
				warn(`[SurvivorMovement] server rejected {action}`)
			end
		end)
	end
	buildBar()
	bindInput()
	player.CharacterAdded:Connect(function(character)
		task.spawn(setup, character)
	end)
	player.CharacterRemoving:Connect(cleanup)
	if player.Character then
		task.spawn(setup, player.Character)
	end
end

return SurvivorMovementController
