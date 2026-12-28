--!strict
-- Studio shooting range, facing the revolver and shotgun on the showcase.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local BigfootHitboxSystem = require(script.Parent.Systems.BigfootHitboxSystem)

return function(): Model?
	local characters = ServerStorage:FindFirstChild("Characters")
	local template = characters and characters:FindFirstChild("Bigfoot")
	local display = workspace:FindFirstChild("DevTools")
	if not display or not template or not template:IsA("Model") then
		return nil
	end
	local dummy = template:Clone()
	dummy.Name = "BigfootDummy"
	dummy:SetAttribute("Role", "Bigfoot")
	local root = dummy:FindFirstChild("HumanoidRootPart") :: BasePart
	local humanoid = dummy:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	humanoid.MaxHealth = Config.Bigfoot.MAX_HEALTH
	humanoid.Health = humanoid.MaxHealth
	-- The shared hitbox raycast handles hits. Solid parts would stop rounds early.
	for _, part in dummy:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
		end
	end
	local box, size = dummy:GetBoundingBox()
	local ground = Vector3.new(64, 0, 1147)
	local target = CFrame.new(ground + Vector3.yAxis * (root.Position.Y - box.Y + size.Y / 2))
	dummy:PivotTo(target * root.CFrame:ToObjectSpace(dummy:GetPivot()))

	local mount = Instance.new("Attachment")
	mount.Position = Vector3.new(0, 4, -5)
	mount.Parent = root
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 226, 187)
	light.Range = 14
	light.Brightness = 2
	light.Parent = mount
	BigfootHitboxSystem.attach(dummy)
	humanoid.HealthChanged:Connect(function(health)
		if health <= 0 then
			task.delay(3, function()
				if humanoid.Parent then
					humanoid.Health = humanoid.MaxHealth
				end
			end)
		end
	end)
	dummy.Parent = display
	return dummy
end
