--!strict
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local player = game:GetService("Players").LocalPlayer
local Flare = {}
local red = Color3.fromRGB(255, 18, 8)
local gold = Color3.fromRGB(255, 199, 92)
local white = Color3.fromRGB(255, 250, 219)
local held: Instance? = nil
local model: Model? = nil
local kicked = -100
local muzzle: Vector3? = nil

local function part(parent: Instance, name: string, size: Vector3, color: Color3)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanQuery = false
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.Color = color
	p.Parent = parent
	return p
end

function Flare.equip(item: Instance?)
	if held == item then
		return
	end
	held = item
	if not item or not item:IsA("Model") then
		return
	end
	if model then
		model:Destroy()
	end
	local gun = item:Clone()
	gun.Name = "SignalPistol"
	for _, p in gun:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanQuery = false
			p.CanCollide = false
			p.CanTouch = false
			p.CastShadow = false
			p.Transparency = 0
		end
	end
	gun:ScaleTo(gun:GetScale() * 1.24)
	gun:PivotTo(CFrame.identity)
	local glove = part(gun, "Glove", Vector3.new(0.31, 0.32, 0.31), Color3.fromRGB(55, 48, 42))
	glove.CFrame = CFrame.new(0.39, -0.21, 0)
	local cuff = part(gun, "Sleeve", Vector3.new(0.88, 0.35, 0.36), Color3.fromRGB(56, 65, 57))
	cuff.CFrame = CFrame.new(0.86, -0.41, 0) * CFrame.Angles(0, 0, -0.4)
	-- The imported muzzle points along +X. Keep the wrist frame independent of the mesh.
	local barrel = gun:FindFirstChild("FlareGun_1", true) :: BasePart
	gun.PrimaryPart = nil
	gun.WorldPivot = CFrame.identity
	barrel.CFrame = CFrame.Angles(0, math.pi, 0)
	for i = 1, 3 do
		local finger = part(gun, "Grip", Vector3.new(0.18, 0.078, 0.30), Color3.fromRGB(68, 59, 53))
		finger.CFrame = CFrame.new(0.265, -0.09 - i * 0.079, 0)
	end
	gun.Parent = workspace.CurrentCamera
	model = gun
end

RunService:BindToRenderStep("RescuePistol", Enum.RenderPriority.Camera.Value + 5, function()
	local camera = workspace.CurrentCamera
	if not model or not camera then
		return
	end
	local t = os.clock() - kicked
	if not held and t > 0.52 then
		model:Destroy()
		model = nil
		muzzle = nil
		return
	end
	local kick = math.exp(-9 * t) * math.sin(math.min(t * 31, math.pi / 2))
	local drop = if held then 0 else math.max(0, t - 0.22) ^ 2 * 11
	local cf = camera.CFrame
		* CFrame.new(0.42, -0.38 - drop, -1.23 + 0.17 * kick)
		* CFrame.Angles(0.07 + 0.38 * kick, 0.155, -0.04 - 0.09 * kick)
		* CFrame.Angles(0, -math.pi / 2, 0)
	model:PivotTo(cf)
	muzzle = cf:PointToWorldSpace(Vector3.new(-0.59, 0.235, 0))
end)

local function emitter(p: BasePart, smoke: boolean)
	local fx = Instance.new("ParticleEmitter")
	fx.Texture = if smoke
		then "rbxasset://textures/particles/smoke_main.dds"
		else "rbxasset://textures/particles/sparkles_main.dds"
	fx.LightEmission = if smoke then 0.12 else 1
	fx.LightInfluence = if smoke then 0.5 else 0
	fx.Rate = if smoke then 32 else 58
	fx.Lifetime = if smoke then NumberRange.new(1.4, 2.7) else NumberRange.new(0.23, 0.64)
	fx.Speed = if smoke then NumberRange.new(0.4, 1.8) else NumberRange.new(2, 9)
	fx.SpreadAngle = Vector2.new(180, 180)
	fx.Acceleration = if smoke then Vector3.new(2, 2, 0) else Vector3.new(1, -26, 0)
	fx.Rotation = NumberRange.new(-180, 180)
	fx.RotSpeed = NumberRange.new(-65, 65)
	fx.Color = if smoke
		then ColorSequence.new(Color3.fromRGB(246, 163, 133), Color3.fromRGB(137, 142, 151))
		else ColorSequence.new(white, red)
	fx.Size = if smoke then NumberSequence.new(0.65, 5.8) else NumberSequence.new(0.52, 0.02)
	fx.Transparency = if smoke then NumberSequence.new(0.66, 1) else NumberSequence.new(0, 1)
	fx.Parent = p
	return fx
