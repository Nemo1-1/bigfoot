--!strict
local player = game:GetService("Players").LocalPlayer
local input = game:GetService("UserInputService")
local arc = require(script.Parent.Parent.Arc)
local truckCard = require(script.Parent.Parent.TruckCard)
local names = require(script.Parent.Parent.ItemText)
local Targets = require(game.ReplicatedStorage.Shared.RepairTargets)
local Controller = {}
local ivory = Color3.fromRGB(242, 232, 207)

local function panel(parent: Instance, size: number)
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.one / 2
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(size, size)
	frame.BorderSizePixel = 0
	frame.BackgroundTransparency = 1
	frame.Parent = parent
	return frame
end

local function makeDial(gui: ScreenGui)
	local dial = panel(gui, 64)
	dial.Name = "Progress"
	dial.Visible = false
	dial.Position = UDim2.new(0.5, 0, 0.5, 99)
	dial.BackgroundColor3 = Color3.fromRGB(24, 22, 20)
	dial.BackgroundTransparency = 0.18
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = dial
	local draw = arc(dial, 30, 180)
	local nut = panel(dial, 32)
	nut.Name = "Nut"
	for i = 0, 2 do
		local face = panel(nut, 16)
		face.Size = UDim2.fromOffset(16, 28)
		face.Rotation = i * 60
		face.BackgroundTransparency = 0
		face.BackgroundColor3 = ivory
	end
	local hole = panel(nut, 13)
	hole.BackgroundTransparency = 0
	hole.BackgroundColor3 = dial.BackgroundColor3
	local inner = Instance.new("UICorner")
	inner.CornerRadius = UDim.new(0.5, 0)
	inner.Parent = hole
	return function(progress: number?)
		dial.Visible = progress ~= nil
		if progress then
			draw(progress, ivory, 1)
			nut.Rotation = progress * 1080
		end
	end
end

