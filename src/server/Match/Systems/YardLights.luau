--!strict
local Lighting = game:GetService("Lighting")
local YardLights = {}

function YardLights.start()
	local yard = workspace:FindFirstChild("RadioYard")
	if not yard then
		return
	end
	local function update()
		local hour = Lighting.ClockTime
		local night = (hour >= 18 or hour < 6) and not workspace:GetAttribute("NightEnded")
		for _, lamp in yard:GetChildren() do
			if lamp.Name == "YardLamp" then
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
