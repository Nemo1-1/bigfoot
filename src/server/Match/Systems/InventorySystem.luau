--!strict
-- Each slot holds the actual world model. Moving it is also the replicated
-- inventory update, so two requests can never claim copies of the same pickup.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Config = require(ReplicatedStorage.Shared.Config).Survivor

local InventorySystem = {}
local remote: RemoteEvent
local lastRequest: { [Player]: number } = {}
local origins: { [Model]: Instance } = {}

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

	for i = 1, Config.INVENTORY_SLOTS do
		local slot = inventory:FindFirstChild(tostring(i))
		if slot and not slot:FindFirstChildOfClass("Model") then
			origins[expected] = expected.Parent
			expected.Parent = slot
			return
		end
	end
end

local function drop(slot: Instance, root: BasePart, params: RaycastParams)
	local item = slot:FindFirstChildOfClass("Model")
	if not item then
		return
	end
	local box, size = item:GetBoundingBox()
	local half = size / 2
	local up = box:VectorToObjectSpace(Vector3.yAxis)
	local lift = math.abs(up.X) * half.X + math.abs(up.Y) * half.Y + math.abs(up.Z) * half.Z
	local forward = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if forward.Magnitude < 0.1 then
		return
	end
	local ahead = forward.Unit
	local side = ahead:Cross(Vector3.yAxis)
	local start = root.Position + Vector3.yAxis
	-- Try nearby positions when another pickup, wall or ledge blocks the drop.
	for _, offset in
		{ ahead * 3.5, ahead * 3 + side * 2, ahead * 3 - side * 2, ahead * 2, ahead * 1.5 }
	do
		if workspace:Raycast(start, offset, params) then
			continue
		end
		local floor = workspace:Raycast(start + offset, -Vector3.yAxis * 10, params)
		if not floor or floor.Normal.Y < 0.65 then
			continue
		end
		-- Anchored loot must not rest on another item or a moving character.
		if not floor.Instance.Anchored then
			continue
		end
		local support: Instance? = floor.Instance
		while support and support ~= workspace and not support:HasTag("PickupItem") do
			support = support.Parent
		end
		if support ~= workspace then
			continue
		end
		local center = floor.Position + Vector3.yAxis * (lift + 0.04)
		if workspace:Raycast(root.Position, center - root.Position, params) then
			continue
		end
		item:PivotTo(item:GetPivot() + (center - box.Position))
		restore(item)
		return
	end
end

local function request(player: Player, action: string, value: any, expected: Instance?)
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
		and typeof(value) == "number"
		and value % 1 == 0
		and value >= 1
		and value <= Config.INVENTORY_SLOTS
	then
		local slot = inventory:FindFirstChild(tostring(value))
		if slot then
			drop(slot, root, params)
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
