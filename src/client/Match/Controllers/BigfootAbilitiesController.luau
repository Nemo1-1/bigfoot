--!strict
-- Bigfoot's action bar. The keys, touch buttons and cooldowns all use the
-- same three server requests. The bar is hidden for every other role.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Input = game:GetService("UserInputService")

local Dash = require(ReplicatedStorage.Shared.BigfootDash)
local Grab = require(ReplicatedStorage.Shared.BigfootGrab)
local Scent = require(ReplicatedStorage.Shared.BigfootScentConfig)
local GrabInput = require(script.Parent.BigfootGrabController)
local ScentInput = require(script.Parent.BigfootScentController)
local player = Players.LocalPlayer
local Controller = {}

local AMBER = Color3.fromRGB(242, 169, 88)
local BONE = Color3.fromRGB(246, 231, 204)
local COAL = Color3.fromRGB(23, 20, 18)
local DULL = Color3.fromRGB(156, 149, 137)
local WIDTH = 126

local function label(parent: GuiObject, text: string, offset: number, width: number, size: number)
	local value = Instance.new("TextLabel")
	value.Size = UDim2.fromOffset(width, 24)
	value.Position = UDim2.fromOffset(offset, 9)
	value.BackgroundTransparency = 1
	value.Font = Enum.Font.GothamBold
	value.TextSize = size
	value.TextColor3 = BONE
	value.Text = text
	value.Parent = parent
	return value
end

-- Small hand-drawn, stepped silhouettes: claw swipe, grasp and boot tread.
local ICONS = {
	LUNGE = {
		"   #   #   #",
		"  ##  ##  ##",
		"  ##  ##  ##",
		" ##  ##  ## ",
		" ##  ##  ## ",
		"##  ##  ##  ",
		"##  ##  ##  ",
		"#   #   #   ",
		"#   #       ",
	},
	GRAB = {
		"    # #    ",
		"  # # # #  ",
		"  # # # #  ",
		"  #######  ",
		"  ####### #",
		"  #########",
		"   ####### ",
		"    #####  ",
		"    ####   ",
	},
	SCENT = {
		"       ### ",
		"      #####",
		"      #####",
		" ###   ### ",
		"#####      ",
		"#####  ### ",
		" ###   ### ",
		"           ",
		" ###       ",
		" ###       ",
	},
}

