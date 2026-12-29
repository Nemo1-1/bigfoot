--!strict
-- Camera for the local Bigfoot, two modes (V switches):
--  * First person: the camera sits at the eyes, a little in front of the face, so the head
--    and fur never block the view; it follows the animated Head bone, so steps give a
--    natural bob, plus a lean (roll) into turns and strafes and a small sway with the steps.
--  * Third person: an orbit camera behind Bigfoot that doesn't clip through walls; mouse
--    wheel zooms. Hold Alt for free look: the body keeps its yaw (BigfootMotionController
--    reads the attribute) so you can orbit around and watch the animations from any side.
-- The starting mode comes from Config.Test.BIGFOOT_THIRD_PERSON.
-- Look input: mouse, right thumbstick, touch drag.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Grab = require(ReplicatedStorage.Shared.BigfootGrab)

local RENDER_STEP_NAME = "BigfootCamera"
local FREE_LOOK_ATTRIBUTE = "BigfootFreeLook" -- on LocalPlayer, read by BigfootMotionController
local TOGGLE_KEY = Enum.KeyCode.V
local FREE_LOOK_KEY = Enum.KeyCode.LeftAlt

local FIELD_OF_VIEW = 75
local PITCH_LIMIT = math.rad(80)
local MOUSE_SENSITIVITY = 0.0035 -- rad per pixel, multiplied by the Roblox sensitivity setting
local GAMEPAD_SPEED = math.rad(220) -- rad/s at full stick
local TOUCH_SENSITIVITY = 0.006

-- First person
local EYE_FORWARD = 0.28 -- studs ahead of the head bone: past the snout and brow ridge, so the face stays behind
local EYE_UP = 0.2 -- the eyes sit slightly above the head bone
local POSITION_RATE = 18 -- 1/s, follow speed for the eye position (smooths bone jitter)
local TURN_LEAN = 0.012 -- roll per rad/s of body turn speed
local STRAFE_LEAN = math.rad(1.2) -- roll at full sideways speed
local STEP_ROLL = math.rad(0.6) -- roll from the head swaying between steps
local LEAN_RATE = 6 -- 1/s
local MAX_LEAN = math.rad(4)

-- Third person
local ORBIT_HEIGHT = 3 -- pivot above HumanoidRootPart (chest height on a ~9-stud Bigfoot)
local CROUCH_ORBIT_HEIGHT = 1.6 -- lower while crouched (character attribute Crouching)
local CROUCH_PIVOT_RATE = 6 -- 1/s, smoothing of the pivot height
local ORBIT_DISTANCE = 16
local ORBIT_MIN, ORBIT_MAX = 7, 30
local ZOOM_STEP = 3
local WALL_MARGIN = 0.8 -- keep the camera this far in front of whatever it hits
local DISTANCE_RATE = 12 -- 1/s, how fast the camera returns after a wall stops blocking it

local BigfootCameraController = {}

local yaw, pitch, roll = 0, 0, 0
local gripView, gripPitch = 0, 0
local eyeLocal: Vector3? = nil -- eye position in HumanoidRootPart space (smoothed)
local lastBodyYaw: number? = nil
local gamepadLook = Vector2.zero
local touchLook = Vector2.zero
local active = false
local thirdPerson = Config.Test.BIGFOOT_THIRD_PERSON
local orbitDistance = ORBIT_DISTANCE
local shownDistance = ORBIT_DISTANCE
local pivotHeight = ORBIT_HEIGHT
local meshes: { [BasePart]: number } = {}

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

local function setFreeLook(on: boolean)
	Players.LocalPlayer:SetAttribute(FREE_LOOK_ATTRIBUTE, on)
end

local function visibility(first: boolean)
	Players.LocalPlayer:SetAttribute("BeastFirstPerson", first)
	for mesh, original in meshes do
		mesh.LocalTransparencyModifier = if first then 1 else original
	end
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
	setFreeLook(false)
	eyeLocal = nil
	gripView, gripPitch = 0, 0
	lastBodyYaw = nil
	visibility(false)
	table.clear(meshes)
end

