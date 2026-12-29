--!strict
-- One survivor's hands: the selected item, the copy the others see and the action in progress.
-- Every item module works through this, so death, switching, dropping, hiding or boarding the
-- truck stop any action in one place.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)

export type Job = { name: string, item: Model, cleanup: (() -> ())? }
export type Session = {
	player: Player,
	slot: number,
	item: Model?,
	held: Model?,
	readyAt: number, -- os.clock() when the next action may start
	aimingSince: number?,
	parryUntil: number,
	job: Job?,
}

local Session = {}

local event: RemoteEvent

function Session.setEvent(remote: RemoteEvent)
	event = remote
end

-- (kind, player, ...) for every client, or for everyone but the player who predicted it.
function Session.emit(kind: string, player: Player, ...: any)
	event:FireAllClients(kind, player, ...)
end

function Session.emitOthers(kind: string, player: Player, ...: any)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			event:FireClient(other, kind, player, ...)
		end
	end
end

-- A short line for one player.
function Session.tell(player: Player, text: string)
	event:FireClient(player, "Message", player, text)
end

-- The character if this player may use items right now.
function Session.actor(player: Player): (Model?, Humanoid?, BasePart?, BasePart?)
	local character = player.Character
	if
		not character
		or not character.Parent
		or character:GetAttribute("Role") == "Bigfoot"
		or character:GetAttribute("Hidden")
		or character:GetAttribute("Grabbed")
		or player:GetAttribute("TruckSeat")
		or player:GetAttribute("Escaped")
	then
		return nil, nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local head = character:FindFirstChild("Head")
	if
		not humanoid
		or humanoid.Health <= 0
		or not root
		or not root:IsA("BasePart")
		or not head
		or not head:IsA("BasePart")
	then
		return nil, nil, nil, nil
	end
	return character, humanoid, root, head
end

local function finite(v: Vector3): boolean
	local sum = v.X + v.Y + v.Z
	return sum == sum and math.abs(sum) ~= math.huge
end

-- Checks a client's camera ray. The origin falls back to the head when it is too far away or
-- behind a wall; a broken direction is refused.
function Session.aim(player: Player, origin: unknown, direction: unknown): (Vector3?, Vector3)
	local character, _, _, head = Session.actor(player)
	if
		not character
		or not head
		or typeof(origin) ~= "Vector3"
		or typeof(direction) ~= "Vector3"
		or not finite(origin)
		or not finite(direction)
		or math.abs(direction.Magnitude - 1) > 0.01
	then
		return nil, Vector3.zAxis
	end
	local from = head.Position
	local delta = origin - from
	if delta.Magnitude > ItemConfig.MAX_ORIGIN_DRIFT then
		return from, direction.Unit
	end
	if delta.Magnitude > 0.01 then
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { character }
		params.RespectCanCollide = true
		if workspace:Raycast(from, delta, params) then
			return from, direction.Unit
		end
	end
	return origin, direction.Unit
end

function Session.time(value: unknown): number?
	return if typeof(value) == "number"
			and value == value
			and math.abs(value) < math.huge
		then value
		else nil
end

function Session.idle(session: Session): boolean
	return session.item ~= nil and session.job == nil and os.clock() >= session.readyAt
end

function Session.begin(session: Session, name: string, cleanup: (() -> ())?): Job?
	local item = session.item
	if not item or not Session.idle(session) then
		return nil
	end
	local job: Job = { name = name, item = item, cleanup = cleanup }
	session.job = job
	return job
end

function Session.alive(session: Session, job: Job): boolean
	return session.job == job and session.item == job.item and Session.actor(session.player) ~= nil
end

function Session.finish(session: Session, job: Job)
	if session.job == job then
		session.job = nil
		if job.cleanup then
			job.cleanup()
		end
	end
end

-- Stops the action. Clients drop its animation and sound.
function Session.cancel(session: Session)
	local job = session.job
	if job then
		Session.finish(session, job)
		Session.emit("Stop", session.player, job.name)
	end
end

-- Waits inside an action. False means it was interrupted (and is already cleaned up).
function Session.wait(session: Session, job: Job, seconds: number): boolean
	local ends = os.clock() + seconds
	repeat
		task.wait(math.min(0.05, math.max(ends - os.clock(), 0)))
		if not Session.alive(session, job) then
			if session.job == job then
				Session.cancel(session)
			end
			return false
		end
	until os.clock() >= ends
	return true
end

return Session
