--!strict
-- Client-only, depth-tested boot prints. Fresh tracks still glow gold, a wounded
-- survivor leaves rust-red tracks. No live position, player label or outline.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Scent = require(ReplicatedStorage.Shared.BigfootScentConfig)

local notice = require(script.Parent.BigfootGrabController).notice
local BigfootScentController = {}
local player = Players.LocalPlayer
local remote: RemoteEvent?
local COPPER = Color3.fromRGB(208, 87, 29)
local GOLD = Color3.fromRGB(255, 215, 115)
local RUST = Color3.fromRGB(172, 30, 28)
local CRIMSON = Color3.fromRGB(255, 86, 63)
local WHITE = Color3.new(1, 1, 1)
local COLD = Color3.fromRGB(209, 230, 246)

local function mist(host: Part, color: Color3, direction: Vector3)
	local fx = Instance.new("ParticleEmitter")
	fx.Name = "Scent"
	fx.Texture = "rbxasset://textures/particles/smoke_main.dds"
	fx.LightEmission = 0.87
	fx.LightInfluence = 0
	fx.Color = ColorSequence.new(color, color:Lerp(WHITE, 0.35))
	fx.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.85),
		NumberSequenceKeypoint.new(0.2, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	fx.Size = NumberSequence.new(0.55, 1.85)
	fx.Rate = 3
	fx.Speed = NumberRange.new(1.25, 2)
	fx.Acceleration = direction * 1.15
	fx.SpreadAngle = Vector2.new(11, 11)
	fx.RotSpeed = NumberRange.new(-65, 65)
	fx.Lifetime = NumberRange.new(0.8, 1.25)
	fx.Parent = host
	fx:Emit(1)
end

-- Three forefoot treads, a gap under the arch, and a narrower rounded heel.
local function footprint(folder: Folder, stamp: Scent.Footprint, start: number, wisp: boolean)
	local freshness = math.clamp(1 - (start - stamp.time) / Scent.HISTORY, 0, 1)
	local color = if stamp.wounded
		then RUST:Lerp(CRIMSON, freshness)
		else COPPER:Lerp(GOLD, freshness)
	local frame = stamp.frame
	local function tread(name: string, shape: Enum.PartType, size: Vector3, offset: CFrame): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		part.CastShadow = false
		part.Shape = shape
		part.Size = size
		part.CFrame = frame * offset
		part.Material = Enum.Material.Neon
		part.Color = color
		part.Transparency = 0.44 - freshness * 0.38
		part.Parent = folder
		return part
	end

	local flat = CFrame.Angles(0, 0, math.pi / 2)
	tread(
		"Toe",
		Enum.PartType.Cylinder,
		Vector3.new(0.04, 0.58, 0.58),
		CFrame.new(0, 0, -0.49) * flat
	)
	local sole =
		tread("Sole", Enum.PartType.Block, Vector3.new(0.64, 0.04, 0.14), CFrame.new(0, 0, -0.095))
	tread("Sole", Enum.PartType.Block, Vector3.new(0.55, 0.04, 0.12), CFrame.new(0, 0, 0.105))
	tread(
		"Heel",
		Enum.PartType.Cylinder,
		Vector3.new(0.04, 0.48, 0.48),
		CFrame.new(0, 0, 0.53) * flat
	)
	if wisp then
		mist(sole, color, frame.LookVector)
	end
end

local function reveal(character: Model, start: number, stamps: { Scent.Footprint })
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		not humanoid
		or player.Character ~= character
		or character:GetAttribute("Role") ~= "Bigfoot"
	then
		return
	end
	if #stamps == 0 then
		notice("No fresh tracks in the last 10 seconds")
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "ScentTracks"
	folder.Parent = workspace
	local vision = Instance.new("ColorCorrectionEffect")
	vision.Name = "ScentVision"
	vision.Parent = workspace.CurrentCamera
	local origin = character:GetPivot().Position
	local function distance(stamp: Scent.Footprint): number
		return (stamp.frame.Position - origin).Magnitude
	end
	table.sort(stamps, function(a, b)
		return distance(a) < distance(b)
	end)
	local nextIndex = 1
	local fading: { Instance }? = nil
	while
		player.Character == character
		and character:GetAttribute("Role") == "Bigfoot"
		and humanoid.Health > 0
	do
		local elapsed = workspace:GetServerTimeNow() - start
		local left = Scent.DURATION - elapsed
		if left <= 0 then
			break
		end
		local strength = math.clamp(math.min(elapsed / 0.23, left / 0.55), 0, 1)
		vision.TintColor = WHITE:Lerp(COLD, strength)
		vision.Saturation = -0.36 * strength
		vision.Contrast = 0.08 * strength

		-- Reveal nearby impressions first. Spread a large group over several frames.
		for i = nextIndex, math.min(nextIndex + 15, #stamps) do
			local stamp = stamps[i]
			if elapsed < math.min(distance(stamp) / 500, 0.42) then
				break
			end
			footprint(folder, stamp, start, i % 2 == 1)
			nextIndex += 1
		end
		if left < 0.55 then
			local parts = fading or folder:GetChildren()
			fading = parts
			for _, part in parts do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = 1 - strength
				end
			end
		end
		RunService.Heartbeat:Wait()
	end
	vision:Destroy()
	folder:Destroy()
end

function BigfootScentController.activate()
	local character = player.Character
	if
		remote
		and character
		and character:GetAttribute("Role") == "Bigfoot"
		and not UserInputService:GetFocusedTextBox()
		and not GuiService.MenuIsOpen
	then
		local left = (character:GetAttribute("ScentCooldownUntil") or 0)
			- workspace:GetServerTimeNow()
		if left > 0 then
			notice("Scent ready in " .. math.ceil(left) .. "s")
			return
		end
		remote:FireServer()
	end
end

function BigfootScentController.start()
	local event =
		ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BigfootScent") :: RemoteEvent
	remote = event
	event.OnClientEvent:Connect(reveal)
	local context = Instance.new("InputContext")
	context.Name = "BigfootScent"
	context.Priority = 2500
	context.Sink = true
	context.Enabled = false
	local action = Instance.new("InputAction")
	action.Name = "Scent"
	action.Type = Enum.InputActionType.Bool
	action.Parent = context
	for _, key in { Enum.KeyCode.Q, Enum.KeyCode.ButtonY } do
		local binding = Instance.new("InputBinding")
		binding.Name = key.Name
		binding.KeyCode = key
		binding.Parent = action
	end
	action.Pressed:Connect(BigfootScentController.activate)
	context.Parent = ReplicatedStorage

	local function bind(character: Model)
		context.Enabled = character:GetAttribute("Role") == "Bigfoot"
	end
	player.CharacterAdded:Connect(bind)
	player.CharacterRemoving:Connect(function()
		context.Enabled = false
	end)
	if player.Character then
		bind(player.Character)
	end
end

return BigfootScentController
