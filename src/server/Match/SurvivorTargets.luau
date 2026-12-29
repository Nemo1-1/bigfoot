--!strict
-- Common server-side target filter for Bigfoot's abilities.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local SurvivorTargets = {}

function SurvivorTargets.available(player: Player): boolean
	local character = player.Character
	if
		not character
		or not character:IsDescendantOf(workspace)
		or character:GetAttribute("Role") == "Bigfoot"
		or character:GetAttribute("Hidden")
		or character:GetAttribute("Grabbed")
		or player:GetAttribute("TruckSeat")
		or player:GetAttribute("Escaped")
		or player:GetAttribute("InCutscene")
	then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	return humanoid ~= nil
		and humanoid.Health > 0
		and root ~= nil
		and root:IsA("BasePart")
		and not root.Anchored
end

function SurvivorTargets.list(): { Model }
	local targets: { Model } = {}
	for _, player in Players:GetPlayers() do
		if SurvivorTargets.available(player) then
			table.insert(targets, player.Character :: Model)
		end
	end
	if RunService:IsStudio() and workspace:GetAttribute("ItemPlaytest") == true then
		local display = workspace:FindFirstChild("DevTools")
		local dummy = display and display:FindFirstChild("SurvivorDummy")
		if dummy and dummy:IsA("Model") and not dummy:GetAttribute("Grabbed") then
			local humanoid = dummy:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 and dummy:FindFirstChild("HumanoidRootPart") then
				table.insert(targets, dummy)
			end
		end
	end
	return targets
end

return SurvivorTargets
