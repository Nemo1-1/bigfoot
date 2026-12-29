--!strict
-- Using items. The client asks through Remotes.ItemAction, the server checks and decides, and
-- Remotes.ItemEvent tells every client what to show. The rules of each item are in Items/, the
-- numbers in Shared.ItemConfig.
--
-- Requests: ("Equip", slot) ("Aim", pitch, aiming) ("Use", origin, direction, renderTime)
--           ("Impact", origin, direction, renderTime) ("Parry") ("Reload") ("Release")
-- Replicated on the character: HeldItem (name), ItemPitch (radians), ItemAiming (bool).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config).Survivor
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local Items = script.Parent.Parent.Items
local Firearms = require(Items.Firearms)
local Gadgets = require(Items.Gadgets)
local Medical = require(Items.Medical)
local Melee = require(Items.Melee)
local Radio = require(Items.Radio)
local Rig = require(Items.Rig)
local Session = require(Items.Session)
local Smoke = require(Items.Smoke)
local Traps = require(Items.Traps)

local MAX_REQUESTS_PER_SECOND = 40
-- Actions that last only while the button is held.
local HELD_JOBS = { Heal = true, Place = true, Talk = true }

local ItemSystem = {}

local action: RemoteEvent
local sessions: { [Player]: Session.Session } = {}
local traffic: { [Player]: { at: number, count: number } } = {}

type Use = (Session.Session, unknown, unknown, unknown) -> ()
local uses: { [string]: Use } = {
	PepperSpray = Gadgets.spray,
	Camera = Gadgets.photo,
	SmokeGrenade = Smoke.throw,
	BearTrap = Traps.place :: any,
	WalkieTalkie = Radio.talk :: any,
}
for name in ItemConfig.Firearms do
	uses[name] = Firearms.fire
end
for name in ItemConfig.Melee do
	uses[name] = Melee.attack :: any
end
for name in ItemConfig.Medical do
	uses[name] = Medical.heal :: any
end

local function clearHeld(session: Session.Session)
	if session.held then
		session.held:Destroy()
		session.held = nil
	end
end

-- Brings the hands in line with the selected slot and the state of the survivor.
local function refresh(session: Session.Session)
	local player = session.player
	local character = Session.actor(player)
	local inventory = player:FindFirstChild("Inventory")
	local slot = inventory and inventory:FindFirstChild(tostring(session.slot))
	local item = if character and slot then slot:FindFirstChildOfClass("Model") else nil
	Radio.refresh(player)
	if
		item == session.item
		and (item == nil or (session.held and session.held.Parent == character))
	then
		return
	end
	Session.cancel(session)
	clearHeld(session)
	session.item = item
	session.aimingSince = nil
	session.parryUntil = 0
	session.readyAt = math.max(session.readyAt, os.clock() + ItemConfig.EQUIP_TIME)
	local body = player.Character
	if not body then
		return
	end
	body:SetAttribute("ItemAiming", false)
	body:SetAttribute("HeldItem", if item then item.Name else nil)
	local arm = body:FindFirstChild("Right Arm")
	if item and arm and arm:IsA("BasePart") then
		session.held = Rig.hold(item, arm)
		if session.held then
			session.held.Parent = body
		end
	end
end

local function onRequest(player: Player, name: unknown, a: unknown, b: unknown, c: unknown)
	local session = sessions[player]
	if not session or typeof(name) ~= "string" then
		return
	end
	local clock = os.clock()
	local meter = traffic[player]
	if clock - meter.at > 1 then
		meter.at, meter.count = clock, 0
	end
	meter.count += 1
	if meter.count > MAX_REQUESTS_PER_SECOND then
		return
	end

	if name == "Equip" then
		if typeof(a) == "number" and a % 1 == 0 and a >= 0 and a <= Config.INVENTORY_SLOTS then
			session.slot = a
			refresh(session)
		end
		return
	end
	local character = Session.actor(player)
	local item = session.item
	if not character or not item then
		return
	end
	if name == "Aim" then
		local pitch = Session.time(a)
		if pitch then
			local limit = ItemConfig.MAX_PITCH
			character:SetAttribute("ItemPitch", math.clamp(pitch, -limit, limit))
		end
		local aiming = b == true
		if aiming ~= (session.aimingSince ~= nil) then
			session.aimingSince = if aiming then clock else nil
			character:SetAttribute("ItemAiming", aiming)
		end
	elseif name == "Use" then
		local use = uses[item.Name]
		if use then
			use(session, a, b, c)
		end
	elseif name == "Impact" then
		Melee.impact(session, a, b, c)
	elseif name == "Parry" then
		Melee.parry(session)
	elseif name == "Reload" then
		Firearms.reload(session)
	elseif name == "Release" then
		local job = session.job
		if job and HELD_JOBS[job.name] then
			Session.cancel(session)
		end
	end
end

-- For Bigfoot's melee: call before dealing damage. True means the shovel blocked it (and stunned
-- Bigfoot unless immune), so the swing must stop there.
function ItemSystem.tryParry(survivor: Player, bigfoot: Model): boolean
	local session = sessions[survivor]
	return session ~= nil and Melee.tryParry(session, bigfoot)
end

local function watchCharacter(session: Session.Session, character: Model)
	local function update()
		if session.player.Character == character then
			refresh(session)
		end
	end
	character:GetAttributeChangedSignal("Hidden"):Connect(update)
	character:GetAttributeChangedSignal("Grabbed"):Connect(update)
	character:GetAttributeChangedSignal("Role"):Connect(update)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Once(update)
	end
	character:WaitForChild("Right Arm", 10)
	update()
end

local function join(player: Player)
	local session: Session.Session = {
		player = player,
		slot = 1,
		item = nil,
		held = nil,
		readyAt = 0,
		aimingSince = nil,
		parryUntil = 0,
		job = nil,
	}
	sessions[player] = session
	traffic[player] = { at = 0, count = 0 }
	local function update()
		if sessions[player] == session then
			refresh(session)
		end
	end
	player:GetAttributeChangedSignal("TruckSeat"):Connect(update)
	player:GetAttributeChangedSignal("Escaped"):Connect(update)
	player.CharacterAdded:Connect(function(character)
		watchCharacter(session, character)
	end)
	if player.Character then
		task.spawn(watchCharacter, session, player.Character)
	end
	-- InventorySystem creates the slots; a swap of the model is a swap in the hands.
	local inventory = player:WaitForChild("Inventory", 20)
	if inventory then
		for i = 1, Config.INVENTORY_SLOTS do
			local slot = inventory:WaitForChild(tostring(i), 20)
			if slot then
				slot.ChildAdded:Connect(update)
				slot.ChildRemoved:Connect(update)
			end
		end
	end
	update()
end

function ItemSystem.init()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	action = Instance.new("RemoteEvent")
	action.Name = "ItemAction"
	action.Parent = remotes
	local event = Instance.new("RemoteEvent")
	event.Name = "ItemEvent"
	event.Parent = remotes
	Session.setEvent(event)
	Rig.init()
	Traps.init()
	Radio.init()
end

function ItemSystem.start()
	action.OnServerEvent:Connect(onRequest)
	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		task.spawn(join, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		if session then
			Session.cancel(session)
			clearHeld(session)
		end
		sessions[player], traffic[player] = nil, nil
		Melee.forget(player)
	end)
	Firearms.start()
	task.spawn(Traps.start)
end

return ItemSystem
