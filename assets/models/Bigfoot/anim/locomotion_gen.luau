-- УСТАРЕЛ: актуальный генератор — locomotion_export.py (v2: свисающие руки, длинный шаг).
-- Этот файл оставлен как Luau-справка по той же математике (поза v1).
-- Генератор анимаций Бигфута v3: стойка, ходьба вперёд/назад/вбок, разворот на месте.
-- Запуск: Studio (Edit), через командную строку или MCP execute_luau. Работает с шаблоном
-- ServerStorage.Characters.Bigfoot и кладёт KeyframeSequence в его AnimSaves.
-- Ноги: траектория стопы + 3D-IK (бедро/колено), поэтому опорная стопа не скользит.
-- Animator умножает сдвиги поз на Model:GetScale(), поэтому сдвиги делим на масштаб.
local SS = game:GetService("ServerStorage")
local m = SS.Characters.Bigfoot
local rootPart = m.PrimaryPart
local scale = m:GetScale()
local bones = {}
for _, d in m:GetDescendants() do
	if d:IsA("Bone") then
		bones[d.Name] = d
		d.Transform = CFrame.identity
	end
end
local rest, pos = {}, {}
for n, b in bones do
	rest[n] = rootPart.CFrame:ToObjectSpace(b.WorldCFrame).Rotation
	pos[n] = rootPart.CFrame:PointToObjectSpace(b.WorldPosition)
