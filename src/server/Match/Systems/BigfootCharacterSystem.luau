--!strict
-- Turns a player into Bigfoot: swaps their character for a clone of
-- ServerStorage.Characters.Bigfoot (rigged in Studio: Humanoid + HumanoidRootPart + skinned meshes).
-- Test mode: players listed in Config.Test.BIGFOOT_USER_IDS spawn as Bigfoot, the rest stay normal.
-- Bigfoot pads: any part tagged "BigfootPad" (CollectionService) turns a player who steps on it
-- into Bigfoot. A testing aid, like BIGFOOT_USER_IDS; remove the pads before release.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local BigfootHitboxSystem = require(script.Parent.BigfootHitboxSystem)
local BigfootMovementSystem = require(script.Parent.BigfootMovementSystem)

local ROLE_ATTRIBUTE = "Role"
local PAD_TAG = "BigfootPad"
local PAD_COOLDOWN = 1 -- seconds before the same player can trigger a pad again

local BigfootCharacterSystem = {}

local template: Model? = nil
local lastPadUse: { [Player]: number } = {}

local function groundBelow(position: Vector3, ignore: Instance): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ignore }
	local hit = workspace:Raycast(position + Vector3.new(0, 10, 0), Vector3.new(0, -200, 0), params)
	return if hit then hit.Position else position
end

function BigfootCharacterSystem.makeBigfoot(player: Player)
	local old = player.Character
	if not template or not old or old:GetAttribute(ROLE_ATTRIBUTE) == "Bigfoot" then
		return
	end

	local character = template:Clone()
	character.Name = player.Name
	local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = character.PrimaryPart :: BasePart
	humanoid.WalkSpeed = Config.Bigfoot.WALK_SPEED
	humanoid.MaxHealth = Config.Bigfoot.MAX_HEALTH
	humanoid.Health = Config.Bigfoot.MAX_HEALTH

	-- Stand where the old character stood, feet on the ground.
	local oldPivot = old:GetPivot()
	local ground = groundBelow(oldPivot.Position, old)
	local _, yaw = oldPivot:ToOrientation()
	local rootTarget = CFrame.new(ground + Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0))
		* CFrame.Angles(0, yaw, 0)
	character:PivotTo(rootTarget * root.CFrame:ToObjectSpace(character:GetPivot()))

	BigfootHitboxSystem.attach(character)
	player.Character = character
	character.Parent = workspace
	BigfootMovementSystem.track(player, character)
	old:Destroy()
end

-- Touched fires on the server for every part of the character; the server decides, the client
-- cannot ask for the swap.
local function onPadTouched(hit: BasePart)
	local character = hit.Parent
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player or not character or character:GetAttribute(ROLE_ATTRIBUTE) == "Bigfoot" then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local now = os.clock()
	if now - (lastPadUse[player] or 0) < PAD_COOLDOWN then
		return
	end
	lastPadUse[player] = now
	BigfootCharacterSystem.makeBigfoot(player)
end

local function watchPad(pad: Instance)
	if pad:IsA("BasePart") then
		pad.Touched:Connect(onPadTouched)
	end
end

function BigfootCharacterSystem.init()
	local characters = ServerStorage:FindFirstChild("Characters")
	local found = characters and characters:FindFirstChild("Bigfoot")
	if found and found:IsA("Model") then
		template = found
	else
		warn("[BigfootCharacter] ServerStorage.Characters.Bigfoot not found")
	end
end

function BigfootCharacterSystem.start()
	local function onPlayer(player: Player)
		if not table.find(Config.Test.BIGFOOT_USER_IDS, player.UserId) then
			return
		end
		player.CharacterAdded:Connect(function()
			-- Defer: let the default character finish spawning before swapping it out.
			task.defer(BigfootCharacterSystem.makeBigfoot, player)
		end)
		if player.Character then
			task.defer(BigfootCharacterSystem.makeBigfoot, player)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end

	for _, pad in CollectionService:GetTagged(PAD_TAG) do
		watchPad(pad)
	end
	CollectionService:GetInstanceAddedSignal(PAD_TAG):Connect(watchPad)
	Players.PlayerRemoving:Connect(function(player)
		lastPadUse[player] = nil
	end)
end

return BigfootCharacterSystem
