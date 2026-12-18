--!strict
local TweenService = game:GetService("TweenService")

local Reticle = {}
local RADIUS = 60
local HALF_SWEEP = 360 * 0.6 / 2
local RISE = math.round(-RADIUS * math.cos(math.rad(HALF_SWEEP)))
local LIGHT = Color3.fromRGB(235, 232, 218)
local LOW = Color3.fromRGB(191, 144, 34)
local EMPTY = Color3.fromRGB(44, 41, 37)
local FADE = TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

export type Hud = {
	screen: ScreenGui,
	set: (self: Hud, fraction: number, exhausted: boolean) -> (),
}

function Reticle.new(parent: Instance): Hud
	local screen = Instance.new("ScreenGui")
	screen.Name = "SurvivorReticle"
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.None
	screen.Enabled = false

	local dot = Instance.new("Frame")
	dot.Name = "Aim"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(6, 6)
	dot.BackgroundColor3 = Color3.new(1, 1, 1)
	dot.BorderSizePixel = 0
	Instance.new("UICorner").Parent = dot
	local outline = Instance.new("UIStroke")
	outline.Transparency = 0.25
	outline.Thickness = 1.25
	outline.Parent = dot
	dot.Parent = screen

	-- Clip a pair of smooth circular strokes at the centre and above the arc.
	-- Each rotating gradient reveals up to 108 degrees of its half.
	local function half(left: boolean)
		local clip = Instance.new("Frame")
		clip.Name = if left then "LeftArc" else "RightArc"
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Size = UDim2.fromOffset(RADIUS + 4, RADIUS + 4 + RISE)
		clip.Position = UDim2.new(0.5, if left then -RADIUS - 4 else 0, 0.5, -RISE)
		clip.Parent = screen

		local function ring(name: string)
			local circle = Instance.new("Frame")
			circle.Name = name
			circle.AnchorPoint = Vector2.new(0.5, 0.5)
			circle.Position = UDim2.new(if left then 1 else 0, 0, 0, RISE)
			circle.Size = UDim2.fromOffset(2 * RADIUS - 3, 2 * RADIUS - 3)
			circle.BackgroundTransparency = 1
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.5, 0)
			corner.Parent = circle
			local stroke = Instance.new("UIStroke")
			stroke.Thickness = 3
			stroke.Parent = circle
			circle.Parent = clip
			return stroke
		end

		local track = ring("Track")
		track.Transparency = 0.45
		local fill = ring("Fill")
		fill.Transparency = 0.09
		local mask = Instance.new("UIGradient")
		mask.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.496, 1),
			NumberSequenceKeypoint.new(0.504, 0),
			NumberSequenceKeypoint.new(1, 0),
		})
		mask.Parent = fill

		return function(amount: number, color: Color3, background: Color3)
			track.Color = background
			fill.Color = color
			fill.Enabled = amount > 0
			mask.Enabled = amount < 1
			mask.Rotation = 180 + HALF_SWEEP * (if left then 1 - amount else -amount)
		end
	end
	local left, right = half(true), half(false)

	local level = Instance.new("NumberValue")
	level.Name = "StaminaFraction"
	level.Parent = screen
	local exhausted = false
	local target = -1
	local function draw(value: number)
		local warning = if exhausted then 1 else math.clamp((0.3 - value) / 0.1, 0, 1)
		local color = LIGHT:Lerp(LOW, warning)
		local track = EMPTY:Lerp(LOW, warning * 0.45)
		left(math.min(1, value * 2), color, track)
		right(math.max(0, value * 2 - 1), color, track)
	end
	level.Changed:Connect(draw)
	screen.Parent = parent

	local function set(self: Hud, fraction: number, depleted: boolean)
		local value = math.clamp(fraction, 0, 1)
		local changed = exhausted ~= depleted
		exhausted = depleted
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
