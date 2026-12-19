-- Local picture, driven by the same server clock for everyone.
local RS = game:GetService("ReplicatedStorage")
local Route = require(RS.Shared.TruckRoute)
local V, CF, A = Vector3.new, CFrame.new, CFrame.Angles
local pi = math.pi
local function ease(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function light(parent, brightness, range, color)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = parent
	return l
end
local function lamp(car, offset, size, color, beam)
	local lens = Instance.new("Part")
	lens.Name = "Lamp"
	lens.Anchored = true
	lens.CanCollide = false
	lens.CanTouch = false
	lens.CanQuery = false
	lens.Material = Enum.Material.Neon
	lens.Color = color
	lens.Size = size
	lens.CFrame = car.Body_Node.Body.CFrame * CF(offset)
	lens.Parent = car
	if beam then
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Left
		spot.Angle = 62
		spot.Range = 76
		spot.Brightness = 6
		spot.Color = color
		spot.Parent = lens
	end
	return lens
end

local function rider(model, i)
	local driver = i == 1
	local side = if i % 2 == 1 then -1 else 1
	local front = i <= 2
	local motors = {}
	local root = model.HumanoidRootPart
	model.PrimaryPart = root
	model.Humanoid.EvaluateStateMachine = false
	local headHeight = root.CFrame:PointToObjectSpace(model.Head.Position).Y
	model:ScaleTo(model:GetScale() * math.clamp(1.37 / math.max(headHeight, 1), 0.62, 1))
	for _, m in model:GetDescendants() do
		if m:IsA("Motor6D") and m.Part1 then
			motors[m.Part1.Name] = { m, m.C0 }
			m.Transform = CFrame.identity
		end
	end
	local function pose(name, rotation)
		local joint = motors[name]
		if joint then
			local motor, base = joint[1], joint[2]
			motor.C0 = CF(base.Position) * rotation * base.Rotation
		end
	end
	for _, s in { "Left", "Right" } do
		pose(s .. "UpperLeg", A(1.38, 0, 0))
		pose(s .. "LowerLeg", A(-1.27, 0, 0))
		pose(s .. " Leg", A(1.4, 0, 0))
	end
	return function(frame, t)
		local u = t - 4.55 - 0.14 * i
		local glance = if driver then -0.54 else side * 0.97
		local head = glance * (ease(u / 0.45) - ease((u - 0.8) / 0.55))
			- glance * 0.52 * (ease((u - 1.44) / 0.46) - ease((u - 2.03) / 0.38))
		local brace = ease((t - 6.1 - 0.08 * i) / 0.54)
		local jolt = math.exp(-math.abs(t - Route.hit) * 6)
			+ math.exp(-math.abs(t - Route.breach) * 9)
		local lean = 0.13 * math.sin(2.5 * t + i) + jolt * 0.38 + brace * 0.16
		model:PivotTo(
			frame
				* CF(
					side * (if front then 1.75 else 0.89),
					(if front then -0.15 else 0.05) + 0.035 * math.sin(t * 13 + i),
					if front then -0.68 else 1.74
				)
				* A(-lean * 0.45, 0, 0)
		)
		pose("Head", A(-0.09 - lean * 0.36, head, 0.07 * math.sin(3 * t + i)))
		pose("UpperTorso", A(-lean * 0.48, head * 0.25, 0.08 * math.sin(2 * t + i)))
		for _, s in { "Left", "Right" } do
			local sign = if s == "Left" then -1 else 1
			local reach = if driver
				then 1.07 + sign * 0.15 * math.sin(t * 3)
				else 0.3 + brace * 0.6 + 0.16 * math.sin(t * 3 + i + sign)
			local shoulder = A(reach, 0, -sign * 0.31)
			pose(s .. "UpperArm", shoulder)
			pose(s .. "LowerArm", A(if driver then 0.6 else 0.98, 0, 0))
			pose(s .. " Arm", shoulder)
		end
	end
end

local function monster(beast, contact)
	local root = beast.HumanoidRootPart
	beast.PrimaryPart = root
	beast.Humanoid.EvaluateStateMachine = false
	local anim = Instance.new("Animation")
	anim.AnimationId = beast:GetAttribute("RunClip")
	local animator = beast.Humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = beast.Humanoid
	local run = animator:LoadAnimation(anim)
	run.Looped = true
	run:Play(0, 1, 2.35)
	-- Rotate in the rig's rest axes, independent of each bone's imported roll.
	local joints = {}
	local moving = {
		Arm = true,
		ForeArm = true,
		Hand = true,
		UpLeg = true,
		Leg = true,
		Foot = true,
		Head = true,
	}
	for _, p in beast:GetDescendants() do
		if p:IsA("Bone") then
			local joint = p.Name:gsub("^Right", ""):gsub("^Left", "")
			if moving[joint] then
				local side = if p.Name:match("^Right") then 1 else -1
				table.insert(
					joints,
					{ p, p.CFrame, root.CFrame:ToObjectSpace(p.WorldCFrame).Rotation, joint, side }
				)
			end
		end
	end
	local resting = false
	return function(t)
		if resting then
			return
		end
		local dt = t - Route.hit
		local reach = ease((dt + 0.43) / 0.36)
		local fly = math.clamp(dt, 0, 0.96)
		-- The back hits first. Slide to a stop, then let the limbs settle separately.
		local slide = math.clamp((dt - 0.96) / 0.58, 0, 1)
		local travel = fly + 0.21 * (1 - (1 - slide) ^ 3)
		local bounce = math.clamp((dt - 0.96) / 0.24, 0, 1)
		local drop = 10 * fly - 14.65 * fly ^ 2 + 0.16 * math.sin(pi * bounce)
		local point = contact + V(-1.7 + math.min(0, dt) * 15 - 12 * travel, drop, 13 * travel)
		beast:PivotTo(
			CF(point)
				* A(0, -1.15 * (1 - reach) - 0.75 * travel, 0)
				* A(pi / 2 * ease(fly / 0.93), 0, 0.36 * math.sin(pi * fly / 0.96))
		)
		for _, joint in joints do
			local bone, base, axis, name, side = table.unpack(joint)
			local lag = dt - side * 0.055
			local loose = ease((lag - 0.28) / 0.83)
			local swing = ease(lag / 0.42) * (1 - ease((lag - 0.68) / 0.58))
			local rotation
			if name == "Arm" then
				rotation = A(
					1.1 * reach * (1 - loose) - 0.12 * loose,
					0,
					side * (0.65 * swing - 0.14 * loose)
				)
			elseif name == "ForeArm" then
				rotation = A(0.42 * swing - 0.32 * ease((lag - 0.76) / 0.5), 0, 0)
			elseif name == "Hand" then
				rotation = A(-0.38 * ease((lag - 0.93) / 0.49), side * 0.23 * loose, 0)
			elseif name == "UpLeg" then
				rotation = A((0.78 + 0.25 * side) * swing, 0, side * (0.19 * swing + 0.08 * loose))
			elseif name == "Leg" then
				rotation = A(-0.8 * swing, 0, 0)
			elseif name == "Foot" then
				rotation = A(-0.5 * loose, -side * 0.8 * loose, 0)
			else
				rotation = A(0.22 * swing, 0.64 * ease((dt - 0.86) / 0.47), 0)
			end
			bone.CFrame = base * axis:Inverse() * rotation * axis
		end
		resting = slide >= 1
		if reach > 0.75 and run.IsPlaying then
			run:Stop(0.15)
		end
	end
end

local function sound(parent, id, volume, speed, looped)
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. id
	s.Volume = volume
	s.PlaybackSpeed = speed
	s.Looped = looped or false
	s.RollOffMaxDistance = 135
	s.RollOffMinDistance = 22
	s.Parent = parent
	return s
end

-- A short fan of hot metal follows the two sides of the broken lock.
local function fracture(stage, gate)
	local origin = Instance.new("Part")
	origin.Name = "LockBurst"
	origin.Anchored = true
	origin.CanCollide, origin.CanTouch, origin.CanQuery = false, false, false
	origin.Transparency = 1
	origin.Size = V(0.2, 0.2, 0.2)
	origin.Position = gate + V(0, 4, 0)
	origin.Parent = stage
	for _, side in { -1, 1 } do
		local sparks = Instance.new("ParticleEmitter")
		sparks.Rate = 0
		sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 232, 154), Color3.fromRGB(255, 95, 27))
		sparks.Size = NumberSequence.new(0.38, 0)
		sparks.LightEmission = 1
		sparks.Speed = NumberRange.new(13, 35)
		sparks.SpreadAngle = Vector2.new(32, 42)
		sparks.EmissionDirection = if side == 1 then Enum.NormalId.Front else Enum.NormalId.Back
		sparks.Lifetime = NumberRange.new(0.18, 0.55)
		sparks.Acceleration = V(14, -58, 0)
		sparks.Parent = origin
		sparks:Emit(42)
	end
