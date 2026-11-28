--!strict
-- Turns a player into Bigfoot: swaps their character for a clone of
-- ServerStorage.Characters.Bigfoot (rigged in Studio: Humanoid + HumanoidRootPart + skinned meshes).
-- Test mode: players listed in Config.Test.BIGFOOT_USER_IDS spawn as Bigfoot, the rest stay normal.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local BigfootHitboxSystem = require(script.Parent.BigfootHitboxSystem)

local ROLE_ATTRIBUTE = "Role"

local BigfootCharacterSystem = {}

local template: Model? = nil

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
	old:Destroy()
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
end

return BigfootCharacterSystem