local function makeSlot(screen: ScreenGui, index: number, name: string, activate: () -> ())
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(0.5, 1)
	button.Position = UDim2.new(0.5, (index - 2) * (WIDTH + 6), 1, -24)
	button.Size = UDim2.fromOffset(WIDTH, 43)
	button.Text = ""
	button.BackgroundColor3 = COAL
	button.BackgroundTransparency = 0.11
	button.BorderSizePixel = 0
	button.Parent = screen
	button.Activated:Connect(activate)
	local border = Instance.new("UIStroke")
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Color = BONE
	border.Transparency = 0.75
	border.Parent = button
	local glyph = Instance.new("Frame")
	glyph.Name = "Glyph"
	glyph.BackgroundTransparency = 1
	glyph.Position = UDim2.fromOffset(8, 11)
	glyph.Size = UDim2.fromOffset(24, 20)
	glyph.Parent = button
	for y, row in ICONS[name] do
		for start, run in row:gmatch("()(#+)") do
			local pixel = Instance.new("Frame")
			pixel.BorderSizePixel = 0
			pixel.Position = UDim2.fromOffset((start - 1) * 2, (y - 1) * 2)
			pixel.Size = UDim2.fromOffset(#run * 2, 2)
			pixel.BackgroundColor3 = AMBER
			pixel.Parent = glyph
		end
	end
	local title = label(button, name, 34, 56, 13)
	local key = label(button, "", 93, 25, 13)
	key.BackgroundColor3 = BONE
	key.TextColor3 = COAL
	key.BackgroundTransparency = 0.08
	Instance.new("UICorner", key).CornerRadius = UDim.new(0, 3)
	local line = Instance.new("Frame")
	line.Name = "Charge"
	line.Position = UDim2.new(0, 0, 1, -2)
	line.BackgroundColor3 = AMBER
	line.BorderSizePixel = 0
	line.Parent = button
	return { button = button, key = key, title = title, glyph = glyph, line = line }
end

function Controller.start()
	if RunService:IsStudio() and workspace:GetAttribute("ItemPlaytest") == true then
		local test = Instance.new("InputContext")
		test.Name = "HuntPractice"
		local change = Instance.new("InputAction")
		change.Name = "BecomeBigfoot"
		change.Type = Enum.InputActionType.Bool
		local key = Instance.new("InputBinding")
		key.KeyCode = Enum.KeyCode.B
		key.Parent = change
		change.Parent = test
		change.Pressed:Connect(function()
			local event = ReplicatedStorage.Remotes:FindFirstChild("TestBigfoot")
			if
				event
				and event:IsA("RemoteEvent")
				and not Input:GetFocusedTextBox()
				and not GuiService.MenuIsOpen
			then
				event:FireServer()
			end
		end)
		test.Enabled = true
		test.Parent = ReplicatedStorage
	end
	local remote =
		ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BigfootDash") :: RemoteEvent
	local function dash()
		local char = player.Character
		if
			char
			and char:GetAttribute("Role") == "Bigfoot"
			and not Input:GetFocusedTextBox()
			and not GuiService.MenuIsOpen
			and workspace:GetServerTimeNow() >= (char:GetAttribute("DashReadyAt") or 0)
		then
			remote:FireServer()
		end
	end
	local context = Instance.new("InputContext")
	context.Name = "BigfootDash"
	context.Enabled = false
	context.Priority = 2500
	context.Sink = true
	local action = Instance.new("InputAction")
	action.Name = "Lunge"
	action.Type = Enum.InputActionType.Bool
	action.Parent = context
	for _, key in { Enum.KeyCode.X, Enum.KeyCode.ButtonR1 } do
		local binding = Instance.new("InputBinding")
		binding.KeyCode = key
		binding.Parent = action
	end
	action.Pressed:Connect(dash)
	context.Parent = ReplicatedStorage

	local hud = Instance.new("ScreenGui")
	hud.Name = "Hunt"
	hud.Enabled = false
	hud.ResetOnSpawn = false
	hud.Parent = player:WaitForChild("PlayerGui")
	local slots = {
		makeSlot(hud, 1, "LUNGE", dash),
		makeSlot(hud, 2, "GRAB", GrabInput.activate),
		makeSlot(hud, 3, "SCENT", ScentInput.activate),
	}
	local keyboard = { "X", "F", "Q" }
	local gamepad = { "RB", "X", "Y" }
	local readyAt = { "DashReadyAt", "GrabReadyAt", "ScentCooldownUntil" }
	local cooldown = { Dash.COOLDOWN, Grab.COOLDOWN, Scent.COOLDOWN }
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.05 then
			return
		end
		elapsed = 0
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local enabled = char ~= nil
			and char:GetAttribute("Role") == "Bigfoot"
			and hum ~= nil
			and hum.Health > 0
		hud.Enabled = enabled
		context.Enabled = enabled
		if not enabled or not char then
			return
		end
		local now = workspace:GetServerTimeNow()
		local touch = Input.PreferredInput == Enum.PreferredInput.Touch
		local keys = if Input.PreferredInput == Enum.PreferredInput.Gamepad
			then gamepad
			else keyboard
		local width = math.min(WIDTH, math.floor((hud.AbsoluteSize.X - 25) / 3))
		local busy = char:GetAttribute("Dashing") or char:GetAttribute("Grabbing")
		for i, slot in slots do
			local remaining = math.max(0, (char:GetAttribute(readyAt[i]) or 0) - now)
			local active = if i == 1
				then char:GetAttribute("Dashing")
				elseif i == 2 then char:GetAttribute("Grabbing")
				else now < (char:GetAttribute("ScentUntil") or 0)
			local locked = busy
				or (i < 3 and char:GetAttribute("Crouching"))
				or (i == 1 and (char:GetAttribute("Stamina") or 0) < Dash.COST)
			local ready = not locked and remaining == 0
			slot.button.Size = UDim2.fromOffset(width, 43)
			slot.button.Position = UDim2.new(0.5, (i - 2) * (width + 6), 1, -24)
			slot.glyph.Visible = width >= WIDTH
			slot.title.Position = UDim2.fromOffset(
				if width < WIDTH then 4 elseif touch and remaining == 0 then 44 else 34,
				9
			)
			slot.title.TextColor3 = if active then AMBER elseif ready then BONE else DULL
			slot.key.Text = if remaining > 0 then tostring(math.ceil(remaining)) else keys[i]
			slot.key.Position = UDim2.fromOffset(width - 33, 9)
			slot.key.Visible = not touch or remaining > 0
			slot.key.BackgroundTransparency = if ready then 0.08 else 1
			slot.key.TextColor3 = if ready then COAL else AMBER
			slot.line.Size = UDim2.new(1 - math.clamp(remaining / cooldown[i], 0, 1), 0, 0, 2)
			slot.line.BackgroundColor3 = if ready or active then AMBER else DULL
		end
	end)
end

return Controller