end

return function(stage, scene, watching)
	local origin, gate = scene:GetAttribute("Origin"), scene:GetAttribute("Gate")
	local path = Route.path(origin, gate)
	local car = stage.EscapePickup
	local body = car.Body_Node.Body
	car.PrimaryPart = body
	local lamps = {}
	local warm = Color3.fromRGB(255, 234, 181)
	local wheels = {}
	for _, p in car:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			if p.Name:match("^Front[LR]%l+$") or p.Name:match("^Rear[LR]%l+$") then
				wheels[p] = body.CFrame:ToObjectSpace(p.CFrame)
			end
		end
	end
	for _, side in { -1, 1 } do
		local l = lamp(car, V(-10.16, -1.15, side * 2.62), V(0.11, 0.56, 0.83), warm, true)
		light(l, 1.5, 7, warm)
		table.insert(lamps, l)
		local rear = lamp(
			car,
			V(10.14, -1.22, side * 3.12),
			V(0.08, 0.72, 0.52),
			Color3.fromRGB(255, 44, 18)
		)
		light(rear, 1, 5, rear.Color)
		table.insert(lamps, rear)
	end
	local fill = light(body, 1.6, 15, Color3.fromRGB(242, 211, 172))
	local key = light(car:FindFirstChild("Glass", true), 1.6, 9, Color3.fromRGB(210, 224, 255))
	local animate = {}
	for i = 1, 4 do
		local model = stage:FindFirstChild("Rider" .. i)
		if model then
			table.insert(animate, rider(model, i))
		end
	end
	local contact = origin + V(0, -0.75, 26.8)
	local attack = monster(stage.Bigfoot, contact)
	local rim = Instance.new("Attachment")
	rim.Position = V(-4, 3, 4)
	rim.Parent = stage.Bigfoot.HumanoidRootPart
	light(rim, 2.4, 13, Color3.fromRGB(186, 208, 240))
	local engine = sound(body, "80317022777602", 0.57, 0.9, true)
	local cues = {
		{ 0, sound(body, "78270463799678", 0.8, 1) },
		{ 0.84, engine },
		{ 1.04, sound(body, "124958986496512", 0.75, 1.06) },
		{ Route.hit, sound(body, "9113524242", 1.6, 0.76) },
		{ Route.breach, sound(body, "136938798370680", 1, 1.46) },
		{ Route.breach, sound(body, "9113524242", 1, 1.3) },
	}
	local nextCue = 1
	local broken = false
	local lit = false
	local function headlights(on)
		for _, p in lamps do
			p.Transparency = if on then 0 else 1
			for _, l in p:GetChildren() do
				l.Enabled = on
			end
		end
	end
	headlights(false)
	local function camera(t, frame)
		local eye, aim, fov
		if t < 1.36 then
			-- A. Slow push until the truck surges into the lens.
			eye = origin + V(6 - t, -2 + t * 0.45, 20 - t * 1.5)
			aim = origin + V(0, -0.5, 8)
			fov = 64
		elseif t < 3.18 then
			-- B. Leave room on the right for the ambush.
			eye = origin + V(-21 + 2 * t, 1.25, 17 + t * 2)
			aim = origin + V(-2, 0, 17 + 6 * (t - 1.36))
			fov = 68 - 7 * ease((t - 1.5) / 0.86)
		elseif t < 4.92 then
			-- C. Let the nose turn from the apron onto the road.
			eye = origin + V(29, 7 + 2 * (t - 3.18), 64)
			aim = frame.Position + frame.LookVector * 2
			fov = 56
		elseif t < 6.85 then
			-- D. Look back through the windshield.
			eye = frame:PointToWorldSpace(V(0.52 - 0.48 * (t - 4.92), 1.06, -5.85))
			aim = frame:PointToWorldSpace(V(-0.36, 0.93, 0))
			fov = 63
		elseif t < 8.36 then
			-- E. Chase the bumper into the locked gate.
			eye = frame.Position + V(-19, 5.8, 6.8)
			aim = frame:PointToWorldSpace(V(0, 0, -10))
			fov = 68
		else
			-- F. The truck disappears. Leave the sky clear for the results.
			local up = ease((t - 9.04) / 3.45)
			eye = gate + V(-30 + 3 * up, 5 + 10 * up, 6)
			aim = eye + V(1, math.tan(math.rad(40) * up), -0.14)
			fov = 62 + 5 * up
		end
		local shake = 0
		for _, at in { Route.hit, Route.breach } do
			if t >= at then
				shake += 0.036 * math.exp(-9 * (t - at))
			end
		end
		local cam = workspace.CurrentCamera
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(eye, aim)
			* A(shake * math.sin(t * 88), 0, shake * math.cos(t * 62))
		cam.Focus = CF(aim)
		cam.FieldOfView = fov
	end
	return function(t)
		if t > Route.disappear then
			if car.Parent then
				stage:ClearAllChildren()
			end
			if watching then
				camera(t, nil)
			end
			return
		end
		local s = Route.distance(t)
		local turn = math.sin(pi * math.clamp((s - 23) / 35, 0, 1))
		local bump = math.exp(-math.abs(t - Route.hit) * 7)
			+ math.exp(-math.abs(t - Route.breach) * 10)
		local frame = path(s)
			* CF(0, 0.045 * math.sin(s * 0.86), 0)
			* A(
				0.045 * bump + 0.032 * math.exp(-((t - 1.32) / 0.32) ^ 2),
				0,
				-0.065 * turn + 0.026 * bump
			)
		local pose = frame * A(0, -pi / 2, 0)
		car:PivotTo(pose)
		for wheel, offset in wheels do
			wheel.CFrame = pose
				* offset
				* A(0, if wheel.Name:find("Front") then 0.35 * turn else 0, s / 1.65)
		end
		attack(t)
		for _, move in animate do
			move(frame, t)
		end
		local on = t > 0.39 and (t < 0.47 or t > 0.53)
		if on ~= lit then
			headlights(on)
			lit = on
		end
		fill.Brightness = if on then 0.48 else 0.12
		key.Brightness = if t > 4.8 and t < 6.9 then 1.35 else 0.32
		engine.PlaybackSpeed = 0.8 + math.min(s / 140, 0.65)
		if t >= Route.breach and not broken then
			broken = true
			if t < Route.breach + 0.22 then
				fracture(stage, gate)
			end
		end
		if t > Route.disappear - 0.7 then
			local fade = ease((Route.disappear - t) / 0.7)
			for _, p in stage:GetDescendants() do
				if p:IsA("BasePart") then
					p.LocalTransparencyModifier = 1 - fade
				elseif p:IsA("Light") then
					p.Brightness = math.min(p.Brightness, fade * 4)
				elseif p:IsA("Sound") then
					p.Volume = math.min(p.Volume, fade)
				elseif p:IsA("Decal") then
					p.Transparency = math.max(p.Transparency, 1 - fade)
				end
			end
		end
		while cues[nextCue] and t >= cues[nextCue][1] do
			local at, sfx = table.unpack(cues[nextCue])
			if t - at < 0.4 or sfx.Looped then
				sfx:Play()
			end
			nextCue += 1
		end
		if watching then
			camera(t, frame)
		end
	end
end
