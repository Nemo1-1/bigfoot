-- Match / Edit only. Keep the imported pickup and the original rock volume recoverable.
assert(
	game.PlaceId == 86918137298700 and not game:GetService("RunService"):IsRunning(),
	"Match Edit only"
)
local V = Vector3.new
local car = workspace.EscapePickup
local body = car.Body_Node.Body
local tunnel = workspace.World.Buildings["3_Sawmill"].ExitArea.Tunnel
local shell = tunnel.Structure
local backups = game.ServerStorage.Backups
local terrain = workspace.Terrain
assert(
	not backups:FindFirstChild("BeforeTunnelExtension") and not body:FindFirstChild("CabLiner"),
	"Already prepared"
)
assert((shell.TubeEnd.Position - V(900, 38.6, 483)).Magnitude < 0.1, "Unexpected tunnel")
local template = {}
for _, part in shell:GetChildren() do
	if part.Name:match("^Tube") and part.Position.X == 891 then
		table.insert(template, part)
	end
end
assert(#template == 17, "Check tunnel section")
local backup = Instance.new("Folder")
backup.Name = "BeforeTunnelExtension"
local min = Vector3int16.new(224, 6, 117)
local region = terrain:CopyRegion(Region3int16.new(min, Vector3int16.new(252, 12, 124)))
region.Name = "Rock"
region:SetAttribute("CellCorner", V(min.X, min.Y, min.Z))
region.Parent = backup
car:Clone().Parent = backup
tunnel:Clone().Parent = backup
backup.Parent = backups

-- Both conflicting faces are baked into Body. Cover them with a single inset panel.
local liner = Instance.new("Part")
liner.Name = "CabLiner"
liner.Anchored = true
liner.CanCollide = false
liner.CanTouch = false
liner.CanQuery = false
liner.CastShadow = false
liner.Size = V(0.085, 4.26, 6.48)
liner.CFrame = body.CFrame * CFrame.new(3.58, 0.27, 0)
liner.Color = Color3.fromRGB(51, 48, 45)
liner.Material = Enum.Material.Fabric
liner.Parent = body

-- Six more copies of the terminal 18-stud vault, below the existing ridge.
terrain:FillBlock(CFrame.new(956, 38, 484), V(112, 28, 32), Enum.Material.Air)
local color = Color3.fromRGB(62, 61, 59)
for _, part in shell:GetChildren() do
	if part.Name == "TubeFloor" then
		part.Material = Enum.Material.Asphalt
		part.Color = color
		if part.Position.X == 859 then
			part.Size = V(25, 1, 14)
			part.CFrame += V(1, 0, 0)
		end
	end
end
for i = 1, 6 do
	for _, part in template do
		local nextPart = part:Clone()
		nextPart.CFrame += V(18 * i, 0, 0)
		nextPart.Parent = shell
	end
end
shell.TubeEnd.CFrame += V(108, 0, 0)
local function road(x1, y1, x2, y2)
	local slope = math.atan2(y2 - y1, x2 - x1)
	local piece = shell.TubeFloor:Clone()
	piece.Name = "AsphaltApproach"
	piece.Size = V(21.6, 1, (x2 - x1) / math.cos(slope))
	piece.CFrame = CFrame.new((x1 + x2) / 2, (y1 + y2) / 2, 483)
		* CFrame.Angles(0, 0, slope)
		* CFrame.Angles(0, math.pi / 2, 0)
		* CFrame.new(0, -0.5, 0)
	piece.Parent = shell
end
road(824, 25.4, 832, 28.12)
road(832, 28.12, 848, 28.12)
road(848, 28.12, 852, 27.6)
-- Keep the weathered stone debris, but clear both wheel tracks.
for _, rock in tunnel.Props:GetChildren() do
	if rock.Name == "Rubble" and math.abs(rock.Position.Z - 483) < 8 then
		rock.CFrame += V(
			0,
			0,
			(if rock.Position.Z >= 483 then 1 else -1) * 9.35 - (rock.Position.Z - 483)
		)
	end
end
local function detail(name, size, position, tint)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = tint
	part.Material = Enum.Material.Concrete
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Position = position
	part.Parent = tunnel.Props
	return part
end
for x = 856, 1004, 12 do
	detail("FadedDash", V(4.6, 0.032, 0.24), V(x, 27.616, 483), Color3.fromRGB(178, 152, 90))
end
for _, side in { -1, 1 } do
	detail(
		"Kerb",
		V(155, 0.42, 1.22),
		V(929.5, 27.8, 483 + side * 10.4),
		Color3.fromRGB(89, 86, 80)
	)
	for x = 855, 1004, 18 do
		local marker = detail(
			"Reflector",
			V(0.22, 0.38, 0.14),
			V(x, 29.15, 483 + side * 10.91),
			Color3.fromRGB(220, 144, 65)
		)
		marker.Material = Enum.Material.Neon
	end
end
-- Prevent grass blades from growing through the extended road.
local low = terrain:CopyRegion(
	Region3int16.new(Vector3int16.new(224, 5, 117), Vector3int16.new(251, 5, 124))
)
low.Name = "Subgrade"
low:SetAttribute("CellCorner", V(224, 5, 117))
low.Parent = backup
terrain:ReplaceMaterial(
	Region3.new(V(896, 20, 468), V(1008, 24, 500)),
	4,
	Enum.Material.Grass,
	Enum.Material.Ground
)
