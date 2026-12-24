--!strict
-- Turns an item model into something a hand can hold: an invisible Grip part whose -Z is the
-- front of the item, the original meshes welded to it, and one Attachment per rig point.
-- Rigs are built once from ServerStorage.ItemAssets and shared through ReplicatedStorage.ItemRigs,
-- so the server's held copy and every client's viewmodel use the same model.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)

local Rig = {}

local folder: Folder
local loose = Instance.new("Folder") -- code-built templates when ItemAssets has none

local function parts(model: Model): { BasePart }
	local list = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and item.Name ~= "DropCollider" and item.Name ~= "Rigging" then
			table.insert(list, item)
		end
	end
	return list
end

-- The mesh axes come from one part (imported parts of an item share them); the box is around all.
local function bounds(model: Model): (CFrame?, Vector3)
	local list = parts(model)
	local body = model:FindFirstChild(model.Name .. "_1", true)
	local first = if body and body:IsA("BasePart") then body else list[1]
	if not first then
		return nil, Vector3.zero
	end
	local axes = first.CFrame
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, part in list do
		local at = axes:ToObjectSpace(part.CFrame)
		local half = part.Size / 2
		for x = -1, 1, 2 do
			for y = -1, 1, 2 do
				for z = -1, 1, 2 do
					local corner = at * (half * Vector3.new(x, y, z))
					low, high = low:Min(corner), high:Max(corner)
				end
			end
		end
	end
	return axes * CFrame.new((low + high) / 2), high - low
end

function Rig.spec(name: string): ItemConfig.Rig
	return ItemConfig.Rigs[name] or ItemConfig.DefaultRig
end

-- World frame of the grip for a model that lies in the world or in a slot.
function Rig.gripFrame(model: Model): CFrame?
	local centre, size = bounds(model)
	if not centre then
		return nil
	end
	local spec = Rig.spec(model.Name)
	return centre
		* CFrame.new(spec.GRIP * size)
		* CFrame.lookAt(Vector3.zero, spec.FORWARD, spec.UP)
end

-- Moves a real item so that its bounding box centre and item axes sit at the target.
-- Model pivots are not used: a dropped model without a PrimaryPart leaves its pivot behind.
function Rig.place(model: Model, target: CFrame, fromBottom: boolean?)
	local centre, size = bounds(model)
	if not centre then
		return
	end
	local spec = Rig.spec(model.Name)
	local frame = centre * CFrame.lookAt(Vector3.zero, spec.FORWARD, spec.UP)
	if fromBottom then
		target *= CFrame.new(0, size.Y / 2, 0)
	end
	local move = target * frame:Inverse()
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CFrame = move * part.CFrame
		end
	end
	model.WorldPivot = move * model.WorldPivot
end

local function build(source: Model): Model?
	local grip = Rig.gripFrame(source)
	local centre, size = bounds(source)
	if not grip or not centre then
		return nil
	end
	local rig = Instance.new("Model")
	rig.Name = source.Name
	local handle = Instance.new("Part")
	handle.Name = "Grip"
	handle.Size = Vector3.one * 0.05
	handle.Transparency = 1
	handle.CanCollide, handle.CanTouch, handle.CanQuery = false, false, false
	handle.Massless = true
	handle.CastShadow = false
	handle.CFrame = CFrame.identity
	handle.Parent = rig
	rig.PrimaryPart = handle
	for _, part in parts(source) do
		local copy = part:Clone()
		for _, child in copy:GetChildren() do
			if
				not (
					child:IsA("SurfaceAppearance")
					or child:IsA("Decal")
					or child:IsA("SpecialMesh")
				)
			then
				child:Destroy()
			end
		end
		for _, tag in copy:GetTags() do
			copy:RemoveTag(tag)
		end
		copy.Anchored = false
		copy.CanCollide, copy.CanTouch, copy.CanQuery = false, false, false
		copy.Massless = true
		copy.CastShadow = false
		copy.CFrame = grip:ToObjectSpace(part.CFrame)
		local weld = Instance.new("Weld")
		weld.Name = "ItemWeld"
		weld.Part0, weld.Part1 = handle, copy
		weld.C0 = copy.CFrame
		weld.Parent = copy
		copy.Parent = rig
	end
	local spec = Rig.spec(source.Name)
	for name, point in spec.POINTS or {} do
		local mark = Instance.new("Attachment")
		mark.Name = name
		mark.Position = (grip:Inverse() * centre) * (point * size)
		mark.Parent = handle
	end
	return rig
end

