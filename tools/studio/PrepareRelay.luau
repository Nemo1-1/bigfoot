-- Run once in Studio Edit on the imported Relay07. Coordinates follow RadioHut/build.py.
assert(
	game.PlaceId == 86918137298700 and not game:GetService("RunService"):IsRunning(),
	"Use Match in Edit mode"
)
assert(not workspace:FindFirstChild("Relay07"), "Relay already prepared")
local original = workspace:FindFirstChild("TaskLamp_Node", true).Parent
assert(
	original.Name == "Scene" and original.Radio_Node and original.Generator_Node,
	"Check Relay07 import"
)
local h = original:Clone()
h.Name = "Relay07"
h.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
local base = h.Base_Node.Base
h.PrimaryPart = base
local s = base.Size.X / 4.98
local origin = base.CFrame * CFrame.new(0, 0.14275 * s, 0)
local function at(x, y, z)
	return origin * CFrame.new(-x * s, z * s, y * s)
end
local function block(parent, name, cf, size)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Transparency = 1
	p.Size = size * s
	p.CFrame = cf
	p.Parent = parent
	return p
end
h.Radio_Node:Destroy()
local assets = game.ServerStorage.ItemAssets
local function copy(name, scale)
	local m = assets[name]:Clone()
	for _, p in { m, table.unpack(m:GetDescendants()) } do
		for _, tag in p:GetTags() do
			p:RemoveTag(tag)
		end
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
		end
	end
	m:ScaleTo(m:GetScale() * scale * s)
	m.Parent = h
	return m
end
local radio = copy("Radio", 0.74)
local face = at(1.736, 0.63, 0.904) * CFrame.Angles(0, -math.pi / 2, 0)
radio:PivotTo(face * CFrame.new(0, 0.693 * 0.74 * s, 0))
local function hidden(p, name)
	p:SetAttribute("ShowWhen", name)
	p.Transparency = 1
	p.CanQuery = false
end
for _, p in radio:GetDescendants() do
	if p:IsA("BasePart") then
		if p.Name == "Radio_1" then
			hidden(p, "Antenna")
		elseif p.Name == "Radio_5" then
			hidden(p, "Microphone")
		elseif p.Name == "Radio_3" then
			hidden(p, "AntennaCable")
		end
	end
end
local function fit(name, scale, cf)
	local m = copy(name, scale)
	local box = m:GetBoundingBox()
	m:PivotTo(cf * box:ToObjectSpace(m:GetPivot()))
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			hidden(p, name)
		end
	end
end
fit("RadioBoard", 0.86, face * CFrame.new(-0.11 * s, 0.383 * s, 0.218 * s))
fit("StarterCord", 0.42, at(-1.098, -1.61, 0.605) * CFrame.Angles(0, math.pi / 2, 0))
fit("Fuse", 0.46, at(-1.813, -1.08, 2.12))
fit("Antenna", 1.62, at(1.64, 1.65, 4.95) * CFrame.Angles(math.pi / 2, 0, 0))
local mounts = {
	RadioBoard = at(1.45, 0.63, 1.2),
	Antenna = at(1.75, 1.45, 1.6),
	AntennaCable = at(1.55, 0.8, 1),
	Microphone = at(1.45, 0.06, 1.15),
	Fuse = at(-1.81, -1.08, 2.12),
	StarterCord = at(-1.1, -1.61, 0.6),
	FuelCan = at(-1.45, -0.964, 1.28),
}
for name, cf in mounts do
	local a = Instance.new("Attachment")
	a.Name = "Mount_" .. name
	a.CFrame = base.CFrame:ToObjectSpace(cf)
	a:SetAttribute("RepairItem", name)
	a.Parent = base
end
h:SetAttribute("InstalledCount", 0)
h:SetAttribute("Ready", false)
for name, d in { Front = -1, Back = 1 } do
	local door = name .. "Door"
	local node = h[door .. "_Node"]
	local p = node[door]
	node.PrimaryPart = p
	node:SetAttribute("HingeOffset", p.CFrame:ToObjectSpace(at(0.762 * d, 3.262 * d, 0)))
	node:SetAttribute("Openable", true)
	node:SetAttribute("SwingAngle", -105)
	node:SetAttribute("PromptLabel", name .. " door")
	local wall = h[name .. "_Node"][name]
	wall.CanCollide = false
	for _, side in { -1, 1 } do
		block(wall.Parent, "Jamb", at(side * 1.537, 3.14 * d, 1.54), Vector3.new(1.57, 3.08, 0.15))
	end
	block(wall.Parent, "Lintel", at(0, 3.14 * d, 2.69), Vector3.new(1.51, 0.78, 0.15))
end
local function lamp(p, cf, color, range, power)
	local a = Instance.new("Attachment")
	a.Name = "Bulb"
	a.CFrame = p.CFrame:ToObjectSpace(cf)
	a.Parent = p
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range * s
	light.Brightness = power
	light.Shadows = true
	light.Enabled = false
	light.Parent = a
end
lamp(h.CeilingLamp_Node.CeilingLamp, at(0, 0, 2.60), Color3.fromRGB(254, 242, 214), 5, 1.85)
lamp(h.TaskLamp_Node.TaskLamp, at(1.765, -0.302, 1.56), Color3.fromRGB(255, 198, 130), 1.65, 2)
for _, name in
	{
		"Radio",
		"Desk_Node",
		"Breaker_Node",
		"Generator_Node",
		"Disconnect_Node",
		"Antenna",
		"RadioBoard",
		"StarterCord",
		"Fuse",
		"AerialSocket_Node",
		"DispatchBoard_Node",
	}
do
	h[name]:SetAttribute("RepairFocus", true)
end
original.Name = "Relay07_Original"
original.Parent = game.ServerStorage.Backups
h.Parent = workspace
return h:GetFullName()
