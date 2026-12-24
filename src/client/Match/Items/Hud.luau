--!strict
-- On-screen side of the items: ammo and charges, control hints, short messages, the progress of
-- held actions, the camera viewfinder and the card for a new photo.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Hud = {}

local IVORY = Color3.fromRGB(242, 232, 207)
local MUTED = Color3.fromRGB(180, 170, 150)
local RUST = Color3.fromRGB(196, 92, 58)

local CARDS: { [string]: { string } } = {
	Trapped = { "Trapped", "Bigfoot held fast in a trap or a net." },
	SilhouetteInTheFog = { "Silhouette in the Fog", "A shape far away between the trees." },
	OnTheProwl = { "On the Prowl", "Bigfoot down on all fours, hunting." },
	CloseEncounter = { "Close Encounter", "His face, much too close." },
	OnTheMove = { "On the Move", "Bigfoot in full stride." },
	StandingTall = { "Standing Tall", "Bigfoot standing still, listening." },
}

local gui: ScreenGui
local count: TextLabel
local reserve: TextLabel
local hint: TextLabel
local message: TextLabel
local bar: Frame
local fill: Frame
local barLabel: TextLabel
local finder: Frame
local ready: TextLabel
local white: Frame
local toast: CanvasGroup
local toastTitle: TextLabel
local toastBody: TextLabel
local toastTag: TextLabel
local messageAt = 0
local toastAt = 0

local function text(parent: Instance, name: string, size: number, font: Enum.Font): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextSize = size
	label.TextColor3 = IVORY
	label.TextStrokeTransparency = 0.45
	label.Text = ""
	label.Parent = parent
	return label
end

local function box(parent: Instance, name: string): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BorderSizePixel = 0
	frame.BackgroundTransparency = 1
	frame.Parent = parent
	return frame
end

local function makeFinder()
	finder = box(gui, "Viewfinder")
	finder.Size = UDim2.fromScale(1, 1)
	finder.Visible = false
	finder.ZIndex = 0
	-- The mask leaves a 3:2 window in the middle at every aspect ratio.
	local window = box(finder, "Window")
	window.AnchorPoint = Vector2.one / 2
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromScale(0.82, 0.82)
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = 1.5
	ratio.Parent = window
	for _, side in
		{
			{ Vector2.new(1, 0.5), UDim2.fromScale(0, 0.5), UDim2.fromOffset(3000, 6000) },
			{ Vector2.new(0, 0.5), UDim2.fromScale(1, 0.5), UDim2.fromOffset(3000, 6000) },
			{ Vector2.new(0.5, 1), UDim2.fromScale(0.5, 0), UDim2.new(1, 4, 0, 3000) },
			{ Vector2.new(0.5, 0), UDim2.fromScale(0.5, 1), UDim2.new(1, 4, 0, 3000) },
		}
	do
		local mask = box(window, "Mask")
		mask.AnchorPoint, mask.Position, mask.Size = side[1], side[2], side[3]
		mask.BackgroundColor3 = Color3.fromRGB(8, 7, 6)
		mask.BackgroundTransparency = 0.04
	end
	for x = 0, 1 do
		for y = 0, 1 do
			local corner = box(window, "Corner")
			corner.AnchorPoint = Vector2.new(x, y)
			corner.Position = UDim2.fromScale(0.04 + x * 0.92, 0.05 + y * 0.9)
			corner.Size = UDim2.fromOffset(34, 34)
			for _, size in { UDim2.new(1, 0, 0, 2), UDim2.new(0, 2, 1, 0) } do
				local line = box(corner, "Line")
				line.AnchorPoint = Vector2.new(x, y)
				line.Position = UDim2.fromScale(x, y)
				line.Size = size
				line.BackgroundTransparency = 0.15
				line.BackgroundColor3 = IVORY
			end
		end
	end
	local ring = box(window, "Focus")
	ring.AnchorPoint = Vector2.one / 2
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromOffset(46, 46)
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = ring
	local stroke = Instance.new("UIStroke")
	stroke.Color = IVORY
	stroke.Transparency = 0.35
	stroke.Thickness = 1.5
	stroke.Parent = ring
	ready = text(window, "Flash", 16, Enum.Font.GothamMedium)
	ready.AnchorPoint = Vector2.new(0.5, 1)
	ready.Position = UDim2.fromScale(0.5, 0.94)
	ready.Size = UDim2.fromOffset(240, 22)
end

local function makeToast()
	toast = Instance.new("CanvasGroup")
	toast.Name = "PhotoCard"
	toast.AnchorPoint = Vector2.new(1, 0)
	toast.Position = UDim2.new(1, -24, 0, 84)
	toast.Size = UDim2.fromOffset(290, 104)
	toast.BackgroundColor3 = Color3.fromRGB(24, 22, 20)
	toast.BackgroundTransparency = 0.12
	toast.GroupTransparency = 1
	toast.Visible = false
	toast.Parent = gui
	local edge = Instance.new("UIStroke")
	edge.Color = Color3.fromRGB(148, 106, 68)
	edge.Thickness = 2
	edge.Parent = toast
	toastTag = text(toast, "Tag", 13, Enum.Font.GothamBold)
	toastTag.Position, toastTag.Size = UDim2.fromOffset(16, 10), UDim2.new(1, -32, 0, 16)
	toastTitle = text(toast, "Title", 20, Enum.Font.GothamBold)
	toastTitle.Position, toastTitle.Size = UDim2.fromOffset(16, 30), UDim2.new(1, -32, 0, 24)
	toastBody = text(toast, "Body", 15, Enum.Font.Gotham)
	toastBody.Position, toastBody.Size = UDim2.fromOffset(16, 56), UDim2.new(1, -32, 0, 38)
	toastBody.TextWrapped = true
	for _, label in { toastTag, toastTitle, toastBody } do
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextStrokeTransparency = 1
	end
	toastBody.TextYAlignment = Enum.TextYAlignment.Top
