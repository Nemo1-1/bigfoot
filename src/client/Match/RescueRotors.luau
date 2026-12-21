local Assets = game:GetService("AssetService")
local CF, A = CFrame.new, CFrame.Angles
local tau = math.pi * 2

-- Integrated blade coverage across an exposure, with a soft hub and two bands of tip paint.
local function exposure(tail)
	local n = if tail then 128 else 256
	local size = Vector2.new(n, n)
	local data = buffer.create(n * n * 4)
	for y = 0, n - 1 do
		for x = 0, n - 1 do
			local dx, dy = (x + 0.5) * 2 / n - 1, (y + 0.5) * 2 / n - 1
			local r = math.sqrt(dx * dx + dy * dy)
			if r < 1 then
				local angle = math.atan2(dy, dx)
				local phase = (angle * (tail and 4 or 5) / tau + r * 0.045) % 1
				local sweep = (1 - phase) ^ 3
				local alpha = (0.065 + 0.28 * sweep + 0.034 * math.cos(r * 120) ^ 2)
					* math.clamp((r - 0.07) * 9, 0, 1)
					* math.clamp((1 - r) * 95, 0, 1)
				local red, green, blue = 34, 43, 55
				if r > (tail and 0.88 or 0.969) then
					red, green, blue = 235, tail and 56 or 170, 37
					alpha *= 1.6
				elseif r > (tail and 0.8 or 0.945) then
					red, green, blue = 221, 224, 217
				end
				local i = (y * n + x) * 4
				buffer.writeu8(data, i, red)
				buffer.writeu8(data, i + 1, green)
				buffer.writeu8(data, i + 2, blue)
				buffer.writeu8(data, i + 3, math.floor(alpha * 255))
			end
		end
	end
	local img = Assets:CreateEditableImage({ Size = size })
	img:WritePixelsBuffer(Vector2.zero, size, data)
	return img
end

local function rotor(stage, ship, tail)
	local mesh = ship:FindFirstChild(tail and "TailRotor" or "MainRotor", true)
	local scale = ship:GetScale()
	local radius = (tail and 1.402 or 7.65) * scale
	-- Imported bounds are asymmetric. Rotate around the shaft, never the mesh centre.
	local hub = if tail
		then CF(ship:GetPivot():PointToObjectSpace(mesh.Position)) * A(math.pi / 2, 0, 0)
		else CF(0, 3.55 * scale, 0)
	local offset = (ship:GetPivot() * hub):ToObjectSpace(mesh.CFrame)
	mesh.Parent = stage
	mesh.CastShadow = false
	local ok, image = false, nil
	if ship:GetAttribute("EditableRotorImages") then
		ok, image = pcall(exposure, tail)
	end
	if ok then
		stage.Destroying:Once(function()
			image:Destroy()
		end)
	end
	local layers = {}
	local angle, previous = 0, 0
	for _, side in { -1, 1 } do
		local disc = Instance.new("Part")
		disc.Name = mesh.Name .. "Exposure"
		disc.Anchored = true
		disc.CanCollide = false
		disc.CanQuery = false
		disc.CanTouch = false
		disc.CastShadow = false
		disc.Shape = Enum.PartType.Cylinder
		disc.Size = Vector3.new(radius * 0.008, radius * 2, radius * 2)
		disc.Material = Enum.Material.SmoothPlastic
		disc.Color = Color3.fromRGB(50, 58, 67)
		disc.Transparency = 1
		disc.Parent = stage
		local gui = Instance.new("SurfaceGui")
		gui.Face = if side == 1 then Enum.NormalId.Right else Enum.NormalId.Left
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(512, 512)
		gui.LightInfluence = 0.68
		gui.Parent = disc
		local marks = {}
		if ok then
			local label = Instance.new("ImageLabel")
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 1)
			label.ImageContent = Content.fromObject(image)
			label.Parent = gui
			table.insert(marks, label)
		else
			-- No editable image permission or memory. Paint concentric arcs with fading highlights.
			for _, d in { 0.22, 0.31, 0.40, 0.49, 0.58, 0.67, 0.76, 0.85, 0.93, 0.977 } do
				local ring = Instance.new("Frame")
				ring.AnchorPoint = Vector2.new(0.5, 0.5)
				ring.Position = UDim2.fromScale(0.5, 0.5)
				ring.Size = UDim2.fromScale(d, d)
				ring.BackgroundTransparency = 1
				ring.Parent = gui
				Instance.new("UICorner", ring).CornerRadius = UDim.new(0.5, 0)
				local stroke = Instance.new("UIStroke")
				stroke.Thickness = if d > 0.95 then 7 else 22
				stroke.Color = if d > 0.95
					then Color3.fromRGB(236, tail and 52 or 169, 40)
					else Color3.fromRGB(94, 107, 127)
				stroke.Parent = ring
				local gradient = Instance.new("UIGradient")
				gradient.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.15),
					NumberSequenceKeypoint.new(0.05, 0.96),
					NumberSequenceKeypoint.new(0.32, 0.93),
					NumberSequenceKeypoint.new(0.37, 0.04),
					NumberSequenceKeypoint.new(0.59, 1),
					NumberSequenceKeypoint.new(0.81, 0.16),
					NumberSequenceKeypoint.new(0.86, 0.95),
					NumberSequenceKeypoint.new(1, 0.25),
				})
				gradient.Rotation = d * 11
				gradient.Parent = stroke
				table.insert(marks, stroke)
			end
		end
		table.insert(layers, { disc, side, marks })
	end
	return function(frame, t, rpm)
		local blend = math.clamp((rpm - 0.30) / 0.30, 0, 1)
		blend = blend * blend * (3 - 2 * blend)
		mesh.Transparency = blend
		local axis = frame * hub
		angle = (angle + (t - previous) * tau * (tail and 22 or 4.8) * rpm) % tau
		previous = t
		mesh.CFrame = axis * A(0, angle, 0) * offset
		local visual = axis * A(0, t * tau * (tail and -2.73 or 2.07), 0)
		for _, layer in layers do
			local disc, side, marks = table.unpack(layer)
			disc.CFrame = visual * CF(0, side * radius * 0.005, 0) * A(0, 0, math.pi / 2)
			disc.Transparency = 1 - blend * (ok and 0.026 or 0.067)
			for _, mark in marks do
				if ok then
					mark.ImageTransparency = 1 - blend
				else
					mark.Transparency = 1 - blend * 0.45
				end
			end
		end
	end
end
return function(stage, ship)
	local main = rotor(stage, ship, false)
	local tail = rotor(stage, ship, true)
	return function(frame, t, rpm)
		main(frame, t, rpm)
		tail(frame, t, rpm)
	end
end
