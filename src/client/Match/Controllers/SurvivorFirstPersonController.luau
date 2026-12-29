--!strict
-- Survivors play in first person only (2026-12-07, Ne_MOoon), with a "real" first-person view
-- instead of Roblox's rigid LockFirstPerson camera: a scripted camera at the eyes that
--   * keeps your own body visible (torso, arms, legs, held items; head and hats are hidden), so
--     looking down shows the chest and the animations play in front of you;
--   * bobs and rolls with the steps (more when running, little when crouching), leans into
--     strafing, dips on landings, and follows the body's height smoothly (crouch, dive, vault);
--   * turns the body to where you look, so strafing, dash (Q) and dive (X) still work.
-- Bigfoot keeps its own camera (BigfootCameraController: V toggles first/third person, Alt
-- orbits), so characters with the Role attribute "Bigfoot" are left alone. Also set in
-- match.project.json (StarterPlayer.CameraMode) and in the Studio-only HorrorEffects script,
-- which used to force third person for survivors.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local RENDER_STEP_NAME = "SurvivorFirstPerson"

local MOUSE_SENSITIVITY = 0.0035 -- rad per pixel, times the Roblox sensitivity setting
local STICK_SENSITIVITY = 2.6 -- rad/s at full right-stick deflection
local PITCH_LIMIT = math.rad(85)
local EYE_UP = 0.2 -- above the centre of the head
local EYE_FORWARD = 0.5 -- ahead of the body, so the chest shows when looking down
local HEIGHT_RATE = 14 -- 1/s, how fast the eye height follows the body
local TURN_RATE = 22 -- 1/s, how fast the body turns to where you look
local STRIDE_LENGTH = 7 -- studs per full stride (two steps)
local BOB_UP = 0.07 -- studs, vertical bob at walking speed
local BOB_SIDE = 0.05
local BOB_ROLL = 0.7 -- degrees
local BOB_BLEND_RATE = 8
local WALK_SPEED_REF = 10
local STRAFE_ROLL = 1.8 -- degrees at run speed
local ROLL_RATE = 8
local LAND_SPRING = 140
local LAND_DAMPING = 16
local LAND_MIN_FALL = 20 -- studs/s of fall speed before a landing is felt
local VISIBILITY_INTERVAL = 0.2

local SurvivorFirstPersonController = {}

local player = Players.LocalPlayer
local active = false
local yaw, pitch = 0, 0
local eyeY = 0
local bobPhase = 0
local bobAmount = 0
local roll = 0
local dip, dipVelocity = 0, 0
local wasGrounded = true
local lastVelocityY = 0
local visibilityTimer = 0
local lastCharacter: Model? = nil

local function approach(value: number, target: number, rate: number, dt: number): number
	return value + (target - value) * (1 - math.exp(-rate * dt))
end

local function survivorParts(): (Model?, Humanoid?, BasePart?, BasePart?)
	local character = player.Character
	if not character or character:GetAttribute("Role") == "Bigfoot" then
		return nil, nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local head = character:FindFirstChild("Head")
	if not humanoid or humanoid.Health <= 0 then
		return nil, nil, nil, nil
	end
	if not root or not root:IsA("BasePart") or not head or not head:IsA("BasePart") then
		return nil, nil, nil, nil
	end
	return character, humanoid, root, head
end

-- Head, hats and hair are hidden for you; everything else (body, arms, tools) stays visible.
-- Hidden under a bed (HideSystem), the whole body is hidden so it does not block the view.
local function applyBodyVisibility(character: Model)
	local prone = character:GetAttribute("Hidden") or character:GetAttribute("Grabbed")
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			local parent = descendant.Parent
			local hidden = prone
				or descendant.Name == "Head"
				or (parent ~= nil and parent:IsA("Accessory"))
			descendant.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

local function release()
	if not active then
		return
	end
	active = false
	RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
	end
	local character = lastCharacter
	if character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.AutoRotate = true
		end
		for _, descendant in character:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.LocalTransparencyModifier = 0
			end
		end
	end
	lastCharacter = nil
end

local function stickLook(): Vector2
	for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			local position = input.Position
			if position.Magnitude > 0.15 then
				return Vector2.new(position.X, position.Y)
			end
		end
	end
	return Vector2.zero
end

