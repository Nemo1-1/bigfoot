--!strict
-- What items do to the world, drawn on each client: shots, impacts, jets, flashes, smoke, nets.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local Sounds = require(script.Parent.Sounds)

local Effects = {}

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local MAX_SHOTS = 48

type Shot = {
	position: Vector3,
	velocity: Vector3,
	gravity: number,
	left: number,
	drawn: Vector3, -- offset from the true path to the muzzle, fading out
	line: BasePart,
	impact: boolean,
	item: string,
}

local shots: { Shot } = {}
local folder: Folder

local function invisible(size: Vector3, frame: CFrame): Part
	local part = Instance.new("Part")
	part.Name = "ItemEffect"
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	part.CFrame = frame
	part.Parent = folder
	return part
end

type Look = {
	texture: string,
	color: ColorSequence,
	size: NumberSequence,
	fade: NumberSequence,
	life: NumberRange,
	speed: NumberRange,
	spread: number,
	pull: Vector3?,
	drag: number?,
	glow: number?,
	light: number?,
	direction: Enum.NormalId?,
	spin: number?,
}

local function emitter(parent: Instance, look: Look): ParticleEmitter
	local fx = Instance.new("ParticleEmitter")
	fx.Enabled = false
	fx.Texture = look.texture
	fx.Color = look.color
	fx.Size = look.size
	fx.Transparency = look.fade
	fx.Lifetime = look.life
	fx.Speed = look.speed
	fx.SpreadAngle = Vector2.new(look.spread, look.spread)
	fx.Acceleration = look.pull or Vector3.zero
	fx.Drag = look.drag or 0
	fx.LightEmission = look.glow or 0
	fx.LightInfluence = look.light or 1
	fx.EmissionDirection = look.direction or Enum.NormalId.Front
	fx.Rotation = NumberRange.new(-180, 180)
	fx.RotSpeed = NumberRange.new(-(look.spin or 60), look.spin or 60)
	fx.Parent = parent
	return fx
end

local function flat(color: Color3): ColorSequence
	return ColorSequence.new(color)
end

-- Muzzle flash, spark shower and smoke. The smoke stays in the air where the shot was.
function Effects.muzzle(frame: CFrame, item: string)
	local big = item == "Shotgun"
	local scale = if big then 1.7 else 1
	local host = invisible(Vector3.one * 0.05, frame)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 110)
	light.Brightness = 7
	light.Range = 15 * scale
	light.Shadows = true
	light.Parent = host
	TweenService:Create(light, TweenInfo.new(0.09), { Brightness = 0 }):Play()
	emitter(host, {
		texture = FIRE,
		color = ColorSequence.new(Color3.fromRGB(255, 240, 190), Color3.fromRGB(255, 120, 40)),
		size = NumberSequence.new(0.42 * scale, 0.06),
		fade = NumberSequence.new(0.05, 1),
		life = NumberRange.new(0.04, 0.08),
		speed = NumberRange.new(5 * scale, 14 * scale),
		spread = if big then 14 else 9,
		glow = 1,
		light = 0,
	}):Emit(if big then 14 else 8)
	emitter(host, {
		texture = SPARK,
		color = flat(Color3.fromRGB(255, 196, 110)),
		size = NumberSequence.new(0.08, 0),
		fade = NumberSequence.new(0, 1),
		life = NumberRange.new(0.08, 0.22),
		speed = NumberRange.new(14, 38),
		spread = 16,
		pull = Vector3.yAxis * -30,
		glow = 1,
		light = 0,
	}):Emit(if big then 16 else 6)
	emitter(host, {
		texture = SMOKE,
		color = flat(Color3.fromRGB(176, 172, 164)),
		size = NumberSequence.new(0.18 * scale, 1.5 * scale),
		fade = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.72),
			NumberSequenceKeypoint.new(0.3, 0.82),
			NumberSequenceKeypoint.new(1, 1),
		}),
		life = NumberRange.new(0.7, 1.6),
		speed = NumberRange.new(1.5, 7 * scale),
		spread = 12,
		pull = Vector3.yAxis * 0.9,
		drag = 5,
	}):Emit(if big then 14 else 7)
	Debris:AddItem(host, 2)
end

local SURFACE_COLORS: { [string]: Color3 } = {
	hit_dirt = Color3.fromRGB(94, 78, 58),
	hit_wood = Color3.fromRGB(142, 112, 78),
	hit_metal = Color3.fromRGB(150, 150, 150),
	hit_stone = Color3.fromRGB(150, 146, 138),
}

