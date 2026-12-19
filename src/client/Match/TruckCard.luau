--!strict
local TweenService = game:GetService("TweenService")
local renderIcon = require(script.Parent.ItemIcon)
local cream = Color3.fromRGB(247, 239, 218)
local sand = Color3.fromRGB(228, 188, 129)
local parts = {
	{ "CarBattery", "Аккумулятор" },
	{ "DriveBelt", "Приводной ремень" },
	{ "SparkPlug", "Свеча зажигания" },
	{ "OilCap", "Моторное масло" },
	{ "FrontLeft", "Переднее колесо" },
	{ "RearRight", "Заднее колесо" },
	{ "SteeringWheel", "Руль" },
	{ "IgnitionKey", "Ключ зажигания" },
	{ "FuelCan", "Канистра" },
}

local function paper(gui: ScreenGui, name: string, height: number)
	local sheet = Instance.new("ImageLabel")
	sheet.Name = name
	sheet.Image = "rbxassetid://105813174784383"
	sheet.BackgroundColor3 = Color3.fromRGB(29, 24, 22)
	sheet.BackgroundTransparency = 0.14
	sheet.ImageTransparency = 0.23
	sheet.BorderSizePixel = 0
	sheet.AnchorPoint = Vector2.new(1, 0)
	sheet.Size = UDim2.fromOffset(322, height)
	sheet.Rotation = -2.5
	sheet.Visible = false
	sheet.Parent = gui
	local edge = Instance.new("UIStroke")
	edge.Color = Color3.fromRGB(148, 106, 68)
	edge.Thickness = 2
	edge.Parent = sheet
	local scale = Instance.new("UIScale")
	scale.Parent = sheet
	return sheet, scale
end

local function ink(
	parent: Instance,
	text: string,
	x: number,
	y: number,
	w: number,
	h: number,
	size: number
)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = UDim2.fromOffset(x, y)
	t.Size = UDim2.fromOffset(w, h)
	t.Font = Enum.Font.AmaticSC
	t.TextSize = size
	t.TextColor3 = cream
	t.TextStrokeColor3 = cream
	t.TextStrokeTransparency = 0.68
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.Text = text
	t.Parent = parent
	return t
end

local function mark(parent: Instance, y: number, done: boolean)
	local group = Instance.new("Frame")
	group.BackgroundTransparency = 1
	group.Position = UDim2.fromOffset(283, y)
	group.Size = UDim2.fromOffset(28, 28)
	group.Parent = parent
	local function stroke(x: number, h: number, length: number, angle: number)
		local brush = Instance.new("Frame")
		brush.BorderSizePixel = 0
		brush.BackgroundColor3 = if done
			then Color3.fromRGB(163, 210, 142)
			else Color3.fromRGB(227, 123, 96)
		brush.AnchorPoint = Vector2.one / 2
		brush.Position = UDim2.fromOffset(x, h)
		brush.Size = UDim2.fromOffset(length, 3)
		brush.Rotation = angle
		brush.Parent = group
		local tip = Instance.new("UICorner")
		tip.CornerRadius = UDim.new(1, 0)
		tip.Parent = brush
	end
	if done then
		stroke(6, 17, 12, 52)
		stroke(17, 12, 25, -55)
	else
		stroke(13, 14, 25, 50)
		stroke(13, 14, 26, -44)
	end
	return group
end

return function(gui: ScreenGui)
	local card, small = paper(gui, "TruckSummary", 132)
	local list, large = paper(gui, "TruckParts", 548)
	ink(card, "МАШИНА ДЛЯ ПОБЕГА", 18, 6, 290, 48, 40)
	local count = ink(card, "", 19, 51, 282, 36, 29)
	local prompt = ink(card, "Нажмите R, чтобы узнать", 12, 91, 292, 32, 25)
	prompt.TextXAlignment = Enum.TextXAlignment.Right
	prompt.TextColor3 = sand
	ink(list, "МАШИНА ДЛЯ ПОБЕГА", 17, 5, 232, 48, 34)
	local tally = ink(list, "", 244, 5, 61, 48, 32)
	tally.TextXAlignment = Enum.TextXAlignment.Right
	tally.TextColor3 = sand
	local close = ink(list, "R  ·  Свернуть", 16, 507, 286, 32, 25)
	close.TextXAlignment = Enum.TextXAlignment.Right
	close.TextColor3 = sand
	local rows = {}
	local function build(body: Instance)
		local icons = game.ReplicatedStorage:FindFirstChild("TruckIcons")
		if not icons then
			return
		end
		for i, part in parts do
			local mount = body:FindFirstChild("Mount_" .. part[1])
			if not mount then
				continue
			end
			local y = 55 + (i - 1) * 50
			local row = rows[i]
			if not row then
				local icon = Instance.new("ViewportFrame")
				icon.BackgroundTransparency = 1
				icon.Position = UDim2.fromOffset(12, y)
				icon.Size = UDim2.fromOffset(48, 48)
				icon.Ambient = Color3.fromRGB(225, 221, 215)
				icon.LightColor = Color3.fromRGB(65, 62, 58)
				icon.Parent = list
				local title = ink(list, part[2], 70, y, 206, 48, 29)
				title.Rotation = if i % 2 == 0 then 0.7 else -0.6
				row = {
					icon = icon,
					yes = mark(list, y + 10, true),
					no = mark(list, y + 10, false),
					title = title,
				}
				rows[i] = row
			end
			if not row.icon.Visible or not row.icon.CurrentCamera then
				renderIcon(
					row.icon,
					icons:FindFirstChild(mount:GetAttribute("RepairItem")) :: Model?
				)
			end
			local done = mount:GetAttribute("Installed") == true
			row.yes.Visible = done
			row.no.Visible = not done
		end
	end

	local target: Instance? = nil
	local expanded = false
	local last = -1
	local function show(open: boolean)
		expanded = open
		card.Visible = target ~= nil and not open
		list.Visible = open
		if open then
			last = -1
			list.Position = UDim2.new(1, 360, 0.14, 0)
			TweenService:Create(
				list,
				TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
				{ Position = UDim2.new(1, -32, 0.14, 0) }
			):Play()
		end
	end
	local function update(car: Instance?)
		if target ~= car then
			target = car
			last = -1
			show(false)
		end
		if not car then
			return
		end
		local size = gui.AbsoluteSize
		small.Scale = math.min(1, size.X / 950, size.Y / 560)
		large.Scale = math.min(small.Scale, size.Y / 690)
		card.Position = UDim2.new(1, -29, 0.21, 0)
		local n = car:GetAttribute("InstalledCount") or 0
		if n ~= last then
			count.Text = "Установлено деталей: " .. n .. " из 9"
			tally.Text = n .. "/9"
			if expanded then
				build(car.Body_Node.Body)
			end
			last = n
		end
	end
	local function toggle()
		if target then
			show(not expanded)
		end
	end
	return update, toggle
end
