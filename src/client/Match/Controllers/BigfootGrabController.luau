--!strict
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local Prompts = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local GrabController = {}
local player = Players.LocalPlayer
local remote: RemoteEvent? = nil

function GrabController.activate()
	local character = player.Character
	if
		remote
		and character
		and character:GetAttribute("Role") == "Bigfoot"
		and not UserInputService:GetFocusedTextBox()
		and not GuiService.MenuIsOpen
		and workspace:GetServerTimeNow() >= (character:GetAttribute("GrabReadyAt") or 0)
	then
		remote:FireServer()
	end
end

local function feedback(event: RemoteEvent)
	local gui = Instance.new("ScreenGui")
	gui.Name = "GrabStatus"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = Color3.fromRGB(250, 224, 186)
	label.TextStrokeTransparency = 0.22
	label.TextSize = 16
	label.TextWrapped = true
	label.Size = UDim2.new(0.9, 0, 0, 50)
	label.Position = UDim2.fromScale(0.05, 0.17)
	label.Visible = false
	label.Parent = gui
	local messageId = 0
	local function show(text: string)
		label.Text = text
		label.Visible = text ~= ""
	end
	event.OnClientEvent:Connect(function(text: string)
		local character = player.Character
		if not character or character:GetAttribute("Grabbed") then
			return
		end
		messageId += 1
		local id = messageId
		show(text)
		task.delay(2.4, function()
			if id == messageId then
				show("")
			end
		end)
	end)
	local function watch(character: Model)
		local function update()
			if player.Character ~= character then
				return
			end
			messageId += 1
			local id = messageId
			while
				character:GetAttribute("Grabbed")
				and id == messageId
				and player.Character == character
			do
				local deadline = character:GetAttribute("LairUntil")
				if deadline then
					local seconds = math.max(0, math.ceil(deadline - workspace:GetServerTimeNow()))
					show("Awaiting rescue in the lair  ·  " .. seconds .. "s")
				else
					show("Grabbed  ·  Your team can break Bigfoot’s grip")
				end
				task.wait(0.15)
			end
			if id == messageId then
				show("")
			end
		end
		character:GetAttributeChangedSignal("Grabbed"):Connect(update)
		task.spawn(update)
	end
	player.CharacterAdded:Connect(watch)
	if player.Character then
		watch(player.Character)
	end
	Prompts.PromptShown:Connect(function(prompt)
		local character = player.Character
		if
			prompt.Name == "FreeSurvivor"
			and character
			and (prompt:IsDescendantOf(character) or character:GetAttribute("Role") == "Bigfoot")
		then
			prompt.Enabled = false
		end
	end)
end

function GrabController.start()
	local event =
		ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BigfootGrab") :: RemoteEvent
	remote = event
	local context = Instance.new("InputContext")
	context.Name = "BigfootGrab"
	context.Priority = 2500
	context.Sink = true
	context.Enabled = false
	local action = Instance.new("InputAction")
	action.Name = "Grab"
	action.Type = Enum.InputActionType.Bool
	action.Parent = context
	for _, key in { Enum.KeyCode.F, Enum.KeyCode.ButtonX } do
		local binding = Instance.new("InputBinding")
		binding.Name = key.Name
		binding.KeyCode = key
		binding.Parent = action
	end
	action.Pressed:Connect(GrabController.activate)
	context.Parent = ReplicatedStorage
	local function bind(character: Model)
		context.Enabled = character:GetAttribute("Role") == "Bigfoot"
	end
	player.CharacterAdded:Connect(bind)
	player.CharacterRemoving:Connect(function()
		context.Enabled = false
	end)
	if player.Character then
		bind(player.Character)
	end
	feedback(event)
end

return GrabController