local function firstPersonCFrame(root: BasePart, head: Bone, dt: number): CFrame
	-- Smooth only the head's motion relative to the body: smoothing the world position
	-- would make the camera trail behind a walking Bigfoot and sink into its head.
	local rootFrame = root.CFrame
	local bodyFrame = rootFrame.Rotation
	local headPos = head.TransformedWorldCFrame.Position
	local localHead = rootFrame:PointToObjectSpace(headPos)
	local target = Vector3.new(
		localHead.X * 0.3,
		localHead.Y + EYE_UP,
		math.max(-1.55, localHead.Z - EYE_FORWARD)
	)
	local holding = root.Parent and root.Parent:GetAttribute("Grabbing")
	gripView += ((if holding then 1 else 0) - gripView) * approachFactor(10, dt)
	local started = holding and root.Parent and root.Parent:GetAttribute("GrabStartedAt")
	local lift = if typeof(started) == "number"
		then Grab.lift(workspace:GetServerTimeNow() - started)
		else 0
	gripPitch += (math.rad(30 * lift - 24) * gripView - gripPitch) * approachFactor(12, dt)
	target = target:Lerp(Vector3.new(-0.35, 2.25 + localHead.Y * 0.13, 0.85), gripView)
	local eye = eyeLocal
	eyeLocal = if eye then eye:Lerp(target, approachFactor(POSITION_RATE, dt)) else target
	local eyePosition = rootFrame * (eyeLocal :: Vector3)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { root.Parent :: Instance }
	params.RespectCanCollide = true
	local obstruction = workspace:Raycast(root.Position, eyePosition - root.Position, params)
	if obstruction then
		eyePosition = obstruction.Position + obstruction.Normal * 0.25
	end

	local _, bodyYaw = rootFrame:ToOrientation()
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

	return CFrame.new(eyePosition)
		* CFrame.Angles(0, yaw - math.rad(31) * gripView, 0)
		* CFrame.Angles(math.clamp(pitch + gripPitch, -PITCH_LIMIT, PITCH_LIMIT), 0, 0)
		* CFrame.Angles(0, 0, roll)
end

local function thirdPersonCFrame(character: Model, root: BasePart, dt: number): CFrame
	local wanted = if character:GetAttribute("Crouching") == true
		then CROUCH_ORBIT_HEIGHT
		else ORBIT_HEIGHT
	pivotHeight += (wanted - pivotHeight) * (1 - math.exp(-CROUCH_PIVOT_RATE * dt))
	local pivot = root.Position + Vector3.new(0, pivotHeight, 0)
	local rotation = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	local back = rotation.LookVector * -1
	-- Don't let walls and trees get between the camera and Bigfoot.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local hit = workspace:Raycast(pivot, back * orbitDistance, params)
	local allowed = if hit
		then math.max((hit.Position - pivot).Magnitude - WALL_MARGIN, 1)
		else orbitDistance
	-- Snap in when blocked, ease back out when free.
	shownDistance = if allowed < shownDistance
		then allowed
		else shownDistance + (allowed - shownDistance) * approachFactor(DISTANCE_RATE, dt)
	roll = 0
	return CFrame.new(pivot + back * shownDistance) * rotation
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
	-- Body and face share a skinned mesh. Hide only the local skin.
	thirdPerson = Config.Test.BIGFOOT_THIRD_PERSON
	for _, part in character:GetChildren() do
		if part:IsA("MeshPart") then
			meshes[part] = part.LocalTransparencyModifier
		end
	end
	visibility(not thirdPerson)

	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FIELD_OF_VIEW
	local _, startYaw = root.CFrame:ToOrientation()
	yaw, pitch, roll = startYaw, math.rad(-10), 0
	shownDistance = orbitDistance
	active = true

	RunService:BindToRenderStep(RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt)
		if not root.Parent then
			stop()
			return
		end
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter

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

		camera.CFrame = if thirdPerson
			then thirdPersonCFrame(character, root, dt)
			else firstPersonCFrame(root, head :: Bone, dt)
	end)
end

function BigfootCameraController.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if not active or processed then
			return
		end
		if input.KeyCode == TOGGLE_KEY then
			thirdPerson = not thirdPerson
			setFreeLook(false)
			eyeLocal = nil
			visibility(not thirdPerson)
		elseif input.KeyCode == FREE_LOOK_KEY and thirdPerson then
			setFreeLook(true)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == FREE_LOOK_KEY then
			setFreeLook(false)
		end
	end)
	UserInputService.InputChanged:Connect(function(input, processed)
		if not active then
			return
		end
		if input.KeyCode == Enum.KeyCode.Thumbstick2 then
			local v = Vector2.new(input.Position.X, input.Position.Y)
			gamepadLook = if v.Magnitude > 0.15 then v else Vector2.zero
		elseif
			input.UserInputType == Enum.UserInputType.MouseWheel
			and not processed
			and thirdPerson
		then
			orbitDistance =
				math.clamp(orbitDistance - input.Position.Z * ZOOM_STEP, ORBIT_MIN, ORBIT_MAX)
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