function Effects.impact(position: Vector3, normal: Vector3, material: string, item: string)
	local kind = Sounds.surface(material)
	local melee = ItemConfig.Melee[item] ~= nil
	local host = invisible(Vector3.one * 0.05, CFrame.lookAlong(position + normal * 0.03, normal))
	if material == "Water" then
		kind = "hit_dirt"
	end
	local color = SURFACE_COLORS[kind]
	emitter(host, {
		texture = SMOKE,
		color = flat(color),
		size = NumberSequence.new(0.14, if melee then 0.7 else 1.1),
		fade = NumberSequence.new(0.45, 1),
		life = NumberRange.new(0.25, 0.7),
		speed = NumberRange.new(2, 8),
		spread = 28,
		pull = Vector3.yAxis * -5,
		drag = 5,
	}):Emit(if melee then 5 else 7)
	if kind == "hit_metal" or (kind == "hit_stone" and not melee) then
		emitter(host, {
			texture = SPARK,
			color = flat(Color3.fromRGB(255, 200, 120)),
			size = NumberSequence.new(0.07, 0),
			fade = NumberSequence.new(0, 1),
			life = NumberRange.new(0.12, 0.35),
			speed = NumberRange.new(9, 26),
			spread = 42,
			pull = Vector3.yAxis * -50,
			glow = 1,
			light = 0,
		}):Emit(if kind == "hit_metal" then 12 else 4)
	else
		-- Chips of bark, splinters or soil.
		for _ = 1, 3 do
			local chip = invisible(
				Vector3.new(0.05, 0.03, 0.09 + math.random() * 0.08),
				CFrame.new(position + normal * 0.08)
			)
			chip.Transparency = 0
			chip.Color = color
			chip.Material = if kind == "hit_wood" then Enum.Material.Wood else Enum.Material.Ground
			chip.Anchored = false
			local side = Random.new():NextUnitVector()
			chip.AssemblyLinearVelocity = (normal * 1.4 + side * 0.8).Unit * math.random(7, 14)
			chip.AssemblyAngularVelocity = side * 25
			Debris:AddItem(chip, 0.8)
		end
	end
	if not melee then
		-- A bullet hole that stays for a while.
		local hole = invisible(
			Vector3.new(0.09, 0.09, 0.012),
			CFrame.lookAlong(position + normal * 0.004, normal)
		)
		hole.Transparency = 0.1
		hole.Color = Color3.fromRGB(24, 21, 18)
		hole.Material = Enum.Material.SmoothPlastic
		TweenService:Create(
			hole,
			TweenInfo.new(4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 14),
			{ Transparency = 1 }
		):Play()
		Debris:AddItem(hole, 18.5)
	end
	Sounds.play(kind, position)
	Debris:AddItem(host, 2)
end

function Effects.blood(position: Vector3, direction: Vector3, head: boolean)
	local host = invisible(Vector3.one * 0.05, CFrame.lookAlong(position, -direction))
	emitter(host, {
		texture = SMOKE,
		color = flat(Color3.fromRGB(92, 12, 10)),
		size = NumberSequence.new(0.16, if head then 1.3 else 0.85),
		fade = NumberSequence.new(0.25, 1),
		life = NumberRange.new(0.2, 0.55),
		speed = NumberRange.new(3, 11),
		spread = 34,
		pull = Vector3.yAxis * -16,
		drag = 3,
	}):Emit(if head then 16 else 9)
	Sounds.play("hit_flesh", position)
	Debris:AddItem(host, 1.5)
end

function Effects.sparks(position: Vector3, amount: number)
	local host = invisible(Vector3.one * 0.05, CFrame.new(position))
	emitter(host, {
		texture = SPARK,
		color = flat(Color3.fromRGB(255, 214, 140)),
		size = NumberSequence.new(0.14, 0),
		fade = NumberSequence.new(0, 1),
		life = NumberRange.new(0.15, 0.45),
		speed = NumberRange.new(9, 24),
		spread = 180,
		pull = Vector3.yAxis * -45,
		glow = 1,
		light = 0,
	}):Emit(amount)
	Debris:AddItem(host, 1)
end

