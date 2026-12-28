--!strict
-- Studio shooting range, facing the revolver and shotgun on the showcase.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local function readout(root: BasePart, humanoid: Humanoid)
	local board = Instance.new("BillboardGui")
	board.Name = "Damage"
	board.Size = UDim2.fromOffset(220, 62)
	board.StudsOffsetWorldSpace = Vector3.new(0, 5.5, 0)
	board.MaxDistance = 95
	board.LightInfluence = 0
	board.Parent = root

	local label = Instance.new("TextLabel")
	label.Name = "Readout"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.PermanentMarker
	label.TextSize = 21
	label.TextColor3 = Color3.fromRGB(250, 228, 188)
	label.TextStrokeTransparency = 0.1
	label.RichText = true
	label.Text = `{humanoid.Health} / {humanoid.MaxHealth} HP`
	label.Parent = board

	local previous = humanoid.Health
	local lastHit = -math.huge
	local damage = 0
	humanoid.HealthChanged:Connect(function(health)
		local now = os.clock()
		-- Pellets from a single volley arrive together.
		if now - lastHit > 0.12 then
			damage = 0
		end
		damage += math.max(previous - health, 0)
		previous, lastHit = health, now
		local hit = if damage > 0 then `<font color="#FF986B">-{damage}</font>\n` else ""
		label.Text = `{hit}{health} / {humanoid.MaxHealth} HP`
		if health <= 0 then
			task.delay(3, function()
				if humanoid.Parent then
					humanoid.Health = humanoid.MaxHealth
				end
			end)
		end
	end)
end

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
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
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
	readout(root, humanoid)
	dummy.Parent = display
	return dummy
end
