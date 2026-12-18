--!strict
-- Number keys, click/tap, mouse wheel and gamepad L1/R1 select a slot. The selection is also written to the LocalPlayer attribute
-- "InventorySlot" so other controllers (use item, show a held item) can read it.
-- The server moves each collected model into a numbered folder under the player.
-- Hidden for Bigfoot (no inventory) and the default CoreGui backpack is turned off.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)

local items = require(script.Parent.Parent.ItemText)
local startCard = require(script.Parent.Parent.ItemCard)

local SLOT_GAP = 0.12 -- gap between slots, in slot widths
local CAPTION_SPACE = 32
local HEIGHT_SCALE = 0.09 * 1.1
local MIN_SIZE = Vector2.new(238, 54) * 1.1
local ATTRIBUTE = "InventorySlot"
local NUMBER_KEYS = {
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Six,
	Enum.KeyCode.Seven,
	Enum.KeyCode.Eight,
	Enum.KeyCode.Nine,
}

-- GraphiteCorners.png: four numbered slots and one shared selected plate.
local ATLAS = "rbxassetid://89901852462843"
local PLATE_TRANSPARENCY = 0.2
local FAST = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local POP = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

type Slot = {
	button: TextButton,
	plate: ImageLabel,
	selectedImage: ImageLabel,
	number: TextLabel,
	scale: UIScale,
	icon: ViewportFrame,
	tweens: { Tween },
}

local InventoryController = {}

local gui: ScreenGui? = nil
local slots: { Slot } = {}
local selected = 0
local caption = Instance.new("TextLabel")
local hideCaption: thread? = nil

local function showName()
	if hideCaption then
		task.cancel(hideCaption)
		hideCaption = nil
	end
	local slot = slots[selected]
	local model = slot and slot.icon:FindFirstChildOfClass("Model")
	local text = model and items[model.Name]
	local function fade(out: boolean)
		TweenService:Create(caption, TweenInfo.new(if out then 0.3 else 0.18), {
			TextTransparency = if out then 1 else 0,
			TextStrokeTransparency = if out then 1 else 0.45,
		}):Play()
	end
	if not model then
		fade(true)
		return
	end
	caption.Text = if text then text[1] else model.Name
	caption.TextTransparency, caption.TextStrokeTransparency = 1, 1
	fade(false)
	hideCaption = task.delay(2, function()
		hideCaption = nil
		fade(true)
	end)
end

local function play(slot: Slot, instance: Instance, info: TweenInfo, goal: { [string]: any })
	local tween = TweenService:Create(instance, info, goal)
	table.insert(slot.tweens, tween)
	tween:Play()
end

local function stopTweens(slot: Slot)
	for _, tween in slot.tweens do
		tween:Cancel()
	end
	table.clear(slot.tweens)
end

local function plateImage(name: string, index: number, zIndex: number): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = name
	-- Roblox can downsample the uploaded atlas. Crop in normalized coordinates.
	label.Size = UDim2.fromScale(2172 / 424, 724 / 424)
	label.Position = UDim2.fromScale(-(8 + (index - 1) * 433) / 424, -146 / 424)
	label.BackgroundTransparency = 1
	label.Image = ATLAS
	label.ScaleType = Enum.ScaleType.Stretch
	label.ZIndex = zIndex
	return label
end

