--!strict
-- Bear trap and falling net. The real item model becomes the trap, so an unused one can be picked
-- back up with E. The server watches Bigfoot's position; survivors never set a trap off.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BigfootStatusSystem = require(script.Parent.Parent.Systems.BigfootStatusSystem)
local InventorySystem = require(script.Parent.Parent.Systems.InventorySystem)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local Rig = require(script.Parent.Rig)
local Session = require(script.Parent.Session)
local Targeting = require(script.Parent.Targeting)

local Traps = {}

local CHECK = 0.1 -- seconds between checks
local UP = Vector3.yAxis

type Armed = { item: Model, from: Vector3, to: Vector3, owner: Player }
local armed: { [Model]: Armed } = {}
local folder: Folder

local function anchor(item: Model)
	for _, part in item:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
		end
	end
end

local function rope(item: Model, from: Vector3, to: Vector3, thickness: number)
	local line = Instance.new("Part")
	line.Name = "Rigging"
	line.Anchored = true
	line.CanCollide, line.CanTouch = false, false
	line.CastShadow = false
	line.Material = Enum.Material.Fabric
	line.Color = Color3.fromRGB(122, 105, 78)
	line.Size = Vector3.new(thickness, thickness, math.max((to - from).Magnitude, 0.05))
	line.CFrame = CFrame.lookAt(
		(from + to) / 2,
		to,
		if math.abs((to - from).Unit.Y) > 0.99 then Vector3.xAxis else UP
	)
	line.Parent = item
end

local function groundUnder(point: Vector3, depth: number): RaycastResult?
	local floor = Targeting.wall(point, -UP * depth)
	return if floor and floor.Normal.Y > 0.6 then floor else nil
end

-- Where a bear trap would go: the ground under the aim, within reach.
local function trapSpot(player: Player): (CFrame?, string?)
	local character, _, root, head = Session.actor(player)
	if not character or not root or not head then
		return nil, nil
	end
	local ahead = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if ahead.Magnitude < 0.01 then
		return nil, nil
	end
	local wall = Targeting.wall(root.Position, ahead.Unit * 3)
	if wall then
		return nil, "Not enough room"
	end
	local floor = groundUnder(root.Position + ahead.Unit * 3, 7)
	if not floor then
		return nil, "Place it on the ground"
	end
	local right = ahead.Unit:Cross(floor.Normal)
	return CFrame.fromMatrix(floor.Position, right.Unit, floor.Normal), nil
end

type NetSpot = { from: Vector3, to: Vector3, top: Vector3, out: Vector3 }

-- A net needs something upright to hang from: the tree or wall the survivor looks at.
local function netSpot(player: Player): (NetSpot?, string?)
	local character, _, root, head = Session.actor(player)
	if not character or not root or not head then
		return nil, nil
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.01 then
		return nil, nil
	end
	local post = Targeting.wall(root.Position, look.Unit * ItemConfig.PLACE_REACH)
	if not post or math.abs(post.Normal.Y) > 0.5 then
		return nil, "Face a tree or a wall"
	end
	local rules = ItemConfig.Net
	local floor = groundUnder(post.Position + post.Normal * 0.4, 8)
	if not floor then
		return nil, "Face a tree or a wall"
	end
	-- The wire runs sideways from the tree, so it crosses the way past it.
	local side = post.Normal:Cross(UP)
	if side.Magnitude < 0.01 then
		return nil, "Face a tree or a wall"
	end
	local from = floor.Position + UP * 0.7
	for _, direction in { side.Unit, -side.Unit, post.Normal * Vector3.new(1, 0, 1) } do
		local out = direction.Unit
		local blocked = Targeting.wall(from, out * rules.WIRE)
		local length = if blocked then blocked.Distance - 0.2 else rules.WIRE
		local stake = length > 4 and groundUnder(from + out * length + UP * 2, 7)
		if stake then
			local roof = Targeting.wall(from, UP * rules.HEIGHT)
			if not roof then
				return {
					from = from,
					to = stake.Position + UP * 0.7,
					top = from + UP * (rules.HEIGHT - 0.7),
					out = out,
				},
					nil
			end
		end
	end
	return nil, "Not enough room"
end

local function arm(item: Model, player: Player, from: Vector3, to: Vector3)
	anchor(item)
	item:SetAttribute("Armed", true)
	item:AddTag("PickupItem")
	armed[item] = { item = item, from = from, to = to, owner = player }
end

