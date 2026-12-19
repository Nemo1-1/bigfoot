--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Inventory = require(script.Parent.InventorySystem)
local Repair = {}
local remote = Instance.new("RemoteEvent")
local jobs: { [Player]: { point: Attachment, id: number } } = {}

local function cancel(player: Player)
	local job = jobs[player]
	if not job then
		return
	end
	jobs[player] = nil
	job.point:SetAttribute("Busy", nil)
	remote:FireClient(player, job.id, nil)
end

function Repair.init()
	remote.Name = "TruckRepair"
	remote.Parent = ReplicatedStorage
end

function Repair.start()
	local car = workspace:FindFirstChild("EscapePickup")
	if not car then
		return
	end
	local body = car.Body_Node.Body
	car:SetAttribute("Duration", 5)
	car:SetAttribute("Reach", 8)
	local total = 0
	-- The original pickups may be installed, carried or streamed out.
	local assets = game:GetService("ServerStorage"):WaitForChild("ItemAssets")
	local icons = Instance.new("Folder")
	icons.Name = "TruckIcons"
	for _, point in body:GetChildren() do
		local name = point:GetAttribute("RepairItem")
		if name then
			total += 1
			local source = assets:FindFirstChild(name)
			if source and not icons:FindFirstChild(name) then
				source:Clone().Parent = icons
			end
		end
	end
	icons.Parent = ReplicatedStorage
	assert(total == 9, "Check the truck repair mounts")
	Players.PlayerRemoving:Connect(cancel)
	remote.OnServerEvent:Connect(function(player, id, point, item)
		if typeof(id) ~= "number" then
			return
		end
		if point == nil then
			if jobs[player] and jobs[player].id == id then
				cancel(player)
			end
			return
		end
		if
			jobs[player]
			or typeof(point) ~= "Instance"
			or not point:IsA("Attachment")
			or point.Parent ~= body
			or point:GetAttribute("Installed")
			or point:GetAttribute("Busy")
		then
			return
		end
		if
			typeof(item) ~= "Instance"
			or not item:IsA("Model")
			or item.Name ~= point:GetAttribute("RepairItem")
		then
			return
		end
		local inventory = player:FindFirstChild("Inventory")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			not inventory
			or not character
			or not root
			or not root:IsA("BasePart")
			or not humanoid
		then
			return
		end

		local gate = point:GetAttribute("Gate")
		local function valid()
			return car.Parent == workspace
				and point.Parent == body
				and player.Character == character
				and root.Parent == character
				and humanoid.Health > 0
				and not character:GetAttribute("Hidden")
				and character:GetAttribute("Role") ~= "Bigfoot"
				and item:IsDescendantOf(inventory)
				and (root.Position - point.WorldPosition).Magnitude <= car:GetAttribute("Reach")
				and (not gate or car[gate]:GetAttribute("Open"))
		end
		if not valid() then
			return
		end
		local start = workspace:GetServerTimeNow()
		local job = { point = point, id = id }
		jobs[player] = job
		point:SetAttribute("Busy", start)
		remote:FireClient(player, id, start)
		repeat
			task.wait(0.05)
			if jobs[player] ~= job then
				return
			end
			if not valid() then
				cancel(player)
				return
			end
		until workspace:GetServerTimeNow() - start >= car:GetAttribute("Duration")

		local name = point.Name:sub(7)
		if name ~= "FuelCan" then
			local part = car:FindFirstChild(name, true)
			if not part or not part:IsA("BasePart") then
				cancel(player)
				return
			end
			part.Transparency = 0
			part.CanQuery = true
			part.CanCollide = point:GetAttribute("RepairItem") == "Wheel"
		end
		Inventory.consume(item)
		point:SetAttribute("Installed", true)
		local count = car:GetAttribute("InstalledCount") + 1
		car:SetAttribute("InstalledCount", count)
		car:SetAttribute("Ready", count == total)
		cancel(player)
	end)
end
return Repair
