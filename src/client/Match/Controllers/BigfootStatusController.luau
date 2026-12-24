--!strict
-- Control effects on Bigfoot, read from the attributes BigfootStatusSystem writes.
-- For Bigfoot himself: a blinding screen, a dark frame while stunned or trapped, a status line.
-- For the survivors: a cloud at his eyes while blind, sparks round his head while stunned.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Items = script.Parent.Parent.Items
local Sounds = require(Items.Sounds)

local BigfootStatusController = {}

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local HEAD = Vector3.new(0, 3.6, -1.2) -- from HumanoidRootPart, standing
local CROUCHED = Vector3.new(0.2, -0.7, -3.4)

local player = Players.LocalPlayer
local gui: ScreenGui
local cover: Frame
local tint: UIGradient
local haze: Frame
local edge: { Frame } = {}
local label: TextLabel
local bar: Frame
local fill: Frame
local blur: BlurEffect
local lasts: { [string]: { ends: number, length: number } } = {}

type Marks = { mount: Attachment, cloud: ParticleEmitter, stars: ParticleEmitter }
local marks: { [Model]: Marks } = {}

local function remaining(character: Model, name: string): number
	local value = character:GetAttribute(name)
	return if typeof(value) == "number" then value - workspace:GetServerTimeNow() else 0
end

local function frame(parent: Instance, name: string): Frame
	local item = Instance.new("Frame")
	item.Name = name
	item.BorderSizePixel = 0
	item.Size = UDim2.fromScale(1, 1)
	item.BackgroundTransparency = 1
	item.Parent = parent
	return item
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "BigfootStatus"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.Enabled = false
	haze = frame(gui, "Smoke")
	haze.BackgroundColor3 = Color3.fromRGB(112, 115, 119)
	-- Four gradients that close in from the sides while he cannot move.
	for i = 0, 3 do
		local side = frame(gui, "Edge")
		side.BackgroundColor3 = Color3.fromRGB(10, 6, 5)
		local shade = Instance.new("UIGradient")
		shade.Rotation = i * 90
		shade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.32, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		shade.Parent = side
		table.insert(edge, side)
	end
	cover = frame(gui, "Blind")
	tint = Instance.new("UIGradient")
	tint.Rotation = 90
	tint.Parent = cover
	label = Instance.new("TextLabel")
	label.Name = "Status"
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.fromScale(0.5, 0.76)
	label.Size = UDim2.fromOffset(400, 30)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 24
	label.TextColor3 = Color3.fromRGB(242, 232, 207)
	label.TextStrokeTransparency = 0.3
	label.Text = ""
	label.Parent = gui
	bar = frame(gui, "Bar")
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0.76, 38)
	bar.Size = UDim2.fromOffset(220, 6)
	bar.BackgroundColor3 = Color3.fromRGB(24, 22, 20)
	bar.BackgroundTransparency = 0.25
	fill = frame(bar, "Fill")
	fill.BackgroundColor3 = Color3.fromRGB(196, 92, 58)
	fill.BackgroundTransparency = 0
	blur = Instance.new("BlurEffect")
	blur.Name = "BigfootBlind"
	blur.Size = 0
	blur.Enabled = false
	blur.Parent = Lighting
	gui.Parent = player:WaitForChild("PlayerGui")
end

-- Share of an effect that is left, remembering how long it was when it started.
local function share(name: string, left: number): number
	local ends = workspace:GetServerTimeNow() + left
	local last = lasts[name]
	if not last or math.abs(last.ends - ends) > 0.25 then
		last = { ends = ends, length = math.max(left, 0.1) }
		lasts[name] = last
	end
	return math.clamp(left / last.length, 0, 1)
end

local wasBlind, wasStunned = false, false

