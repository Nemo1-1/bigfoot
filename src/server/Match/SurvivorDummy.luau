--!strict
-- A local Studio training target. No avatar downloads, inventory or persistent edits.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Survivor = require(ReplicatedStorage.Shared.Config).Survivor

local function makeDummy(home: CFrame): Model
	local dummy = Instance.new("Model")
	dummy.Name = "SurvivorDummy"
	dummy:SetAttribute("SurvivorDummy", true)
	dummy:SetAttribute("Home", home)

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2, 2, 1)
	root.Anchored = true
	root.Transparency = 1
	root.CanCollide, root.CanTouch, root.CanQuery = false, false, false
	root.CFrame = home
	root.Parent = dummy
	dummy.PrimaryPart = root

	local function piece(name: string, size: Vector3, offset: Vector3, color: Color3)
		local part = Instance.new("Part")
		part.Name, part.Size, part.Color = name, size, color
		part.Material = Enum.Material.Fabric
		part.CanCollide, part.CanTouch = false, false
		part.CFrame = home + home:VectorToWorldSpace(offset)
		part.Parent = dummy
		local joint = Instance.new("WeldConstraint")
		joint.Part0, joint.Part1 = root, part
		joint.Parent = part
	end

	local canvas = Color3.fromRGB(188, 162, 114)
	local jacket = Color3.fromRGB(191, 80, 35)
	local denim = Color3.fromRGB(54, 63, 65)
	piece("Torso", Vector3.new(2, 2, 1), Vector3.zero, jacket)
	piece("Head", Vector3.new(1.15, 1, 1.1), Vector3.new(0, 1.5, 0), canvas)
	piece("Visor", Vector3.new(1.2, 0.21, 0.42), Vector3.new(0, 1.84, -0.68), denim)
	piece("Cap", Vector3.new(1.24, 0.35, 1.22), Vector3.new(0, 1.98, 0), denim)
	for _, sign in { -1, 1 } do
		local side = if sign < 0 then "Left" else "Right"
		piece(side .. " Arm", Vector3.new(0.84, 2, 0.9), Vector3.new(sign * 1.46, 0, 0), canvas)
		piece(side .. " Leg", Vector3.new(0.96, 2, 1), Vector3.new(sign * 0.5, -2, 0), denim)
		piece("Reflector", Vector3.new(2, 0.22, 1.02), Vector3.new(0, sign * 0.45, 0), canvas)
	end
	local hum = Instance.new("Humanoid")
	hum.DisplayName = "Training Dummy"
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	hum.MaxHealth = Survivor.MAX_HEALTH
	hum.Health = hum.MaxHealth
	hum.NameDisplayDistance = 28
	hum.HealthDisplayDistance = 36
	hum.Parent = dummy
	-- A lethal dash is independent of the grab system, which handles its own reset.
	hum.HealthChanged:Connect(function(hp)
		if hp <= 0 and not dummy:GetAttribute("Grabbed") then
			task.delay(3, function()
				if dummy.Parent and hum.Health <= 0 and not dummy:GetAttribute("Grabbed") then
					root.CFrame = home
					hum.Health = hum.MaxHealth
				end
			end)
		end
	end)
	return dummy
end

local function onCharacter(character: Model)
	if character:GetAttribute("Role") ~= "Bigfoot" then
		return
	end
	local display = workspace:FindFirstChild("DevTools")
	local root = character:FindFirstChild("HumanoidRootPart")
	if
		not display
		or display:FindFirstChild("SurvivorDummy")
		or not root
		or not root:IsA("BasePart")
	then
		return
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local forward = root.CFrame.LookVector
	local hit = workspace:Raycast(root.Position + forward * 5, Vector3.new(0, -14, 0), params)
	local point = if hit then hit.Position else root.Position + forward * 5 - Vector3.yAxis * 4.67
	local home = CFrame.lookAlong(point + Vector3.yAxis * 3, forward)
	makeDummy(home).Parent = display
end

return function()
	if not RunService:IsStudio() or workspace:GetAttribute("ItemPlaytest") ~= true then
		return
	end
	local function watch(player: Player)
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			onCharacter(player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end
