--!strict
-- Reveal each half of a circular stroke with a rotating gradient.
return function(screen: Instance, radius: number, sweep: number, thickness: number?)
	local width = thickness or 3
	local rise = if sweep == 180
		then radius + 4
		else math.round(-radius * math.cos(math.rad(sweep)))
	local function half(left: boolean)
		local clip = Instance.new("Frame")
		clip.Name = if left then "LeftArc" else "RightArc"
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Size = UDim2.fromOffset(radius + 4, radius + 4 + rise)
		clip.Position = UDim2.new(0.5, if left then -radius - 4 else 0, 0.5, -rise)
		clip.Parent = screen

		local circle = Instance.new("Frame")
		circle.Name = "Fill"
		circle.AnchorPoint = Vector2.new(0.5, 0.5)
		circle.Position = UDim2.new(if left then 1 else 0, 0, 0, rise)
		circle.Size = UDim2.fromOffset(2 * radius - width, 2 * radius - width)
		circle.BackgroundTransparency = 1
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = circle
		local fill = Instance.new("UIStroke")
		fill.Thickness = width
		fill.Transparency = 1
		fill.Parent = circle
		circle.Parent = clip
		local mask = Instance.new("UIGradient")
		mask.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.496, 1),
			NumberSequenceKeypoint.new(0.504, 0),
			NumberSequenceKeypoint.new(1, 0),
		})
		mask.Parent = fill

		return function(amount: number, color: Color3, opacity: number)
			fill.Transparency = 1 - opacity
			fill.Color = color
			fill.Enabled = amount > 0
			mask.Enabled = amount < 1
			mask.Rotation = 180 + sweep * (if left then 1 - amount else -amount)
		end
	end

	local left, right = half(true), half(false)
	return function(value: number, color: Color3, alpha: number)
		left(math.min(1, value * 2), color, alpha)
		right(math.max(0, value * 2 - 1), color, alpha)
	end
end