end
local r, TAU = math.rad, math.pi * 2
local X = Vector3.xAxis
local function ss(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function basis(d, n)
	local nn = (n - d * n:Dot(d)).Unit
	return CFrame.fromMatrix(Vector3.zero, nn, d, nn:Cross(d))
end
local function rotY(a)
	return CFrame.Angles(0, a, 0)
end
local function toLocal(n, R)
	local W = rest[n]
	return W:Inverse() * R * W
end

local HEEL = Vector3.new(0, -0.95, 0.35)
local legs = {}
for _, side in { "Right", "Left" } do
	local H, K, A, T = pos[side .. "UpLeg"], pos[side .. "Leg"], pos[side .. "Foot"], pos[side .. "Toe"]
	local toe = (T - A) + Vector3.new(0, -0.25, 0)
	legs[side] = {
		H = H, A = A, L1 = (K - H).Magnitude, L2 = (A - K).Magnitude,
		B1 = basis((K - H).Unit, X), B2 = basis((A - K).Unit, X),
		toe = toe, ground = A.Y + math.min(HEEL.Y, toe.Y),
		outX = if side == "Right" then 1 else -1,
	}
end
local hipsPivot = pos.Hips
local stats = { maxReach = 0 }

-- Стопа: P — где стоит лодыжка плоской стопы (XZ), yaw/pitch, точка опоры при наклоне.
local function footPose(L, P, yaw, pitch, pivot, lift)
	local Ry = rotY(yaw)
	local R = Ry * CFrame.Angles(pitch, 0, 0)
	local h, t = R * HEEL, R * L.toe
	local y = L.ground - math.min(h.Y, t.Y) + (lift or 0)
	local xz = P
	if pivot == "heel" then
		local d = (Ry * HEEL) - h
		xz = P + Vector3.new(d.X, 0, d.Z)
	elseif pivot == "toe" then
		local d = (Ry * L.toe) - t
		xz = P + Vector3.new(d.X, 0, d.Z)
	end
	return Vector3.new(xz.X, y, xz.Z), R
end

local function solveLeg(T, side, L, Rh, rootOff, ankle, footR, yawLocal)
	local Hp = rootOff + hipsPivot + Rh * (L.H - hipsPivot)
	local v = ankle - Hp
	stats.maxReach = math.max(stats.maxReach, v.Magnitude / (L.L1 + L.L2))
	local d = math.clamp(v.Magnitude, math.abs(L.L1 - L.L2) + 1e-3, (L.L1 + L.L2) * 0.999)
	local u = v.Unit
	local pole = rotY(yawLocal) * Vector3.new(0, 0, -1)
	local pd = (pole - u * pole:Dot(u)).Unit
	local along = (L.L1 ^ 2 - L.L2 ^ 2 + d ^ 2) / (2 * d)
	local hh = math.sqrt(math.max(L.L1 ^ 2 - along ^ 2, 0))
	local K = Hp + u * along + pd * hh
	local A2 = Hp + u * d
	local n = u:Cross(pd).Unit
	local R1 = basis((K - Hp).Unit, n) * L.B1:Inverse()
	local R2 = basis((A2 - K).Unit, n) * L.B2:Inverse()
	T[side .. "UpLeg"] = Rh:Inverse() * R1
	T[side .. "Leg"] = R1:Inverse() * R2
	T[side .. "Foot"] = R2:Inverse() * footR
end

local function arms(T, sw, swl, jl, amp)
	T.RightShoulder = CFrame.Angles(0, r(4 * sw * amp / 16), r(-1.5 * jl))
	T.LeftShoulder = CFrame.Angles(0, r(4 * sw * amp / 16), r(1.5 * jl))
	T.RightArm = CFrame.Angles(r(6 + amp * sw), 0, 0) * CFrame.Angles(0, 0, r(-24))
	T.LeftArm = CFrame.Angles(r(6 - amp * sw), 0, 0) * CFrame.Angles(0, 0, r(24))
	T.RightForeArm = CFrame.Angles(r(38 + amp * 0.6 * swl + 6 * jl), 0, 0)
	T.LeftForeArm = CFrame.Angles(r(38 - amp * 0.6 * swl + 6 * jl), 0, 0)
	T.RightHand = CFrame.Angles(r(amp * 0.5 * swl), 0, 0)
	T.LeftHand = CFrame.Angles(r(-amp * 0.5 * swl), 0, 0)
end

local function jolt(u, lag)
	local x = (u - lag) % 0.5
	return math.exp(-((x - 0.06) / 0.05) ^ 2)
end

-- Ходьба в направлении dir (оси модели: -Z вперёд, +X вправо).
local function gait(dir, S, D, LIFT, BOB, SPREAD)
	local f, sd = -dir.Z, dir.X
	local cP, cPiv, pP, pPiv = 0, nil, 0, nil
	if f > 0.3 then
		cP, cPiv, pP, pPiv = r(12 * f), "heel", r(-32 * f), "toe"
	elseif f < -0.3 then
		cP, cPiv, pP, pPiv = r(10 * f), "toe", r(-24 * f), "heel"
	end
	local flat = Vector3.new(dir.X, 0, dir.Z)
	return function(u)
		local T = {}
		local c = math.cos(TAU * u)
		local dy = -0.3 - BOB * (0.5 + 0.5 * math.cos(TAU * 2 * (u - 0.1)))
		local rootOff = Vector3.new(0.05 * math.sin(TAU * u), dy, 0)
		T.Root = CFrame.new(rootOff)
		local Rh = CFrame.Angles(0, r(4 * c * f), 0) * CFrame.Angles(0, 0, r(2.5 * math.sin(TAU * u)))
		T.Hips = Rh
		for side, L in legs do
			local lu = if side == "Right" then u else (u + 0.5) % 1
			local A0 = Vector3.new(L.A.X + L.outX * SPREAD, 0, L.A.Z)
			local ankle, footR
			if lu < D then
				local s = lu / D
				local P = A0 + flat * (S / 2) * (1 - 2 * s)
				local p, piv = 0, nil
				if s < 0.12 and cP ~= 0 then
					p, piv = cP * (1 - s / 0.12), cPiv
				elseif s > 0.75 and pP ~= 0 then
					p, piv = pP * ((s - 0.75) / 0.25) ^ 1.3, pPiv
				end
				ankle, footR = footPose(L, P, 0, p, piv)
			else
				local s = (lu - D) / (1 - D)
				local e = ss(s)
				local a0 = footPose(L, A0 - flat * (S / 2), 0, pP, pPiv)
				local a1 = footPose(L, A0 + flat * (S / 2), 0, cP, cPiv)
				local p = pP + (cP - pP) * e - r(10) * math.sin(math.pi * s) * math.max(f, 0)
				local _, R = footPose(L, A0, 0, p, nil)
				ankle = a0:Lerp(a1, e) + Vector3.new(0, LIFT * math.sin(math.pi * s ^ 0.8), 0)
				footR = R
			end
			solveLeg(T, side, L, Rh, rootOff, ankle, footR, 0)
		end
		local j, jl = jolt(u, 0), jolt(u, 0.05)
		T.Spine = Rh:Inverse() * CFrame.Angles(r(-8 * math.max(f, 0.4) - 2.5 * j), r(-2 * c * f), r(-3 * sd))
		T.Spine1 = CFrame.Angles(r(-3), r(-1.5 * c * f), 0)
		T.Spine2 = CFrame.Angles(r(-2 - 1.5 * jl), r(-1.5 * c * f), 0)
		T.Neck = CFrame.Angles(r(12 + 1.5 * j), r(5 * c * f), 0)
		T.Head = CFrame.Angles(r(1 - 3 * jl), 0, r(2 * sd))
		local sgn = if f >= -0.3 then 1 else -1
		arms(T, -math.cos(TAU * (u - 0.06)) * sgn, -math.cos(TAU * (u - 0.14)) * sgn, jl, 16 * math.abs(f) + 5 * math.abs(sd))
		return T
	end
end

-- Стойка: дыхание, лёгкий перенос веса, стопы стоят.
local function idle(u)
	local T = {}
	local b = math.sin(TAU * u)
	local rootOff = Vector3.new(0.05 * math.sin(TAU * u + 1), -0.3 - 0.05 * b, 0)
	T.Root = CFrame.new(rootOff)
	local Rh = CFrame.Angles(0, 0, r(1.2 * math.sin(TAU * u + 1)))
	T.Hips = Rh
	for side, L in legs do
		local ankle, R = footPose(L, Vector3.new(L.A.X, 0, L.A.Z), 0, 0, nil)
		solveLeg(T, side, L, Rh, rootOff, ankle, R, 0)
	end
	T.Spine = Rh:Inverse() * CFrame.Angles(r(-8), 0, 0)
	T.Spine1 = CFrame.Angles(r(-3 + 0.8 * b), 0, 0)
	T.Spine2 = CFrame.Angles(r(-2 + 1.6 * b), 0, 0)
	T.Neck = CFrame.Angles(r(12 - 1.2 * b), r(3 * math.sin(TAU * u * 2 + 0.4)), 0)
	T.Head = CFrame.Angles(r(1), r(2 * math.sin(TAU * u * 2 + 0.9)), 0)
	arms(T, 0.12 * math.sin(TAU * u + 0.5), 0.12 * math.sin(TAU * u + 1.0), 0, 16)
	T.RightShoulder = T.RightShoulder * CFrame.Angles(0, 0, r(1.5 * b))
	T.LeftShoulder = T.LeftShoulder * CFrame.Angles(0, 0, r(-1.5 * b))
	return T
end

-- Разворот на месте на 90°: одна нога отводится назад по дуге, потом вторая, корпус ведёт.
-- Код в контроллере поворачивает HumanoidRootPart по той же кривой: 90° * smoothstep(t/TURN_TIME).
local TURN_TIME = 1.0
local function turn(sign)
	return function(u)
		local t = u * TURN_TIME
		local T = {}
		local theta = sign * r(90) * ss(t / TURN_TIME)
		local lead = if sign > 0 then "Left" else "Right"
		local st, yl = {}, {}
		for side in legs do
			local w0, w1 = 0.05, 0.5
			if side ~= lead then
				w0, w1 = 0.47, 0.93
			end
			local s = math.clamp((t / TURN_TIME - w0) / (w1 - w0), 0, 1)
			st[side] = s
			yl[side] = sign * r(90) * ss(s) - theta
		end
		local bump = 0
		for _, s in st do
			bump += math.sin(math.pi * s)
		end
		local rootOff = Vector3.new(0, -0.3 - 0.25 * bump, 0)
		T.Root = CFrame.new(rootOff)
		local Rh = CFrame.Angles(0, (yl.Right + yl.Left) * 0.5, 0)
		T.Hips = Rh
		for side, L in legs do
			local s, y = st[side], yl[side]
			local P = rotY(y) * Vector3.new(L.A.X, 0, L.A.Z + 0.6 * math.sin(math.pi * s))
			local ankle, R = footPose(L, P, y, 0, nil, 1.0 * math.sin(math.pi * s))
			solveLeg(T, side, L, Rh, rootOff, ankle, R, y)
		end
		local k = math.sin(math.pi * math.clamp(t / TURN_TIME, 0, 1))
		T.Spine = Rh:Inverse() * CFrame.Angles(r(-8), sign * r(8) * k, 0)
		T.Spine1 = CFrame.Angles(r(-3), sign * r(4) * k, 0)
		T.Spine2 = CFrame.Angles(r(-2), sign * r(4) * k, 0)
		T.Neck = CFrame.Angles(r(12), sign * r(6) * k, 0)
		T.Head = CFrame.Angles(r(1), sign * r(6) * k, 0)
		arms(T, 0.3 * k * sign, 0.3 * k * sign, 0, 16)
		return T
	end
end

local function build(name, sampler, duration, samples, loop, priority, attrs)
	local seq = Instance.new("KeyframeSequence")
	seq.Name = name
	seq.Loop = loop
	seq.Priority = priority
	for k, v in attrs do
		seq:SetAttribute(k, v)
	end
	local need = {}
	for n in sampler(0) do
		local b = bones[n]
		while b and b:IsA("Bone") do
			need[b] = true
			b = b.Parent
		end
	end
	for i = 0, samples do
		local u = if loop then (i % samples) / samples else i / samples
		local T = sampler(u)
		local kf = Instance.new("Keyframe")
		kf.Time = duration * i / samples
		local rp = Instance.new("Pose")
		rp.Name = rootPart.Name
		rp.Weight = 0
		rp.Parent = kf
		local made = {}
		local function poseFor(b)
			if made[b] then
				return made[b]
			end
			local parent = if b.Parent:IsA("Bone") then poseFor(b.Parent) else rp
			local ps = Instance.new("Pose")
			ps.Name = b.Name
			local cf = if T[b.Name] then toLocal(b.Name, T[b.Name]) else CFrame.identity
			ps.CFrame = CFrame.new(cf.Position / scale) * cf.Rotation
			ps.Weight = 1
			ps.EasingStyle = Enum.PoseEasingStyle.Linear
			ps.Parent = parent
			made[b] = ps
			return ps
		end
		for b in need do
			poseFor(b)
		end
		kf.Parent = seq
	end
	return seq
end

-- Все циклы ходьбы одной длины, чтобы фазы шагов совпадали при смешивании направлений.
local CYCLE = 1.0
local M, P = Enum.AnimationPriority.Movement, Enum.AnimationPriority.Idle
local specs = {
	{ "Bigfoot_WalkForward", gait(Vector3.new(0, 0, -1), 5.2, 0.55, 2.0, 0.5, 0), 5.2 / (0.55 * CYCLE) },
	{ "Bigfoot_WalkBackward", gait(Vector3.new(0, 0, 1), 3.4, 0.58, 1.5, 0.35, 0), 3.4 / (0.58 * CYCLE) },
	{ "Bigfoot_WalkRight", gait(Vector3.new(1, 0, 0), 2.0, 0.5, 1.3, 0.3, 0.35), 2.0 / (0.5 * CYCLE) },
	{ "Bigfoot_WalkLeft", gait(Vector3.new(-1, 0, 0), 2.0, 0.5, 1.3, 0.3, 0.35), 2.0 / (0.5 * CYCLE) },
}
local as = m:FindFirstChild("AnimSaves") or Instance.new("Model")
as.Name = "AnimSaves"
as.Parent = m
as:ClearAllChildren()
local report = {}
for _, s in specs do
	stats.maxReach = 0
	local seq = build(s[1], s[2], CYCLE, 40, true, M, { GroundSpeed = s[3] })
	seq.Parent = as
	table.insert(report, string.format("%s speed=%.2f reach=%.3f", s[1], s[3], stats.maxReach))
end
stats.maxReach = 0
build("Bigfoot_Idle", idle, 3.0, 60, true, P, {}).Parent = as
table.insert(report, string.format("Bigfoot_Idle reach=%.3f", stats.maxReach))
for _, t in { { "Bigfoot_TurnLeft", 1 }, { "Bigfoot_TurnRight", -1 } } do
	stats.maxReach = 0
	build(t[1], turn(t[2]), TURN_TIME, 30, false, Enum.AnimationPriority.Action, { TurnDegrees = t[2] * 90 }).Parent = as
	table.insert(report, string.format("%s reach=%.3f", t[1], stats.maxReach))
end
return table.concat(report, "\n")
