--!strict
-- Moving parts of an item: the revolver's cylinder, the shotgun's barrels, the BANG gun's fist.
-- offset() returns the extra transform of one mesh in grip space for open = 0..1.
-- Parts a model does not have are simply not asked for, so the unsplit imports work too:
-- there the loose rounds slide out of the closed frame and the shotgun only tips.

local Hinges = {}

local FIST_TRAVEL = 1.5 -- studs at the original size

type Points = { [string]: Vector3 }

local function about(pivot: Vector3, rotation: CFrame): CFrame
	return CFrame.new(pivot) * rotation * CFrame.new(-pivot)
end

function Hinges.offset(
	item: string,
	part: string,
	points: Points,
	open: number,
	hasCylinder: boolean,
	scale: number
): CFrame
	if open <= 0 then
		return CFrame.identity
	end
	if item == "Revolver" and (part == "Revolver_2" or part == "Revolver_3") then
		if hasCylinder and points.Crane then
			return about(points.Crane, CFrame.Angles(0, 0, math.rad(82 * open)))
		elseif part == "Revolver_2" then
			return CFrame.new(0, 0.05 * open * scale, 0.16 * open * scale)
		end
	elseif item == "Shotgun" and part == "Shotgun_2" and points.Hinge then
		return about(points.Hinge, CFrame.Angles(math.rad(-36 * open), 0, 0))
	elseif item == "BangGun" then
		-- The coils spread out between the barrel and the fist.
		local coil = tonumber(part:match("^Coil_(%d)$"))
		if part == "Fist" then
			return CFrame.new(0, 0, -FIST_TRAVEL * open * scale)
		elseif coil then
			return CFrame.new(0, 0, -FIST_TRAVEL * coil / 7 * open * scale)
		end
	end
	return CFrame.identity
end

return Hinges