function Effects.splinters(position: Vector3)
	for i = 1, 7 do
		local metal = i > 5
		local chip = invisible(
			if metal
				then Vector3.new(0.5, 0.06, 0.4)
				else Vector3.new(0.1, 0.1, 0.4 + math.random() * 0.7),
			CFrame.new(position) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		)
		chip.Transparency = 0
		chip.Color = if metal then Color3.fromRGB(92, 92, 94) else Color3.fromRGB(116, 84, 54)
		chip.Material = if metal then Enum.Material.CorrodedMetal else Enum.Material.Wood
		chip.CollisionGroup = "Default"
		chip.CanCollide = true
		chip.Anchored = false
		chip.AssemblyLinearVelocity = Random.new():NextUnitVector() * 9 + Vector3.yAxis * 8
		chip.AssemblyAngularVelocity = Random.new():NextUnitVector() * 20
		Debris:AddItem(chip, 6)
	end
	Sounds.play("shovel_break", position)
end

-- Bullets ------------------------------------------------------------------------------------

-- Flies the picture of one shot: every pellet with the speed and drop the server uses.
-- origin/aim are what the server flies from; muzzle is where the streaks appear to start.
function Effects.shoot(item: string, origin: Vector3, aim: Vector3, muzzle: Vector3)
	local gun = ItemConfig.Firearms[item]
	if not gun then
		return
	end
	for _, offset in gun.PATTERN do
		if #shots >= MAX_SHOTS then
			table.remove(shots, 1).line:Destroy()
		end
		local line = invisible(Vector3.new(0.035, 0.035, 1), CFrame.new(muzzle))
		line.Material = Enum.Material.Neon
		line.Color = Color3.fromRGB(255, 214, 150)
		table.insert(shots, {
			position = origin,
			velocity = ItemConfig.spread(aim, offset) * gun.SPEED,
			gravity = gun.GRAVITY,
			left = gun.RANGE,
			drawn = muzzle - origin,
			line = line,
			impact = true,
			item = item,
		})
	end
end

local function characters(): ({ Instance }, { Model })
	local all: { Instance } = {}
	local bigfoots: { Model } = {}
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if character then
			table.insert(all, character)
			if character:GetAttribute("Role") == "Bigfoot" then
				table.insert(bigfoots, character)
			end
		end
	end
	return all, bigfoots
end

local function fly(dt: number)
	if #shots == 0 then
		return
	end
	local ignore, bigfoots = characters()
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	params.IgnoreWater = false
	for i = #shots, 1, -1 do
		local shot = shots[i]
		local step = shot.velocity * dt - Vector3.yAxis * (shot.gravity * dt * dt / 2)
		local length = math.min(step.Magnitude, shot.left)
		local from = shot.position
		local direction = step.Unit
		local hit = workspace:Raycast(from, direction * length, params)
		local travelled = if hit then hit.Distance else length
		-- The server reports blood; here the streak only has to stop at the body.
		local stopped = false
		for _, bigfoot in bigfoots do
			local root = bigfoot:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local along = math.clamp((root.Position - from):Dot(direction), 0, travelled)
				local gap = from + direction * along - root.Position
				if (gap * Vector3.new(1, 0.35, 1)).Magnitude < 1.6 then
					stopped = true
				end
			end
		end
		local to = from + direction * travelled
		local before = shot.drawn
		shot.drawn *= math.exp(-dt * 14)
		local tail, tip = from + before, to + shot.drawn
		if (tip - tail).Magnitude > 0.05 then
			local streak = math.min((tip - tail).Magnitude, 14)
			shot.line.Size = Vector3.new(0.035, 0.035, streak)
			shot.line.CFrame = CFrame.lookAt(tip - (tip - tail).Unit * streak / 2, tip)
			shot.line.Transparency = 0.55
		end
		shot.position = to
		shot.velocity -= Vector3.yAxis * shot.gravity * dt
		shot.left -= length
		if hit and not stopped then
			Effects.impact(hit.Position, hit.Normal, hit.Material.Name, shot.item)
		end
		if hit or stopped or shot.left <= 0 then
			table.remove(shots, i)
			Debris:AddItem(shot.line, 0.03)
		end
	end
end

-- Pepper spray -------------------------------------------------------------------------------

