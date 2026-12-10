--!strict
-- HideController: the client side of hiding under beds (HideSystem).
--   * A hidden survivor crawls out with Space (or E / gamepad A); a hint says so.
--   * Bigfoot does not see hidden survivors at all, and gets no "hide" prompts on beds.
-- The server decides who is hidden (character attribute Hidden); this only draws it.

local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SPOT_TAG = "HideUnderBed"
local EXIT_ACTION = "HideExit"
local REFRESH_INTERVAL = 0.2

local HideController = {}

local player = Players.LocalPlayer
local remote: RemoteEvent? = nil
local exitBound = false
local hint: ScreenGui? = nil
local timer = 0
local veiled: { [Model]: boolean } = {}

local function isBigfoot(): boolean
	local character = player.Character
	return character ~= nil and character:GetAttribute("Role") == "Bigfoot"
end

local function makeHint(): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "HideHint"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.fromScale(0.5, 0.8)
	label.Size = UDim2.fromScale(0.3, 0.04)
	label.BackgroundTransparency = 1
	label.Text = "Пробел — вылезти"
	label.TextColor3 = Color3.fromRGB(220, 214, 200)
	label.TextStrokeTransparency = 0.5
	label.TextScaled = true
	label.Font = Enum.Font.GothamMedium
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 22
	limit.Parent = label
	label.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

local function onExit(_: string, state: Enum.UserInputState): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin and remote then
		remote:FireServer("Exit")
	end
	return Enum.ContextActionResult.Sink
end

local function setExitBound(on: boolean)
	if on == exitBound then
		return
	end
	exitBound = on
	if on then
		ContextActionService:BindActionAtPriority(
			EXIT_ACTION,
			onExit,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.Space,
			Enum.KeyCode.E,
			Enum.KeyCode.ButtonA
		)
	else
		ContextActionService:UnbindAction(EXIT_ACTION)
	end
	if hint then
		hint.Enabled = on
	end
end

local function setVeil(character: Model, on: boolean)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") or d:IsA("Decal") then
			d.LocalTransparencyModifier = if on then 1 else 0
		elseif d:IsA("Light") then
			d.Enabled = not on
		end
	end
end

local function refresh()
	local bigfoot = isBigfoot()
	-- Bigfoot: hidden survivors vanish.
	local seen: { [Model]: boolean } = {}
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if other ~= player and character then
			local hide = bigfoot and character:GetAttribute("Hidden") == true
			if hide then
				seen[character] = true
				setVeil(character, true)
			end
		end
	end
	for character in veiled do
		if not seen[character] and character.Parent then
			setVeil(character, false)
		end
	end
	veiled = seen
	-- Bigfoot gets no prompts on beds (a local change only).
	for _, spot in CollectionService:GetTagged(SPOT_TAG) do
		local prompt = spot:FindFirstChildWhichIsA("ProximityPrompt", true)
		if prompt and bigfoot and prompt.Enabled then
			prompt.Enabled = false
		end
	end
	-- Survivor under a bed: Space crawls out.
	local mine = player.Character
	setExitBound(not bigfoot and mine ~= nil and mine:GetAttribute("Hidden") == true)
end

function HideController.init() end

function HideController.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	remote = remotes:WaitForChild("Hide") :: RemoteEvent
	hint = makeHint()
	RunService.Heartbeat:Connect(function(dt: number)
		timer -= dt
		if timer <= 0 then
			timer = REFRESH_INTERVAL
			refresh()
		end
	end)
end

return HideController
