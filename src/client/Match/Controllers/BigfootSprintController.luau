--!strict
-- Shift / left stick held, or tap Run on touch. Motion and the feet read the
-- replicated sprint state. The client never sends a speed or a stamina value.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Movement = require(ReplicatedStorage.Shared.BigfootMovementConfig)
local Reticle = require(script.Parent.SurvivorMovementController.Reticle)
local arc = require(script.Parent.Parent.Arc)
local BigfootSprintController = {}

local AMBER = Color3.fromRGB(255, 174, 85)
local CHARCOAL = Color3.fromRGB(33, 17, 12)

-- Solid amber fill over a dark channel.
local function clawArc(screen: Instance, radius: number, sweep: number)
	local channel = arc(screen, radius + 1, sweep, 7)
	local fill = arc(screen, radius, sweep, 5)
	return function(amount: number, color: Color3, opacity: number)
		channel(1, CHARCOAL, opacity * 0.8)
		fill(amount, color, opacity)
	end
end

local function runButton(screen: ScreenGui): TextButton
	local button = Instance.new("TextButton")
	button.Name = "Run"
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.new(1, -55, 1, -204)
	button.Size = UDim2.fromOffset(58, 58)
	button.BackgroundColor3 = CHARCOAL
	button.BackgroundTransparency = 0.22
	button.Font = Enum.Font.GothamBold
	button.Text = "RUN"
	button.TextSize = 15
	button.TextColor3 = AMBER
	Instance.new("UICorner", button).CornerRadius = UDim.new(0.5, 0)
	local edge = Instance.new("UIStroke")
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Color = AMBER
	edge.Parent = button
	button.Parent = screen
	return button
end

function BigfootSprintController.start()
	local player = Players.LocalPlayer
	local remote =
		ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BigfootMovement") :: RemoteEvent
	local hud = Reticle.new(player:WaitForChild("PlayerGui"), {
		name = "BigfootReticle",
		light = AMBER,
		low = Color3.fromRGB(236, 73, 50),
		arc = clawArc,
	})
	local button = runButton(hud.screen)
	local context = Instance.new("InputContext")
	context.Name = "BigfootSprint"
	context.Enabled = false
	local action = Instance.new("InputAction")
	action.Name = "Run"
	action.Type = Enum.InputActionType.Bool
	for _, key in { Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift, Enum.KeyCode.ButtonL3 } do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
	end
	local touch = Instance.new("InputBinding")
	touch.UIButton = button
	touch.Parent = action
	action.Parent = context
	context.Parent = ReplicatedStorage

	local held = false
	local function request(on: boolean)
		if held == on then
			return
		end
		held = on
		button.TextColor3 = if held then CHARCOAL else AMBER
		button.BackgroundColor3 = if held then AMBER else CHARCOAL
		remote:FireServer("Run", held)
	end
	local function release()
		request(false)
	end
	local function deviceChanged()
		release()
		button.Visible = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end
	deviceChanged()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(deviceChanged)
	UserInputService.WindowFocusReleased:Connect(release)
	UserInputService.TextBoxFocused:Connect(release)
	GuiService.MenuOpened:Connect(release)
	action.StateChanged:Connect(function(down: boolean)
		if not context.Enabled or UserInputService:GetFocusedTextBox() or GuiService.MenuIsOpen then
			return
		end
		if not button.Visible then
			request(down)
		elseif down then
			request(not held)
		end
	end)

	local connections: { RBXScriptConnection } = {}
	local function cleanup()
		context.Enabled = false
		release()
		hud.screen.Enabled = false
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
	end
	local function setup(character: Model)
		cleanup()
		if character:GetAttribute("Role") ~= "Bigfoot" then
			return
		end
		local humanoid = character:WaitForChild("Humanoid", 10)
		if
			not humanoid
			or not humanoid:IsA("Humanoid")
			or humanoid.Health <= 0
			or character ~= player.Character
		then
			return
		end
		local function refresh()
			local stamina = character:GetAttribute("Stamina")
			hud:set(
				if typeof(stamina) == "number" then stamina / Movement.MAX_STAMINA else 1,
				character:GetAttribute("Exhausted") == true
			)
		end
		for _, name in { "Stamina", "Exhausted" } do
			table.insert(connections, character:GetAttributeChangedSignal(name):Connect(refresh))
		end
		table.insert(connections, humanoid.Died:Once(cleanup))
		context.Enabled = true
		refresh()
	end
	player.CharacterRemoving:Connect(cleanup)
	player.CharacterAdded:Connect(setup)
	if player.Character then
		setup(player.Character)
	end
end

return BigfootSprintController
