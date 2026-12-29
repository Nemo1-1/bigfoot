-- The illustration covers 1792 studs, centred at the world origin, north = -Z.
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local Encoding = game:GetService("EncodingService")
local player = Players.LocalPlayer
local size, span = 1024, 1792
local meters = span * 0.28
local radius = 15 * size / meters
local zoom = span / 246
local paper = Color3.fromRGB(216, 202, 177)
local center = Vector2.new(0.5, 0.5)
local dark = Color3.fromRGB(15, 15, 17)
local brass = Color3.fromRGB(145, 111, 84)
local orange = Color3.fromRGB(244, 157, 55)

local function make(kind, parent, props)
	local obj = Instance.new(kind)
	for k, v in props do
		obj[k] = v
	end
	obj.Parent = parent
	return obj
end

local function panel(parent, name, width, class)
	return make(class or "Frame", parent, {
		Name = name,
		AnchorPoint = center,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(width, width),
		BackgroundColor3 = dark,
		BorderSizePixel = 0,
	})
end

local function ring(obj, color, width)
	make("UICorner", obj, { CornerRadius = UDim.new(0.5, 0) })
	make("UIStroke", obj, { Color = color, Thickness = width })
end

local function label(parent, name, value, color, height)
	local t = panel(parent, name, 1, "TextLabel")
	t.BackgroundTransparency = 1
	t.Text = value
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = color
	t.TextSize = height
	t.TextStrokeTransparency = 0.32
	return t
end

local function mist(parent)
	parent.BackgroundColor3 = Color3.fromRGB(31, 33, 35)
	local rng = Random.new(73)
	for _ = 1, 18 do
		local cloud = panel(parent, "Mist", rng:NextNumber(0.28, 0.74), "ImageLabel")
		cloud.BackgroundTransparency = 1
		cloud.Position = UDim2.fromScale(rng:NextNumber(), rng:NextNumber())
		cloud.Image = "rbxasset://textures/particles/smoke_main.dds"
		cloud.ImageColor3 = Color3.fromRGB(70, 72, 74)
		cloud.ImageTransparency = 0.73
	end
end

-- Both views share the same discovery mask. Keep the mist underneath so
-- the untouched part of the image can stay transparent.
local function surface(pivot, full)
	local image
	local ok = pcall(function()
		image = game:GetService("AssetService")
			:CreateEditableImage({ Size = Vector2.new(size, size) })
		if image then
			image:WritePixelsBuffer(Vector2.zero, Vector2.one, buffer.create(4))
		end
	end)
	if not ok and image then
		image:Destroy()
		image = nil
	end
	local update, draw
	if image then
		local content = Content.fromObject(image)
		local terrain = panel(pivot, "Terrain", zoom, "ImageLabel")
		terrain.BackgroundTransparency = 1
		terrain.ImageContent = content
		local layer = panel(full, "Artwork", 1, "ImageLabel")
		layer.BackgroundTransparency = 1
		layer.ZIndex = 2
		layer.ImageContent = content
		draw = function(x, y, wide)
			if not wide then
				terrain.Position =
					UDim2.fromScale(0.5 + (0.5 - x / size) * zoom, 0.5 + (0.5 - y / size) * zoom)
			end
		end
	else
		update, draw = require(script.Parent.Parent.MapRaster).new(size, zoom, pivot, full)
	end
	local encoded = require(script.Parent.Parent.MapArt)
	local art = Encoding:DecompressBuffer(
		Encoding:Base64Decode(buffer.fromstring(encoded)),
		Enum.CompressionAlgorithm.Zstd
	)
	local palette = {}
	for i = 0, 63 do
		local rgb = Color3.fromRGB(
			buffer.readu8(art, i * 3),
			buffer.readu8(art, i * 3 + 1),
			buffer.readu8(art, i * 3 + 2)
		)
		-- Increase the contrast of roads and landmarks without lifting the ground.
		palette[i] = if rgb.G > 0.1
			then Color3.new(rgb.R * 1.45 - 0.027, rgb.G * 1.45 - 0.027, rgb.B * 1.45 - 0.027)
			else dark
	end
	local pixels = if image then buffer.create(size * size * 4) else nil
	local seen = buffer.create(size * size)
	local last
	local function reveal(x, y)
		local pos = Vector2.new(x, y)
		if last and (pos - last).Magnitude < 0.45 then
			return
		end
		last = pos
		local left, top = math.max(0, math.floor(x - radius)), math.max(0, math.floor(y - radius))
		local right, bottom =
			math.min(size, math.ceil(x + radius)), math.min(size, math.ceil(y + radius))
		local width, height = right - left, bottom - top
		if width <= 0 or height <= 0 then
			return
		end
		local changed = false
		for j = top, bottom - 1 do
			for i = left, right - 1 do
				local index = j * size + i
				local old = buffer.readu8(seen, index)
				if old == 255 then
					continue
				end
				local d = math.sqrt((i + 0.5 - x) ^ 2 + (j + 0.5 - y) ^ 2)
				local t = math.clamp(
					(radius - d) / (radius * 0.20) + 0.22 * math.noise(i / 6, j / 6, 1),
					0,
					1
				)
				local alpha = math.round(255 * t * t * (3 - 2 * t))
				if alpha <= old or d >= radius then
					continue
				end
				changed = true
				buffer.writeu8(seen, index, alpha)
				local rgb = palette[buffer.readu8(art, 192 + index)]
				if pixels then
					buffer.writeu8(pixels, index * 4, math.round(rgb.R * 255))
					buffer.writeu8(pixels, index * 4 + 1, math.round(rgb.G * 255))
					buffer.writeu8(pixels, index * 4 + 2, math.round(rgb.B * 255))
					buffer.writeu8(pixels, index * 4 + 3, alpha)
				else
					update(i, j, rgb, alpha / 255)
				end
			end
		end
		if changed and image then
			local patch = buffer.create(width * height * 4)
			for row = 0, height - 1 do
				buffer.copy(
					patch,
					row * width * 4,
					pixels,
					((top + row) * size + left) * 4,
					width * 4
				)
			end
			image:WritePixelsBuffer(Vector2.new(left, top), Vector2.new(width, height), patch)
		end
		return changed
	end
	return image, reveal, draw
