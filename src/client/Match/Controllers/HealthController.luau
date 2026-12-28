--!strict
local StarterGui = game:GetService("StarterGui")

local HealthController = {}

function HealthController.start()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
end

return HealthController
