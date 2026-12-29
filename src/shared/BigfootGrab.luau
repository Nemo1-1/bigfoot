--!strict
-- The procedural right arm and the server-held survivor follow the same clock.
local Grab = {
	COOLDOWN = 20,
	INTERVAL = 1.5,
	DAMAGE = 20,
	BREAK_DAMAGE = 100,
	REAR_REACH = 6,
	CLOSE_REACH = 3.6,
}

function Grab.lift(elapsed: number): number
	local t = math.max(0, elapsed) % Grab.INTERVAL
	if t < 1.12 then
		local a = math.clamp((t - 0.10) / 0.87, 0, 1)
		return a * a * (3 - 2 * a)
	end
	-- Accelerate into the impact, then let the weight settle before lifting.
	local a = (t - 1.12) / (Grab.INTERVAL - 1.12)
	return 1 - a * a * a
end

function Grab.hand(elapsed: number): Vector3
	local lift = Grab.lift(elapsed)
	return Vector3.new(1.55 + 0.3 * lift, -2.8 + 4.85 * lift, -2.95 + 0.25 * lift)
end

-- Rotate onto the back during the descent. The grip stays on the upper torso.
function Grab.victim(elapsed: number): CFrame
	local lift = Grab.lift(elapsed)
	return CFrame.new(Grab.hand(elapsed))
		* CFrame.Angles(math.rad(90 - 82 * lift), 0, 0)
		* CFrame.new(0, -0.65, 0.85)
end

return table.freeze(Grab)
