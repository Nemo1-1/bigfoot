--!strict
-- Server-side aiming at Bigfoot. Survivors are never targets and never block a line, so there is
-- no friendly fire and shots pass through teammates.

local Players = game:GetService("Players")

local BigfootHitboxSystem = require(script.Parent.Parent.Systems.BigfootHitboxSystem)
local BigfootStatusSystem = require(script.Parent.Parent.Systems.BigfootStatusSystem)

local Targeting = {}

-- Solid world only: characters, pickups and decoration without collision are ignored.
function Targeting.wall(origin: Vector3, ray: Vector3): RaycastResult?
	local characters: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(characters, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = characters
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return workspace:Raycast(origin, ray, params)
end

export type Hit = { character: Model, part: string, distance: number, position: Vector3 }

-- The first Bigfoot on a line, unless a wall is closer.
function Targeting.line(
	origin: Vector3,
	direction: Vector3,
	length: number,
	renderTime: number?
): (Hit?, RaycastResult?)
	local wall = Targeting.wall(origin, direction * length)
	local reach = if wall then wall.Distance else length
	local best: Hit? = nil
	for _, character in BigfootStatusSystem.targets() do
		local part, distance =
			BigfootHitboxSystem.raycast(character, origin, direction, reach, renderTime)
		if part and (not best or distance < best.distance) then
			best = {
				character = character,
				part = part,
				distance = distance,
				position = origin + direction * distance,
			}
		end
	end
	return best, wall
end

-- The nearest Bigfoot whose head or body is inside a cone and in clear view.
function Targeting.cone(
	origin: Vector3,
	direction: Vector3,
	range: number,
	halfAngle: number,
	renderTime: number?
): Hit?
	local best: Hit? = nil
	for _, character in BigfootStatusSystem.targets() do
		local root = BigfootHitboxSystem.rootAt(character, renderTime)
		if not root then
			continue
		end
		local crouching = character:GetAttribute("Crouching") == true
		local points = {
			Head = root
				* (if crouching then Vector3.new(0.2, -0.7, -3.3) else Vector3.new(0, 3.6, -1)),
			Body = root.Position,
		}
		for name, point in points do
			local delta = point - origin
			local distance = delta.Magnitude
			-- A big target close up fills the view: allow for about a stud and a half of its width.
			local limit = halfAngle + math.deg(math.atan2(1.5, distance))
			local angle = math.deg(math.acos(math.clamp(delta.Unit:Dot(direction), -1, 1)))
			if
				distance > 0.01
				and distance <= range
				and angle <= limit
				and (not best or distance < best.distance)
				and not Targeting.wall(origin, delta)
			then
				best = { character = character, part = name, distance = distance, position = point }
			end
		end
	end
	return best
end

return Targeting
