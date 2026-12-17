-- Studio Edit mode, Match. Rebuild from the original estate grid stored in ServerStorage.Backups.
local e = workspace.World.Buildings["6_Hut"].Estate
local m = e.Maze
local backups = game.ServerStorage.Backups
local old = backups:FindFirstChild("Maze_Before_1217") or m
local new = Instance.new("Model")
new.Name = "Maze"
new:SetAttribute("EstateHedgeVersion", 2)
local function folder(n)
	local f = Instance.new("Folder")
	f.Name = n
	f.Parent = new
	return f
end
local walls, blocks, greens = folder("Hedges"), folder("ClimbBlockers"), folder("Foliage")
local lines = {}
for _, v in old.Hedges:GetChildren() do
	local h = v.Size.X > v.Size.Z
	local p = v.Position
	local key = (h and "X" or "Z") .. (h and p.Z or p.X)
	lines[key] = lines[key] or { h = h, c = h and p.Z or p.X, mid = {} }
	table.insert(lines[key].mid, h and p.X or p.Z)
end
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { workspace.Terrain }
local function floorY(x, z)
	return workspace:Raycast(Vector3.new(x, 75, z), Vector3.new(0, -100, 0), rp).Position.Y
end
local fern = workspace.World.Vegetation.NewBushes.Ferns:FindFirstChildWhichIsA("MeshPart", true)
local rng = Random.new(293)
local function leaf(pos, size, yaw, roll, tint)
	local p = fern:Clone()
	p.SurfaceAppearance.Color = Color3.fromRGB(112, 135, 92)
	p.Name = "Fronds"
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(roll, 0, 0)
	p.Color = Color3.fromRGB(tint, tint, tint - 8)
	p.Parent = greens
end
local function run(h, c, l, r)
	local function at(t, y, d)
		return if h then Vector3.new(t, y, c + d) else Vector3.new(c + d, y, t)
	end
	local function dim(w, y, d)
		return if h then Vector3.new(w, y, d) else Vector3.new(d, y, w)
	end
	local low, high = 99, -99
	for i = l - 1, r + 1 do
		for j = -1, 1 do
			local v = at(i, 0, j)
			local y = floorY(v.X, v.Z)
			low = math.min(y, low)
			high = math.max(y, high)
		end
	end
	local top = math.floor((high + 11.75) * 4 + 0.5) / 4 + (h and 0.12 or 0)
	local bottom = low - 1.25
	local w = old.Hedges.Hedge:Clone()
	w.Size = dim(r - l + 2.20, top - bottom, 2.4)
	w.CFrame = CFrame.new(at((l + r) / 2, (top + bottom) / 2, 0))
	w.Material = Enum.Material.Grass
	w.Color = Color3.fromRGB(50, 79, 38)
	w.CanTouch = false
	w.Parent = walls
	local b = old.ClimbBlockers.ClimbBlocker:Clone()
	b.Size = dim(r - l + 2.4, 30, 2.45)
	b.CFrame = CFrame.new(at((l + r) / 2, top + 14.94, 0))
	b.CanTouch = false
	b.CastShadow = false
	b.Parent = blocks
	local yaw = h and 0 or math.pi / 2
	for i = l + 6, r - 1, 12 do
		local sign = rng:NextInteger(0, 1) * 2 - 1
		local offset = rng:NextNumber(-3, 3)
		local mid = at(i + offset, 0, sign * 1.52)
		local ground = floorY(mid.X, mid.Z)
		leaf(
			mid + Vector3.yAxis * (ground + 0.52),
			Vector3.new(rng:NextNumber(3.5, 6.4), rng:NextNumber(1.6, 3.3), 3.65),
			yaw,
			0,
			155
		)
		leaf(
			at(i, top - 0.08, 0),
			Vector3.new(13.4, 1.55, 3.8),
			yaw,
			rng:NextNumber(-0.13, 0.13),
			151
		)
		if rng:NextNumber() < 0.42 then
			local side = -sign
			local pos = at(i - offset, ground + rng:NextNumber(1.7, 3.4), side * 1.15)
			leaf(pos, Vector3.new(5.2, 1.5, 4.4), yaw, side * (h and 1 or -1) * math.pi / 2, 145)
		end
	end
end
local keys = {}
for k in lines do
	table.insert(keys, k)
end
table.sort(keys)
for _, key in keys do
	local line = lines[key]
	table.sort(line.mid)
	local l, r
	for _, t in line.mid do
		if r and t - 6 ~= r then
			run(line.h, line.c, l, r)
			l = nil
		end
		l = l or t - 6
		r = t + 6
	end
	run(line.h, line.c, l, r)
end
assert(#walls:GetChildren() > 0)
if old == m then
	m.Name = "Maze_Before_1217"
	m.Parent = backups
else
	assert(m:GetAttribute("EstateHedgeVersion") == 2)
	m:Destroy()
end
new.Parent = e
game:GetService("ChangeHistoryService"):SetWaypoint("Rebuild estate maze")
return { #walls:GetChildren(), #greens:GetChildren() }
