--!strict
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local Prompts = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Tween = game:GetService("TweenService")
local Grab = require(ReplicatedStorage.Shared.BigfootGrab)
local GrabController = {}
local notify: ((string) -> ())? = nil

function GrabController.notice(message: string)
	if notify then
		notify(message)
	end
end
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
	local panel = Instance.new("CanvasGroup")
	panel.Name = "HuntNotice"
	panel.Size = UDim2.new(0.86, 0, 0, 56)
	local limits = Instance.new("UISizeConstraint")
	limits.MaxSize = Vector2.new(408, 56)
	limits.Parent = panel
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.BackgroundColor3 = Color3.fromRGB(27, 22, 19)
	panel.BackgroundTransparency = 0.1
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = gui
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 5)
	local amber = Color3.fromRGB(250, 171, 82)
	local mark = Instance.new("TextLabel")
	mark.Font = Enum.Font.GothamBlack
	mark.Text = "!"
	mark.TextSize = 19
	mark.TextColor3 = Color3.fromRGB(40, 24, 14)
	mark.BackgroundColor3 = amber
	mark.Size = UDim2.fromOffset(25, 25)
	mark.Position = UDim2.fromOffset(14, 15)
	Instance.new("UICorner", mark).CornerRadius = UDim.new(1, 0)
	mark.Parent = panel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -62, 1, -6)
	label.Position = UDim2.fromOffset(51, 2)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 15
	label.TextColor3 = Color3.fromRGB(255, 218, 166)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextWrapped = true
	label.Parent = panel
	local bar = Instance.new("Frame")
	bar.BorderSizePixel = 0
	bar.Position = UDim2.new(0, 0, 1, -4)
	bar.BackgroundColor3 = amber
	bar.Parent = panel
	local tap = Instance.new("TextButton")
	tap.BackgroundTransparency = 1
	tap.Text = ""
	tap.Size = UDim2.fromScale(1, 1)
	tap.Parent = panel
	local function struggle()
		if player.Character and player.Character:GetAttribute("EscapeScore") ~= nil then
			event:FireServer("Struggle")
		end
	end
	tap.Activated:Connect(struggle)
	local context = Instance.new("InputContext")
	context.Name = "Struggle"
	context.Enabled = false
	context.Priority = 3000
	context.Sink = true
	local action = Instance.new("InputAction")
	action.Name = "BreakFree"
	action.Type = Enum.InputActionType.Bool
	for _, code in { Enum.KeyCode.E, Enum.KeyCode.ButtonR2 } do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = code
		binding.Parent = action
	end
	action.Parent = context
	context.Parent = ReplicatedStorage
	action.Pressed:Connect(function()
		if not UserInputService:GetFocusedTextBox() and not GuiService.MenuIsOpen then
			struggle()
		end
	end)
	local messageId = 0
	local showing = false
	local function show(text: string)
		local visible = text ~= ""
		if visible then
			label.Text = text
		end
		if visible == showing then
			return
		end
		showing = visible
		if visible then
			panel.GroupTransparency = 1
			panel.Position = UDim2.new(0.5, 0, 0.17, 10)
			panel.Visible = true
		end
		local tween = Tween:Create(
			panel,
			TweenInfo.new(
				if visible then 0.22 else 0.28,
				Enum.EasingStyle.Quad,
				Enum.EasingDirection.Out
			),
			{
				GroupTransparency = if visible then 0 else 1,
				Position = UDim2.new(0.5, 0, 0.17, if visible then 0 else -5),
			}
		)
		tween.Completed:Once(function()
			if not showing then
				panel.Visible = false
			end
		end)
		tween:Play()
	end
	notify = function(text: string)
		local character = player.Character
		if
			not character
			or character:GetAttribute("Grabbed")
			or character:GetAttribute("Grabbing")
		then
			return
		end
		messageId += 1
		local id = messageId
		bar.Visible = false
		show(text)
		task.delay(2.4, function()
			if id == messageId then
				show("")
			end
		end)
	end
	event.OnClientEvent:Connect(GrabController.notice)
	player.CharacterRemoving:Connect(function()
		context.Enabled = false
		messageId += 1
		show("")
	end)
	local function watch(character: Model)
		local function update()
			if player.Character ~= character then
				return
			end
			messageId += 1
			local id = messageId
			context.Enabled = false
			while
				id == messageId
				and player.Character == character
				and (character:GetAttribute("Grabbed") or character:GetAttribute("Grabbing"))
			do
				local deadline = character:GetAttribute("LairUntil")
				local score = character:GetAttribute("EscapeScore")
				local hunter = character:GetAttribute("Grabbing") == true
				context.Enabled = score ~= nil
				bar.Visible = context.Enabled
				if deadline then
					show(
						"Awaiting rescue in the lair  ·  "
							.. math.max(0, math.ceil(deadline - workspace:GetServerTimeNow()))
							.. "s"
					)
				elseif typeof(score) == "number" then
					local prompt = if UserInputService.PreferredInput
							== Enum.PreferredInput.Touch
						then "Tap here"
						elseif
							UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
						then "Tap RT"
						else "Tap E"
					show(
						prompt
							.. (
								if hunter
									then " rapidly to hold your grip"
									else " rapidly to break free"
							)
					)
					bar.Size = UDim2.new(
						if hunter then 1 - score / Grab.ESCAPE else score / Grab.ESCAPE,
						0,
						0,
						4
					)
				end
				task.wait(0.045)
			end
			if id == messageId then
				show("")
			end
		end
		character:GetAttributeChangedSignal("Grabbed"):Connect(update)
		character:GetAttributeChangedSignal("Grabbing"):Connect(update)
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