-- Follows frame() for the length of the burst, so the jet turns with the hand.
function Effects.spray(frame: () -> CFrame?, seconds: number): () -> ()
	local first = frame()
	if not first then
		return function() end
	end
	local range = ItemConfig.PepperSpray.RANGE
	local host = invisible(Vector3.one * 0.05, first)
	-- A tight fast jet that breaks up into a hanging mist.
	local jet = emitter(host, {
		texture = SMOKE,
		color = ColorSequence.new(Color3.fromRGB(255, 226, 190), Color3.fromRGB(226, 142, 74)),
		size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.4, 0.55),
			NumberSequenceKeypoint.new(1, 2.2),
		}),
		fade = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(0.5, 0.72),
			NumberSequenceKeypoint.new(1, 1),
		}),
		life = NumberRange.new(0.35, 0.6),
		speed = NumberRange.new(range * 2.6, range * 3.1),
		spread = 4,
		pull = Vector3.yAxis * -3,
		drag = 2.4,
		glow = 0.1,
	})
	local mist = emitter(host, {
		texture = SMOKE,
		color = flat(Color3.fromRGB(222, 156, 98)),
		size = NumberSequence.new(0.3, 3),
		fade = NumberSequence.new(0.86, 1),
		life = NumberRange.new(0.9, 1.7),
		speed = NumberRange.new(range * 0.8, range * 2),
		spread = 11,
		drag = 3.5,
	})
	jet.Rate, mist.Rate = 150, 22
	jet.Enabled, mist.Enabled = true, true
	local sound = Sounds.play("spray", host)
	local ends = os.clock() + seconds
	local connection: RBXScriptConnection
	local done = false
	local function stop()
		if done then
			return
		end
		done = true
		connection:Disconnect()
		jet.Enabled, mist.Enabled = false, false
		if sound and sound.Parent then
			TweenService:Create(sound, TweenInfo.new(0.12), { Volume = 0 }):Play()
		end
		Debris:AddItem(host, 2)
	end
	connection = RunService.PreRender:Connect(function()
		local at = frame()
		if not at or os.clock() >= ends then
			stop()
			return
		end
		host.CFrame = at
		-- Stop the jet at walls: shorten the life of the droplets.
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = (characters())
		params.RespectCanCollide = true
		local wall = workspace:Raycast(at.Position, at.LookVector * range, params)
		local share = if wall then math.clamp(wall.Distance / range, 0.12, 1) else 1
		jet.Lifetime = NumberRange.new(0.35 * share, 0.6 * share)
		mist.Lifetime = NumberRange.new(0.9 * share, 1.7 * share)
	end)
	return stop
end

-- Camera flash: a hard white burst that throws light on everything in front.
function Effects.flash(position: Vector3, aim: Vector3)
	local host = invisible(Vector3.one * 0.05, CFrame.lookAlong(position + aim * 0.3, aim))
	local cone = Instance.new("SpotLight")
	cone.Face = Enum.NormalId.Front
	cone.Angle = 82
	cone.Range = 60
	cone.Brightness = 40
	cone.Color = Color3.fromRGB(236, 242, 255)
	cone.Shadows = true
	cone.Parent = host
	local glow = Instance.new("PointLight")
	glow.Range = 16
	glow.Brightness = 8
	glow.Color = cone.Color
	glow.Parent = host
	local fall = TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(cone, fall, { Brightness = 0 }):Play()
	TweenService:Create(glow, fall, { Brightness = 0 }):Play()
	emitter(host, {
		texture = SPARK,
		color = flat(Color3.new(1, 1, 1)),
		size = NumberSequence.new(1.1, 0.1),
		fade = NumberSequence.new(0, 1),
		life = NumberRange.new(0.06, 0.1),
		speed = NumberRange.new(0, 0.1),
		spread = 180,
		glow = 1,
		light = 0,
	}):Emit(2)
	Debris:AddItem(host, 0.6)
end