local function buildSlot(index: number, parent: Instance, width: number): Slot
	local button = Instance.new("TextButton")
	button.Name = "Slot" .. index
	button.Text = ""
	button.AutoButtonColor = false
	button.LayoutOrder = index
	button.Size = UDim2.fromScale(width, 1)
	button.BackgroundTransparency = 1
	button.ClipsDescendants = true
	button.BorderSizePixel = 0

	local scale = Instance.new("UIScale")
	scale.Parent = button

	local plate = plateImage("Plate", index, 1)
	plate.ImageTransparency = PLATE_TRANSPARENCY
	plate.Parent = button
	local selectedImage = plateImage("PlateSelected", 5, 2)
	selectedImage.ImageTransparency = 1
	selectedImage.Parent = button

	local icon = Instance.new("ViewportFrame")
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromScale(0.84, 0.84)
	icon.BackgroundTransparency = 1
	icon.Ambient = Color3.fromRGB(225, 221, 215)
	icon.LightColor = Color3.fromRGB(65, 62, 58)
	icon.LightDirection = Vector3.new(-0.6, -1, -0.4)
	icon.ImageTransparency = 0.10
	icon.Visible = false
	icon.ZIndex = 3
	icon.Parent = button

	local number = Instance.new("TextLabel")
	number.Name = "Number"
	number.Position = UDim2.fromScale(0.09, 0.08)
	number.Size = UDim2.fromScale(0.22, 0.23)
	number.BackgroundTransparency = 1
	number.Text = tostring(index)
	number.TextScaled = true
	number.Font = Enum.Font.PermanentMarker
	number.TextColor3 = Color3.fromRGB(180, 163, 146)
	number.TextTransparency = 1
	number.TextXAlignment = Enum.TextXAlignment.Left
	number.ZIndex = 4
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 24
	limit.MinTextSize = 8
	limit.Parent = number
	number.Parent = button

	button.Parent = parent
	return {
		button = button,
		plate = plate,
		number = number,
		selectedImage = selectedImage,
		scale = scale,
		icon = icon,
		tweens = {},
	}
end

local function paint(slot: Slot, on: boolean)
	stopTweens(slot)
	local normal = if on then 1 else PLATE_TRANSPARENCY
	local active = if on then PLATE_TRANSPARENCY else 1
	local scale = if on then 1.07 else 1
	play(slot, slot.plate, FAST, { ImageTransparency = normal })
	play(slot, slot.selectedImage, FAST, { ImageTransparency = active })
	play(slot, slot.number, FAST, { TextTransparency = active })
	play(slot, slot.scale, if on then POP else FAST, { Scale = scale })
end

-- Selects a slot (1..INVENTORY_SLOTS); 0 deselects.
function InventoryController.select(index: number)
	if index < 0 or index > #slots or index == selected then
		return
	end
	local previous = slots[selected]
	if previous then
		paint(previous, false)
	end
	selected = index
	local slot = slots[index]
	if slot then
		paint(slot, true)
	end
	showName()
	Players.LocalPlayer:SetAttribute(ATTRIBUTE, selected)
end

function InventoryController.getSelected(): number
	return selected
end

-- Show the broad side, even for thin keys or a rifle lying flat.
local function renderIcon(icon: ViewportFrame, item: Model?)
	icon.Visible = false
	icon:ClearAllChildren()
	if not item then
		return
	end
	local model = item:Clone()
	local _, size = model:GetBoundingBox()
	local longest = math.max(size.X, size.Y, size.Z)
	if longest <= 0 then
		model:Destroy()
		return
	end
	model:ScaleTo(model:GetScale() * 3 / longest)
	local box, bounds = model:GetBoundingBox()
	model:PivotTo(box:ToObjectSpace(model:GetPivot()))

	local front = if bounds.X <= math.min(bounds.Y, bounds.Z)
		then Vector3.xAxis
		elseif bounds.Y <= bounds.Z then Vector3.yAxis
		else Vector3.zAxis
	local up = if front == Vector3.yAxis then Vector3.zAxis else Vector3.yAxis
	local view = CFrame.lookAt(Vector3.zero, -front, up)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local slim = math.min(bounds.X + bounds.Y, bounds.Y + bounds.Z, bounds.X + bounds.Z) < 1.5
	local tilt = if slim then -0.62 else -0.18
	camera.CFrame = view
		* CFrame.Angles(-0.12, 0.16, tilt)
		* CFrame.new(0, 0, if slim then 5.9 else 7.3)
	camera.Parent = icon
	icon.CurrentCamera = camera
	model.Parent = icon
	icon.Visible = true
end

local function watchSlot(slot: Slot, folder: Instance)
	local function refresh()
		renderIcon(slot.icon, folder:FindFirstChildOfClass("Model"))
		if slots[selected] == slot then
			showName()
		end
	end
	folder.ChildAdded:Connect(refresh)
	folder.ChildRemoved:Connect(refresh)
	refresh()
end

local params = RaycastParams.new()
local function aim(): (Model?, Vector3?)
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	if not camera or not character or character:GetAttribute("Hidden") then
		return nil, nil
	end
	local center = camera.ViewportSize / 2
	local ray = camera:ViewportPointToRay(center.X, center.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * Config.Survivor.PICKUP_RANGE, params)
	if not hit then
		return nil, nil
	end
	local item: Instance? = hit.Instance
	while item and not item:HasTag("PickupItem") do
		item = item.Parent
	end
	if item and item:IsA("Model") then
		return item, hit.Position
	end
	return nil, nil
