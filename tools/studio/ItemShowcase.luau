local ss = game.ServerStorage.ItemAssets
local spawnPad = workspace.World.Markers["1_Camp"].SpawnLocation
local root = Instance.new("Model")
root.Name = "ItemShowcase"
assert(not workspace.DevTools:FindFirstChild(root.Name))
local groups = {
	{
		"Weapons",
		"Revolver",
		"AmmoPistol",
		"Shotgun",
		"AmmoShotgun",
		"ShotgunShell",
		"Knife",
		"Shovel",
		"FlareGun",
	},
	{
		"Gear",
		"FlashlightPro",
		"Battery",
		"WalkieTalkie",
		"Camera",
		"Camcorder",
		"FirstAidKit",
		"Bandage",
		"PepperSpray",
	},
	{
		"Vehicle",
		"Keys",
		"FuelCan",
		"CarBattery",
		"Wheel",
		"SteeringWheel",
		"SparkPlug",
		"MotorOil",
		"BoltCutters",
	},
	{
		"Radio and traps",
		"Radio",
		"RadioBoard",
		"Antenna",
		"AntennaCable",
		"FuseBox",
		"BearTrap",
		"SmokeGrenade",
	},
}
local function part(p, n, cf, size, color, material)
	local b = Instance.new("Part")
	b.Name = n
	b.Anchored = true
	b.Size = size
	b.CFrame = cf
	b.Material = material or Enum.Material.Metal
	b.Color = color
	b.TopSurface = Enum.SurfaceType.Smooth
	b.BottomSurface = Enum.SurfaceType.Smooth
	b.Parent = p
	return b
end
local function label(p, txt)
	local s = Instance.new("SurfaceGui")
	s.Face = Enum.NormalId.Back
	s.CanvasSize = Vector2.new(600, 78)
	s.ZOffset = 0.03
	s.LightInfluence = 0
	s.MaxDistance = 47
	s.Parent = p
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.GothamBold
	t.TextSize = 43
	t.TextColor3 = Color3.fromRGB(248, 238, 206)
	t.Text = txt
	t.Parent = s
end
local dark = Color3.fromRGB(32, 39, 39)
local count = 0
for i, g in groups do
	local aisle = Instance.new("Model")
	aisle.Name = g[1]
	aisle.Parent = root
	local z = 1610 - (i - 1) * 10
	local len = (#g - 1) * 5
	local color = ({
		Color3.fromRGB(197, 117, 63),
		Color3.fromRGB(77, 158, 137),
		Color3.fromRGB(205, 166, 72),
		Color3.fromRGB(103, 146, 183),
	})[i]
	part(aisle, "Bench", CFrame.new(75, 2.5, z), Vector3.new(len, 0.86, 3.6), dark)
	for x = -len / 2 + 1, len / 2, 9 do
		part(aisle, "Stand", CFrame.new(75 + x, 1, z), Vector3.new(0.32, 2.2, 3.1), dark)
	end
	for j = 2, #g do
		local k = g[j]
		local x = 75 + (j - 2 - (#g - 2) / 2) * 5
		local mat = part(
			aisle,
			"Mat",
			CFrame.new(x, 2.97, z),
			Vector3.new(4.91, 0.08, 3.52),
			Color3.fromRGB(129, 127, 107),
			Enum.Material.Fabric
		)
		part(
			aisle,
			"Trim",
			CFrame.new(x, 2.91, z + 1.83),
			Vector3.new(4.93, 0.07, 0.08),
			color,
			Enum.Material.Neon
		)
		local plaque =
			part(aisle, "Label", CFrame.new(x, 2.51, z + 1.82), Vector3.new(4.96, 0.66, 0.05), dark)
		label(plaque, string.format("%02d   %s", count + 1, k:gsub("(%l)(%u)", "%1 %2"):upper()))
		local m = assert(ss:FindFirstChild(k), k):Clone()
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanTouch = false
			elseif d:IsA("Light") then
				d.Enabled = false
			end
		end
		local yaw = ({
			Revolver = 1.57,
			Shotgun = 1.57,
			Knife = 1.57,
			Shovel = 0.92,
			FlashlightPro = 0.44,
			Wheel = 1.18,
			Antenna = 1.1,
			Camera = 2.8,
			Radio = 2.9,
			FirstAidKit = 1.57,
			MotorOil = math.pi,
			AmmoPistol = math.pi,
			AmmoShotgun = math.pi,
			Camcorder = 1.2,
		})[k] or 0.2
		m:PivotTo(CFrame.Angles(0, yaw, 0))
		local lo, hi = Vector3.one * 1e5, -Vector3.one * 1e5
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency < 1 then
				for _, u in { -1, 1 } do
					for _, v in { -1, 1 } do
						for _, w in { -1, 1 } do
							local pt = p.CFrame * (p.Size * Vector3.new(u, v, w) * 0.5)
							lo = lo:Min(pt)
							hi = hi:Max(pt)
						end
					end
				end
			end
		end
		m:PivotTo(
			m:GetPivot() + Vector3.new(x - (lo.X + hi.X) / 2, 3.02 - lo.Y, z - (lo.Z + hi.Z) / 2)
		)
		m.Parent = aisle
		count += 1
	end
	for _, dx in { -10, 10 } do
		local x = 75 + dx
		part(aisle, "Post", CFrame.new(x, 5, z - 1.72), Vector3.new(0.14, 10, 0.14), dark)
		part(aisle, "Arm", CFrame.new(x, 10, z - 0.86), Vector3.new(0.14, 0.15, 1.86), dark)
		local strip = part(
			aisle,
			"Lamp",
			CFrame.new(x, 9.92, z),
			Vector3.new(8, 0.1, 0.38),
			Color3.fromRGB(255, 237, 195),
			Enum.Material.Neon
		)
		local light = Instance.new("SurfaceLight")
		light.Face = Enum.NormalId.Bottom
		light.Range = 15
		light.Angle = 125
		light.Brightness = 2
		light.Color = strip.Color
		light.Parent = strip
	end
end
assert(count == 31)
root.Parent = workspace.DevTools
spawnPad:SetAttribute("BeforeShowcase", spawnPad.CFrame)
spawnPad:SetAttribute("BeforeShowcaseTransparency", spawnPad.Transparency)
spawnPad.CFrame = CFrame.new(75, -spawnPad.Size.Y / 2 + 0.04, 1624)
spawnPad.Transparency = 1
workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(82, 19, 1627), Vector3.new(75, 3, 1596))
game:GetService("ChangeHistoryService"):SetWaypoint("Item showcase and spawn")
return count
