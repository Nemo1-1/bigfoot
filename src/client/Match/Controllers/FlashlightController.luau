--!strict
-- Flashlight on the client: F asks FlashlightSystem to switch it on / off, and every frame the
-- left arm of each character with FlashlightOn is turned to point the light. Your own arm aims
-- at the spot the camera looks at; other players' arms use their body yaw plus the replicated
-- FlashlightPitch attribute.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local TOGGLE_KEY = Enum.KeyCode.F
local CONVERGE_DISTANCE = 25 -- studs ahead of the camera where your beam centre lands
local AIM_SEND_INTERVAL = 0.1 -- seconds between pitch updates to the server
local AIM_SEND_THRESHOLD = 0.03 -- radians of change worth sending

local player = Players.LocalPlayer

local FlashlightController = {}

local remote: RemoteEvent
local posed: { [Motor6D]: boolean } = {}
local lastSentPitch = 0
local sendTimer = 0

local function shoulderOf(character: Model): (BasePart?, Motor6D?)
	local torso = character:FindFirstChild("Torso")
	if not torso or not torso:IsA("BasePart") then
		return nil, nil
	end
	local shoulder = torso:FindFirstChild("Left Shoulder")
	if not shoulder or not shoulder:IsA("Motor6D") then
		return nil, nil
	end
	return torso, shoulder
end

-- The haze beam starts right next to your camera, in first person it is a flat grey wedge.
-- Others still see it; on your own flashlight it is switched off (locally only).
local function hideOwnHaze(character: Model)
	local held = character:FindFirstChild("HeldFlashlight")
	if not held or held:GetAttribute("HazeHidden") then
		return
	end
	for _, descendant in held:GetDescendants() do
		if descendant:IsA("Beam") then
			descendant.Enabled = false
		end
	end
	held:SetAttribute("HazeHidden", true)
end

local function aimFor(character: Model, shoulderPosition: Vector3): Vector3?
	if character == player.Character then
		local camera = workspace.CurrentCamera
		if not camera then
			return nil
		end
		local view = camera.CFrame
		local target = view.Position + view.LookVector * CONVERGE_DISTANCE
		return (target - shoulderPosition).Unit
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local pitch = character:GetAttribute("FlashlightPitch")
	local angle = if typeof(pitch) == "number" then pitch else 0
	return (root.CFrame.Rotation * CFrame.Angles(angle, 0, 0)).LookVector
end

-- Where the torso is this frame. Torso.CFrame still holds last frame's pose (the run clip bobs
-- and leans it every frame), so it is rebuilt from the root and this frame's RootJoint pose.
local function torsoFrame(character: Model, torso: BasePart): CFrame
	local root = character:FindFirstChild("HumanoidRootPart")
	local rootJoint = root and root:FindFirstChild("RootJoint")
	if not root or not root:IsA("BasePart") or not rootJoint or not rootJoint:IsA("Motor6D") then
		return torso.CFrame
	end
	return root.CFrame * rootJoint.C0 * rootJoint.Transform * rootJoint.C1:Inverse()
end

-- Motor6D: Part1 = Part0 * C0 * Transform * C1:Inverse(). We want the arm's -Y along the aim.
local function pose(character: Model, active: { [Motor6D]: boolean })
	local torso, shoulder = shoulderOf(character)
	if not torso or not shoulder then
		return
	end
	local joint = torsoFrame(character, torso) * shoulder.C0
	local aim = aimFor(character, joint.Position)
	if not aim then
		return
	end
	local up = -aim
	local right = joint.RightVector
	right -= up * right:Dot(up)
	if right.Magnitude < 1e-3 then
		right = joint.LookVector
	end
	local arm = CFrame.fromMatrix(Vector3.zero, right.Unit, up)
	shoulder.Transform = joint.Rotation:Inverse() * arm * shoulder.C1.Rotation
	active[shoulder] = true
end

local function sendAim(dt: number)
	sendTimer += dt
	if sendTimer < AIM_SEND_INTERVAL then
		return
	end
	sendTimer = 0
	local character = player.Character
	local camera = workspace.CurrentCamera
	if not character or not camera or character:GetAttribute("FlashlightOn") ~= true then
		return
	end
	local pitch = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))
	if math.abs(pitch - lastSentPitch) >= AIM_SEND_THRESHOLD then
		lastSentPitch = pitch
		remote:FireServer("Aim", pitch)
	end
end

local function step(dt: number)
	local active: { [Motor6D]: boolean } = {}
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if character and character:GetAttribute("FlashlightOn") == true then
			pose(character, active)
			if other == player then
				hideOwnHaze(character)
			end
		end
	end
	-- Arms whose light just went off go back to the animation.
	for shoulder in posed do
		if not active[shoulder] and shoulder.Parent then
			shoulder.Transform = CFrame.identity
		end
	end
	posed = active
	sendAim(dt)
end

function FlashlightController.init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	remote = remotes:WaitForChild("Flashlight") :: RemoteEvent
end

function FlashlightController.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or input.KeyCode ~= TOGGLE_KEY then
			return
		end
		remote:FireServer("Toggle")
	end)
	-- After the Animator wrote this frame's pose, before physics: our Transform wins.
	RunService.PreSimulation:Connect(step)
end

return FlashlightController
