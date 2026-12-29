--!strict
-- X: plant the left foot, load the right leg, drive through a left-handed sweep.
local Dash = {
	COST = 30,
	DAMAGE = 30,
	COOLDOWN = 8,
	DISTANCE = 12,
	WINDUP = 0.34,
	TRAVEL = 0.4,
	RECOVERY = 0.32,
}

-- The hit window follows the wrist, relative to the HumanoidRootPart.
function Dash.sweep(flight: number): number
	local t = math.clamp((flight - 0.14) / 0.78, 0, 1)
	return t * t * (3 - 2 * t)
end

function Dash.hand(flight: number): Vector3
	local t = Dash.sweep(flight)
	local arc = (t - 0.5) * math.rad(135)
	return Vector3.new(-0.45 + 3.55 * math.sin(arc), 0.85 - 1.2 * t, -0.85 - 3.35 * math.cos(arc))
end

return table.freeze(Dash)
