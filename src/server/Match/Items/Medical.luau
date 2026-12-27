--!strict
-- First aid kit and bandage: hold to heal. What an interrupted kit has left stays on the item.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventorySystem = require(script.Parent.Parent.Systems.InventorySystem)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local ItemState = require(script.Parent.ItemState)
local Session = require(script.Parent.Session)

local Medical = {}

function Medical.heal(session: Session.Session)
	local item = session.item
	local rules = item and ItemConfig.Medical[item.Name]
	local _, humanoid = Session.actor(session.player)
	if not item or not rules or not humanoid or not Session.idle(session) then
		return
	end
	if humanoid.Health >= humanoid.MaxHealth then
		Session.tell(session.player, "You are at full health")
		return
	end
	local job = Session.begin(session, "Heal")
	if not job then
		return
	end
	local left = ItemState.number(item, "HealLeft")
	Session.emit("Action", session.player, "Heal", left / rules.HEAL * rules.TIME)
	local last = os.clock()
	while left > 0 and humanoid.Health < humanoid.MaxHealth do
		if not Session.wait(session, job, 0.1) then
			return
		end
		local clock = os.clock()
		local amount = math.min(
			left,
			rules.HEAL / rules.TIME * (clock - last),
			humanoid.MaxHealth - humanoid.Health
		)
		last = clock
		humanoid.Health += amount
		left -= amount
		item:SetAttribute("HealLeft", left)
	end
	Session.finish(session, job)
	Session.emit("Stop", session.player, "Heal")
	if left < 0.5 then
		InventorySystem.consume(item)
	end
end

return Medical
