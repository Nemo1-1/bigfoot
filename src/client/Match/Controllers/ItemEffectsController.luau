--!strict
-- Shows what items do in the world for this player: other survivors' shots and tools, hits,
-- traps, smoke clouds and the radio. Remotes.ItemEvent carries the events of ItemSystem.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Items = script.Parent.Parent.Items
local Effects = require(Items.Effects)
local Hud = require(Items.Hud)
local Sounds = require(Items.Sounds)

local ItemEffectsController = {}

local localPlayer = Players.LocalPlayer
local crackle: { [Player]: { Sound } } = {}

-- World frame of a rig point on the copy in someone's hand.
local function pointOf(player: Player, name: string): CFrame?
	local character = player.Character
	local held = character and character:FindFirstChild("HeldItem")
	local grip = held and held:FindFirstChild("Grip")
	local mark = grip and grip:FindFirstChild(name)
	return if mark and mark:IsA("Attachment") then mark.WorldCFrame else nil
end

local function handOf(player: Player): BasePart?
	local arm = player.Character and player.Character:FindFirstChild("Right Arm")
	return if arm and arm:IsA("BasePart") then arm else nil
end

local ACTION_SOUNDS: { [string]: { name: string, at: number }? } = {
	Dry = { name = "dry_fire", at = 0 },
	Bang = { name = "spring_bang", at = 0 },
	Heal = { name = "bandage", at = 0 },
	Place = { name = "trap_set", at = 0.4 },
	Throw = { name = "pin_pull", at = 0.35 },
	Parry = { name = "swing_light", at = 0 },
}
local function onAction(player: Player, name: string, time: number)
	local hand = handOf(player)
	local character = player.Character
	if not hand or not character then
		return
	end
	local item = character:GetAttribute("HeldItem")
	if name == "Spray" then
		Effects.spray(function()
			return pointOf(player, "Muzzle")
		end, time)
		return
	elseif name == "Swing" then
		Sounds.play(if item == "Shovel" then "swing_heavy" else "swing_light", hand)
		return
	end
	local reload = if typeof(item) == "string" then Sounds.RELOAD[item] else nil
	local sound = reload and reload[name]
	local delayed = if name == "ReloadRound" then 0.62 else 0.4
	local own = ACTION_SOUNDS[name]
	if not sound and own then
		sound, delayed = own.name, own.at
	end
	if sound then
		task.delay(time * delayed, function()
			if hand.Parent then
				Sounds.play(sound, hand)
			end
		end)
	end
end

local function setRadio(player: Player, on: boolean, listeners: { Player })
	for _, sound in crackle[player] or {} do
		sound:Destroy()
	end
	crackle[player] = nil
	local list = {}
	-- The set in the speaker's hand and every set that receives: Bigfoot can hear them too.
	local ends = table.clone(listeners)
	table.insert(ends, player)
	for _, one in ends do
		local character = one.Character
		local torso = character and character:FindFirstChild("Torso")
		if torso then
			if one ~= localPlayer or player ~= localPlayer then
				Sounds.play("radio_click", torso)
			end
			if on and one ~= player then
				local static = Sounds.make("radio_static", torso)
				static.Looped = true
				static:Play()
				table.insert(list, static)
			end
		end
	end
	if on then
		crackle[player] = list
	end
end

local handlers: { [string]: (Player, any, any, any, any) -> () } = {
	Shot = function(player, item, origin, aim)
		local muzzle = pointOf(player, "Muzzle") or CFrame.lookAlong(origin + aim * 1.6, aim)
		Effects.muzzle(CFrame.lookAlong(muzzle.Position, aim), item)
		Effects.shoot(item, origin, aim, muzzle.Position)
		Sounds.play(if item == "Shotgun" then "shotgun_shot" else "revolver_shot", muzzle.Position)
	end,
	Action = function(player, name, time)
		if player ~= localPlayer then
			onAction(player, name, time)
		end
	end,
	Blood = function(_, position, direction, head)
		Effects.blood(position, direction, head)
	end,
	MeleeHit = function(_, item, position)
		if item == "Shovel" then
			Sounds.play("hit_wood", position)
		end
	end,
	Impact = function(_, position, normal, material, item)
		Effects.impact(position, normal, material, item)
	end,
	Flash = function(_, origin, aim)
		Effects.flash(origin, aim)
		Sounds.play("shutter", origin)
	end,
	Punch = function(_, position)
		Effects.puff(position)
		Sounds.play("hit_flesh", position)
	end,
	Parried = function(_, position)
		Effects.sparks(position, 22)
		Sounds.play("parry", position)
	end,
	Broken = function(_, position)
		Effects.splinters(position)
	end,
	Placed = function(_, _, position)
		Sounds.play("trap_set", position)
	end,
	Sprung = function(_, item, bigfoot, position, seconds)
		if item == "Net" then
			if bigfoot then
				Effects.net(bigfoot, seconds)
			end
		else
			Sounds.play("trap_snap", position)
			Effects.sparks(position - Vector3.yAxis * 3, 10)
			Effects.puff(position - Vector3.yAxis * 3.5)
		end
	end,
	Radio = function(player, on, listeners)
		setRadio(player, on, listeners)
	end,
}

-- "/r text" goes to everyone who carries a walkie-talkie.
local function connectChat()
	local channel = TextChatService:WaitForChild("Radio", 30)
	local command = TextChatService:WaitForChild("RadioCommand", 30)
	if
		not channel
		or not channel:IsA("TextChannel")
		or not command
		or not command:IsA("TextChatCommand")
	then
		return
	end
	command.Triggered:Connect(function(source, words)
		if source.UserId ~= localPlayer.UserId then
			return
		end
		local message = words:gsub("^/%S+%s*", "")
		if message == "" then
			return
		end
		if channel:FindFirstChild(localPlayer.Name) then
			channel:SendAsync(message)
			Sounds.play("radio_click")
		else
			Hud.message("You need a walkie-talkie")
		end
	end)
	channel.OnIncomingMessage = function(message: TextChatMessage)
		local look = Instance.new("TextChatMessageProperties")
		look.PrefixText = `<font color="#8FB58A">[RADIO]</font> {message.PrefixText}`
		return look
	end
end

local function onCloud(part: Instance)
	if part:IsA("BasePart") then
		-- The attributes arrive together with the part.
		Effects.cloud(part)
	end
end

function ItemEffectsController.start()
	Effects.start()
	local event = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ItemEvent") :: RemoteEvent
	event.OnClientEvent:Connect(function(kind: string, player: Player, a, b, c, d)
		local handler = handlers[kind]
		if handler then
			handler(player, a, b, c, d)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		for _, sound in crackle[player] or {} do
			sound:Destroy()
		end
		crackle[player] = nil
	end)
	CollectionService:GetInstanceAddedSignal("SmokeCloud"):Connect(onCloud)
	for _, part in CollectionService:GetTagged("SmokeCloud") do
		onCloud(part)
	end
	task.spawn(connectChat)
end

return ItemEffectsController
