-- The illustration covers 1792 studs, centred at the world origin, north = -Z.
local Players = game:GetService("Players")
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local Encoding = game:GetService("EncodingService")
local player = Players.LocalPlayer
local size, span = 1024, 1792
local scale = size / span
local radius = 15 / 0.28 * scale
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

-- Keep the original palette indices and only rewrite the moving brush rectangle.
local function surface()
	local image
	local ok = pcall(function()
		image = game:GetService("AssetService")
			:CreateEditableImage({ Size = Vector2.new(size, size) })
		image:WritePixelsBuffer(Vector2.zero, Vector2.one, buffer.create(4))
	end)
	if not ok and image then
		image:Destroy()
		image = nil
	end
	local encoded = require(script.Parent.Parent.MapArt)
	local art = Encoding:DecompressBuffer(
		Encoding:Base64Decode(buffer.fromstring(encoded)),
		Enum.CompressionAlgorithm.Zstd
	)
	local pixels = buffer.create(size * size * 4)
	local seen = buffer.create(size * size)
	for y = 0, size - 1 do
		for x = 0, size - 1 do
			local mist = 18
				+ 11 * math.noise(x / 58, y / 58, 3)
				+ 6 * math.noise(x / 19, y / 19, 7)
				+ 3 * math.noise(x / 6, y / 6, 5)
			local shade = math.floor(mist)
			buffer.writeu32(pixels, (y * size + x) * 4, 0xff020000 + shade * 65793)
		end
		if y % 128 == 127 then
			task.wait()
		end
	end
	if image then
		image:WritePixelsBuffer(Vector2.zero, Vector2.new(size, size), pixels)
	end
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
				local color = buffer.readu8(art, 192 + index) * 3
				local weight = (alpha - old) / (255 - old)
				for k = 0, 2 do
					local from = buffer.readu8(pixels, index * 4 + k)
					buffer.writeu8(
						pixels,
						index * 4 + k,
						math.round(from + (buffer.readu8(art, color + k) - from) * weight)
					)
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
	return image, reveal, pixels, seen
end

-- Without Mesh & Image APIs, draw horizontal strips only in explored cells.
-- Recycle the same strips between views and bound the overview cost as it fills.
local function strips(pixels, seen)
	local pool, cells = {}, {}
	local count = 0
	local function mark(x, y)
		for j = math.max(0, math.floor((y - radius) / 16)), math.min(63, math.floor((y + radius) / 16)) do
			for i = math.max(0, math.floor((x - radius) / 16)), math.min(63, math.floor((x + radius) / 16)) do
				local id = j * 64 + i
				if not cells[id] then
					count += 1
				end
				cells[id] = true
			end
		end
	end
	local function draw(parent, x, y, wide)
		local stride = if wide then math.clamp(math.ceil(math.sqrt(count / 220)), 1, 5) else 1
		local used = 0
		local blocks = {}
		for id in cells do
			local bx, by = id % 64, math.floor(id / 64)
			if not wide and (math.abs(bx * 16 + 8 - x) > 83 or math.abs(by * 16 + 8 - y) > 83) then
				continue
			end
			local a, b = bx - bx % stride, by - by % stride
			local key = b * 64 + a
			if blocks[key] then
				continue
			end
			blocks[key] = true
			for row = 0, 15 do
				local j = b * 16 + row * stride
				if j >= size then
					break
				end
				local visible = false
				for k = 0, 15 do
					local i = math.min(size - 1, a * 16 + k * stride)
					local index = j * size + i
					if buffer.readu8(seen, index) > 0 then
						visible = true
						break
					end
				end
				if not visible then
					continue
				end
				local colors = {}
				for k = 0, 15 do
					local i = math.min(size - 1, a * 16 + k * stride)
					local index = j * size + i
					local p = index * 4
					colors[k + 1] = ColorSequenceKeypoint.new(
						k / 15,
						Color3.fromRGB(
							buffer.readu8(pixels, p),
							buffer.readu8(pixels, p + 1),
							buffer.readu8(pixels, p + 2)
						)
					)
				end
				used += 1
				local part = pool[used]
				if not part then
					part = make(
						"Frame",
						parent,
						{ BorderSizePixel = 0, BackgroundColor3 = Color3.new(1, 1, 1), ZIndex = 2 }
					)
					make("UIGradient", part, {})
					pool[used] = part
				end
				part.Parent = parent
				part.Position = UDim2.fromScale(a * 16 / size, j / size)
				part.Size = UDim2.new(16 * stride / size, 1, stride / size, 1)
				part.UIGradient.Color = ColorSequence.new(colors)
			end
		end
		for i = used + 1, #pool do
			pool[i].Visible = false
		end
		for i = 1, used do
			pool[i].Visible = true
		end
	end
	return mark, draw
end

