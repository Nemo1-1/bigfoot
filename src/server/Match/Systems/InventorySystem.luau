--!strict
-- Each slot holds the actual world model. Moving it is also the replicated
-- inventory update, so two requests can never claim copies of the same pickup.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Config = require(ReplicatedStorage.Shared.Config).Survivor
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local ItemState = require(script.Parent.Parent.Items.ItemState)

local InventorySystem = {}
local remote: RemoteEvent
local lastRequest: { [Player]: number } = {}
local origins: { [Model]: Instance } = {}

function InventorySystem.consume(item: Model)
	origins[item] = nil
	item:Destroy()
end

-- Moves an item out of the inventory into the world for good (a set trap, a thrown grenade).
function InventorySystem.take(item: Model, parent: Instance)
	origins[item] = nil
	item.Parent = parent
end

local function restore(item: Model)
	local parent = origins[item]
	origins[item] = nil
	item.Parent = if parent and parent:IsDescendantOf(workspace) then parent else workspace
end

local function register(player: Player)
	local inventory = Instance.new("Folder")
	inventory.Name = "Inventory"
	for i = 1, Config.INVENTORY_SLOTS do
		local slot = Instance.new("Folder")
		slot.Name = tostring(i)
		slot.Parent = inventory
	end
	inventory.Parent = player
end

-- Return unspent items to the last pickup location on respawn or disconnect.
local function release(player: Player)
	local inventory = player:FindFirstChild("Inventory")
	if inventory then
		for _, slot in inventory:GetChildren() do
			local item = slot:FindFirstChildOfClass("Model")
			if item then
				restore(item)
			end
		end
	end
	lastRequest[player] = nil
end

-- A single temporary collider keeps thin and multi-part pickups together.
local function settle(item: Model)
	local collider = item:FindFirstChild("DropCollider")
	if not collider then
		return
	end
	collider:Destroy()
	for _, part in item:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			-- Anchoring can strand clients on the last physics packet. Replicate the final pose.
			part.CFrame += Vector3.yAxis * 0.005
		end
	end
end

local function pickup(
	inventory: Instance,
	head: BasePart,
	point: Vector3,
	expected: Instance,
	params: RaycastParams
)
	local delta = point - head.Position
	if not (delta.Magnitude > 0 and delta.Magnitude <= Config.PICKUP_RANGE) then
		return
	end
	local hit = workspace:Raycast(head.Position, delta.Unit * (delta.Magnitude + 0.25), params)
	if not hit or hit.Distance > Config.PICKUP_RANGE then
		return
	end
	if
		not expected:IsA("Model")
		or not expected:HasTag("PickupItem")
		or not hit.Instance:IsDescendantOf(expected)
		or not expected.Parent
	then
		return
	end

	ItemState.ensure(expected)
	-- Ammunition tops up a stack of the same kind first.
	local ammo = ItemConfig.Ammo[expected.Name]
	if ammo then
		for i = 1, Config.INVENTORY_SLOTS do
			local slot = inventory:FindFirstChild(tostring(i))
			local stack = slot and slot:FindFirstChildOfClass("Model")
			local kind = stack and ItemConfig.Ammo[stack.Name]
			if stack and kind and kind.KIND == ammo.KIND then
				local held = stack:GetAttribute("Rounds") :: number
				local extra = expected:GetAttribute("Rounds") :: number
				local moved = math.clamp(kind.STACK - held, 0, extra)
				stack:SetAttribute("Rounds", held + moved)
				expected:SetAttribute("Rounds", extra - moved)
				if extra - moved <= 0 then
					InventorySystem.consume(expected)
					return
				end
			end
		end
	end

	for i = 1, Config.INVENTORY_SLOTS do
		local slot = inventory:FindFirstChild(tostring(i))
		if slot and not slot:FindFirstChildOfClass("Model") then
			settle(expected)
			ItemState.disarm(expected)
			origins[expected] = expected.Parent
			expected.Parent = slot
			return
		end
	end
end

