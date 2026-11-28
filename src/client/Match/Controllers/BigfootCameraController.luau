--!strict
-- First-person camera for the local Bigfoot.
-- The camera sits at the eyes, a little in front of the face, so the head and fur never
-- block the view; it follows the animated Head bone, so steps give a natural bob.
-- On top of that: smoothed position, a lean (roll) into turns and strafes, and a small
-- side-to-side roll synced to the steps. Look input: mouse, right thumbstick, touch drag.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local RENDER_STEP_NAME = "BigfootCamera"
local EYE_FORWARD = 1.9 -- studs ahead of the head bone: past the snout and brow ridge, so the face stays behind
local EYE_UP = 0.3 -- the eyes sit slightly above the head bone
local FIELD_OF_VIEW = 75
local PITCH_LIMIT = math.rad(80)
local MOUSE_SENSITIVITY = 0.0035 -- rad per pixel, multiplied by the Roblox sensitivity setting
local GAMEPAD_SPEED = math.rad(220) -- rad/s at full stick
local TOUCH_SENSITIVITY = 0.006
local POSITION_RATE = 18 -- 1/s, follow speed for the eye position (smooths bone jitter)
local TURN_LEAN = 0.012 -- roll per rad/s of body turn speed
local STRAFE_LEAN = math.rad(1.2) -- roll at full sideways speed
local STEP_ROLL = math.rad(0.6) -- roll from the head swaying between steps
local LEAN_RATE = 6 -- 1/s
local MAX_LEAN = math.rad(4)

local BigfootCameraController = {}

local yaw, pitch, roll = 0, 0, 0
local eyeLocal: Vector3? = nil -- eye position in HumanoidRootPart space (smoothed)
local lastBodyYaw: number? = nil
local gamepadLook = Vector2.zero
local touchLook = Vector2.zero
local active = false

local function approachFactor(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

local function findBone(character: Model, name: string): Bone?
	for _, d in character:GetDescendants() do
		if d:IsA("Bone") and d.Name == name then
			return d
		end
	end
	return nil
end

local function stop()
	if not active then
		return
	end
	active = false
	RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	eyeLocal = nil
	lastBodyYaw = nil
end

local function setup(character: Model)
	stop()
	if character:GetAttribute("Role") ~= "Bigfoot" then
		return
	end
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	local head = findBone(character, "Head")
	if not head then
		warn("[BigfootCamera] no Head bone")
		return
	end
	-- Hide only the eyeballs: the camera sits right in front of them.
	local eyes = character:FindFirstChild("Bigfoot_Eyes")
	if eyes and eyes:IsA("BasePart") then
		eyes.LocalTransparencyModifier = 1
	end

	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FIELD_OF_VIEW
	local _, startYaw = root.CFrame:ToOrientation()
	yaw, pitch, roll = startYaw, 0, 0
	active = true

	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
		if not root.Parent then
			stop()
			return
		end
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter

		-- Look input --------------------------------------------------------------------
		local sensitivity = UserSettings():GetService("UserGameSettings").MouseSensitivity
		local mouse = UserInputService:GetMouseDelta()
		yaw -= mouse.X * MOUSE_SENSITIVITY * sensitivity
		pitch -= mouse.Y * MOUSE_SENSITIVITY * sensitivity
		yaw -= gamepadLook.X * GAMEPAD_SPEED * dt
		pitch += gamepadLook.Y * GAMEPAD_SPEED * dt
		yaw -= touchLook.X * TOUCH_SENSITIVITY
		pitch -= touchLook.Y * TOUCH_SENSITIVITY
		touchLook = Vector2.zero
		pitch = math.clamp(pitch, -PITCH_LIMIT, PITCH_LIMIT)

		-- Eye position from the animated head bone, ahead of the face --------------------
		-- Smooth only the head's motion relative to the body: smoothing the world position
		-- would make the camera trail behind a walking Bigfoot and sink into its head.
		local rootFrame = root.CFrame
		local bodyFrame = rootFrame.Rotation
		local headPos = head.TransformedWorldCFrame.Position
		local target = rootFrame:PointToObjectSpace(headPos) + Vector3.new(0, EYE_UP, -EYE_FORWARD)
		local eye = eyeLocal
		eyeLocal = if eye then eye:Lerp(target, approachFactor(POSITION_RATE, dt)) else target
		local eyePosition = rootFrame * (eyeLocal :: Vector3)

		-- Lean into turns and strafes, plus a small sway with the steps ------------------
		local _, bodyYaw = root.CFrame:ToOrientation()
		local turnSpeed = 0
		if lastBodyYaw and dt > 0 then
			turnSpeed = ((bodyYaw - lastBodyYaw + math.pi) % (2 * math.pi) - math.pi) / dt
		end
		lastBodyYaw = bodyYaw
		local localVelocity = bodyFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
		local headSway = bodyFrame:VectorToObjectSpace(headPos - root.Position).X
		local targetRoll = -turnSpeed * TURN_LEAN
			- (localVelocity.X / 16) * STRAFE_LEAN
			- headSway * STEP_ROLL
		targetRoll = math.clamp(targetRoll, -MAX_LEAN, MAX_LEAN)
		roll += (targetRoll - roll) * approachFactor(LEAN_RATE, dt)

		camera.CFrame = CFrame.new(eyePosition)
			* CFrame.Angles(0, yaw, 0)
			* CFrame.Angles(pitch, 0, 0)
			* CFrame.Angles(0, 0, roll)
	end)
end

function BigfootCameraController.start()
	UserInputService.InputChanged:Connect(function(input, processed)
		if not active then
			return
		end
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			local v = Vector2.new(input.Position.X, input.Position.Y)
			gamepadLook = if v.Magnitude > 0.15 then v else Vector2.zero
		elseif input.UserInputType == Enum.UserInputType.Touch and not processed then
			-- Right half of the screen looks around; the left half is the move thumbstick.
			if input.Position.X > workspace.CurrentCamera.ViewportSize.X / 2 then
				touchLook += Vector2.new(input.Delta.X, input.Delta.Y)
			end
		end
	end)

	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(setup)
	player.CharacterRemoving:Connect(stop)
	if player.Character then
		task.spawn(setup, player.Character)
	end
end

return BigfootCameraController