local function mist(parent, rows)
	for row = 0, rows - 1 do
		local colors = {}
		for k = 0, 18 do
			local h = math.floor(
				18
					+ 13 * math.noise(k * 0.39, row * 7 / rows, 3)
					+ 5 * math.noise(k, row * 17 / rows, 0.6)
			)
			colors[k + 1] = ColorSequenceKeypoint.new(k / 18, Color3.fromRGB(h, h, h + 2))
		end
		local band = make(
			"Frame",
			parent,
			{
				BorderSizePixel = 0,
				BackgroundColor3 = Color3.new(1, 1, 1),
				Position = UDim2.fromScale(0, row / rows),
				Size = UDim2.new(1, 0, 1 / rows, 1),
			}
		)
		make("UIGradient", band, { Color = ColorSequence.new(colors) })
	end
end

local function start()
	local image, reveal, pixels, seen = surface()
	local mark, draw
	if not image then
		mark, draw = strips(pixels, seen)
	end
	local gui = make("ScreenGui", player:WaitForChild("PlayerGui"), {
		Name = "FieldMap",
		ResetOnSpawn = false,
		DisplayOrder = 22,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local mini = panel(gui, "Compass", 1)
	mini.AnchorPoint = Vector2.new(1, 0)
	mini.Position = UDim2.new(1, -18, 0, 37)
	mini.Size = UDim2.fromOffset(180, 180)
	local uiScale = make("UIScale", mini, { Scale = 1 })
	ring(mini, Color3.fromRGB(47, 34, 28), 3)
	ring(panel(mini, "Rim", 0.98), brass, 1.6)
	local clip = panel(mini, "Dial", 0.915, "CanvasGroup")
	ring(clip, Color3.fromRGB(83, 66, 55), 1)
	local pivot = panel(clip, "Heading", 1)
	pivot.BackgroundTransparency = 1
	local function map(parent, zoom)
		local view = panel(parent, "Terrain", zoom, "ImageLabel")
		if image then
			view.ImageContent = Content.fromObject(image)
		end
		return view
	end
	local zoom = span / 246
	local terrain = map(pivot, zoom)
	if not image then
		terrain.BackgroundTransparency = 1
		pivot.ZIndex = 2
		mist(clip, 72)
	end
	local points = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
	local letters = {}
	for i = 1, 8, 2 do
		local t = label(
			mini,
			points[i],
			points[i],
			if i == 1 then orange else Color3.fromRGB(215, 202, 177),
			12
		)
		t.Size = UDim2.fromOffset(15, 15)
		letters[i] = t
	end
	local badge = panel(mini, "Direction", 1)
	badge.Size = UDim2.fromOffset(58, 21)
	badge.Position = UDim2.new(0.5, 0, 0, -16)
	make("UICorner", badge, { CornerRadius = UDim.new(0, 6) })
	make("UIStroke", badge, { Color = brass, Thickness = 1 })
	local heading = label(badge, "Bearing", "N", Color3.fromRGB(231, 212, 184), 13)
	label(mini, "Player", "▲", orange, 23)
	local overlay = panel(gui, "Overview", 1)
	overlay.BackgroundTransparency = 0.31
	overlay.Visible = false
	local full = map(overlay, 0.88)
	if not image then
		mist(full, 160)
	end
	make("UIAspectRatioConstraint", full, { AspectRatio = 1 })
	make("UIStroke", full, { Color = brass, Thickness = 2 })
	local arrow = label(full, "Player", "▲", orange, 25)
	arrow.ZIndex = 3
	arrow.Size = UDim2.fromOffset(24, 24)
	local dirty = true
	local function toggle()
		dirty = true
		overlay.Visible = not overlay.Visible
		mini.Visible = not overlay.Visible
	end
	local key = Input.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.M and not Input:GetFocusedTextBox() then
			toggle()
		end
	end)
	local angle = 0
	local nextDraw = 0
	local pending = false
	local lastDraw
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
		if draw then
			if changed then
				mark(x, y)
				pending = true
			end
			if
				not overlay.Visible
				and lastDraw
				and (lastDraw - Vector2.new(x, y)).Magnitude > 6
			then
				pending = true
			end
			if dirty or (pending and os.clock() >= nextDraw) then
				draw(if overlay.Visible then full else terrain, x, y, overlay.Visible)
				lastDraw = Vector2.new(x, y)
				dirty = false
				pending = false
				nextDraw = os.clock() + 0.12
			end
		end
		if overlay.Visible then
			arrow.Position =
				UDim2.fromScale(math.clamp(u, 0.015, 0.985), math.clamp(v, 0.015, 0.985))
			arrow.Rotation = math.deg(angle)
			return
		end
		pivot.Rotation = -math.deg(angle)
		terrain.Position = UDim2.fromScale(0.5 + (0.5 - u) * zoom, 0.5 + (0.5 - v) * zoom)
		heading.Text = points[math.round(angle * 4 / math.pi) % 8 + 1]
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
