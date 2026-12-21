--!strict
local Rules =
	{ Hold = 2, Transmission = 3, Reach = 7, MinY = Vector3.new(0, math.sin(math.rad(50)), 0).Y }

function Rules.onDeck(position: Vector3): boolean
	local deck = workspace:GetAttribute("RescueDeck")
	if typeof(deck) ~= "CFrame" then
		return false
	end
	local p = deck:PointToObjectSpace(position)
	return math.abs(p.X) <= 5.9 and math.abs(p.Z) <= 5.9 and p.Y > 0.5 and p.Y < 8
end

return Rules
