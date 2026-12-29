-- For clients without EditableImage access. Store ink, not GuiObjects, for
-- the explored world. Only the visible rows of each view need geometry.
local patchSize = 192
local maxRuns = 11000

-- Zero is untouched fog. The next shades go from light mist to exposed
-- ground, then from dim to bright ink. Coarser samples keep thin roads.
local colors = {
	Color3.fromRGB(29, 31, 33),
	Color3.fromRGB(24, 25, 27),
	Color3.fromRGB(19, 20, 21),
	Color3.fromRGB(15, 15, 16),
}
local strength = table.create(#colors, 0)
strength[0] = 0
for i = 1, 16 do
	local v = 18 + i * 12
	for _ = 1, 3 do
		table.insert(strength, i)
	end
	table.insert(colors, Color3.fromRGB(v, v, v + 1))
	table.insert(colors, Color3.fromRGB(v - 13, v, v + 10))
	table.insert(colors, Color3.fromRGB(v, v + 1, v - 12))
end

local function ink(rgb, alpha)
	if rgb.G < 0.11 or alpha < 0.12 then
		return math.round(alpha * 4)
	end
	local shade = math.clamp(math.round((rgb.G * 255 - 18) * alpha / 12), 0, 16)
	if shade == 0 then
		return math.round(alpha * 4)
	end
	local tint = if rgb.B - rgb.R > 0.03 then 1 elseif rgb.G - rgb.B > 0.02 then 2 else 0
	return 2 + shade * 3 + tint
end

-- Average four samples, giving the brightest one a little extra weight
-- so a narrow trail survives without expanding to fill the whole cell.
local function downsample(level, x, y)
	local n, data = level.width, level.data
	local at = 2 * (y * n + x)
	local a, b = buffer.readu8(data, at), buffer.readu8(data, at + 1)
	local c, d = buffer.readu8(data, at + n), buffer.readu8(data, at + n + 1)
	local peak = math.max(a, b, c, d)
	if peak < 2 then
		return 0
	end
	local sum = strength[a] + strength[b] + strength[c] + strength[d] + strength[peak]
	local shade = 2 * math.round(sum / 10)
	return if shade == 0 then 4 else 2 + shade * 3 + (peak - 2) % 3
end

local function pyramid(size)
	local levels = {}
	for _, step in { 1, 2, 4, 8 } do
		local n = size / step
		table.insert(levels, {
			step = step,
			width = n,
			data = buffer.create(n * n),
			runs = 0,
			first = {},
			last = {},
			version = {},
		})
	end

	local function update(x, y, rgb, alpha)
		local value = ink(rgb, alpha)
		for i, level in levels do
			local col, row = math.floor(x / level.step), math.floor(y / level.step)
			local offset = row * level.width + col
			local data = level.data
			local old = buffer.readu8(data, offset)
			if i > 1 then
				value = downsample(levels[i - 1], col, row)
			end
			if old == value then
				break
			end
			-- Replacing a cell can start, split or join a horizontal run.
			local left = if col > 0 then buffer.readu8(data, offset - 1) else 0
			local right = if col + 1 < level.width then buffer.readu8(data, offset + 1) else 0
			if old == 0 then
				level.runs += 1
			else
				if old == left then
					level.runs += 1
				end
				if old == right then
					level.runs += 1
				end
			end
			if value == left then
				level.runs -= 1
			end
			if value == right then
				level.runs -= 1
			end
			buffer.writeu8(data, offset, value)
			level.first[row] = math.min(level.first[row] or col, col)
			level.last[row] = math.max(level.last[row] or col, col)
			level.version[row] = (level.version[row] or 0) + 1
		end
	end
	return levels, update
end

-- Each boundary is rounded once in world space, before translation and
-- rotation. Adjacent spans share a pixel edge even on a fractional UIScale.
local function renderer(parent)
	local rows, spare = {}, {}
	local previous, length, originX, originY

	local function span(row, index, color, px, py, w, h)
		local part = row[index] or table.remove(spare)
		if not part then
			part = Instance.new("Frame")
			part.BorderSizePixel = 0
			part.ZIndex = 2
		end
		row[index] = part
		part.BackgroundColor3 = colors[color]
		part.Position = UDim2.fromScale(px, py)
		part.Size = UDim2.fromScale(w, h)
		if not part.Parent then
			part.Parent = parent
		end
		part.Visible = true
	end

	local function release(parts, used)
		while #parts > used do
			local part = table.remove(parts)
			part.Visible = false
			table.insert(spare, part)
		end
	end

	return function(level, pixels, x0, y0, side)
		local n = level.width
		local unit = pixels / n
		local edge = math.round(side * unit)
		-- Quantize relative to the patch, keeping its inner grid stationary as it pans.
		local ox, oy = x0, y0
		local reset = previous ~= level or length ~= pixels or originX ~= x0 or originY ~= y0
		if reset then
			for _, row in rows do
				release(row, 0)
			end
			table.clear(rows)
			previous, length, originX, originY = level, pixels, x0, y0
		end
		for y = math.max(0, y0), math.min(n, y0 + side) - 1 do
			local version = level.version[y]
			local row = rows[y]
			if not version or (row and row.version == version) then
				continue
			end
			local first = math.max(level.first[y], x0)
			local last = math.min(level.last[y], x0 + side - 1)
			local top = math.round((y - oy) * unit)
			local bottom = math.round((y + 1 - oy) * unit)
			if first > last or bottom == top then
				continue
			end
			row = row or {}
			rows[y] = row
			row.version = version
			local used, start, color = 0, first, 0
			for x = first, last + 1 do
				local value = if x > last then 0 else buffer.readu8(level.data, y * n + x)
				if value == color then
					continue
				end
				if color > 0 then
					local left = math.round((start - ox) * unit)
					local right = math.round((x - ox) * unit)
					if right > left then
						used += 1
						span(
							row,
							used,
							color,
							left / edge,
							top / edge,
							(right - left) / edge,
							(bottom - top) / edge
						)
					end
				end
				start, color = x, value
			end
			release(row, used)
		end
	end
end

local function new(size, zoom, pivot, full)
	local levels, update = pyramid(size)
	-- Flatten the small north-up patch before rotating it inside the dial.
	-- Its extra margin lets the camera pan without rebuilding every row.
	local patch = Instance.new("CanvasGroup")
	patch.Name = "Terrain"
	patch.BackgroundTransparency = 1
	patch.AnchorPoint = Vector2.new(0.5, 0.5)
	patch.Parent = pivot
	local drawPatch, drawFull = renderer(patch), renderer(full)
	local x0, y0, lastWidth, lastView
	local overviewLevel = 1
	local pending, nextDraw = false, 0
	local function draw(x, y, wide, changed)
		local width = if wide then full.AbsoluteSize.X else pivot.AbsoluteSize.X
		if width < 1 then
			return
		end
		local refresh = lastView ~= wide or lastWidth ~= width
		lastView, lastWidth = wide, width
		pending = pending or changed
		local now = os.clock()
		if pending and now >= nextDraw then
			refresh = true
			nextDraw = now + 0.08
			pending = false
		end
		if wide then
			if not refresh then
				return
			end
			local pixels = math.round(width)
			-- Only reduce detail as the map fills. A changing fog edge must
			-- not flip the entire view back and forth between resolutions.
			while overviewLevel < #levels and levels[overviewLevel].runs > maxRuns do
				overviewLevel += 1
			end
			local level = levels[overviewLevel]
			drawFull(level, pixels, 0, 0, level.width)
			return
		end
		-- Align recentering to 32-texel blocks with a whole pixel footprint.
		-- This keeps the field of view stable across monitors and avoids a
		-- sampling phase change every time the player crosses a patch edge.
		local block = 32
		local pixels = size * math.round(width * zoom * block / size) / block
		local unit = pixels / size
		local edge = math.round(patchSize * unit)
		local half = patchSize / 2
		local margin = math.ceil(width / (2 * unit)) + 2
		if
			not x0
			or math.abs(x - x0 - half) > half - margin
			or math.abs(y - y0 - half) > half - margin
		then
			x0, y0 = math.round(x / block) * block - half, math.round(y / block) * block - half
			refresh = true
		end
		if refresh then
			patch.Size = UDim2.fromScale(edge / width, edge / width)
			drawPatch(levels[1], pixels, x0, y0, patchSize)
		end
		patch.Position = UDim2.fromScale(
			0.5 + ((x0 + half) * unit - math.round(x * unit)) / width,
			0.5 + ((y0 + half) * unit - math.round(y * unit)) / width
		)
	end
	return update, draw
end

return { new = new }
