--!strict
-- Distances are measured along the centreline, from the garage to the tunnel.
local Route = { hit = 2.35, breach = 8.0, finish = 13.2 }
local V = Vector3.new
local turn = 22
local arc = turn * math.pi / 2
-- time, distance, speed. Brief speed ramp across the impact.
local knots = {
	{ 0, 0, 0 },
	{ 1, 0, 0 },
	{ 2.05, 12, 22 },
	{ 2.35, 16, 7 },
	{ 2.78, 19.4, 11 },
	{ 3.1, 24, 19 },
	{ 4.8, 58, 25 },
	{ 6.5, 116, 43 },
	{ 8, 186.8, 50 },
	{ 9.05, 239, 49 },
}
function Route.distance(t: number)
	for i = 2, #knots do
		local l, r = knots[i - 1], knots[i]
		if t <= r[1] then
			local dt = r[1] - l[1]
			local u = math.clamp((t - l[1]) / dt, 0, 1)
			return l[2]
				+ (r[2] - l[2]) * u * u * (3 - 2 * u)
				+ dt * u * (1 - u) * ((1 - u) * l[3] - u * r[3])
		end
	end
	return 239
end

function Route.path(origin: Vector3, gate: Vector3)
	local straight = gate.Z - origin.Z - turn
	local function position(s: number)
		local angle = math.clamp((s - straight) / turn, 0, math.pi / 2)
		local x = origin.X + turn * (1 - math.cos(angle)) + math.max(0, s - straight - arc)
		local z = origin.Z + math.min(s, straight) + turn * math.sin(angle)
		-- Crown of the dirt road, then the raised concrete apron.
		local grade = math.clamp((x - origin.X) / (gate.X - 11 - origin.X), 0, 1)
		local rise = (gate.Y + 4.85 - origin.Y) * grade ^ 1.62
		local dip = -0.8 * math.exp(-((z - 464) / 6) ^ 2)
		local lip = 0.6 * math.exp(-((x - gate.X + 11) / 6) ^ 2)
		return V(x, origin.Y + dip + rise + lip, z)
	end
	return function(s: number)
		local front, back = position(s + 6.5), position(s - 6.5)
		return CFrame.lookAlong((front + back) / 2, front - back)
	end
end
return Route
