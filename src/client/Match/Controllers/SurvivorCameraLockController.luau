--!strict
-- Camera lock for survivors on Ctrl: an over-the-shoulder camera, the cursor locked in the
-- middle, and the body turned to where the camera looks, so you can strafe and dash sideways
-- while watching Bigfoot. Ctrl again returns to the normal Roblox camera.
-- Roblox's own lock sits on Shift, our run key, so it is switched off for the place
-- (StarterPlayer.EnableMouseLockOption = false in match.project.json); ours is a small
-- scripted camera (same approach as BigfootCameraController) that only runs while locked.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local RENDER_STEP_NAME = "SurvivorCameraLock"
local CURSOR = "rbxasset://textures/MouseLockedCursor.png"

local SHOULDER = Vector3.new(1.75, 0, 0) -- same offset as Roblox's shift lock
local PIVOT_HEIGHT = 1.5 -- above HumanoidRootPart, at the head
local PITCH_LIMIT = math.rad(75)
local MOUSE_SENSITIVITY = 0.0035 -- rad per pixel, times the Roblox sensitivity setting
local ZOOM_MIN, ZOOM_MAX, ZOOM_STEP = 4, 25, 2
local FOLLOW_RATE = 10 -- 1/s, like the soft follow of the normal camera
local FOLLOW_RATE_Y = 6
local TURN_RATE = 20 -- 1/s, how fast the body turns to the camera
local WALL_MARGIN = 0.5
local DISTANCE_RATE = 10 -- 1/s, easing back out after a wall stops blocking

local SurvivorCameraLockController = {}

local player = Players.LocalPlayer
local locked = false
local yaw, pitch = 0, 0
local zoom = 12
local shownDistance = 12
local focus: Vector3? = nil

local function approachFactor(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

local function survivorParts(): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character or character:GetAttribute("Role") == "Bigfoot" then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, root
end

local function unlock()
	if not locked then
		return
	end
	locked = false
	RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIcon = ""
	local _, humanoid = survivorParts()
	if humanoid then
		humanoid.AutoRotate = true
	end
	focus = nil
end

local function update(dt: number)
	local character, humanoid, root = survivorParts()
	if not character or not humanoid or not root then
		unlock()
		return
	end
	local camera = workspace.CurrentCamera
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter

	local sensitivity = UserSettings():GetService("UserGameSettings").MouseSensitivity
	local mouse = UserInputService:GetMouseDelta()
	yaw -= mouse.X * MOUSE_SENSITIVITY * sensitivity
	pitch = math.clamp(pitch - mouse.Y * MOUSE_SENSITIVITY * sensitivity, -PITCH_LIMIT, PITCH_LIMIT)

	-- The body faces the camera, except while an action moves it on its own (vault arc).
	humanoid.AutoRotate = false
	if not humanoid.PlatformStand then
		local _, bodyYaw = root.CFrame:ToOrientation()
		local diff = (yaw - bodyYaw + math.pi) % (2 * math.pi) - math.pi
		local newYaw = bodyYaw + diff * approachFactor(TURN_RATE, dt)
		root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, newYaw, 0)
	end

	-- Soft follow of the body, slower vertically.
	local target = root.Position + Vector3.new(0, PIVOT_HEIGHT, 0)
	local current = focus or target
	if (current - target).Magnitude > 12 then
		current = target
	end
	local a, ay = approachFactor(FOLLOW_RATE, dt), approachFactor(FOLLOW_RATE_Y, dt)
	current = Vector3.new(
		current.X + (target.X - current.X) * a,
		current.Y + (target.Y - current.Y) * ay,
		current.Z + (target.Z - current.Z) * a
	)
	focus = current

	local rotation = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	local pivot = current + rotation:VectorToWorldSpace(SHOULDER)
	local back = -rotation.LookVector
	-- Keep walls and trees from coming between the camera and the survivor.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(pivot, back * zoom, params)
	local allowed = if hit
		then math.max((hit.Position - pivot).Magnitude - WALL_MARGIN, 0.5)
		else zoom
	shownDistance = if allowed < shownDistance
		then allowed
		else shownDistance + (allowed - shownDistance) * approachFactor(DISTANCE_RATE, dt)
	camera.CFrame = CFrame.new(pivot + back * shownDistance) * rotation
end

local function lock()
	local _, _, root = survivorParts()
	if locked or not root then
		return
	end
	locked = true
	-- Start from wherever the normal camera is, so the switch doesn't jump.
	local camera = workspace.CurrentCamera
	local rx, ry = camera.CFrame:ToOrientation()
	yaw, pitch = ry, math.clamp(rx, -PITCH_LIMIT, PITCH_LIMIT)
	local pivotNow = root.Position + Vector3.new(0, PIVOT_HEIGHT, 0)
	zoom = math.clamp((camera.CFrame.Position - pivotNow).Magnitude, ZOOM_MIN, ZOOM_MAX)
	shownDistance = zoom
	focus = nil
	camera.CameraType = Enum.CameraType.Scriptable
	UserInputService.MouseIcon = CURSOR
	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, update)
end

function SurvivorCameraLockController.start()
	ContextActionService:BindAction("SurvivorCameraLock", function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			if locked then
				unlock()
			else
				lock()
			end
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl)

	UserInputService.InputChanged:Connect(function(input, processed)
		if locked and not processed and input.UserInputType == Enum.UserInputType.MouseWheel then
			zoom = math.clamp(zoom - input.Position.Z * ZOOM_STEP, ZOOM_MIN, ZOOM_MAX)
		end
	end)
	player.CharacterRemoving:Connect(unlock)
end

return SurvivorCameraLockController
