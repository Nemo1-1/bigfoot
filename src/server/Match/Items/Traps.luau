--!strict
-- Bear trap. The real item model becomes the trap, so an unused one can be picked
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

type Armed = { item: Model, position: Vector3, owner: Player }
local armed: { [Model]: Armed } = {}
local folder: Folder

local function anchor(item: Model)
	for _, part in item:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanQuery = true
			part.CanCollide = false
		end
	end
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

local function arm(item: Model, player: Player, position: Vector3)
	anchor(item)
	item:SetAttribute("Armed", true)
	item:AddTag("PickupItem")
	armed[item] = { item = item, position = position, owner = player }
end

function Traps.place(session: Session.Session)
	local item = session.item
	if not item then
		return
	end
	local player = session.player
	local time = ItemConfig.BearTrap.PLACE_TIME
	if not Session.idle(session) then
		return
	end
	local spot, problem = trapSpot(player)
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
	spot, problem = trapSpot(player)
	Session.finish(session, job)
	if not spot then
		Session.emit("Stop", player, "Place")
		if problem then
			Session.tell(player, problem)
		end
		return
	end
	InventorySystem.take(item, folder)
	item:SetAttribute("FoldedScale", item:GetScale())
	item:ScaleTo(item:GetScale() * 1.55)
	Rig.place(item, spot, true)
	arm(item, player, spot.Position)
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
	local hold = ItemConfig.BearTrap.HOLD
	if not BigfootStatusSystem.control(bigfoot, "Trap", hold, item.Name) then
		return
	end
	armed[item] = nil
	item:RemoveTag("PickupItem")
	item:SetAttribute("Armed", nil)
	local root = bigfoot:FindFirstChild("HumanoidRootPart") :: BasePart
	snapJaws(item)
	BigfootStatusSystem.damage(bigfoot, ItemConfig.BearTrap.DAMAGE)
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
		local radius = ItemConfig.BearTrap.RADIUS
		for _, bigfoot in BigfootStatusSystem.targets() do
			local root = bigfoot:FindFirstChild("HumanoidRootPart") :: BasePart
			local delta = root.Position - trap.position
			local distance = Vector2.new(delta.X, delta.Z).Magnitude
			if distance <= radius and delta.Y > -1 and delta.Y < 8 then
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
