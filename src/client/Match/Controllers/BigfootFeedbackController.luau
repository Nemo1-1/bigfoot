--!strict
-- The practice target and player-controlled Bigfoot share the same feedback.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local TAG = "BigfootTarget"
local DAMAGE_RANGE = 400
local FOCUS_RANGE = 20
local watches: { [Instance]: RBXScriptConnection } = {}

local function points(value: number): string
	return tostring(math.round(value * 10) / 10)
end

local function label(parent: Instance, size: number): TextLabel
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.PermanentMarker
	text.TextSize = size
	text.TextColor3 = Color3.fromRGB(255, 232, 199)
	text.TextStrokeColor3 = Color3.fromRGB(35, 13, 9)
	text.TextStrokeTransparency = 0.1
	text.Text = ""
	text.Parent = parent
	return text
end

local function pop(head: BasePart, side: number): TextLabel
	local board = Instance.new("BillboardGui")
	board.Name = "HitDamage"
	board.Size = UDim2.fromOffset(160, 65)
	board.StudsOffsetWorldSpace = Vector3.new(0, 1, 0)
	board.SizeOffset = Vector2.new(side * 0.33, 0)
	board.MaxDistance = DAMAGE_RANGE
	board.LightInfluence = 0
	board.Parent = head

	local text = label(board, 17)
	text.TextColor3 = Color3.fromRGB(255, 153, 88)
	TweenService
		:Create(board, TweenInfo.new(0.52, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			StudsOffsetWorldSpace = Vector3.new(0, 2.55, 0),
		})
		:Play()
	TweenService
		:Create(text, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			TextSize = 34,
		})
		:Play()
	local fade = TweenService:Create(
		text,
		TweenInfo.new(0.23, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 1),
		{
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}
	)
	fade.Completed:Once(function()
		board:Destroy()
	end)
	fade:Play()
	return text
end

local function watch(humanoid: Instance)
	if not humanoid:IsA("Humanoid") or watches[humanoid] then
		return
	end
	local previous = humanoid.Health
	local last = -math.huge
	local side, damage = 0, 0
	local numberLabel: TextLabel? = nil
	watches[humanoid] = humanoid.HealthChanged:Connect(function(health)
		local lost = previous - health
		previous = health
		local model = humanoid.Parent
		if lost <= 0 or not model or model == player.Character then
			return
		end
		local head = model:FindFirstChild("Hitbox_Head")
		if not head or not head:IsA("BasePart") then
			return
		end
		-- Replication can split one shotgun volley across several health updates.
		local now = os.clock()
		if not numberLabel or not numberLabel.Parent or now - last > 0.12 then
			side = if now - last > 1.23 then 0 elseif side > 0 then -1 else 1
			numberLabel = pop(head, side)
			damage = 0
		end
		last = now
		damage += lost
		numberLabel.Text = points(damage)
	end)
end

local params = RaycastParams.new()
params.IgnoreWater = true

local function lookingAt(): Humanoid?
	local camera, character = workspace.CurrentCamera, player.Character
	if
		not camera
		or not character
		or player:GetAttribute("InCutscene")
		or player:GetAttribute("Escaped")
	then
		return nil
	end
	params.FilterDescendantsInstances = { character, camera }
	local hit = workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * FOCUS_RANGE, params)
	local model = hit and hit.Instance:FindFirstAncestorOfClass("Model")
	local target = model and model:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local targetRoot = model and model:FindFirstChild("HumanoidRootPart")
	if not target or not target:HasTag(TAG) or target.Health <= 0 then
		return nil
	end
	if not root or not root:IsA("BasePart") or not targetRoot or not targetRoot:IsA("BasePart") then
		return nil
	end
	return if (root.Position - targetRoot.Position).Magnitude <= FOCUS_RANGE then target else nil
end

local function focusBar()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BigfootFocus"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local group = Instance.new("Frame")
	group.Name = "Health"
	group.BackgroundTransparency = 1
	group.Size = UDim2.fromOffset(164, 58)
	group.AnchorPoint = Vector2.new(0, 0.5)
	group.Position = UDim2.new(0, 20, 0.5, 0)
	group.Parent = gui

	local title = label(group, 19)
	title.Text = "BIGFOOT"
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Size = UDim2.new(1, -8, 0, 24)
	title.Position = UDim2.fromOffset(4, 0)

	local track = Instance.new("Frame")
	track.BackgroundColor3 = Color3.fromRGB(54, 25, 21)
	track.BorderColor3 = Color3.fromRGB(24, 13, 11)
	track.Size = UDim2.new(1, -8, 0, 5)
	track.Position = UDim2.fromOffset(4, 27)
	track.Parent = group
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = Color3.fromRGB(219, 67, 42)
	fill.BorderSizePixel = 0
	fill.Parent = track

	local count = label(group, 16)
	count.Font = Enum.Font.Oswald
	count.TextXAlignment = Enum.TextXAlignment.Left
	count.Position = UDim2.fromOffset(4, 34)
	count.Size = UDim2.new(1, -8, 0, 20)

	RunService:BindToRenderStep("BigfootFocus", Enum.RenderPriority.Last.Value, function()
		local target = lookingAt()
		if target then
			local hp, maxHp = target.Health, target.MaxHealth
			count.Text = `{points(hp)} / {points(maxHp)} HP`
			fill.Size = UDim2.fromScale(math.clamp(hp / math.max(maxHp, 1), 0, 1), 1)
		end
		gui.Enabled = target ~= nil
	end)
end

return {
	start = function()
		CollectionService:GetInstanceAddedSignal(TAG):Connect(watch)
		CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
			if watches[instance] then
				watches[instance]:Disconnect()
				watches[instance] = nil
			end
		end)
		for _, instance in CollectionService:GetTagged(TAG) do
			watch(instance)
		end
		focusBar()
	end,
}
