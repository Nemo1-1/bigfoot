--!strict
-- Walkie-talkie. Everyone who carries one shares a channel:
--   * text: the "Radio" TextChannel, written to with "/r message";
--   * voice: while a survivor holds the talk button their microphone is wired straight to the
--     other radios. Needs VoiceChatService.UseAudioApi = Enabled in the place; without a voice
--     device only the text and the crackle work;
--   * crackle: a sound at the speaker and at every listening radio. Bigfoot hears it nearby.

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")

local Session = require(script.Parent.Session)

local Radio = {}

local NAME = "WalkieTalkie"

type Line = { output: AudioDeviceOutput, source: TextSource?, joined: boolean }
local lines: { [Player]: Line } = {}
local speaking: { [Player]: { Instance } } = {}
local channel: TextChannel
local audio: Folder

local function owns(player: Player): boolean
	local inventory = player:FindFirstChild("Inventory")
	if not inventory or player:GetAttribute("Escaped") then
		return false
	end
	for _, slot in inventory:GetChildren() do
		if slot:FindFirstChild(NAME) then
			return true
		end
	end
	return false
end

local function wire(from: Instance, to: Instance, parent: Instance)
	local link = Instance.new("Wire")
	link.SourceInstance, link.TargetInstance = from, to
	link.Parent = parent
end

local function join(player: Player)
	if lines[player] then
		return
	end
	local output = Instance.new("AudioDeviceOutput")
	output.Name = player.Name
	output.Player = player
	output.Parent = audio
	local line: Line = { output = output, source = nil, joined = true }
	lines[player] = line
	task.spawn(function()
		local ok, source = pcall(function()
			return (channel:AddUserAsync(player.UserId))
		end)
		if not ok then
			return
		end
		if line.joined then
			line.source = source
		elseif source then
			source:Destroy()
		end
	end)
end

local function leave(player: Player)
	local line = lines[player]
	if line then
		lines[player] = nil
		line.joined = false
		line.output:Destroy()
		if line.source then
			line.source:Destroy()
		end
	end
end

local function others(player: Player): { Player }
	local list = {}
	for other in lines do
		if other ~= player then
			table.insert(list, other)
		end
	end
	return list
end

function Radio.stop(player: Player)
	local chain = speaking[player]
	if chain then
		speaking[player] = nil
		for _, piece in chain do
			piece:Destroy()
		end
		Session.emit("Radio", player, false, others(player))
	end
end

function Radio.talk(session: Session.Session)
	local player = session.player
	local item = session.item
	if not item or item.Name ~= NAME or speaking[player] then
		return
	end
	local job = Session.begin(session, "Talk", function()
		Radio.stop(player)
	end)
	if not job then
		return
	end
	-- Narrow the voice to a radio band before it reaches the other sets.
	local tone = Instance.new("AudioEqualizer")
	tone.LowGain, tone.MidGain, tone.HighGain = -40, 4, -18
	tone.Parent = audio
	local chain: { Instance } = { tone }
	speaking[player] = chain
	local microphone = player:FindFirstChildWhichIsA("AudioDeviceInput")
	local listeners = others(player)
	if microphone then
		local feed = Instance.new("Folder")
		feed.Name = "Feed"
		feed.Parent = audio
		table.insert(chain, feed)
		wire(microphone, tone, feed)
		for _, other in listeners do
			wire(tone, lines[other].output, feed)
		end
	end
	Session.emit("Radio", player, true, listeners)
	-- Hold until released, switched away or interrupted.
	while Session.wait(session, job, 0.2) do
		continue
	end
end

function Radio.refresh(player: Player)
	if owns(player) then
		join(player)
	else
		Radio.stop(player)
		leave(player)
	end
end

function Radio.forget(player: Player)
	Radio.stop(player)
	leave(player)
end

function Radio.init()
	channel = Instance.new("TextChannel")
	channel.Name = "Radio"
	channel.Parent = TextChatService
	local command = Instance.new("TextChatCommand")
	command.Name = "RadioCommand"
	command.PrimaryAlias = "/r"
	command.SecondaryAlias = "/radio"
	command.Parent = TextChatService
	audio = Instance.new("Folder")
	audio.Name = "RadioAudio"
	audio.Parent = workspace
	Players.PlayerRemoving:Connect(Radio.forget)
end

return Radio
