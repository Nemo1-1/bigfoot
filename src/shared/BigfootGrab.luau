--!strict
-- The procedural right arm and the server-held survivor follow the same clock.
local Grab = {
	COOLDOWN = 20,
	INTERVAL = 1.5,
	DAMAGE = 20 / 1.3,
	BREAK_DAMAGE = 100,
	ESCAPE = 12,
	PRESS_INTERVAL = 0.085,
	INITIAL = 4,
	REAR_REACH = 6,
	CLOSE_REACH = 3.6,
}

local function ease(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- B_ThrowGround_CamFix: load low, extend overhead, then drive through
-- the ground. Keep a short impact hold before the next lift.
function Grab.lift(elapsed: number): number
	local t = math.max(0, elapsed) % Grab.INTERVAL
	if t < 1.06 then
		return ease((t - 0.12) / 0.89)
	end
	return 1 - ease(((t - 1.06) / 0.44) ^ 1.65)
end

function Grab.hand(elapsed: number): Vector3
	local lift = Grab.lift(elapsed)
	local reach = math.sin(lift * math.pi)
	return Vector3.new(1.7 + 0.4 * lift, -2.9 + 7.35 * lift, -2.9 + 1.25 * lift - 0.8 * reach)
end

function Grab.victim(elapsed: number): CFrame
	local lift = Grab.lift(elapsed)
	-- Palm grips the upper chest. Legs swing away from the attacker.
	return CFrame.new(Grab.hand(elapsed))
		* CFrame.Angles(math.rad(90 - 77 * lift), 0, math.rad(-12 * lift))
		* CFrame.new(0, -0.62, 1.09 - 0.45 * lift)
end

return table.freeze(Grab)