local function block(
	model: Model,
	name: string,
	size: Vector3,
	at: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = at
	part.Color = color
	part.Material = material
	part.Shape = shape or Enum.PartType.Block
	part.Anchored = true
	part.CanCollide, part.CanTouch = false, false
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Parent = model
	return part
end

-- The two items without an imported model. A model with the same name in ItemAssets wins.
local function makeBangGun(): Model
	local model = Instance.new("Model")
	model.Name = "BangGun"
	local red, brass = Color3.fromRGB(142, 34, 28), Color3.fromRGB(176, 137, 66)
	local wood, steel = Color3.fromRGB(86, 58, 38), Color3.fromRGB(96, 97, 100)
	local roll = CFrame.Angles(0, math.pi / 2, 0)
	block(
		model,
		"BangGun_1",
		Vector3.new(0.24, 0.26, 0.62),
		CFrame.new(0, 0.1, 0.12),
		wood,
		Enum.Material.Wood
	)
	block(
		model,
		"Barrel",
		Vector3.new(0.52, 0.34, 0.34),
		CFrame.new(0, 0.14, -0.3) * roll,
		brass,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	block(
		model,
		"Handle",
		Vector3.new(0.17, 0.44, 0.2),
		CFrame.new(0, -0.18, 0.3) * CFrame.Angles(0.3, 0, 0),
		wood,
		Enum.Material.Wood
	)
	block(
		model,
		"Trigger",
		Vector3.new(0.05, 0.12, 0.05),
		CFrame.new(0, -0.08, 0.1),
		steel,
		Enum.Material.Metal
	)
	block(
		model,
		"Fist",
		Vector3.new(0.34, 0.32, 0.26),
		CFrame.new(0, 0.14, -0.62),
		red,
		Enum.Material.Leather
	)
	-- The spring sits inside the barrel until the punch (Hinges.luau spreads it).
	for i = 1, 6 do
		block(
			model,
			"Coil_" .. i,
			Vector3.new(0.05, 0.26 - i % 2 * 0.03, 0.26 - i % 2 * 0.03),
			CFrame.new(0, 0.14, -0.2 - i * 0.045) * roll,
			steel,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
	for i = -1, 1 do
		block(
			model,
			"Fist",
			Vector3.new(0.1, 0.12, 0.1),
			CFrame.new(i * 0.11, 0.22, -0.74),
			red,
			Enum.Material.Leather
		)
	end
	return model
end

local function makeNet(): Model
	local model = Instance.new("Model")
	model.Name = "Net"
	local rope, dark = Color3.fromRGB(139, 118, 84), Color3.fromRGB(98, 82, 58)
	for i = 1, 5 do
		block(
			model,
			"Net_" .. i,
			Vector3.new(0.9 - math.abs(i - 3) * 0.12, 0.24, 0.24),
			CFrame.new(0, (i % 2) * 0.14, (i - 3) * 0.13) * CFrame.Angles(0, (i - 3) * 0.06, 0),
			if i % 2 == 0 then dark else rope,
			Enum.Material.Fabric,
			Enum.PartType.Cylinder
		)
	end
	for _, x in { -0.26, 0.26 } do
		block(
			model,
			"Strap",
			Vector3.new(0.07, 0.46, 0.72),
			CFrame.new(x, 0.07, 0),
			dark,
			Enum.Material.Fabric
		)
	end
	return model
end

function Rig.template(name: string): Model?
	local assets = ServerStorage:FindFirstChild("ItemAssets")
	local found = assets and assets:FindFirstChild(name) or loose:FindFirstChild(name)
	return if found and found:IsA("Model") then found else nil
end

function Rig.get(item: Model): Model?
	local found = folder:FindFirstChild(item.Name)
	if not found then
		found = build(Rig.template(item.Name) or item)
		if found then
			found.Parent = folder
		end
	end
	return if found and found:IsA("Model") then found else nil
end

-- Welds a copy of the rig into the right hand: the item points out of the fist (arm -Y).
function Rig.hold(item: Model, arm: BasePart): Model?
	local rig = Rig.get(item)
	if not rig then
		return nil
	end
	local held = rig:Clone()
	held.Name = "HeldItem"
	local grip = held.PrimaryPart :: BasePart
	local weld = Instance.new("Weld")
	weld.Name = "GripWeld"
	weld.Part0, weld.Part1 = arm, grip
	weld.C0 = CFrame.new(0, -1, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
	held:PivotTo(arm.CFrame * weld.C0)
	weld.Parent = grip
	return held
end

function Rig.init()
	folder = Instance.new("Folder")
	folder.Name = "ItemRigs"
	folder.Parent = ReplicatedStorage
	loose.Name = "CodeItems"
	loose.Parent = ServerStorage
	makeBangGun().Parent = loose
	makeNet().Parent = loose
	-- Everything a survivor can carry gets its rig up front, so the first draw is instant.
	local assets = ServerStorage:FindFirstChild("ItemAssets")
	for _, library in { assets, loose } :: { Instance } do
		for _, source in library:GetChildren() do
			if source:IsA("Model") and not source.Name:match("^BFImport_") then
				Rig.get(source)
			end
		end
	end
end

return Rig
