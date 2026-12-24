--!strict
-- What an item remembers. The state lives in attributes on the real model, so it follows the
-- item through slots, drops and pickups and replicates to every client:
--   Ammo (loaded rounds), Rounds (loose ammunition), Charges, Durability, HealLeft.
-- Armed marks a set trap; its extra parts are named "Rigging".

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)

local ItemState = {}

local function default(item: Model, name: string, value: number)
	if item:GetAttribute(name) == nil then
		item:SetAttribute(name, value)
	end
end

-- Fills in a fresh item. Set an attribute in Studio to place, say, a revolver with two rounds.
function ItemState.ensure(item: Model)
	local firearm = ItemConfig.Firearms[item.Name]
	if firearm then
		default(item, "Ammo", firearm.MAGAZINE)
	end
	local ammo = ItemConfig.Ammo[item.Name]
	if ammo then
		default(item, "Rounds", ammo.ROUNDS)
	end
	local medical = ItemConfig.Medical[item.Name]
	if medical then
		default(item, "HealLeft", medical.HEAL)
	end
	if item.Name == "PepperSpray" then
		default(item, "Charges", ItemConfig.PepperSpray.CHARGES)
	elseif item.Name == "Shovel" then
		default(item, "Durability", ItemConfig.Parry.DURABILITY)
	end
end

function ItemState.number(item: Model, name: string): number
	local value = item:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

-- Picking a set trap back up folds it.
function ItemState.disarm(item: Model)
	item:SetAttribute("Armed", nil)
	for _, child in item:GetChildren() do
		if child.Name == "Rigging" then
			child:Destroy()
		end
	end
end

return ItemState
