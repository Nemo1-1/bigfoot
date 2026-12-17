-- Run in the Match Studio command bar after inserting the GLB packages into
-- ServerStorage.ItemAssets as BFImport_<name>. Originals remain intact.
local assets = game:GetService("ServerStorage"):WaitForChild("ItemAssets", 5)
assert(assets, "ItemAssets is missing")
local sizes = {
	AmmoPistol = 0.44,
	AmmoShotgun = 0.48,
	Antenna = 2,
	AntennaCable = 1,
	Bandage = 0.34,
	Battery = 0.22,
	BearTrap = 1.65,
	BoltCutters = 2.65,
	Camcorder = 0.8,
	Camera = 0.65,
	CarBattery = 1.05,
	FirstAidKit = 1,
	FlareGun = 0.95,
	FlashlightPro = 1.65,
	FuelCan = 1.7,
	FuseBox = 1,
	Keys = 0.75,
	Knife = 1,
	MotorOil = 0.87,
	PepperSpray = 0.5,
	Radio = 1.9,
	Revolver = 1.05,
	Shotgun = 3.75,
	ShotgunShell = 0.28,
	Shovel = 3.6,
	SmokeGrenade = 0.55,
	SparkPlug = 0.36,
	SteeringWheel = 1.35,
	WalkieTalkie = 0.8,
	Wheel = 2.46,
	RadioBoard = 0.76,
}

local function makeLamp(model, body, lens)
	local grip = Instance.new("Part")
	grip.Name = "Handle"
	grip.Size = Vector3.new(0.4, 0.3, 0.3)
	grip.Transparency = 1
	grip.CFrame = CFrame.identity
	grip.Parent = model
	-- Align the glass with the left face of the grip. The arm weld points -X forward.
	local forward = (lens.Position - body.Position).Unit
	local right = -forward
	local back = right:Cross(Vector3.yAxis).Unit
	local frame = CFrame.fromMatrix(body.Position, right, back:Cross(right), back)
	for _, p in model:GetChildren() do
		if p ~= grip then
			p.CFrame = CFrame.new(-0.29, 0, 0) * frame:ToObjectSpace(p.CFrame)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = grip
			weld.Part1 = p
			weld.Parent = p
		end
	end
	lens.Color = Color3.fromRGB(238, 238, 228)
	lens.Material = Enum.Material.Glass
	lens.Transparency = 0.24
	local origin = Instance.new("Attachment")
	origin.Name = "LightOrigin"
	origin.Position = lens.Position - Vector3.new(0.13, 0, 0)
	origin.Parent = grip
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Left
	light.Color = Color3.fromRGB(255, 242, 218)
	light.Range = 36
	light.Angle = 65
	light.Brightness = 13
	light.Shadows = true
	light.Parent = origin
	model.PrimaryPart = grip
end

local colors = {
	Antenna_1 = Color3.fromRGB(181, 181, 181),
	Antenna_12 = Color3.fromRGB(214, 214, 214),
	RadioBoard_2 = Color3.fromRGB(36, 40, 42),
	RadioBoard_22 = Color3.fromRGB(211, 205, 189),
	RadioBoard_23 = Color3.fromRGB(173, 134, 89),
}

local function build(name, src, length)
	local model = Instance.new("Model")
	model.Name = name
	local body, lens
	for _, v in src:GetDescendants() do
		if not v:IsA("MeshPart") then
			continue
		end
		local p = v:Clone()
		for _, child in p:GetChildren() do
			if not child:IsA("SurfaceAppearance") then
				child:Destroy()
			end
		end
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.Massless = true
		p.Parent = model
		if name == "FlashlightPro" then
			if v.Name == "FlashlightPro_1" then
				body = p
			else
				lens = p
			end
		end
	end
	assert(#model:GetChildren() > 0, name)
	model.WorldPivot = src:GetPivot()
	model:PivotTo(CFrame.identity)
	local cf, size = model:GetBoundingBox()
	model.WorldPivot = cf
	model:PivotTo(CFrame.identity)
	model:ScaleTo(length / math.max(size.X, size.Y, size.Z))
	if name == "FlashlightPro" then
		assert(body and lens, "Check lens and body names")
		assert(
			body:FindFirstChildOfClass("SurfaceAppearance") or body.TextureID ~= "",
			"Missing flashlight texture"
		)
		makeLamp(model, body, lens)
	end
	model:SetAttribute("TargetStuds", length)
	model.Parent = assets
	print(name, model:GetExtentsSize())
end

for name, length in sizes do
	local src = assets:FindFirstChild("BFImport_" .. name)
	if src and src:IsA("Model") and not assets:FindFirstChild(name) then
		build(name, src, length)
	end
end
for _, name in { "Antenna", "RadioBoard" } do
	local model = assets:FindFirstChild(name)
	if model then
		for _, p in model:GetChildren() do
			if colors[p.Name] then
				p.Color = colors[p.Name]
			end
		end
	end
end
game:GetService("ChangeHistoryService"):SetWaypoint("Prepare Bigfoot item templates")