local function drawOwn(character: Model)
	local stun, trap = remaining(character, "StunUntil"), remaining(character, "TrapUntil")
	local blind, slow = remaining(character, "BlindUntil"), remaining(character, "SlowUntil")
	local spray = character:GetAttribute("BlindKind") == "Spray"

	-- Blindness: nothing at all at first, the picture comes back only in the last moments.
	if blind > 0 then
		local clear = math.clamp(1 - blind / (if spray then 1.1 else 0.8), 0, 1)
		cover.BackgroundTransparency = clear ^ 1.6
		cover.BackgroundColor3 = Color3.new(1, 1, 1)
		tint.Color = if spray
			then ColorSequence.new(Color3.fromRGB(96, 44, 14), Color3.fromRGB(150, 82, 30))
			else ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(226, 234, 255))
		blur.Enabled = true
		blur.Size = if spray then 34 else 24
	elseif blind > -1.2 and wasBlind then
		-- Watering eyes for a second after the picture is back.
		cover.BackgroundTransparency = 1
		blur.Size = 16 * (1 + blind / 1.2)
	else
		cover.BackgroundTransparency = 1
		blur.Enabled = false
	end
	if blind > 0 and not wasBlind then
		wasBlind = true
		if not spray then
			Sounds.play("ear_ring")
		end
	elseif blind <= -1.2 then
		wasBlind = false
	end

	local stuck = math.max(stun, trap)
	local pressure = math.clamp(stuck * 2, 0, 1)
	for _, side in edge do
		side.BackgroundTransparency = 1 - 0.8 * pressure
	end
	if stun > 0 and not wasStunned then
		Sounds.play("ear_ring")
	end
	wasStunned = stun > 0

	local word, left = "", 0
	if trap > 0 then
		word, left =
			(if character:GetAttribute("TrapKind") == "Net" then "CAUGHT IN A NET" else "TRAPPED"),
			trap
	elseif stun > 0 then
		word, left = "STUNNED", stun
	elseif blind > 0 then
		word, left = "BLINDED", blind
	elseif slow > 0 then
		word, left = "SLOWED", slow
	end
	label.Text = word
	bar.Visible = word ~= ""
	fill.Size = UDim2.fromScale(if word == "" then 0 else share(word, left), 1)

	-- Standing in a smoke cloud: particles alone leave gaps right at the camera.
	local camera = workspace.CurrentCamera
	local thick = 0
	for _, part in CollectionService:GetTagged("SmokeCloud") do
		local ends, radius = part:GetAttribute("EndsAt"), part:GetAttribute("Radius")
		if part:IsA("BasePart") and typeof(ends) == "number" and typeof(radius) == "number" then
			local rest = ends - workspace:GetServerTimeNow()
			local depth = 1 - (camera.CFrame.Position - part.Position).Magnitude / radius
			thick = math.max(thick, math.clamp(depth * 3, 0, 1) * math.clamp(rest / 2, 0, 1))
		end
	end
	haze.BackgroundTransparency = 1 - 0.86 * thick
end

local function makeMarks(root: BasePart): Marks
	local mount = Instance.new("Attachment")
	mount.Name = "StatusMarks"
	mount.Parent = root
	local cloud = Instance.new("ParticleEmitter")
	cloud.Texture = SMOKE
	cloud.Rate = 16
	cloud.Lifetime = NumberRange.new(0.5, 0.9)
	cloud.Speed = NumberRange.new(0.3, 1.4)
	cloud.SpreadAngle = Vector2.new(180, 180)
	cloud.Size = NumberSequence.new(0.7, 1.7)
	cloud.Transparency = NumberSequence.new(0.6, 1)
	cloud.Enabled = false
	cloud.Parent = mount
	local stars = Instance.new("ParticleEmitter")
	stars.Texture = SPARK
	stars.Rate = 14
	stars.Lifetime = NumberRange.new(0.4, 0.8)
	stars.Speed = NumberRange.new(2, 4)
	stars.SpreadAngle = Vector2.new(180, 180)
	stars.Size = NumberSequence.new(0.4, 0)
	stars.Color = ColorSequence.new(Color3.fromRGB(255, 226, 150))
	stars.LightEmission = 1
	stars.Drag = 3
	stars.Enabled = false
	stars.Parent = mount
	return { mount = mount, cloud = cloud, stars = stars }
end

local function drawOther(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local set = marks[character]
	if not set or set.mount.Parent ~= root then
		set = makeMarks(root)
		marks[character] = set
	end
	set.mount.Position = if character:GetAttribute("Crouching") == true then CROUCHED else HEAD
	set.cloud.Enabled = remaining(character, "BlindUntil") > 0
	set.cloud.Color = ColorSequence.new(
		if character:GetAttribute("BlindKind") == "Spray"
			then Color3.fromRGB(222, 142, 74)
			else Color3.fromRGB(230, 236, 255)
	)
	set.stars.Enabled = remaining(character, "StunUntil") > 0
end

function BigfootStatusController.start()
	build()
	RunService.PreRender:Connect(function()
		local own = player.Character
		local isBigfoot = own ~= nil and own:GetAttribute("Role") == "Bigfoot"
		gui.Enabled = isBigfoot
		if own and isBigfoot then
			drawOwn(own)
		else
			blur.Enabled = false
		end
		for character in marks do
			if not character.Parent then
				marks[character] = nil
			end
		end
		for _, other in Players:GetPlayers() do
			local character = other.Character
			if other ~= player and character and character:GetAttribute("Role") == "Bigfoot" then
				drawOther(character)
			end
		end
	end)
end

return BigfootStatusController