end

function Hud.start()
	gui = Instance.new("ScreenGui")
	gui.Name = "Items"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 4
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local corner = box(gui, "Readout")
	corner.AnchorPoint = Vector2.one
	corner.Position = UDim2.new(1, -28, 1, -28)
	corner.Size = UDim2.fromOffset(420, 84)
	count = text(corner, "Count", 40, Enum.Font.GothamBold)
	count.AnchorPoint = Vector2.new(1, 0)
	count.Position = UDim2.fromScale(1, 0)
	count.Size = UDim2.new(1, 0, 0, 44)
	count.RichText = true
	count.TextXAlignment = Enum.TextXAlignment.Right
	reserve = text(corner, "Reserve", 15, Enum.Font.GothamMedium)
	reserve.Position = UDim2.fromOffset(0, 44)
	reserve.Size = UDim2.new(1, 0, 0, 18)
	reserve.TextXAlignment = Enum.TextXAlignment.Right
	reserve.TextColor3 = MUTED
	hint = text(corner, "Hint", 14, Enum.Font.GothamMedium)
	hint.Position = UDim2.fromOffset(-200, 66)
	hint.Size = UDim2.new(1, 200, 0, 18)
	hint.TextXAlignment = Enum.TextXAlignment.Right
	hint.TextColor3 = IVORY

	message = text(gui, "Message", 18, Enum.Font.GothamMedium)
	message.AnchorPoint = Vector2.new(0.5, 0)
	message.Position = UDim2.new(0.5, 0, 0.5, 176)
	message.Size = UDim2.new(1, 0, 0, 24)
	message.TextTransparency, message.TextStrokeTransparency = 1, 1

	bar = box(gui, "Progress")
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0.5, 120)
	bar.Size = UDim2.fromOffset(220, 6)
	bar.BackgroundColor3 = Color3.fromRGB(24, 22, 20)
	bar.BackgroundTransparency = 0.25
	bar.Visible = false
	fill = box(bar, "Fill")
	fill.BackgroundColor3 = IVORY
	fill.BackgroundTransparency = 0
	fill.Size = UDim2.fromScale(0, 1)
	barLabel = text(bar, "Label", 15, Enum.Font.GothamMedium)
	barLabel.Position = UDim2.fromOffset(0, -24)
	barLabel.Size = UDim2.new(1, 0, 0, 20)

	makeFinder()
	makeToast()
	white = box(gui, "Shutter")
	white.Size = UDim2.fromScale(1, 1)
	white.BackgroundColor3 = Color3.new(1, 1, 1)
	white.ZIndex = 5
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

function Hud.show(on: boolean)
	gui.Enabled = on
end

function Hud.readout(big: string, small: string, help: string, low: boolean)
	count.Text = big
	count.TextColor3 = if low then RUST else IVORY
	reserve.Text = small
	hint.Text = help
end

function Hud.message(line: string)
	messageAt = os.clock()
	local at = messageAt
	message.Text = line
	message.TextTransparency, message.TextStrokeTransparency = 0, 0.45
	task.delay(1.6, function()
		if at == messageAt then
			TweenService:Create(message, TweenInfo.new(0.35), {
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			}):Play()
		end
	end)
end

function Hud.progress(share: number?, label: string?)
	bar.Visible = share ~= nil
	if share then
		fill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
		barLabel.Text = label or ""
	end
end

-- charge: 0..1 of the flash, 1 = ready
function Hud.viewfinder(on: boolean, charge: number)
	finder.Visible = on
	if on then
		ready.Text = if charge >= 1 then "FLASH READY" else `CHARGING {math.floor(charge * 100)}%`
		ready.TextColor3 = if charge >= 1 then IVORY else RUST
	end
end

function Hud.shutter()
	white.BackgroundTransparency = 0.25
	TweenService:Create(
		white,
		TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	):Play()
end

function Hud.photo(card: string, isNew: boolean)
	local copy = CARDS[card] or { card, "" }
	toastTag.Text = if isNew then "NEW PHOTO" else "PHOTO"
	toastTag.TextColor3 = if isNew then RUST else MUTED
	toastTitle.Text = copy[1]
	toastBody.Text = copy[2]
	toast.Visible = true
	toastAt = os.clock()
	local at = toastAt
	TweenService:Create(toast, TweenInfo.new(0.25), { GroupTransparency = 0 }):Play()
	task.delay(4, function()
		if at ~= toastAt then
			return
		end
		TweenService:Create(toast, TweenInfo.new(0.4), { GroupTransparency = 1 }):Play()
		task.wait(0.4)
		if at == toastAt then
			toast.Visible = false
		end
	end)
end

return Hud
