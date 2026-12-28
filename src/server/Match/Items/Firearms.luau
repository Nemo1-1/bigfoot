--!strict
-- Revolver and shotgun. The client only says where it aimed; the server spends the round, flies
-- every pellet itself and decides the hits against Bigfoot's lag-compensated hitboxes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BigfootStatusSystem = require(script.Parent.Parent.Systems.BigfootStatusSystem)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local ItemState = require(script.Parent.ItemState)
local Session = require(script.Parent.Session)
local Targeting = require(script.Parent.Targeting)

type Projectile = {
	player: Player,
	position: Vector3,
	velocity: Vector3,
	gravity: number,
	left: number,
	damage: number,
	renderTime: number?,
}

local Firearms = {}

local flying: { Projectile } = {}

local function advance(shot: Projectile, dt: number): boolean
	local step = shot.velocity * dt - Vector3.yAxis * (shot.gravity * dt * dt / 2)
	local length = math.min(step.Magnitude, shot.left)
	if length < 1e-4 then
		return false
	end
	local direction = step.Unit
	local hit, wall = Targeting.line(shot.position, direction, length, shot.renderTime)
	if hit then
		local head = hit.part == "Head"
		BigfootStatusSystem.damage(hit.character, shot.damage, head)
		Session.emit("Blood", shot.player, hit.position, direction, head)
		return false
	elseif wall then
		return false
	end
	shot.position += direction * length
	shot.velocity -= Vector3.yAxis * shot.gravity * dt
	shot.left -= length
	if shot.renderTime then
		shot.renderTime += dt
	end
	return shot.left > 0
end

function Firearms.fire(
	session: Session.Session,
	origin: unknown,
	direction: unknown,
	renderTime: unknown
)
	local item = session.item
	local gun = item and ItemConfig.Firearms[item.Name]
	if not item or not gun or not Session.idle(session) then
		return
	end
	local from, aim = Session.aim(session.player, origin, direction)
	if not from then
		return
	end
	local ammo = ItemState.number(item, "Ammo")
	if ammo <= 0 then
		session.readyAt = os.clock() + 0.25
		Session.emitOthers("Action", session.player, "Dry", 0.25)
		return
	end
	-- A little slack: packets of a steady trigger finger do not arrive perfectly spaced.
	session.readyAt = os.clock() + gun.COOLDOWN * 0.9
	item:SetAttribute("Ammo", ammo - 1)
	Session.emitOthers("Shot", session.player, item.Name, from, aim)
	for _, offset in gun.PATTERN do
		local shot: Projectile = {
			player = session.player,
			position = from,
			velocity = ItemConfig.spread(aim, offset) * gun.SPEED,
			gravity = gun.GRAVITY,
			left = gun.RANGE,
			damage = gun.DAMAGE,
			renderTime = Session.time(renderTime),
		}
		-- Fly the first step right away: point-blank hits land with the shot.
		if advance(shot, 1 / 60) then
			table.insert(flying, shot)
		end
	end
end

-- Rounds go in one by one, so an interrupted reload keeps those already loaded.
function Firearms.reload(session: Session.Session)
	local item = session.item
	local gun = item and ItemConfig.Firearms[item.Name]
	if not item or not gun or not Session.idle(session) then
		return
	end
	if ItemState.number(item, "Ammo") >= gun.MAGAZINE then
		return
	end
	local player = session.player
	local key = gun.AMMO .. "Reserve"
	if (player:GetAttribute(key) or 0) <= 0 then
		Session.tell(player, "No ammo")
		return
	end
	local job = Session.begin(session, "Reload")
	if not job then
		return
	end
	Session.emit("Action", player, "ReloadOpen", gun.RELOAD_OPEN)
	if not Session.wait(session, job, gun.RELOAD_OPEN) then
		return
	end
	while ItemState.number(item, "Ammo") < gun.MAGAZINE and (player:GetAttribute(key) or 0) > 0 do
		Session.emit("Action", player, "ReloadRound", gun.RELOAD_ROUND)
		if not Session.wait(session, job, gun.RELOAD_ROUND) then
			return
		end
		local left = player:GetAttribute(key) or 0
		if left <= 0 then
			break
		end
		player:SetAttribute(key, left - 1)
		item:SetAttribute("Ammo", ItemState.number(item, "Ammo") + 1)
	end
	Session.emit("Action", player, "ReloadClose", gun.RELOAD_CLOSE)
	if Session.wait(session, job, gun.RELOAD_CLOSE) then
		Session.finish(session, job)
	end
end

function Firearms.start()
	RunService.Heartbeat:Connect(function(dt)
		for i = #flying, 1, -1 do
			if not advance(flying[i], dt) then
				table.remove(flying, i)
			end
		end
	end)
end

return Firearms