end

function Flare.launch(shooter: Player, origin: Vector3, direction: Vector3, at: number)
	local localShot = shooter == player
	if localShot then
		kicked = os.clock()
	end
	local launch = if localShot and muzzle then muzzle else origin
	local flash = part(workspace, "MuzzleFlash", Vector3.one * 0.18, white)
	flash.Position = launch
	flash.Shape = Enum.PartType.Ball
	flash.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Range = 19
	light.Color = gold
	light.Brightness = 5
	light.Parent = flash
	local burst = emitter(flash, false)
	burst.Enabled = false
	burst.Speed = NumberRange.new(6, 20)
	burst:Emit(26)
	local puff = emitter(flash, true)
	puff.Enabled = false
	puff.Size = NumberSequence.new(0.12, 1.25)
	puff:Emit(3)
	Debris:AddItem(flash, 3)
	local core = part(workspace, "RescueFlare", Vector3.one * 0.35, white)
	core.Position = launch
	core.Shape = Enum.PartType.Ball
	core.Material = Enum.Material.Neon
	local glow = light:Clone()
	glow.Range = 35
	glow.Color = red
	glow.Parent = core
	local halo = Instance.new("BillboardGui")
	halo.Name = "Corona"
	halo.LightInfluence = 0
	halo.Parent = core
	-- Layered falloff stays visible against fog without relying on an external sprite.
	for i = 1, 28 do
		local f = i / 28
		local radius = (1 - f) ^ 2 + 0.027
		local disk = Instance.new("Frame")
		disk.BorderSizePixel = 0
		disk.BackgroundTransparency = 1 - (0.012 + 0.125 * f ^ 2)
		disk.BackgroundColor3 = if i < 23 then red elseif i < 27 then gold else white
		disk.AnchorPoint = Vector2.one / 2
		disk.Position = UDim2.fromScale(0.5, 0.5)
		disk.Size = UDim2.fromScale(radius, radius)
		disk.ZIndex = i
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = disk
		disk.Parent = halo
	end
	local smoke = emitter(core, true)
	smoke.Enabled = false
	local sparks = emitter(core, false)
	local trail = Instance.new("Trail")
	local function edge(x: number)
		local a = Instance.new("Attachment")
		a.Position = Vector3.new(x, 0, 0)
		a.Parent = core
		return a
	end
	trail.Attachment0 = edge(-0.19)
	trail.Attachment1 = edge(0.19)
	trail.FaceCamera = true
	trail.LightEmission = 1
	trail.Lifetime = 0.38
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, white),
		ColorSequenceKeypoint.new(0.18, gold),
		ColorSequenceKeypoint.new(1, red),
	})
	trail.Transparency = NumberSequence.new(0, 1)
	trail.Parent = core
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.max(0, workspace:GetServerTimeNow() - at)
		if t >= 7 then
			connection:Disconnect()
			smoke.Enabled = false
			sparks.Enabled = false
			trail.Enabled = false
			core.Transparency = 1
			glow.Enabled = false
			halo.Enabled = false
			Debris:AddItem(core, 3)
			return
		end
		if flash.Parent then
			light.Brightness = 5 * math.max(0, 1 - t * 7)
			flash.Transparency = math.min(1, t * 11)
		end
		-- Rapid launch, then drift down under the flare's parachute.
		local rise = math.min(t, 2)
		local drift = math.max(0, t - 2)
		local travel = rise * (1 - rise / 4)
		smoke.Enabled = t > 0.09
		local wind = rise * rise * (3 - rise) * 0.25
		core.Position = launch:Lerp(origin, math.min(1, t * 6))
			+ direction * 104 * travel
			+ Vector3.new(9 * wind + 3.3 * drift, -5 * drift, 4 * wind + 1.4 * drift)
		local strength = math.clamp((7 - t) * 1.25, 0, 1) * (0.92 + 0.08 * math.sin(t * 42))
		glow.Brightness = 4 * strength
		local span = (math.min(1, t * 3) * 24 + 1) * strength
		halo.Size = UDim2.fromScale(span, span)
		core.Size = Vector3.one * math.max(0.01, math.min(0.65, 0.12 + t) * strength)
	end)
end
return Flare
