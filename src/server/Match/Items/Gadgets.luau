--!strict
-- Pepper spray, camera and BANG gun: one press, one cone, one effect on Bigfoot.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BigfootHitboxSystem = require(script.Parent.Parent.Systems.BigfootHitboxSystem)
local BigfootStatusSystem = require(script.Parent.Parent.Systems.BigfootStatusSystem)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local ItemState = require(script.Parent.ItemState)
local PhotoAlbumSystem = require(script.Parent.Parent.Systems.PhotoAlbumSystem)
local Session = require(script.Parent.Session)
local Smoke = require(script.Parent.Smoke)
local Targeting = require(script.Parent.Targeting)

local Gadgets = {}

local AFTER_USE = 0.5 -- seconds the hands are busy; the long recharge belongs to the item itself

-- Recharging is kept on the item, so it survives a switch and does not block the next item.
local function charging(item: Model, name: string): boolean
	return workspace:GetServerTimeNow() < ItemState.number(item, name)
end

function Gadgets.spray(
	session: Session.Session,
	origin: unknown,
	direction: unknown,
	renderTime: unknown
)
	local item = session.item
	if not item or not Session.idle(session) then
		return
	end
	local rules = ItemConfig.PepperSpray
	local player = session.player
	local from, aim = Session.aim(player, origin, direction)
	if not from then
		return
	end
	local charges = ItemState.number(item, "Charges")
	if charges <= 0 then
		session.readyAt = os.clock() + 0.3
		Session.tell(player, "The can is empty")
		return
	end
	local job = Session.begin(session, "Spray")
	if not job then
		return
	end
	local started = os.clock()
	item:SetAttribute("Charges", charges - 1)
	Session.emitOthers("Action", player, "Spray", rules.DURATION)
	-- The burst can catch Bigfoot as he runs into it; later checks follow the live camera pitch.
	local seen = Session.time(renderTime)
	local hit = Targeting.cone(from, aim, rules.RANGE, rules.HALF_ANGLE, seen)
	while not hit and os.clock() - started < rules.DURATION do
		if not Session.wait(session, job, 0.1) then
			session.readyAt = started + rules.COOLDOWN
			return
		end
		local character, _, root, head = Session.actor(player)
		if character and root and head then
			local pitch = character:GetAttribute("ItemPitch")
			local look = root.CFrame.Rotation
				* CFrame.Angles(if typeof(pitch) == "number" then pitch else 0, 0, 0)
			hit = Targeting.cone(head.Position, look.LookVector, rules.RANGE, rules.HALF_ANGLE)
		end
	end
	if hit then
		if not BigfootStatusSystem.control(hit.character, "Blind", rules.BLIND, "Spray") then
			Session.tell(player, "Bigfoot shrugs it off")
		end
	end
	session.readyAt = started + rules.COOLDOWN
	Session.finish(session, job)
end

-- Which card a shot is worth. The album keeps the best names; rarity is up to its future UI.
local function cardFor(hit: Targeting.Hit): string
	local character = hit.character
	local root = BigfootHitboxSystem.rootAt(character)
	local time = workspace:GetServerTimeNow()
	local trapped = character:GetAttribute("TrapUntil")
	if typeof(trapped) == "number" and trapped > time then
		return "Trapped"
	elseif hit.distance > 50 then
		return "SilhouetteInTheFog"
	elseif character:GetAttribute("Crouching") == true then
		return "OnTheProwl"
	elseif hit.distance < 12 and hit.part == "Head" then
		return "CloseEncounter"
	end
	local body = character:FindFirstChild("HumanoidRootPart")
	if root and body and body:IsA("BasePart") and body.AssemblyLinearVelocity.Magnitude > 4 then
		return "OnTheMove"
	end
	return "StandingTall"
end

function Gadgets.photo(
	session: Session.Session,
	origin: unknown,
	direction: unknown,
	renderTime: unknown
)
	local item = session.item
	local rules = ItemConfig.Camera
	local since = session.aimingSince
	if
		not item
		or not Session.idle(session)
		or charging(item, "FlashReadyAt")
		or not since
		or os.clock() - since < rules.RAISE_TIME * 0.7
	then
		return
	end
	local player = session.player
	local from, aim = Session.aim(player, origin, direction)
	if not from then
		return
	end
	session.readyAt = os.clock() + AFTER_USE
	item:SetAttribute("FlashReadyAt", workspace:GetServerTimeNow() + rules.COOLDOWN)
	Session.emitOthers("Flash", player, from, aim)
	local hit =
		Targeting.cone(from, aim, rules.PHOTO_RANGE, rules.HALF_ANGLE, Session.time(renderTime))
	if not hit or Smoke.blocks(from, hit.position) then
		return
	end
	local card = cardFor(hit)
	if
		hit.distance <= rules.FLASH_RANGE
		and BigfootStatusSystem.control(hit.character, "Blind", rules.BLIND, "Flash")
	then
		BigfootStatusSystem.slow(hit.character, rules.SLOW, rules.SLOW_TIME)
	end
	PhotoAlbumSystem.add(player, card, hit.distance)
end

function Gadgets.bang(
	session: Session.Session,
	origin: unknown,
	direction: unknown,
	renderTime: unknown
)
	local item = session.item
	if not item or not Session.idle(session) or charging(item, "SpringReadyAt") then
		return
	end
	local rules = ItemConfig.BangGun
	local from, aim = Session.aim(session.player, origin, direction)
	if not from then
		return
	end
	session.readyAt = os.clock() + AFTER_USE
	item:SetAttribute("SpringReadyAt", workspace:GetServerTimeNow() + rules.COOLDOWN)
	Session.emitOthers("Action", session.player, "Bang", 0.9)
	local hit = Targeting.cone(from, aim, rules.RANGE, rules.HALF_ANGLE, Session.time(renderTime))
	if hit then
		Session.emit("Punch", session.player, hit.position)
		if BigfootStatusSystem.control(hit.character, "Stun", rules.STUN) then
			BigfootStatusSystem.push(hit.character, aim, rules.KNOCKBACK, rules.KNOCK_TIME)
		else
			Session.tell(session.player, "Bigfoot shrugs it off")
		end
	end
end

return Gadgets
