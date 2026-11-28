-- Генератор цикла ходьбы Бигфута v2 (запускать в Studio, Edit, через командную строку или MCP execute_luau).
-- Ноги: заданная траектория стопы + аналитическая IK (опорная стопа стоит на земле и равномерно уходит назад).
-- Результат: workspace.Bigfoot.AnimSaves.Bigfoot_Walk (и копия в ServerStorage.RBX_ANIMSAVES.Bigfoot).
-- ВАЖНО: Animator умножает смещения поз на Model:GetScale() — поэтому сдвиги в позах делим на масштаб.
local m = workspace.Bigfoot
local rootPart = m.PrimaryPart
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
local CYCLE, SAMPLES = 1.25, 40
local D = 0.58 -- доля опоры
local S = 4.2 -- ход стопы за опору (стады); скорость по земле = S / (D * CYCLE) ≈ 5.8 стада/с
local LIFT = 1.9 -- подъём стопы на шаге
local HEEL = Vector2.new(-0.95, 0.35) -- (dy, dz) пятка от лодыжки
local function toLocal(n, R)
	local W = rest[n]
	return W:Inverse() * R * W
end
local function rot(v, a)
	return Vector2.new(v.X * math.cos(a) - v.Y * math.sin(a), v.X * math.sin(a) + v.Y * math.cos(a))
end
local function ang(v)
	return math.atan2(-v.Y, -v.X)
end
local function ss(t)
	return t * t * (3 - 2 * t)
end

local legs = {}
for _, side in { "Right", "Left" } do
	local H, K, A, T = pos[side .. "UpLeg"], pos[side .. "Leg"], pos[side .. "Foot"], pos[side .. "Toe"]
	local hk = Vector2.new(K.Y - H.Y, K.Z - H.Z)
	local ka = Vector2.new(A.Y - K.Y, A.Z - K.Z)
	local toe = Vector2.new(T.Y - A.Y - 0.25, T.Z - A.Z)
	legs[side] = {
		H = H, A = A, L1 = hk.Magnitude, L2 = ka.Magnitude, a1r = ang(hk), a2r = ang(ka),
		toe = toe, ground = A.Y + math.min(HEEL.X, toe.X),
	}
end
local hipsPivot = pos.Hips

local function footAt(L, u)
	local zFront, zBack = L.A.Z - S / 2, L.A.Z + S / 2
	local function settle(z, p, pivotHeel)
		local heel, toe = rot(HEEL, r(p)), rot(L.toe, r(p))
		local y = L.ground - math.min(heel.X, toe.X)
		local corr = if pivotHeel then (HEEL.Y - heel.Y) else (L.toe.Y - toe.Y)
		return y, z + corr
	end
	if u < D then
		local s = u / D
		local z = zFront + (zBack - zFront) * s
		local p = 0
		if s < 0.1 then
			p = 12 * (1 - s / 0.1)
		elseif s > 0.75 then
			p = -32 * ((s - 0.75) / 0.25) ^ 1.3
		end
		local y, zz = settle(z, p, p > 0)
		return y, zz, p
	else
		local s = (u - D) / (1 - D)
		local y0, z0 = settle(zBack, -32, false)
		local y1, z1 = settle(zFront, 12, true)
		local e = ss(s)
		local z = z0 + (z1 - z0) * e
		local y = y0 + (y1 - y0) * e + LIFT * math.sin(math.pi * s ^ 0.8)
		local p = -32 + 44 * ss(s) - 12 * math.sin(math.pi * s)
		return y, z, p
	end
end

local function jolt(u, lag)
	local x = (u - lag) % 0.5
	return math.exp(-((x - 0.06) / 0.05) ^ 2)
end