end

local function cycle(step: number)
	local count = #slots
	local start = if selected == 0 and step < 0 then 1 else selected
	InventoryController.select((start - 1 + step) % count + 1)
end

local function updateVisibility(character: Model?)
	if gui then
		-- Bigfoot has no inventory.
		gui.Enabled = not (character and character:GetAttribute("Role") == "Bigfoot")
	end
end

local function watchCharacter(character: Model)
	params.FilterDescendantsInstances = { character }
	updateVisibility(character)
	character:GetAttributeChangedSignal("Role"):Connect(function()
		updateVisibility(character)
	end)
end

function InventoryController.init() end

function InventoryController.start()
	local player = Players.LocalPlayer
	local count = Config.Survivor.INVENTORY_SLOTS
	local remote = ReplicatedStorage:WaitForChild("InventoryAction") :: RemoteEvent
	local inventory = player:WaitForChild("Inventory")

	-- The default Roblox hotbar would fight over the number keys.
	for _ = 1, 10 do
		if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Backpack, false) then
			break
		end
		task.wait(0.5)
	end

	local screen = Instance.new("ScreenGui")
	screen.Name = "Inventory"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 5
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local ratio = count + (count - 1) * SLOT_GAP -- hotbar width / height
	local bar = Instance.new("Frame")
	bar.Name = "Hotbar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -CAPTION_SPACE)
	bar.Size = UDim2.fromScale(0, HEIGHT_SCALE)
	bar.BackgroundTransparency = 1
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = ratio
	aspect.DominantAxis = Enum.DominantAxis.Height
	aspect.Parent = bar
	local limits = Instance.new("UISizeConstraint")
	limits.MinSize = MIN_SIZE
	limits.Parent = bar
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(SLOT_GAP / ratio, 0)
	layout.Parent = bar

	for i = 1, count do
		local slot = buildSlot(i, bar, 1 / ratio)
		slots[i] = slot
		watchSlot(slot, inventory:WaitForChild(tostring(i)))
		slot.button.Activated:Connect(function()
			InventoryController.select(i)
		end)
	end
	bar.Parent = screen
	screen.Parent = player:WaitForChild("PlayerGui")
	gui = screen
	caption.Name = "ItemName"
	caption.BackgroundTransparency = 1
	caption.Size = UDim2.new(1, 0, 0, CAPTION_SPACE)
	caption.Position = UDim2.new(0, 0, 1, -CAPTION_SPACE)
	caption.TextColor3 = Color3.fromRGB(229, 221, 205)
	caption.TextSize = 16
	caption.TextTransparency = 1
	caption.TextStrokeTransparency = 1
	caption.Font = Enum.Font.GothamMedium
	caption.Parent = screen
	startCard(screen, aim)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not screen.Enabled then
			return
		end
		local index = table.find(NUMBER_KEYS, input.KeyCode)
		if index then
			InventoryController.select(index)
		elseif input.KeyCode == Enum.KeyCode.E then
			local item, point = aim()
			if item then
				remote:FireServer("Pick", point, item)
			end
		elseif input.KeyCode == Enum.KeyCode.G and selected > 0 then
			remote:FireServer("Drop", selected, workspace.CurrentCamera.CFrame.LookVector)
		elseif input.KeyCode == Enum.KeyCode.ButtonR1 then
			cycle(1)
		elseif input.KeyCode == Enum.KeyCode.ButtonL1 then
			cycle(-1)
		end
	end)

	-- Keep every wheel step, including fast bursts. paint() retargets active tweens.
	UserInputService.InputChanged:Connect(function(input, processed)
		if
			processed
			or not screen.Enabled
			or input.UserInputType ~= Enum.UserInputType.MouseWheel
		then
			return
		end
		local delta = input.Position.Z
		if delta ~= 0 then
			cycle(-math.sign(delta) * math.max(1, math.round(math.abs(delta))))
		end
	end)

	InventoryController.select(1)
	if player.Character then
		watchCharacter(player.Character)
	end
	player.CharacterAdded:Connect(watchCharacter)
end

return InventoryController