function Controller.start()
	local remote = game.ReplicatedStorage:WaitForChild("TruckRepair") :: RemoteEvent
	local inventory = player:WaitForChild("Inventory")
	local gui = Instance.new("ScreenGui")
	gui.Name = "Repair"
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local dial = makeDial(gui)
	local updateCard, toggleCard = truckCard(gui)
	local ray = RaycastParams.new()
	local function aimedTarget()
		local camera = workspace.CurrentCamera
		local character = player.Character
		if
			not camera
			or not character
			or character:GetAttribute("Hidden")
			or character:GetAttribute("Role") == "Bigfoot"
		then
			return nil
		end
		local cf = camera.CFrame
		ray.FilterDescendantsInstances = { character }
		local hit = workspace:Raycast(cf.Position, cf.LookVector * 18, ray)
		if not hit then
			return nil
		end
		for name in Targets.counts do
			local target = workspace:FindFirstChild(name)
			if target and hit.Instance:IsDescendantOf(target) and target:GetAttribute("Reach") then
				if name == "Relay07" then
					local node = hit.Instance
					while node.Parent ~= target do
						node = node.Parent
					end
					if not node:GetAttribute("RepairFocus") then
						return nil
					end
				end
				return target
			end
		end
		return nil
	end
	local hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.BackgroundTransparency = 1
	hint.Position = UDim2.new(0, 0, 0.5, 137)
	hint.Size = UDim2.new(1, 0, 0, 26)
	hint.Font = Enum.Font.GothamMedium
	hint.TextColor3 = ivory
	hint.TextStrokeTransparency = 0.3
	hint.TextSize = 16
	hint.Text = ""
	hint.Parent = gui
	local rescue = hint:Clone()
	rescue.Name = "RescueStatus"
	rescue.Position = UDim2.fromScale(0, 0.1)
	rescue.Visible = false
	rescue.Parent = gui

	local hammer = Instance.new("Sound")
	hammer.Name = "Hammer"
	hammer.SoundId = "rbxassetid://116627489699928"
	hammer.Volume = 0.55
	hammer.Looped = true
	hammer.Parent = gui
	local duration = 5
	local started: number? = nil
	local holding = false
	local pending: InputObject? = nil
	local requestId = 0
	local function stop()
		pending = nil
		if holding then
			remote:FireServer(requestId, nil)
		end
		holding = false
		started = nil
		hammer:Stop()
		dial(nil)
	end
	remote.OnClientEvent:Connect(function(id: number, at: number?, seconds: number?)
		-- An old cancellation can arrive after R was pressed again.
		if id ~= requestId or not holding then
			return
		end
		if at then
			duration = seconds or 5
			started = at
			hammer:Play()
		else
			holding = false
			stop()
		end
	end)

	local function atStation(car: Instance?)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if
			not car
			or not character
			or not root
			or not root:IsA("BasePart")
			or not car:GetAttribute("Reach")
			or character:GetAttribute("Role") == "Bigfoot"
			or character:GetAttribute("Hidden")
		then
			return
		end
		local body = Targets.body(car)
		if not body or (car.Name == "Relay07" and not Targets.inside(body, root.Position)) then
			return
		end
		local reach = car:GetAttribute("Reach")
		local outside = body.CFrame:PointToObjectSpace(root.Position):Abs() - body.Size / 2
		if outside:Max(Vector3.zero).Magnitude > reach then
			return
		end
		if car:GetAttribute("Ready") then
			return
		end
		local slot = inventory:FindFirstChild(tostring(player:GetAttribute("InventorySlot")))
		local item = slot and slot:FindFirstChildOfClass("Model")
		if not item then
			return
		end
		local best, distance = nil, reach
		for _, p in body:GetChildren() do
			if
				p:IsA("Attachment")
				and p:GetAttribute("RepairItem") == item.Name
				and not p:GetAttribute("Installed")
			then
				local d = (p.WorldPosition - root.Position).Magnitude
				if d <= distance then
					best, distance = p, d
				end
			end
		end
		if not best then
			return
		end
		local gate = best:GetAttribute("Gate")
		if gate and not car[gate]:GetAttribute("Open") then
			return nil, nil, "Open the " .. string.lower(car[gate]:GetAttribute("PromptLabel"))
		end
		if best:GetAttribute("Busy") then
			return nil, nil, "Repair in progress"
		end
		return best,
			item,
			"Hold R  ·  " .. (if item.Name == "FuelCan"
				then (if car.Name == "Relay07" then "Refuel generator" else "Refuel truck")
				else "Install " .. names[item.Name][1])
	end

	local function nearest()
		local p, item, message = atStation(workspace:FindFirstChild("Relay07"))
		if message then
			return p, item, message
		end
		return atStation(workspace:FindFirstChild("EscapePickup"))
	end
	input.InputBegan:Connect(function(key, processed)
		if processed or key.KeyCode ~= Enum.KeyCode.R or holding or pending then
			return
		end
		local point, item = nearest()
		if not point then
			toggleCard()
			return
		end
		pending = key
		task.delay(0.22, function()
			if pending ~= key then
				return
			end
			pending = nil
			local current, selected = nearest()
			if current ~= point or selected ~= item then
				return
			end
			holding = true
			requestId += 1
			remote:FireServer(requestId, point, item)
		end)
	end)
	input.InputEnded:Connect(function(key)
		if key.KeyCode == Enum.KeyCode.R then
			if pending then
				toggleCard()
			end
			stop()
		end
	end)
	input.WindowFocusReleased:Connect(stop)
	player:GetAttributeChangedSignal("InventorySlot"):Connect(stop)
	game:GetService("RunService").RenderStepped:Connect(function()
		local eta = workspace:GetAttribute("RescueETA")
		local char = player.Character
		rescue.Visible = eta ~= nil
			and char ~= nil
			and char:GetAttribute("Role") ~= "Bigfoot"
			and not player:GetAttribute("Escaped")
		if rescue.Visible then
			local remaining = math.ceil(eta - workspace:GetServerTimeNow())
			rescue.Text = if remaining > 0
				then ("Rescue confirmed  ·  Helipad in %ds"):format(remaining)
				else "Rescue confirmed  ·  Bring a flare gun to the helipad"
		end
		updateCard(aimedTarget())
		if started then
			dial(math.clamp((workspace:GetServerTimeNow() - started) / duration, 0, 1))
			hint.Text = ""
		else
			local _, _, message = nearest()
			hint.Text = message or ""
		end
	end)
end
return Controller
