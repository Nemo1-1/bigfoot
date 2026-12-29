--!strict
-- HideSystem: survivors crawl under beds and watch from there, Granny-style.
--
-- In the map: a HideSpot part tagged "HideUnderBed" under a raised bed (gap of about two
-- studs). Its CFrame is where the body lies: LookVector points to where the head is (the
-- side the survivor watches), Y is just above the floor. Attributes:
--   * ExitOffset (Vector3): where the root goes when crawling out, in the spot's space;
-- and an Attachment "PromptPoint" child at the bed's side for the prompt.
--
-- While hidden the character carries the attribute Hidden = true. Bigfoot's client does not
-- draw hidden survivors (HideController), and any Bigfoot attack must skip them. The server
-- owns the state: it anchors the body under the bed and lets it out again.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FlashlightSystem = require(script.Parent.FlashlightSystem)

local TAG = "HideUnderBed"
local PROMPT_DISTANCE = 6
local EXTRA_REACH = 6 -- slack over the prompt distance for lag
local COOLDOWN = 0.8 -- seconds between hiding and crawling out
local LIE = CFrame.Angles(-math.pi / 2, 0, 0) -- root on its belly, head toward the spot's LookVector

local HideSystem = {}

type Hider = { spot: BasePart, since: number, character: Model }

local remote: RemoteEvent
local hiders: { [Player]: Hider } = {}
local occupant: { [BasePart]: Player } = {}
local lastAction: { [Player]: number } = {}

local function aliveSurvivor(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if
		not character
		or character:GetAttribute("Role") == "Bigfoot"
		or character:GetAttribute("Grabbed")
	then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") then
		return nil, nil, nil
	end
	return character, humanoid, root
end

local function promptOf(spot: BasePart): ProximityPrompt?
	return spot:FindFirstChildWhichIsA("ProximityPrompt", true)
end

local function setPromptFree(spot: BasePart, free: boolean)
	local prompt = promptOf(spot)
	if prompt then
		prompt.Enabled = free
	end
end

local function release(player: Player, moveOut: boolean)
	local hider = hiders[player]
	if not hider then
		return
	end
	hiders[player] = nil
	occupant[hider.spot] = nil
	setPromptFree(hider.spot, true)
	local character = hider.character
	character:SetAttribute("Hidden", nil)
	if character.Parent == nil then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		if moveOut then
			local offset = hider.spot:GetAttribute("ExitOffset")
			local out = if typeof(offset) == "Vector3"
				then hider.spot.CFrame:PointToWorldSpace(offset)
				else root.Position + Vector3.new(0, 3, 0)
			local look = hider.spot.CFrame.LookVector
			root.CFrame = CFrame.lookAt(out, out + Vector3.new(look.X, 0, look.Z))
		end
		root.Anchored = false
	end
	if humanoid then
		humanoid.PlatformStand = false
	end
end

local function hide(player: Player, spot: BasePart)
	local character, humanoid, root = aliveSurvivor(player)
	if not character or not humanoid or not root then
		return
	end
	if hiders[player] or occupant[spot] then
		return
	end
	local now = os.clock()
	if now - (lastAction[player] or 0) < COOLDOWN then
		return
	end
	local anchor = promptOf(spot)
	local anchorPos = if anchor
			and anchor.Parent
			and anchor.Parent:IsA("Attachment")
		then (anchor.Parent :: Attachment).WorldPosition
		else spot.Position
	if (root.Position - anchorPos).Magnitude > PROMPT_DISTANCE + EXTRA_REACH then
		return
	end
	lastAction[player] = now
	FlashlightSystem.forceOff(character)
	hiders[player] = { spot = spot, since = now, character = character }
	occupant[spot] = player
	setPromptFree(spot, false)
	humanoid.PlatformStand = true
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	root.CFrame = spot.CFrame * LIE
	character:SetAttribute("Hidden", true)
	humanoid.Died:Once(function()
		if hiders[player] and hiders[player].character == character then
			release(player, false)
		end
	end)
end

local function hookSpot(spot: Instance)
	if not spot:IsA("BasePart") or promptOf(spot) then
		return
	end
	local point = spot:FindFirstChild("PromptPoint")
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "Кровать"
	prompt.ActionText = "Спрятаться"
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.HoldDuration = 0.25
	prompt.RequiresLineOfSight = false
	prompt.Parent = if point and point:IsA("Attachment") then point else spot
	prompt.Triggered:Connect(function(player: Player)
		hide(player, spot)
	end)
end

-- Public API for other systems: whether a character is hidden right now.
function HideSystem.isHidden(character: Model): boolean
	return character:GetAttribute("Hidden") == true
end

function HideSystem.init()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	remote = Instance.new("RemoteEvent")
	remote.Name = "Hide"
	remote.Parent = remotes
end

function HideSystem.start()
	for _, spot in CollectionService:GetTagged(TAG) do
		hookSpot(spot)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(hookSpot)
	remote.OnServerEvent:Connect(function(player: Player, action: unknown)
		if action ~= "Exit" then
			return
		end
		local hider = hiders[player]
		if not hider or os.clock() - hider.since < COOLDOWN then
			return
		end
		lastAction[player] = os.clock()
		release(player, true)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		release(player, false)
		lastAction[player] = nil
	end)
	-- A new character (respawn) leaves the old hiding place.
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			release(player, false)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return HideSystem
