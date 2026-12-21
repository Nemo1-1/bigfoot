--!strict
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local YardLights = {}

function YardLights.start()
	local function update()
		local hour = Lighting.ClockTime
		local night = (hour >= 18 or hour < 6) and not workspace:GetAttribute("NightEnded")
		for _, lamp in CollectionService:GetTagged("RadioYardLamp") do
			if lamp:IsDescendantOf(workspace) then
				local glass = lamp.Glass
				glass.Material = if night then Enum.Material.Neon else Enum.Material.Plastic
				glass.Color = if night
					then Color3.fromRGB(255, 223, 181)
					else Color3.fromRGB(127, 137, 146)
				glass.Bulb.WarmLight.Enabled = night
			end
		end
	end
	Lighting:GetPropertyChangedSignal("ClockTime"):Connect(update)
	workspace:GetAttributeChangedSignal("NightEnded"):Connect(update)
	update()
end

return YardLights
