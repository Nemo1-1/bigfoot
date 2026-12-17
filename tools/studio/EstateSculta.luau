-- One-time Studio migration. Requires the five imported Scene models and the original estate.
-- Twin EastGlass rbxassetid://127081009976202
-- Twin TwinIron rbxassetid://115161296441712
-- Twin TwinIron2 rbxassetid://99828840943417
-- Twin WestGlass rbxassetid://82039363890455
-- Lantern LanternIron rbxassetid://136617977575929
-- Lantern LanternIron2 rbxassetid://137435004423021
-- Lantern WestGlass rbxassetid://107594085716347
-- Border Border rbxassetid://132572859729207 rbxassetid://83200831574274
-- Column Column rbxassetid://83099555253151 rbxassetid://114932764826340
-- Boxwood Boxwood rbxassetid://126594965841949 rbxassetid://108778967846819
local e = workspace.World.Buildings["6_Hut"].Estate
local ss = game.ServerStorage
local backup = Instance.new("Folder")
backup.Name = "EstateBeforeSculta1217"
assert(not ss.Backups:FindFirstChild(backup.Name))
local kit = Instance.new("Folder")
kit.Name = "EstateSculta"
assert(not ss:FindFirstChild(kit.Name))
local imports = {}
for _, s in workspace:GetChildren() do
	if s.Name ~= "Scene" then
		continue
	end
	for _, key in { "Lantern", "Twin", "Boxwood", "Column", "Border" } do
		local part = s:FindFirstChild(key, true) or s:FindFirstChild(key .. "Iron2", true)
		if not part then
			continue
		end
		assert(not imports[key])
		imports[key] = s
		local model = Instance.new("Model")
		model.Name = key
		model.Parent = kit
		local lamp = key == "Lantern" or key == "Twin"
		for _, d in s:GetDescendants() do
			if d:IsA("MeshPart") then
				local p = d:Clone()
				p.Anchored = true
				p.CanTouch = false
				p.CanCollide = false
				if lamp then
					p.Material = Enum.Material.Metal
					p.Color = Color3.fromRGB(37, 56, 48)
					if p.Name:find("Glass") then
						p.Material = Enum.Material.Glass
						p.Color = Color3.fromRGB(204, 201, 169)
						p.Transparency = 0.16
					elseif p.Name == key .. "Iron" then
						p.Color = Color3.fromRGB(68, 89, 74)
					end
				else
					assert(p.TextureID ~= "")
					p.Color = Color3.new(1, 1, 1)
					p.DoubleSided = true
				end
				p.Parent = model
			end
		end
		local pos = part.Position - Vector3.yAxis * part.Size.Y / 2
		if key == "Lantern" then
			pos -= Vector3.xAxis * 1.265
		end
		model.WorldPivot = CFrame.new(pos)
		model:PivotTo(CFrame.identity)
	end
end
assert(#kit:GetChildren() == 5)
local bushes = Instance.new("Folder")
bushes.Name = "Topiary"
local lamps = Instance.new("Folder")
lamps.Name = "StreetLamps"
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { workspace.Terrain }
local function ground(x, z)
	return workspace:Raycast(Vector3.new(x, 80, z), Vector3.new(0, -120, 0), rp).Position.Y
end
local function plant(x, z, rot, size)
	local key = if size.Y > 8 then "Column" elseif size.Y < 4 then "Border" else "Boxwood"
	local b = kit[key]:Clone()
	local p = b[key]
	p.Size = size
	local y = ground(x, z)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local d = rot * Vector3.new(sx * size.X * 0.42, 0, sz * size.Z * 0.42)
			y = math.min(y, ground(x + d.X, z + d.Z))
		end
	end
	p.CFrame = CFrame.new(x, y + size.Y / 2 - 0.12, z) * rot
	b.PrimaryPart = p
	b.Parent = bushes
end
for _, b in e.Topiary:GetChildren() do
	local p = b:FindFirstChildWhichIsA("MeshPart", true)
	plant(p.Position.X, p.Position.Z, p.CFrame.Rotation, p.Size)
end
for _, p in { { -307, 364 }, { -283, 364 }, { -367, 469 }, { -287, 314 } } do
	plant(p[1], p[2], CFrame.identity, Vector3.new(4.6, 4.6, 4.6))
end
for _, x in { -264, -330 } do
	plant(x, 379, CFrame.identity, Vector3.new(6.2, 3.4, 3))
end
local drop = {
	[323] = true,
	[386] = true,
	[452] = true,
	[493] = true,
	[470] = true,
	[520] = true,
	[430] = true,
	[484] = true,
}
for _, v in e.StreetLamps:GetChildren() do
	local pos = v.Base.Position
	local x, z = pos.X, pos.Z
	local light = v:FindFirstChildWhichIsA("PointLight", true)
	if drop[math.round(z)] and not light then
		continue
	end
	local twin = v.Name == "StreetLamp_Double"
	local b = (if twin then kit.Twin else kit.Lantern):Clone()
	local y = ground(x, z) - 0.17
	local dir = Vector3.new(-295 - x, 0, -425 + z)
	if light then
		local q = light.Parent.Position - pos
		dir = Vector3.new(q.X, 0, -q.Z)
	end
	local angle = if twin or dir.Magnitude < 0.1 then 0 else math.atan2(dir.Z, dir.X)
	b:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, angle, 0))
	local pole = Instance.new("Part")
	pole.Name = "PoleCollision"
	pole.Anchored = true
	pole.Transparency = 1
	pole.Size = Vector3.new(1.15, 11, 1.15)
	pole.CFrame = CFrame.new(x, y + 5.5, z)
	pole.CanTouch = false
	pole.Parent = b
	if light then
		local g = b.WestGlass
		if
			twin
			and (b.EastGlass.Position - light.Parent.Position).Magnitude
				< (g.Position - light.Parent.Position).Magnitude
		then
			g = b.EastGlass
		end
		g.Material = Enum.Material.Neon
		g.Color = Color3.fromRGB(255, 219, 154)
		g.Transparency = 0.05
		local l = light:Clone()
		l.Parent = g
	end
	b.Parent = lamps
end
assert(#lamps:GetChildren() == 17 and #bushes:GetChildren() == 47)
local originals = Instance.new("Folder")
originals.Name = "Imports"
originals.Parent = backup
backup.Parent = ss.Backups
for name, s in imports do
	s.Name = name
	s.Parent = originals
end
kit.Parent = ss
e.Topiary.Parent = backup
e.StreetLamps.Parent = backup
bushes.Parent = e
lamps.Parent = e
game:GetService("ChangeHistoryService"):SetWaypoint("Install estate lamps and boxwood")
return true