-- Smoke grenade cloud, drawn from the attributes of the server's tagged part.
function Effects.cloud(part: BasePart)
	local starts, ends, radius =
		part:GetAttribute("StartedAt"), part:GetAttribute("EndsAt"), part:GetAttribute("Radius")
	if typeof(starts) ~= "number" or typeof(ends) ~= "number" or typeof(radius) ~= "number" then
		return
	end
	local left = ends - workspace:GetServerTimeNow()
	if left <= 0 then
		return
	end
	local host = invisible(Vector3.one, CFrame.new(part.Position))
	-- Slow, big, dark enough not to glow in the night.
	local function layer(size: number, rate: number, fade: number): ParticleEmitter
		local fx = emitter(host, {
			texture = SMOKE,
			color = ColorSequence.new(Color3.fromRGB(172, 174, 176), Color3.fromRGB(126, 129, 134)),
			size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, size * 0.3),
				NumberSequenceKeypoint.new(0.25, size),
				NumberSequenceKeypoint.new(1, size * 1.25),
			}),
			fade = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.12, fade),
				NumberSequenceKeypoint.new(0.7, fade),
				NumberSequenceKeypoint.new(1, 1),
			}),
			life = NumberRange.new(3.2, 4.4),
			speed = NumberRange.new(radius * 0.05, radius * 0.75),
			spread = 180,
			drag = 1.2,
			spin = 14,
		})
		fx.Rate = rate
		fx.Enabled = true
		return fx
	end
	local dense = layer(radius * 0.85, 26, 0.12)
	local wide = layer(radius * 1.15, 12, 0.35)
	if workspace:GetServerTimeNow() - starts < 1 then
		dense:Emit(34)
		wide:Emit(12)
	else
		dense:FastForward(200)
	end
	local hiss = Sounds.play("smoke_hiss", host)
	-- Particles live four seconds: stop early, so the cover ends when the server says so.
	task.delay(math.max(left - 3, 0), function()
		dense.Enabled, wide.Enabled = false, false
		if hiss and hiss.Parent then
			hiss:Stop()
		end
		Debris:AddItem(host, 5)
	end)
end

-- The net over Bigfoot: ropes on a dome that settle on him and stay until it lets go.
function Effects.net(bigfoot: Model, seconds: number)
	local root = bigfoot:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end
	local model = Instance.new("Model")
	model.Name = "NetDrape"
	local lines: { { part: Part, a: Vector3, b: Vector3 } } = {}
	-- Dome points around the body: ring by ring from the crown to the ground.
	local RINGS, SIDES = 5, 10
	local crouching = bigfoot:GetAttribute("Crouching") == true
	local top, bottom = if crouching then 1.6 else 5.2, -4.2
	local function point(ring: number, side: number): Vector3
		local down = ring / RINGS
		local reach = 0.4 + 2.9 * math.sin(down * math.pi / 2) ^ 0.8
		local angle = side / SIDES * 2 * math.pi + ring * 0.12
		return Vector3.new(
			math.cos(angle) * reach,
			top + (bottom - top) * down ^ 1.5,
			math.sin(angle) * reach * (if crouching then 1.4 else 1)
		)
	end
	local function line(from: Vector3, to: Vector3)
		local part = invisible(Vector3.new(0.08, 0.08, (to - from).Magnitude), CFrame.identity)
		part.Transparency = 0
		part.Color = Color3.fromRGB(139, 118, 84)
		part.Material = Enum.Material.Fabric
		part.Parent = model
		table.insert(lines, { part = part, a = from, b = to })
	end
	for ring = 1, RINGS do
		for side = 1, SIDES do
			line(point(ring, side), point(ring, side % SIDES + 1))
			line(point(ring - 1, side), point(ring, side))
		end
	end
	model.Parent = folder
	Sounds.play("net_fall", root)
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.PreRender:Connect(function()
		local age = os.clock() - started
		if age > seconds or not root.Parent then
			connection:Disconnect()
			model:Destroy()
			return
		end
		local fall = math.clamp(age / 0.35, 0, 1)
		local lift = (1 - fall * fall) * 6
		-- He struggles: the ropes shiver.
		local shake = math.noise(age * 6, 3) * 0.16
		local base = CFrame.new(root.Position + Vector3.yAxis * lift)
			* CFrame.Angles(shake * 0.4, shake, shake * 0.4)
		for _, piece in lines do
			local from, to = base * piece.a, base * piece.b
			piece.part.CFrame = CFrame.lookAt((from + to) / 2, to)
		end
	end)
end

function Effects.puff(position: Vector3)
	local host =
		invisible(Vector3.one * 0.05, CFrame.new(position) * CFrame.Angles(math.pi / 2, 0, 0))
	emitter(host, {
		texture = SMOKE,
		color = flat(SURFACE_COLORS.hit_dirt),
		size = NumberSequence.new(0.4, 2.2),
		fade = NumberSequence.new(0.6, 1),
		life = NumberRange.new(0.4, 0.9),
		speed = NumberRange.new(2, 7),
		spread = 70,
		drag = 4,
	}):Emit(12)
	Debris:AddItem(host, 1.5)
end

function Effects.start()
	folder = Instance.new("Folder")
	folder.Name = "ItemEffects"
	folder.Parent = workspace
	RunService.PreRender:Connect(fly)
end

return Effects
