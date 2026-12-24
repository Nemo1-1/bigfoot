--!strict
local player = game:GetService("Players").LocalPlayer
local storage = game:GetService("ReplicatedStorage")
local Rules = require(storage.Shared.RescueRules)
local Targets = require(storage.Shared.RepairTargets)
local Flare = require(script.Parent.Flare)
local Rescue = {}
-- True while the microphone is in reach: R calls for help instead of reloading a gun.
Rescue.atMicrophone = false
local warningUntil = 0
local warning = ""
local function gunIn(inventory: Instance, slot: number)
	local folder = inventory:FindFirstChild(tostring(slot))
	return folder and folder:FindFirstChild("FlareGun")
end

function Rescue.tryFire(inventory: Instance, slot: number): boolean
	if workspace:GetAttribute("RescuePhase") ~= "AwaitingFlare" or not gunIn(inventory, slot) then
		return false
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	if not camera or not root or not root:IsA("BasePart") then
		return true
	end
	local direction = camera.CFrame.LookVector
	if not Rules.onDeck(root.Position) then
		warning = "Climb to the top of the radio tower!"
	elseif direction.Y <= Rules.MinY then
		warning = "Aim higher!"
	else
		warningUntil = 0
		storage.RescueSignal:FireServer("Fire", slot, direction)
		return true
	end
	warningUntil = os.clock() + 1
	return true
end

-- The arcs are in studs so their apparent size follows the radio.
local function radioWaves(gui: ScreenGui, mount: BasePart)
	local board = Instance.new("BillboardGui")
	board.Name = "RadioWaves"
	board.Adornee = mount
	board.Size = UDim2.fromScale(4.6, 2.8)
	board.StudsOffsetWorldSpace = Vector3.new(0, 1.85, 0)
	board.MaxDistance = 24
	board.LightInfluence = 0
	board.Parent = gui
	local bands = {}
	for _ = 1, 7 do
		local row = {}
		for _ = 1, 16 do
			local line = Instance.new("Frame")
			line.BorderSizePixel = 0
			line.AnchorPoint = Vector2.one / 2
			line.BackgroundColor3 = Color3.fromRGB(84, 224, 243)
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.5, 0)
			corner.Parent = line
			line.Parent = board
			table.insert(row, line)
		end
		table.insert(bands, row)
	end
	return board,
		function(age: number)
			for i, row in bands do
				local t = (age - (i - 1) * 0.26) / 1.44
				local width = 0.16 + 0.81 * t
				local alpha = math.clamp(t * 7, 0, 1) * math.clamp((1 - t) * 3, 0, 1)
				for j, line in row do
					line.Visible = alpha > 0
					if alpha <= 0 then
						continue
					end
					local x = (j - 8.5) / 8
					line.Position = UDim2.fromScale(
						0.5 + x * 0.5 * width,
						0.94 - 0.88 * t + 0.16 * width * x * x
					)
					line.Size = UDim2.new(width * 0.077, 0, 0.013, 1)
					line.Rotation = math.deg(math.atan(0.39 * x))
					line.BackgroundTransparency = 1 - 0.92 * alpha
				end
			end
		end
end

function Rescue.start(gui: ScreenGui, template: TextLabel, inventory: Instance)
	local remote = storage:WaitForChild("RescueSignal") :: RemoteEvent
	remote.OnClientEvent:Connect(Flare.launch)
	local status = template:Clone()
	status.Name = "RescueStatus"
	status.Position = UDim2.fromScale(0.05, 0.095)
	status.Size = UDim2.fromScale(0.9, 0.08)
	status.TextWrapped = true
	status.Font = Enum.Font.GothamBold
	status.TextSize = 19
	status.Parent = gui
	local action = template:Clone()
	action.Name = "FlareHint"
	action.Position = UDim2.new(0, 0, 0.5, 73)
	action.TextColor3 = Color3.new(1, 1, 1)
	action.Parent = gui
	local holding: number? = nil
	local waves: BillboardGui? = nil
	local draw: ((number) -> ())? = nil
	local function release()
		if holding then
			remote:FireServer("Release")
			holding = nil
		end
	end
	local function nearby()
		local h = workspace:FindFirstChild("Relay07")
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if
			not h
			or not h:GetAttribute("Ready")
			or workspace:GetAttribute("RescuePhase")
			or not char
			or char:GetAttribute("Hidden")
			or char:GetAttribute("Role") == "Bigfoot"
			or player:GetAttribute("Escaped")
			or not root
			or not root:IsA("BasePart")
		then
			return nil, false
		end
		local base = Targets.body(h)
		if not base or not Targets.inside(base, root.Position) then
			return nil, false
		end
		return h, (base.Mount_Microphone.WorldPosition - root.Position).Magnitude <= Rules.Reach
	end
	local function begin()
		local h, within = nearby()
		if not h then
			return false
		end
		if within and not holding then
			holding = os.clock()
			remote:FireServer("Call")
		end
		return true
	end
	local function update()
		local phase = workspace:GetAttribute("RescuePhase")
		status.Visible = phase == "AwaitingFlare"
		action.Visible = false
		if phase == "Transmitting" then
			local hut = workspace:FindFirstChild("Relay07")
			if hut and not waves then
				waves, draw = radioWaves(gui, hut.Radio.Radio_9)
			end
			if draw then
				draw(
					workspace:GetServerTimeNow()
						- (workspace:GetAttribute("TransmissionAt") or workspace:GetServerTimeNow())
				)
			end
		elseif waves then
			waves:Destroy()
			waves = nil
			draw = nil
		end
		local gun = nil
		if status.Visible then
			status.Text = "Climb the radio tower and fire a flare into the sky!"
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local above = root and root:IsA("BasePart") and Rules.onDeck(root.Position)
			gun = gunIn(inventory, player:GetAttribute("InventorySlot") or 0)
			action.Visible = above == true or os.clock() < warningUntil
			action.Text = if os.clock() < warningUntil
				then warning
				elseif gun then "E  ·  Fire flare"
				else "Equip the flare gun"
			if not above then
				gun = nil
			end
		end
		Flare.equip(gun)
		local h, within = nearby()
		Rescue.atMicrophone = within == true
		if not within then
			release()
		end
		return h,
			if holding then math.clamp((os.clock() - holding) / Rules.Hold, 0, 1) else nil,
			within
	end
	return { update = update, begin = begin, release = release }
end
return Rescue
