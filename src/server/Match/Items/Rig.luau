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

local function parts(model: Model): { BasePart }
	local list = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and item.Name ~= "DropCollider" then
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

function Rig.template(name: string): Model?
	local assets = ServerStorage:FindFirstChild("ItemAssets")
	local found = assets and assets:FindFirstChild(name)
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
	-- Everything a survivor can carry gets its rig up front, so the first draw is instant.
	local assets = ServerStorage:FindFirstChild("ItemAssets")
	if assets then
		for _, source in assets:GetChildren() do
			if source:IsA("Model") and not source.Name:match("^BFImport_") then
				Rig.get(source)
			end
		end
	end
end

return Rig
