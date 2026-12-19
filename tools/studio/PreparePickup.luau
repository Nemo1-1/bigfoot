-- Run once in Match Edit with the unmodified PickupEscape import.
local storage = game.ServerStorage
local backup = storage.Backups
assert(
	not workspace:FindFirstChild("EscapePickup") and not backup:FindFirstChild("PickupBeforeRepair"),
	"Pickup or backup already exists"
)
local car
for _, candidate in workspace:GetChildren() do
	if
		candidate:FindFirstChild("Hood_Node") and candidate:FindFirstChild("GlassRearHatch", true)
	then
		assert(not car, "Multiple imports")
		car = candidate
	end
end
assert(car, "PickupEscape import not found")
local body = car.Body_Node.Body
local copy = car:Clone()
copy.Name = "PickupBeforeRepair"
copy.Parent = backup
car.Name = "EscapePickup"
car.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
car:SetAttribute("Ready", false)
car:SetAttribute("InstalledCount", 0)

-- Studio imported the glTF with local X and Z reversed.
local function hinge(name, offset, angle, label)
	local node = car[name .. "_Node"]
	local panel = node[name]
	node.PrimaryPart = panel
	local axis = if name:find("Door") then CFrame.identity else CFrame.Angles(math.pi / 2, 0, 0)
	local pivot = body.CFrame * CFrame.new(body.Size * offset) * axis
	node:SetAttribute("HingeOffset", panel.CFrame:ToObjectSpace(pivot))
	node:SetAttribute("SwingAngle", angle)
	node:SetAttribute("PromptLabel", label)
	node:SetAttribute("Openable", true)
end
hinge("Hood", Vector3.new(-0.226638, 0.050168, 0), -64, "Hood")
hinge("RearHatch", Vector3.new(0.489778, 0.331131, 0), 101, "Rear hatch")
hinge("Tailgate", Vector3.new(0.488074, -0.256336, 0), -90, "Tailgate")
hinge("RearDoorR", Vector3.new(0.039313, -0.126122, -0.442417), 70, "Rear door")
hinge("FrontDoorR", Vector3.new(-0.19546, -0.126122, -0.442417), 64, "Passenger door")
hinge("RearDoorL", Vector3.new(0.039313, -0.126122, 0.442417), -70, "Rear door")
hinge("FrontDoorL", Vector3.new(-0.19546, -0.126122, 0.442417), -64, "Driver door")
for _, part in car:GetDescendants() do
	if part:IsA("MeshPart") and part.Name:match("^Glass") then
		part.Transparency = 0.78
		part.Color = Color3.fromRGB(76, 101, 113)
		part.CastShadow = false
	end
end

local key = storage.ItemAssets.IgnitionKey:FindFirstChildWhichIsA("MeshPart", true):Clone()
key.Name = "IgnitionKey"
key.Anchored = true
key.CFrame = body.CFrame
	* CFrame.new(body.Size * Vector3.new(-0.10397, -0.047492, 0.173676))
	* CFrame.Angles(0, math.pi / 2, 0)
key.Parent = car
local function mount(name, item, offset, gate)
	local point = Instance.new("Attachment")
	point.Name = "Mount_" .. name
	point.Position = body.Size * offset
	point:SetAttribute("RepairItem", item)
	point:SetAttribute("Gate", gate)
	point.Parent = body
	if name ~= "FuelCan" then
		local mesh = assert(car:FindFirstChild(name, true))
		mesh.CanCollide, mesh.CanTouch, mesh.CanQuery = false, false, false
		mesh.Transparency = 1
	end
end
mount("CarBattery", "CarBattery", Vector3.new(-0.285416, -0.147657, 0.219381), "Hood_Node")
mount("DriveBelt", "DriveBelt", Vector3.new(-0.382528, -0.162682, 0), "Hood_Node")
mount("SparkPlug", "SparkPlug", Vector3.new(-0.329713, -0.084553, -0.095979), "Hood_Node")
mount("OilCap", "MotorOil", Vector3.new(-0.28712, -0.055005, -0.077697), "Hood_Node")
mount("IgnitionKey", "IgnitionKey", Vector3.new(-0.10397, -0.047492, 0.173676), "FrontDoorL_Node")
mount("FuelCan", "FuelCan", Vector3.new(0.201849, -0.062517, 0.450644))
mount(
	"SteeringWheel",
	"SteeringWheel",
	Vector3.new(-0.081992, -0.014438, 0.216181),
	"FrontDoorL_Node"
)
mount("RearRight", "Wheel", Vector3.new(0.321109, -0.408086, -0.422308))
mount("FrontLeft", "Wheel", Vector3.new(-0.304157, -0.408086, 0.422308))
local extra = workspace.DevTools.Wheel:Clone()
extra:PivotTo(extra:GetPivot() + Vector3.new(1.5, 0, 0))
extra.Parent = workspace.DevTools
return car:GetFullName()
