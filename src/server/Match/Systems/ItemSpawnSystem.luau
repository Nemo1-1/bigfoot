--!strict
-- Puts the two items without a showcase model into the match: the net, and the BANG gun, which
-- appears in half of the matches and never more than once.
-- Parts tagged "BangGunSpawn" / "NetSpawn" choose the place (one at random); without any the item
-- lies on free ground by the showcase.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local Items = script.Parent.Parent.Items
local ItemState = require(Items.ItemState)
local Rig = require(Items.Rig)

local ItemSpawnSystem = {}

local random = Random.new()

local function freeGround(near: Vector3): Vector3?
	for radius = 4, 16, 2 do
		for step = 0, 11 do
			local angle = step * math.pi / 6 + radius
			local above = near + Vector3.new(math.cos(angle) * radius, 6, math.sin(angle) * radius)
			local floor = workspace:Raycast(above, -Vector3.yAxis * 16)
			if floor and floor.Normal.Y > 0.9 then
				local space = CFrame.new(floor.Position + Vector3.yAxis * 1.1)
				if #workspace:GetPartBoundsInBox(space, Vector3.new(2, 1.8, 2)) == 0 then
					return floor.Position
				end
			end
		end
	end
	return nil
end

local function spot(tag: string): Vector3?
	local marks = CollectionService:GetTagged(tag)
	if #marks > 0 then
		local mark = marks[random:NextInteger(1, #marks)]
		if mark:IsA("BasePart") then
			return mark.Position + Vector3.yAxis * mark.Size.Y / 2
		end
	end
	local display = workspace:FindFirstChild("DevTools")
	local neighbour = display and display:FindFirstChild("PepperSpray")
	if neighbour and neighbour:IsA("Model") then
		return freeGround((neighbour:GetBoundingBox()).Position)
	end
	return nil
end

local function spawnItem(name: string, tag: string)
	if #CollectionService:GetTagged("PickupItem") > 0 then
		for _, item in CollectionService:GetTagged("PickupItem") do
			if item.Name == name then
				return
			end
		end
	end
	local source = Rig.template(name)
	local position = spot(tag)
	if not source or not position then
		warn(`[ItemSpawn] no place for {name}: tag a part "{tag}"`)
		return
	end
	local item = source:Clone()
	for _, part in item:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = true
		end
	end
	item.Parent = workspace
	Rig.place(item, CFrame.new(position) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0), true)
	ItemState.ensure(item)
	item:AddTag("PickupItem")
end

function ItemSpawnSystem.start()
	-- InventorySystem tags the showcase in its own start().
	task.wait(1)
	spawnItem("Net", "NetSpawn")
	if random:NextNumber() < ItemConfig.BangGun.SPAWN_CHANCE then
		spawnItem("BangGun", "BangGunSpawn")
	end
end

return ItemSpawnSystem