local function update(dt: number)
	if player:GetAttribute("InCutscene") then
		return
	end
	local character, humanoid, root, head = survivorParts()
	if not character or not humanoid or not root or not head then
		release()
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = false

	-- Look.
	local sensitivity = UserSettings():GetService("UserGameSettings").MouseSensitivity
	local mouse = UserInputService:GetMouseDelta()
	local stick = stickLook()
	yaw -= mouse.X * MOUSE_SENSITIVITY * sensitivity + stick.X * STICK_SENSITIVITY * dt
	pitch = math.clamp(
		pitch - mouse.Y * MOUSE_SENSITIVITY * sensitivity + stick.Y * STICK_SENSITIVITY * dt,
		-PITCH_LIMIT,
		PITCH_LIMIT
	)

	-- The body faces where you look, except while an action moves it on its own (vault arc).
	humanoid.AutoRotate = false
	if
		not humanoid.PlatformStand
		and not root.Anchored
		and not player:GetAttribute("TruckSeat")
	then
		local _, bodyYaw = root.CFrame:ToOrientation()
		local diff = (yaw - bodyYaw + math.pi) % (2 * math.pi) - math.pi
		local newYaw = bodyYaw + diff * (1 - math.exp(-TURN_RATE * dt))
		root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, newYaw, 0)
	end

	visibilityTimer -= dt
	if visibilityTimer <= 0 then
		visibilityTimer = VISIBILITY_INTERVAL
		applyBodyVisibility(character)
	end

	-- Movement feel.
	local velocity = root.AssemblyLinearVelocity
	local flatVelocity = Vector3.new(velocity.X, 0, velocity.Z)
	local speed = flatVelocity.Magnitude
	local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
	if grounded and not wasGrounded then
		local fall = -lastVelocityY
		if fall > LAND_MIN_FALL then
			dipVelocity = -math.clamp(fall * 0.05, 1, 3.5)
		end
	end
	wasGrounded = grounded
	lastVelocityY = velocity.Y

	local walking = grounded and speed > 1
	bobAmount = approach(bobAmount, if walking then 1 else 0, BOB_BLEND_RATE, dt)
	bobPhase = (bobPhase + dt * speed / STRIDE_LENGTH * 2 * math.pi) % (2 * math.pi)
	local strength = math.clamp(speed / WALK_SPEED_REF, 0, 1.6) * bobAmount
	local bobY = math.sin(bobPhase * 2) * BOB_UP * strength
	local bobX = math.sin(bobPhase) * BOB_SIDE * strength
	local bobRoll = math.sin(bobPhase) * BOB_ROLL * strength

	local rightVector = CFrame.Angles(0, yaw, 0).RightVector
	local strafe = flatVelocity:Dot(rightVector) / 18
	roll = approach(roll, -strafe * STRAFE_ROLL, ROLL_RATE, dt)

	dipVelocity += (-LAND_SPRING * dip - LAND_DAMPING * dipVelocity) * dt
	dip += dipVelocity * dt

	-- Eye position: ahead of the body, the height follows the head (crouch, dive, vault) softly.
	local targetY = head.Position.Y + EYE_UP
	if eyeY == 0 or math.abs(eyeY - targetY) > 6 then
		eyeY = targetY
	end
	eyeY = approach(eyeY, targetY, HEIGHT_RATE, dt)
	local look = CFrame.Angles(0, yaw, 0)
	local forward = look.LookVector
	-- With a horizontal body the eyes need to follow the head.
	local hidden = character:GetAttribute("Hidden") or character:GetAttribute("Grabbed")
	local eyeBase = if hidden then head.Position else root.Position
	local position = Vector3.new(eyeBase.X, eyeY, eyeBase.Z)
		+ forward * (if hidden then 0 else EYE_FORWARD)

	local rotation = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	camera.CFrame = CFrame.new(position)
		* rotation
		* CFrame.new(bobX, bobY + dip, 0)
		* CFrame.Angles(0, 0, math.rad(bobRoll + roll))
end

-- Turns the look by radians (weapon recoil). Shows on the next frame.
function SurvivorFirstPersonController.addLook(yawBy: number, pitchBy: number)
	yaw += yawBy
	pitch = math.clamp(pitch + pitchBy, -PITCH_LIMIT, PITCH_LIMIT)
end

local function activate(character: Model)
	if active then
		return
	end
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root or not root:IsA("BasePart") or player.Character ~= character or active then
		return
	end
	active = true
	lastCharacter = character
	local _, startYaw = root.CFrame:ToOrientation()
	yaw, pitch = startYaw, 0
	eyeY = 0
	bobPhase, bobAmount, roll, dip, dipVelocity = 0, 0, 0, 0, 0
	wasGrounded, lastVelocityY = true, 0
	visibilityTimer = 0
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, update)
end

local function apply(character: Model?)
	if character == nil or character:GetAttribute("Role") == "Bigfoot" then
		release()
		return -- Bigfoot's camera is handled by HorrorEffects and BigfootCameraController
	end
	player.CameraMode = Enum.CameraMode.LockFirstPerson
	task.defer(function()
		if player.Character == character and character:GetAttribute("Role") ~= "Bigfoot" then
			activate(character)
		end
	end)
end

local function watch(character: Model)
	release()
	apply(character)
	character:GetAttributeChangedSignal("Role"):Connect(function()
		apply(character)
	end)
end

function SurvivorFirstPersonController.start()
	player:GetAttributeChangedSignal("TruckSeat"):Connect(function()
		local truck = workspace:FindFirstChild("EscapePickup")
		if truck and player:GetAttribute("TruckSeat") then
			local _, direction = (truck.Body_Node.Body.CFrame * CFrame.Angles(0, math.pi / 2, 0)):ToOrientation()
			yaw, pitch = direction, 0
		end
	end)
	if player.Character then
		watch(player.Character)
	end
	player.CharacterAdded:Connect(watch)
	player.CharacterRemoving:Connect(release)
end

return SurvivorFirstPersonController