function Traps.place(session: Session.Session)
	local item = session.item
	if not item then
		return
	end
	local player = session.player
	local isNet = item.Name == "Net"
	local time = if isNet then ItemConfig.Net.PLACE_TIME else ItemConfig.BearTrap.PLACE_TIME
	local function check(): (any, string?)
		if isNet then
			return netSpot(player)
		end
		return trapSpot(player)
	end
	if not Session.idle(session) then
		return
	end
	local spot, problem = check()
	if not spot then
		session.readyAt = os.clock() + 0.3
		if problem then
			Session.tell(player, problem)
		end
		return
	end
	local job = Session.begin(session, "Place")
	if not job then
		return
	end
	Session.emit("Action", player, "Place", time)
	if not Session.wait(session, job, time) then
		return
	end
	spot, problem = check()
	Session.finish(session, job)
	if not spot then
		Session.emit("Stop", player, "Place")
		if problem then
			Session.tell(player, problem)
		end
		return
	end
	InventorySystem.take(item, folder)
	if isNet then
		local net = spot :: NetSpot
		Rig.place(item, CFrame.lookAt(net.top, net.top + net.out))
		arm(item, player, net.from, net.to)
		rope(item, net.from, net.to, 0.05)
		rope(item, net.from, net.top, 0.05)
		rope(item, net.to, net.to - UP * 1, 0.14)
	else
		Rig.place(item, spot :: CFrame, true)
		arm(item, player, (spot :: CFrame).Position, (spot :: CFrame).Position)
	end
	Session.emit("Placed", player, item.Name, item:GetPivot().Position)
end

local function distanceTo(trap: Armed, point: Vector3): (number, number)
	local flat = Vector3.new(1, 0, 1)
	local a, b, p = trap.from * flat, trap.to * flat, point * flat
	local along = b - a
	local t = if along.Magnitude < 0.01
		then 0
		else math.clamp((p - a):Dot(along) / along:Dot(along), 0, 1)
	return (a + along * t - p).Magnitude, point.Y - trap.from:Lerp(trap.to, t).Y
end

-- The jaws are their own meshes (BearTrap_2 / _3): swing them shut about the hinge line, which
-- is where the two halves meet.
local function snapJaws(item: Model)
	local left, right =
		item:FindFirstChild("BearTrap_2", true), item:FindFirstChild("BearTrap_3", true)
	if not left or not right or not left:IsA("BasePart") or not right:IsA("BasePart") then
		return
	end
	local axes = left.CFrame.Rotation
	local gap = left.Position - right.Position
	local sign = if gap:Dot(axes.XVector) > 0 then 1 else -1
	for part, side in { [left] = sign, [right] = -sign } :: { [BasePart]: number } do
		local hinge = part.CFrame * CFrame.new(-side * part.Size.X / 2, -part.Size.Y / 2, 0)
		local turn = CFrame.Angles(0, 0, side * math.rad(78))
		part.CFrame = hinge * turn * hinge:Inverse() * part.CFrame
	end
end

local function trigger(trap: Armed, bigfoot: Model)
	local item = trap.item
	local net = item.Name == "Net"
	local hold = if net then ItemConfig.Net.HOLD else ItemConfig.BearTrap.HOLD
	if not BigfootStatusSystem.control(bigfoot, "Trap", hold, item.Name) then
		return
	end
	armed[item] = nil
	item:RemoveTag("PickupItem")
	item:SetAttribute("Armed", nil)
	bigfoot:SetAttribute("TrapKind", item.Name)
	local root = bigfoot:FindFirstChild("HumanoidRootPart") :: BasePart
	if net then
		for _, part in item:GetDescendants() do
			if part:IsA("BasePart") then
				part.Transparency = 1
			end
		end
	else
		snapJaws(item)
		BigfootStatusSystem.damage(bigfoot, ItemConfig.BearTrap.DAMAGE)
	end
	Session.emit("Sprung", trap.owner, item.Name, bigfoot, root.Position, hold)
	task.delay(hold, function()
		InventorySystem.consume(item)
	end)
end

local function check()
	for item, trap in armed do
		-- Picked back up, or removed with the map.
		if item.Parent ~= folder or not item:GetAttribute("Armed") then
			armed[item] = nil
			continue
		end
		local radius = if item.Name == "Net"
			then ItemConfig.Net.RADIUS
			else ItemConfig.BearTrap.RADIUS
		for _, bigfoot in BigfootStatusSystem.targets() do
			local root = bigfoot:FindFirstChild("HumanoidRootPart") :: BasePart
			local distance, height = distanceTo(trap, root.Position)
			if distance <= radius and height > -1 and height < 8 then
				trigger(trap, bigfoot)
				break
			end
		end
	end
end

function Traps.init()
	folder = Instance.new("Folder")
	folder.Name = "PlacedTraps"
	folder.Parent = workspace
end

function Traps.start()
	while true do
		task.wait(CHECK)
		check()
	end
end

return Traps