end

local function overview(overlay)
	local full = panel(overlay, "Terrain", 0.88)
	full.ClipsDescendants = true
	make("UIAspectRatioConstraint", full, { AspectRatio = 1 })
	make("UIStroke", full, { Color = brass, Thickness = 2 })
	mist(full)

	-- Each grid interval and the scale bar represent 50 metres.
	local interval = 50 / meters
	local function line(x, y, w, h, opacity)
		return make("Frame", full, {
			Name = "Grid",
			Position = UDim2.fromScale(x, y),
			Size = UDim2.new(w, if w == 0 then 1 else 0, h, if h == 0 then 1 else 0),
			BorderSizePixel = 0,
			BackgroundColor3 = paper,
			BackgroundTransparency = 1 - opacity,
			ZIndex = 3,
		})
	end
	for i = -4, 4 do
		local at = 0.5 + i * interval
		line(at, 0, 0, 1, 0.055)
		line(0, at, 1, 0, 0.055)
		for _, edge in { 0, 0.99 } do
			line(at, edge, 0, 0.01, 0.65)
			line(edge, at, 0.01, 0, 0.65)
		end
	end
	local function caption(name, text, pos, anchor)
		local t = label(full, name, text, paper, 13)
		t.Position = pos
		t.AnchorPoint = anchor
		t.Size = UDim2.fromOffset(95, 18)
		t.TextXAlignment = if anchor.X == 0
			then Enum.TextXAlignment.Left
			else Enum.TextXAlignment.Right
		t.ZIndex = 4
		return t
	end
	caption("Title", "FIELD MAP", UDim2.fromOffset(16, 12), Vector2.zero)
	caption("North", "▲ N", UDim2.new(1, -16, 0, 12), Vector2.new(1, 0)).TextColor3 = orange
	caption("Scale", "50 m", UDim2.new(0.035, 0, 0.962, -4), Vector2.new(0, 1))
	line(0.035, 0.962, interval, 0, 0.85)
	for _, x in { 0.035, 0.035 + interval } do
		line(x, 0.954, 0, 0.008, 0.85)
	end
	caption("Close", "[M]  CLOSE", UDim2.new(1, -16, 1, -12), Vector2.one)
	local arrow = label(full, "Player", "▲", orange, 30)
	arrow.ZIndex = 5
	arrow.Size = UDim2.fromOffset(24, 24)
	return full, arrow
