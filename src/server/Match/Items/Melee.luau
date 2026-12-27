--!strict
-- Knife, shovel and the shovel's parry.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BigfootStatusSystem = require(script.Parent.Parent.Systems.BigfootStatusSystem)
local InventorySystem = require(script.Parent.Parent.Systems.InventorySystem)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local ItemState = require(script.Parent.ItemState)
local Session = require(script.Parent.Session)
local Targeting = require(script.Parent.Targeting)

local Melee = {}

local LATE = 0.35 -- seconds after the wind-up in which the client's aim still counts
local SWEEP = { 0, -0.5, 0.5, -1, 1 } -- shares of the arc, centre first

local aims: { [Player]: { origin: unknown, direction: unknown, renderTime: unknown } } = {}

function Melee.attack(session: Session.Session)
	local item = session.item
	local spec = item and ItemConfig.Melee[item.Name]
	if not item or not spec then
		return
	end
	local player = session.player
	local job = Session.begin(session, "Swing")
	if not job then
		return
	end
	local started = os.clock()
	aims[player] = nil
	Session.emitOthers("Action", player, "Swing", spec.COOLDOWN)
	if not Session.wait(session, job, spec.WINDUP) then
		return
	end
	-- The aim is taken at the moment of the hit, not at the click.
	local ends = os.clock() + LATE
	while not aims[player] and os.clock() < ends do
		if not Session.wait(session, job, 0.03) then
			return
		end
	end
	local packet = aims[player]
	aims[player] = nil
	if packet then
		local origin, aim = Session.aim(player, packet.origin, packet.direction)
		if origin then
			local best: Targeting.Hit? = nil
			local wall: RaycastResult? = nil
			local frame = CFrame.lookAt(
				Vector3.zero,
				aim,
				if math.abs(aim.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
			)
			for _, share in SWEEP do
				local direction = (frame * CFrame.Angles(0, math.rad(spec.ARC * share), 0)).LookVector
				local hit, blocked =
					Targeting.line(origin, direction, spec.RANGE, Session.time(packet.renderTime))
				if hit then
					best = hit
					break
				end
				wall = wall or blocked
			end
			if best then
				local head = best.part == "Head"
				BigfootStatusSystem.damage(best.character, spec.DAMAGE, head)
				Session.emit("Blood", player, best.position, aim, head)
				Session.emit("MeleeHit", player, item.Name, best.position)
			elseif wall then
				Session.emit(
					"Impact",
					player,
					wall.Position,
					wall.Normal,
					wall.Material.Name,
					item.Name
				)
			end
		end
	end
	session.readyAt = started + spec.COOLDOWN
	Session.finish(session, job)
end

-- The client's camera ray at the moment of the hit.
function Melee.impact(
	session: Session.Session,
	origin: unknown,
	direction: unknown,
	renderTime: unknown
)
	local job = session.job
	if job and job.name == "Swing" then
		aims[session.player] = { origin = origin, direction = direction, renderTime = renderTime }
	end
end

function Melee.parry(session: Session.Session)
	local item = session.item
	if not item or item.Name ~= "Shovel" then
		return
	end
	local job = Session.begin(session, "Parry")
	if not job then
		return
	end
	local rules = ItemConfig.Parry
	local started = os.clock()
	session.parryUntil = started + rules.WINDOW
	Session.emitOthers("Action", session.player, "Parry", rules.WINDOW)
	if Session.wait(session, job, rules.WINDOW) then
		Session.finish(session, job)
	end
	session.parryUntil = 0
	session.readyAt = math.max(session.readyAt, started + rules.COOLDOWN)
end

-- A Bigfoot swing reached this survivor. True means the shovel stopped it: no damage.
function Melee.tryParry(session: Session.Session, bigfoot: Model): boolean
	local item = session.item
	local _, _, root = Session.actor(session.player)
	local attacker = bigfoot:FindFirstChild("HumanoidRootPart")
	if
		not item
		or item.Name ~= "Shovel"
		or not root
		or not attacker
		or not attacker:IsA("BasePart")
		or os.clock() > session.parryUntil
	then
		return false
	end
	local delta = (attacker.Position - root.Position) * Vector3.new(1, 0, 1)
	if
		delta.Magnitude > 0.1
		and delta.Unit:Dot(root.CFrame.LookVector) < ItemConfig.Parry.FACING
	then
		return false
	end
	session.parryUntil = 0
	BigfootStatusSystem.control(bigfoot, "Stun", ItemConfig.Parry.STUN)
	Session.emit("Parried", session.player, root.Position + root.CFrame.LookVector * 1.6)
	local left = ItemState.number(item, "Durability") - 1
	item:SetAttribute("Durability", left)
	if left <= 0 then
		Session.emit("Broken", session.player, root.Position + root.CFrame.LookVector * 1.6)
		Session.tell(session.player, "The shovel broke")
		InventorySystem.consume(item)
	end
	return true
end

function Melee.forget(player: Player)
	aims[player] = nil
end

return Melee
