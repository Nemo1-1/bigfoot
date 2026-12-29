--!strict
local TweenService = game:GetService("TweenService")

local Reticle = {}
local RADIUS = 60
local HALF_SWEEP = 360 * 0.35 / 2
local arc = require(script.Parent.Parent.Parent.Arc)
local LIGHT = Color3.fromRGB(235, 232, 218)
local LOW = Color3.fromRGB(191, 144, 34)
local SHOW = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local HIDE = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
local FADE = TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

export type Hud = {
	screen: ScreenGui,
	set: (self: Hud, fraction: number, exhausted: boolean) -> (),
}

type Style = {
	name: string,
	light: Color3,
	low: Color3,
	arc: (Instance, number, number) -> (number, Color3, number) -> (),
}

function Reticle.new(parent: Instance, style: Style?): Hud
	local screen = Instance.new("ScreenGui")
	screen.Name = if style then style.name else "SurvivorReticle"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.None
	screen.Enabled = false

	local dot = Instance.new("Frame")
	dot.Name = "Aim"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(4, 4)
	dot.BackgroundColor3 = Color3.new(1, 1, 1)
	dot.BorderSizePixel = 0
	Instance.new("UICorner").Parent = dot
	local outline = Instance.new("UIStroke")
	outline.Transparency = 0.25
	outline.Thickness = 1
	outline.Parent = dot
	dot.Parent = screen

	local drawArc = (if style then style.arc else arc)(screen, RADIUS, HALF_SWEEP)
	local light = if style then style.light else LIGHT
	local low = if style then style.low else LOW
	local level = Instance.new("NumberValue")
	level.Name = "StaminaFraction"
	level.Parent = screen
	local opacity = Instance.new("NumberValue")
	opacity.Name = "ArcOpacity"
	opacity.Parent = screen
	local exhausted = false
	local target = 1
	local function draw(value: number)
		local warning = if exhausted then 1 else math.clamp((0.3 - value) / 0.1, 0, 1)
		local color = light:Lerp(low, warning)
		drawArc(value, color, opacity.Value)
	end
	level.Changed:Connect(draw)
	opacity.Changed:Connect(function()
		draw(level.Value)
	end)
	screen.Parent = parent

	local function set(self: Hud, fraction: number, depleted: boolean)
		local value = math.clamp(fraction, 0, 1)
		local changed = exhausted ~= depleted
		exhausted = depleted
		-- Only change visibility when crossing full stamina, not on every tick.
		local active = value < 1
		if active ~= (target < 1) then
			TweenService
				:Create(opacity, if active then SHOW else HIDE, { Value = if active then 1 else 0 })
				:Play()
		end
		if not self.screen.Enabled then
			level.Value = value
			draw(value)
			self.screen.Enabled = true
		elseif value ~= target then
			TweenService:Create(level, FADE, { Value = value }):Play()
		elseif changed then
			draw(level.Value)
		end
		target = value
	end
	return { screen = screen, set = set }
end

return Reticle