local function sample(u)
	local T = {}
	local c = math.cos(TAU * u)
	local dy = -0.3 - 0.5 * (0.5 + 0.5 * math.cos(TAU * 2 * (u - 0.1)))
	local rootOff = Vector3.new(0.06 * math.sin(TAU * u), dy, 0)
	T.Root = CFrame.new(rootOff)
	local Rh = CFrame.Angles(0, r(4 * c), 0) * CFrame.Angles(0, 0, r(2.5 * math.sin(TAU * u)))
	T.Hips = Rh
	for side, L in legs do
		local lu = if side == "Right" then u else (u + 0.5) % 1
		local ay, az, p = footAt(L, lu)
		local hp = rootOff + hipsPivot + (Rh * (L.H - hipsPivot))
		local v = Vector2.new(ay - hp.Y, az - hp.Z)
		local d = math.clamp(v.Magnitude, math.abs(L.L1 - L.L2) + 1e-3, (L.L1 + L.L2) * 0.999)
		local base = ang(v)
		local a1 = base + math.acos(math.clamp((L.L1 ^ 2 + d ^ 2 - L.L2 ^ 2) / (2 * L.L1 * d), -1, 1))
		local a2 = base - math.acos(math.clamp((L.L2 ^ 2 + d ^ 2 - L.L1 ^ 2) / (2 * L.L2 * d), -1, 1))
		T[side .. "UpLeg"] = Rh:Inverse() * CFrame.Angles(a1 - L.a1r, 0, 0)
		T[side .. "Leg"] = CFrame.Angles((a2 - a1) - (L.a2r - L.a1r), 0, 0)
		T[side .. "Foot"] = CFrame.Angles(r(p) - (a2 - L.a2r), 0, 0)
	end
	local j, jl = jolt(u, 0), jolt(u, 0.05)
	T.Spine = Rh:Inverse() * CFrame.Angles(r(-8 - 2.5 * j), r(-2 * c), 0)
	T.Spine1 = CFrame.Angles(r(-3), r(-1.5 * c), 0)
	T.Spine2 = CFrame.Angles(r(-2 - 1.5 * jl), r(-1.5 * c), 0)
	T.Neck = CFrame.Angles(r(12 + 1.5 * j), r(5 * c), 0)
	T.Head = CFrame.Angles(r(1 - 3 * jl), 0, 0)
	local sw = -math.cos(TAU * (u - 0.06))
	local swl = -math.cos(TAU * (u - 0.14))
	T.RightShoulder = CFrame.Angles(0, r(4 * sw), r(-1.5 * jl))
	T.LeftShoulder = CFrame.Angles(0, r(4 * sw), r(1.5 * jl))
	T.RightArm = CFrame.Angles(r(6 + 16 * sw), 0, 0) * CFrame.Angles(0, 0, r(-24))
	T.LeftArm = CFrame.Angles(r(6 - 16 * sw), 0, 0) * CFrame.Angles(0, 0, r(24))
	T.RightForeArm = CFrame.Angles(r(38 + 10 * swl + 6 * jl), 0, 0)
	T.LeftForeArm = CFrame.Angles(r(38 - 10 * swl + 6 * jl), 0, 0)
	T.RightHand = CFrame.Angles(r(8 * swl), 0, 0)
	T.LeftHand = CFrame.Angles(r(-8 * swl), 0, 0)
	return T
end

local scale = m:GetScale()
local seq = Instance.new("KeyframeSequence")
seq.Name = "Bigfoot_Walk"
seq.Loop = true
seq.Priority = Enum.AnimationPriority.Movement
local need = {}
for n in sample(0) do
	local b = bones[n]
	while b and b:IsA("Bone") do
		need[b] = true
		b = b.Parent
	end
end
for i = 0, SAMPLES do
	local T = sample((i % SAMPLES) / SAMPLES)
	local kf = Instance.new("Keyframe")
	kf.Time = CYCLE * i / SAMPLES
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
local as = m:FindFirstChild("AnimSaves") or Instance.new("Model")
as.Name = "AnimSaves"
as.Parent = m
local old = as:FindFirstChild("Bigfoot_Walk")
if old then
	old:Destroy()
end
seq.Parent = as
