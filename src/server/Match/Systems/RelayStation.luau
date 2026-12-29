--!strict
local Targets = require(game.ReplicatedStorage.Shared.RepairTargets)
local Rules = require(game.ReplicatedStorage.Shared.RescueRules)
local Inventory = require(script.Parent.InventorySystem)
local signal = Instance.new("RemoteEvent")
signal.Name = "RescueSignal"
signal.Parent = game.ReplicatedStorage
local Station = {}

local function canUse(player: Player, base: BasePart, position: Vector3, reach: number): boolean
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local human = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not human or not root or not root:IsA("BasePart") then
		return false
	end
	return human.Health > 0
		and not char:GetAttribute("Hidden")
		and not char:GetAttribute("Grabbed")
		and char:GetAttribute("Role") ~= "Bigfoot"
		and not player:GetAttribute("Escaped")
		and Targets.inside(base, root.Position)
		and (root.Position - position).Magnitude <= reach
end

function Station.start()
	local hut = workspace:FindFirstChild("Relay07")
	if not hut then
		return
	end
	local base = Targets.body(hut)
	if not base then
		return
	end
	local switch = hut.Switch_Node.Switch
	local off = switch.CFrame
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "LightsPrompt"
	prompt.ObjectText = "Lights"
	prompt.MaxActivationDistance = 5
	prompt.RequiresLineOfSight = false
	prompt.Parent = switch
	local function set(on: boolean)
		hut:SetAttribute("LightsOn", on)
		switch.CFrame = if on then off * CFrame.Angles(-0.44, 0, 0) else off
		prompt.ActionText = if on then "Turn off" else "Turn on"
		hut.CeilingLamp_Node.CeilingLamp.Bulb.PointLight.Enabled = on
		hut.TaskLamp_Node.TaskLamp.Bulb.PointLight.Enabled = on
	end
	set(false)
	local nextUse = 0
	prompt.Triggered:Connect(function(player)
		if
			os.clock() > nextUse
			and canUse(player, base, switch.Position, prompt.MaxActivationDistance)
		then
			nextUse = os.clock() + 0.25
			set(not hut:GetAttribute("LightsOn"))
		end
	end)

	local mic = base:FindFirstChild("Mount_Microphone")
	if not mic or not mic:IsA("Attachment") then
		return
	end
	-- Platform2 consists of two contiguous half decks. Replicate their frame even outside streaming range.
	local halves = {}
	for _, part in workspace.World.Buildings["7_Radio"].RadioTower.Structure:GetChildren() do
		if part.Name == "Platform2" and part:IsA("BasePart") then
			table.insert(halves, part)
		end
	end
	assert(#halves == 2, "Check radio tower deck")
	local first, second = halves[1], halves[2]
	workspace:SetAttribute(
		"RescueDeck",
		CFrame.new((first.Position + second.Position) / 2) * first.CFrame.Rotation
	)
	local calls = {}
	local function valid(player: Player)
		return hut:GetAttribute("Ready")
			and not workspace:GetAttribute("RescuePhase")
			and canUse(player, base, mic.WorldPosition, Rules.Reach)
	end
	signal.OnServerEvent:Connect(function(player, action, value, direction)
		if action == "Release" then
			calls[player] = nil
		elseif action == "Call" then
			if calls[player] or not valid(player) then
				return
			end
			local job = {}
			calls[player] = job
			local start = workspace:GetServerTimeNow()
			repeat
				task.wait(0.05)
				if calls[player] ~= job then
					return
				end
				if not valid(player) then
					calls[player] = nil
					return
				end
			until workspace:GetServerTimeNow() - start >= Rules.Hold
			calls[player] = nil
			workspace:SetAttribute("TransmissionAt", workspace:GetServerTimeNow())
			workspace:SetAttribute("RescuePhase", "Transmitting")
			task.delay(Rules.Transmission, function()
				workspace:SetAttribute("RescuePhase", "AwaitingFlare")
			end)
		elseif action == "Fire" and workspace:GetAttribute("RescuePhase") == "AwaitingFlare" then
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local human = char and char:FindFirstChildOfClass("Humanoid")
			if
				not char
				or not root
				or not root:IsA("BasePart")
				or not human
				or human.Health <= 0
				or char:GetAttribute("Hidden")
				or char:GetAttribute("Grabbed")
				or char:GetAttribute("Role") == "Bigfoot"
				or player:GetAttribute("Escaped")
				or player:GetAttribute("TruckSeat")
				or not Rules.onDeck(root.Position)
			then
				return
			end
			local inv = player:FindFirstChild("Inventory")
			local slot = inv and inv:FindFirstChild(tostring(value))
			local gun = slot and slot:FindFirstChild("FlareGun")
			if
				not gun
				or not gun:IsA("Model")
				or typeof(direction) ~= "Vector3"
				or not (
					math.abs(direction.Magnitude - 1) < 0.001
					and direction.Unit.Y > Rules.MinY
					and direction.Y > Rules.MinY
				)
			then
				return
			end
			local origin = root.Position + Vector3.yAxis * 1.5 + direction.Unit * 1.4
			local now = workspace:GetServerTimeNow()
			workspace:SetAttribute("FlareShooter", player.UserId)
			workspace:SetAttribute("FlareOrigin", origin)
			workspace:SetAttribute("FlareDirection", direction.Unit)
			workspace:SetAttribute("FlareFiredAt", now)
			workspace:SetAttribute("RescuePhase", "FlareFired")
			Inventory.consume(gun)
			signal:FireAllClients(player, origin, direction.Unit, now)
		end
	end)
end
return Station