end

local function start()
	local gui = make("ScreenGui", player:WaitForChild("PlayerGui"), {
		Name = "FieldMap",
		ResetOnSpawn = false,
		DisplayOrder = 22,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local mini = panel(gui, "Compass", 1)
	mini.AnchorPoint = Vector2.new(1, 0)
	mini.Position = UDim2.new(1, -18, 0, 17)
	mini.Size = UDim2.fromOffset(180, 180)
	local uiScale = make("UIScale", mini, { Scale = 1 })
	ring(mini, Color3.fromRGB(47, 34, 28), 3)
	ring(panel(mini, "Rim", 0.98), brass, 1.6)
	local clip = panel(mini, "Dial", 0.915, "CanvasGroup")
	ring(clip, Color3.fromRGB(83, 66, 55), 1)
	local pivot = panel(clip, "Heading", 1)
	pivot.BackgroundTransparency = 1
	pivot.ZIndex = 2
	mist(clip)
	local points = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
	local letters = {}
	for i = 1, 8, 2 do
		local t = label(mini, points[i], points[i], if i == 1 then orange else paper, 12)
		t.Size = UDim2.fromOffset(15, 15)
		letters[i] = t
	end
	local ticks = panel(mini, "Graduations", 1)
	ticks.BackgroundTransparency = 1
	for i = 0, 71 do
		local a = math.rad(i * 5)
		local length = if i % 18 == 0 then 5 elseif i % 3 == 0 then 4 else 2
		local tickRadius = 0.474 - length / 360
		make("Frame", ticks, {
			Name = "Tick",
			AnchorPoint = center,
			Size = UDim2.fromOffset(1, length),
			Position = UDim2.fromScale(
				0.5 + tickRadius * math.sin(a),
				0.5 - tickRadius * math.cos(a)
			),
			Rotation = i * 5,
			BorderSizePixel = 0,
			BackgroundColor3 = if i == 0 then orange else paper,
			BackgroundTransparency = if i % 3 == 0 then 0.48 else 0.73,
		})
	end
	label(mini, "Player", "▲", orange, 23)
	local overlay = panel(gui, "Overview", 1)
	overlay.BackgroundTransparency = 0.31
	overlay.Visible = false
	local full, arrow = overview(overlay)
	local image, reveal, draw = surface(pivot, full)
	local function toggle()
		overlay.Visible = not overlay.Visible
		mini.Visible = not overlay.Visible
	end
	local key = Input.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.M and not Input:GetFocusedTextBox() then
			toggle()
		end
	end)
	local angle = 0
	local frame = Run.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not camera or not root then
			return
		end
		local view = camera.ViewportSize
		uiScale.Scale = math.clamp(math.min(view.X, view.Y) / 920, 0.6, 1.45)
		local look = camera.CFrame.LookVector
		if math.abs(look.X) + math.abs(look.Z) > 0.001 then
			angle = math.atan2(look.X, -look.Z)
		end
		local u, v = 0.5 + root.Position.X / span, 0.5 + root.Position.Z / span
		local x, y = u * size, v * size
		local changed = reveal(x, y)
		draw(x, y, overlay.Visible, changed)
		if overlay.Visible then
			local inset = math.min(0.5, 12 / math.max(1, full.AbsoluteSize.X))
			arrow.Position =
				UDim2.fromScale(math.clamp(u, inset, 1 - inset), math.clamp(v, inset, 1 - inset))
			arrow.Rotation = math.deg(angle)
			return
		end
		pivot.Rotation = -math.deg(angle)
		ticks.Rotation = pivot.Rotation
		for i, t in letters do
			local a = (i - 1) * math.pi / 4 - angle
			t.Position = UDim2.fromScale(0.5 + 0.408 * math.sin(a), 0.5 - 0.408 * math.cos(a))
		end
	end)
	gui.Destroying:Connect(function()
		key:Disconnect()
		frame:Disconnect()
		if image then
			image:Destroy()
		end
	end)
end

return { start = start }