local function drop(slot: Instance, root: BasePart, params: RaycastParams, look: Vector3)
	local item = slot:FindFirstChildOfClass("Model")
	if not item or not (math.abs(look.Magnitude - 1) < 0.01) then
		return
	end
	local start = root.Position
	local box, size = item:GetBoundingBox()
	local ahead = look * Vector3.new(1, 0, 1)
	local offset = ahead * 0.65
	params.RespectCanCollide = true
	if workspace:Raycast(start, offset, params) then
		return
	end
	local floor = workspace:Raycast(start + ahead * 1.8, -Vector3.yAxis * 12, params)
	if not floor or floor.Normal.Y < 0.6 then
		return
	end

	local original = item:GetPivot()
	item:PivotTo(original + (start + offset - box.Position))
	local body = Instance.new("Part")
	body.Name = "DropCollider"
	body.Transparency = 1
	body.Size = size:Max(Vector3.one * 0.12)
	body.CFrame = box.Rotation + start + offset
	body.CustomPhysicalProperties = PhysicalProperties.new(1, 0.65, 0.1)
	for _, part in item:GetDescendants() do
		if part:IsA("BasePart") then
			local joint = Instance.new("WeldConstraint")
			joint.Part0, joint.Part1 = body, part
			joint.Parent = body
			part.Anchored = false
		end
	end
	for _, part in (root.Parent :: Model):GetDescendants() do
		if part:IsA("BasePart") and part.CanCollide then
			local ignore = Instance.new("NoCollisionConstraint")
			ignore.Part0, ignore.Part1 = body, part
			ignore.Parent = body
		end
	end
	body.Parent = item
	restore(item)
	body:SetNetworkOwner(nil)
	body:ApplyImpulse((look * 5.2 + Vector3.yAxis * 1.8) * body.AssemblyMass)
	body.AssemblyAngularVelocity = Vector3.new(1.1, 0.6, -0.8)
	task.spawn(function()
		for i = 1, 40 do
			task.wait(0.1)
			if not body.Parent then
				return
			end
			if body.Position.Y < start.Y - 14 or i == 40 then
				item:PivotTo(original)
				break
			end
			if
				body.AssemblyLinearVelocity.Magnitude < 0.15
				and body.AssemblyAngularVelocity.Magnitude < 0.3
			then
				break
			end
		end
		settle(item)
	end)
end

local function request(player: Player, action: string, value: any, expected: any)
	local now = os.clock()
	if now - (lastRequest[player] or -1) < 0.08 then
		return
	end
	lastRequest[player] = now
	local character = player.Character
	local inventory = player:FindFirstChild("Inventory")
	if
		not character
		or not inventory
		or character:GetAttribute("Role") == "Bigfoot"
		or character:GetAttribute("Hidden")
		or player:GetAttribute("TruckSeat")
	then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local head = character:FindFirstChild("Head")
	local root = character:FindFirstChild("HumanoidRootPart")
	if
		not humanoid
		or humanoid.Health <= 0
		or not head
		or not head:IsA("BasePart")
		or not root
		or not root:IsA("BasePart")
	then
		return
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	if action == "Pick" and typeof(value) == "Vector3" and typeof(expected) == "Instance" then
		pickup(inventory, head, value, expected, params)
	elseif
		action == "Drop"
		and typeof(expected) == "Vector3"
		and typeof(value) == "number"
		and value % 1 == 0
		and value >= 1
		and value <= Config.INVENTORY_SLOTS
	then
		local slot = inventory:FindFirstChild(tostring(value))
		if slot then
			drop(slot, root, params, expected)
		end
	end
end

function InventorySystem.init()
	remote = Instance.new("RemoteEvent")
	remote.Name = "InventoryAction"
	remote.Parent = ReplicatedStorage
end

function InventorySystem.start()
	-- The display copies are real pickups in Play. Never move the asset library.
	local display = workspace:FindFirstChild("DevTools")
	local assets = ServerStorage:FindFirstChild("ItemAssets")
	if display and assets then
		for _, item in display:GetChildren() do
			if item:IsA("Model") and assets:FindFirstChild(item.Name) then
				ItemState.ensure(item)
				item:AddTag("PickupItem")
			end
		end
	end
	local function join(player: Player)
		register(player)
		player.CharacterRemoving:Connect(function()
			release(player)
		end)
	end
	Players.PlayerAdded:Connect(join)
	Players.PlayerRemoving:Connect(release)
	for _, player in Players:GetPlayers() do
		join(player)
	end
	remote.OnServerEvent:Connect(request)
end

return InventorySystem
