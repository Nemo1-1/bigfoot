--!strict
-- Photo cards taken this match. The album screen and saving do not exist yet, this is what they
-- plug into:
--   * player.PhotoAlbum (Folder, replicated): one attribute per card = how many photos;
--   * PhotoAlbumSystem.captured fires (player, card, distance, isNew);
--   * export() / load() use the photoCards shape of Types.PlayerProfile.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Session = require(script.Parent.Parent.Items.Session)
local Types = require(ReplicatedStorage.Shared.Types)

local PhotoAlbumSystem = {}

local signal = Instance.new("BindableEvent")
PhotoAlbumSystem.captured = signal.Event

local function album(player: Player): Folder
	local found = player:FindFirstChild("PhotoAlbum")
	if found and found:IsA("Folder") then
		return found
	end
	local folder = Instance.new("Folder")
	folder.Name = "PhotoAlbum"
	folder.Parent = player
	return folder
end

function PhotoAlbumSystem.add(player: Player, card: string, distance: number)
	local folder = album(player)
	local count = folder:GetAttribute(card)
	local before = if typeof(count) == "number" then count else 0
	folder:SetAttribute(card, before + 1)
	Session.emit("Photo", player, card, before == 0)
	signal:Fire(player, card, distance, before == 0)
end

function PhotoAlbumSystem.export(player: Player): typeof(({} :: Types.PlayerProfile).photoCards)
	local cards = {}
	for name in album(player):GetAttributes() do
		cards[name] = true
	end
	return cards
end

-- Marks cards from a saved profile as already owned.
function PhotoAlbumSystem.load(player: Player, cards: { [string]: boolean })
	local folder = album(player)
	for name, owned in cards do
		if owned and folder:GetAttribute(name) == nil then
			folder:SetAttribute(name, 1)
		end
	end
end

function PhotoAlbumSystem.start()
	Players.PlayerAdded:Connect(function(player)
		album(player)
	end)
	for _, player in Players:GetPlayers() do
		album(player)
	end
end

return PhotoAlbumSystem
