--!strict
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local items = require(script.Parent.ItemText)
local DEPTH = 0.85
local PAPER = "rbxassetid://105813174784383"

local function label(parent: Instance, y: number, size: number, font: Enum.Font)
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(48, y)
	text.Size = UDim2.fromOffset(704, 295 - y)
	text.TextColor3 = Color3.fromRGB(241, 235, 223)
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Top
	text.Font = font
	text.TextSize = size
	text.TextWrapped = true
	text.TextStrokeTransparency = 0.65
	text.Parent = parent
	return text
end

local function start(screen: ScreenGui, aim: () -> Model?)
	local highlight = Instance.new("Highlight")
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillTransparency = 1
	highlight.OutlineColor = Color3.fromRGB(225, 223, 216)
	highlight.Enabled = false
	highlight.Parent = workspace

	local plane = Instance.new("Part")
	plane.Name = "PickupCard"
	plane.Anchored = true
	plane.CanCollide, plane.CanTouch, plane.CanQuery = false, false, false
	plane.Transparency = 1
	plane.Parent = workspace
	local surface = Instance.new("SurfaceGui")
	surface.Brightness = 1.25
	surface.LightInfluence = 0
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	surface.CanvasSize = Vector2.new(800, 328)
	surface.Enabled = false
	surface.Parent = plane
	local paper = Instance.new("ImageLabel")
	paper.Size = UDim2.fromScale(1, 1)
	paper.Image = PAPER
	paper.BackgroundTransparency = 1
	paper.Parent = surface
	local edge = Instance.new("UIStroke")
	edge.Color = Color3.fromRGB(148, 106, 68)
	edge.Thickness = 4
	edge.Parent = paper
	local title = label(paper, 35, 52, Enum.Font.GothamBold)
	local body = label(paper, 106, 34, Enum.Font.Gotham)

	local line = Instance.new("ImageLabel")
	line.Name = "Pointer"
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.BackgroundColor3 = Color3.fromRGB(166, 125, 83)
	line.BorderSizePixel = 0
	line.Image = PAPER
	line.Visible = false
	line.Parent = screen

	local visibility = Instance.new("NumberValue")
	local current: Model? = nil
	local sway = Vector2.zero
	local last = CFrame.identity
	RunService:BindToRenderStep("PickupCard", Enum.RenderPriority.Last.Value, function(dt)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local target = if screen.Enabled then aim() else nil
		if target ~= current then
			current = target
			if target then
				local copy = items[target.Name]
				title.Text = if copy then copy[1] else target.Name
				body.Text = if copy then copy[2] else ""
				highlight.Adornee = target
			end
			TweenService:Create(
				visibility,
				TweenInfo.new(0.26, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
				{ Value = if target then 1 else 0 }
			):Play()
		end

		local alpha = visibility.Value
		local show = alpha > 0 and screen.Enabled
		surface.Enabled, line.Visible = show, show
		highlight.Enabled = show and current ~= nil
		local cf = camera.CFrame
		local delta = last:ToObjectSpace(cf)
		last = cf
		if not show then
			return
		end

		highlight.OutlineTransparency = 1 - 0.62 * alpha
		paper.ImageTransparency = 1 - 0.6 * alpha
		edge.Transparency = 1 - 0.9 * alpha
		title.TextTransparency, body.TextTransparency = 1 - alpha, 1 - alpha
		title.TextStrokeTransparency, body.TextStrokeTransparency =
			1 - alpha * 0.35, 1 - alpha * 0.35
		line.BackgroundTransparency, line.ImageTransparency = 1 - alpha, 1 - alpha * 0.42

		-- Keep motion in screen pixels even as the field of view changes.
		local center = camera.ViewportSize / 2
		local width = math.min(center.X * 0.69, center.Y * 1.08, 450)
		local unit = DEPTH * math.tan(math.rad(camera.FieldOfView / 2)) / center.Y
		local pitch, yaw = delta:ToOrientation()
		local drift = Vector2.new(yaw * 4 - delta.X, -pitch * 4 + delta.Y) / math.max(dt, 0.001)
		sway = sway:Lerp(
			Vector2.new(math.clamp(drift.X, -14, 14), math.clamp(drift.Y, -10, 10)),
			1 - math.exp(-9 * dt)
		)
		local x = width * 0.72 + sway.X
		local y = 30 * (1 - alpha) + sway.Y + math.sin(time() * 2) * 1.5
		local size = width * unit
		plane.Size = Vector3.new(size, size * 0.41, 0.01)
		plane.CFrame = cf
			* CFrame.new(x * unit, -y * unit, -DEPTH)
			* CFrame.Angles(0.04, math.pi - 0.19, -0.025 + sway.X * 0.003)
		local tip =
			camera:WorldToViewportPoint(plane.CFrame * Vector3.new(size / 2, size * 0.07, -0.005))
		local offset = Vector2.new(tip.X, tip.Y) - center
		line.Size = UDim2.fromOffset(offset.Magnitude, 2.5)
		line.Position = UDim2.new(
			0.5,
			offset.X / 2,
			0,
			center.Y + offset.Y / 2 - (center.Y * 2 - screen.AbsoluteSize.Y)
		)
		line.Rotation = math.deg(math.atan2(offset.Y, offset.X))
	end)
end

return start
