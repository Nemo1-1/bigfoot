local CF, V, A = CFrame.new, Vector3.new, CFrame.Angles
local pi = math.pi
local function smooth(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local function cable(stage)
	local line = Instance.new("Part")
	line.Name = "Lifeline"
	line.Color = Color3.fromRGB(49, 43, 34)
	line.Material = Enum.Material.Fabric
	line.Anchored = true
	line.CanCollide = false
	line.CanTouch = false
	line.CanQuery = false
	line.Parent = stage
	local endcap = line:Clone()
	endcap.Size = V(0.21, 0.49, 0.21)
	endcap.Color = Color3.fromRGB(230, 146, 35)
	endcap.Parent = stage
	return function(a, b)
		local length = (b - a).Magnitude
		if length < 0.05 then
			line.Transparency = 1
			endcap.Transparency = 1
			return
		end
		line.Transparency = 0
		endcap.Transparency = 0
		line.Size = V(0.115, 0.115, length)
		line.CFrame = CFrame.lookAt((a + b) / 2, b, Vector3.xAxis)
		endcap.CFrame = CF(b)
	end
end

local function climber(stage, actor, index, count, center)
	local joints = {}
	local root = actor.PrimaryPart
	local hum = actor.Humanoid
	local classic = hum.RigType == Enum.HumanoidRigType.R6
	local height = if classic
		then root.Size.Y / 2 + actor["Left Leg"].Size.Y
		else root.Size.Y / 2 + hum.HipHeight
	for _, m in actor:GetDescendants() do
		if m:IsA("Motor6D") and m.Part1 then
			joints[m.Part1.Name] = { m, m.C0 }
			m.Transform = CF()
		end
	end
	local function pose(name, rotation)
		local j = joints[name]
		if j then
			j[1].C0 = CF(j[2].Position) * rotation * j[2].Rotation
		end
	end
	local line = cable(stage)
	local lane = index - (count + 1) / 2
	local x = lane * 2.08
	local delay = (index - 1) * 0.64
	local base = center + V(x, height, 1.72 - 0.12 * math.abs(lane))
	local seats = {
		V(-4.95, 3.05, 1.49),
		V(-4.95, 3.05, -1.49),
		V(-1.25, 3.05, -2.44),
		V(1.76, 3.05, -2.44),
		V(-1.6, 2.54, 2.78),
	}
	actor:ScaleTo(actor:GetScale() * 0.93)
	height *= 0.93
	return function(t, ship)
		local drop = smooth((t - 8.65 - index * 0.095) / 1.29)
		local turn = smooth((t - 3.12 - index * 0.073) / 0.53)
		local body = smooth((t - 3.38 - index * 0.073) / 1.31)
		local square = smooth((t - 7.04 - index * 0.065) / 1.72)
		local reach = smooth((t - 10.35 - delay) / 0.72)
		local u = math.clamp((t - 11.04 - delay) / 3.67, 0, 1)
		local pull = smooth(u - 0.011 * math.sin(12 * pi * u))
		local board = smooth((t - 14.18 - delay) / 0.68)
		local stop = 1 - smooth((u - 0.81) / 0.19)
		local stride = math.sin(6 * pi * u) * reach * stop
		local a = ship:PointToWorldSpace(V(1.49 + x * 0.54, 6.05, 5.51))
		local b = center
			+ V(
				x + 0.32 * math.sin(t * 3 + index) * (1 - reach),
				0.48,
				0.63 - 0.15 * math.abs(lane) + 0.26 * math.sin(4 * t + index) * (1 - reach)
			)
		local retract = smooth((t - 14.72 - delay) / 1.24)
		line(a, a:Lerp(b, drop * (1 - retract)))
		local sit = smooth((t - 14.86 - delay) / 0.66)
		if sit > 0 then
			local seat = ship
				* CF(seats[index])
				* A(0, if index <= 2 then -pi / 2 elseif index == 5 then 0 else pi, 0)
			actor:PivotTo((ship * CF(1.39, 3.08, 1.75) * A(-0.415, 0, 0)):Lerp(seat, sit))
			pose("Head", A(0.04, 0.23 * math.sin(t * 2 + index), 0))
			for _, side in { "Left", "Right" } do
				pose(side .. "UpperArm", A(0.32, 0, 0))
				pose(side .. " Arm", A(0.35, 0, 0))
				pose(side .. "UpperLeg", A(1.4, 0, 0))
				pose(side .. "LowerLeg", A(-1.32, 0, 0))
				pose(side .. " Leg", A(1.39, 0, 0))
			end
			return
		end
		local p = base:Lerp(a + V(0, -2.75, 1.09), pull)
			+ V(0.081 * stride, 0.049 * math.sin(t * 3 + index) + 0.12 * stride ^ 2, -0.13 * reach)
		p = p:Lerp(ship:PointToWorldSpace(V(1.39, 3.08, 1.75)), board)
		local yaw = 2.83 - 1.47 * body - 1.36 * square
		local frame = CF(p) * A(0, yaw, 0) * A(-0.135 * reach - 0.28 * board, 0, 0.053 * stride)
		actor:PivotTo(frame)
		pose(
			"Head",
			A(
				0.055 + 0.39 * turn + 0.31 * square - 0.37 * reach - 0.26 * board,
				-0.83 * (turn - body) - 0.39 * (body - square),
				0.04 * math.sin(2 * t + index)
			)
		)
		pose("UpperTorso", A(-0.12 * reach, -0.3 * (turn - body), 0.08 * stride))
		for _, side in { "Left", "Right" } do
			local sign = if side == "Left" then -1 else 1
			local swing = stride * sign
			local arm = A(
				0.08 + 0.061 * math.sin(2 * t + index) + reach * (2.2 + 0.59 * swing) - board * 0.9,
				0,
				-sign * 0.57 * reach
			)
			pose(side .. "UpperArm", arm)
			pose(side .. "LowerArm", A(0.12 + 0.58 * reach, 0, 0))
			local j = joints[side .. " Arm"]
			if classic and j then
				-- Aim the arm down its local Y axis from the shoulder, alternating the loaded hand.
				local motor, rest = j[1], j[2]
				local at = V(sign * 1.09, 0.65, 0)
				local grip = frame:PointToObjectSpace(
					b:Lerp(a, math.clamp((p.Y + 1.63 + 0.61 * swing - b.Y) / (a.Y - b.Y), 0, 1))
				)
				local down = (grip - at).Unit
				local right = V(1, 0, 0):Cross(down).Unit
				local r = CFrame.fromMatrix(at, right, -down) * A(0, pi / 2, 0)
				local target = r * CF(0, -motor.Part1.Size.Y * 0.49, 0) * motor.C1
				motor.C0 = (
					CF(rest.Position)
					* A(0.09 * math.sin(2.8 * t + index), 0, 0)
					* rest.Rotation
				):Lerp(target, reach * (1 - board * 0.6))
			end
			local lift = reach * (0.42 - 0.38 * swing) + 0.44 * board
			local leg = A(lift, 0, sign * 0.13 * reach)
			pose(side .. "UpperLeg", leg)
			pose(side .. "LowerLeg", A(-lift * 1.19, 0, 0))
			pose(side .. " Leg", A(lift * 0.65, 0, sign * 0.11 * reach))
		end
	end
end

local function pursuit(beast, scene, center)
	local root = beast.PrimaryPart
	local animator = beast.Humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = beast.Humanoid
	local function track(name)
		local clip = Instance.new("Animation")
		clip.AnimationId = beast:GetAttribute(name)
		local animation = animator:LoadAnimation(clip)
		animation.Priority = Enum.AnimationPriority.Movement
		animation.Looped = true
		animation:Play(0, if name == "Idle" then 1 else 0.001, 1)
		return animation
	end
	local idle, run = track("Idle"), track("Walk")
	local bone = beast:FindFirstChild("Head", true)
	if not (bone and bone:IsA("Bone")) then
		for _, obj in beast:GetDescendants() do
			if obj:IsA("Bone") and obj.Name == "Head" then
				bone = obj
				break
			end
		end
	end
	local rest = bone.CFrame
	local axis = root.CFrame:ToObjectSpace(bone.WorldCFrame).Rotation
	local native = beast:GetAttribute("Stride") or 8.27
	local function step(id, volume, rate)
		local s = Instance.new("Sound")
		s.SoundId = "rbxassetid://" .. id
		s.Volume = volume
		s.PlaybackSpeed = rate
		s.RollOffMinDistance = 18
		s.RollOffMaxDistance = 85
		s.Parent = root
		return s
	end
	local dirt = step("83249973538428", 0.52, 0.79)
	local hit = step("9113524242", 0.21, 0.76)
	local last = 0
	return function(t, heli)
		local elapsed = math.max(0, t - 27.36)
		local u = math.min(1, elapsed / 1.18)
		local weight = smooth(u) * (1 - smooth((t - 30.99) / 0.49))
		-- Integral of the same smoothstep that drives the stride rate.
		local d = math.min(48, 13.6 * (1.18 * (u ^ 3 - 0.5 * u ^ 4) + math.max(0, elapsed - 1.18)))
		local i = math.floor(d / 2)
		local lo, hi = scene:GetAttribute("Ground" .. i), scene:GetAttribute("Ground" .. (i + 1))
		local floor = lo + (hi - lo) * (d / 2 - i)
		local pos = center + V(41 + d, floor + beast.Humanoid.HipHeight + root.Size.Y / 2, -12)
		local look = heli - pos
		local pitch = math.clamp(math.atan2(look.Y, math.max(1, look.X)), 0, 1.02)
		local lean = 0.21 * smooth((t - 26.97) / 0.74) - 0.095 * weight
		beast:PivotTo(
			CF(pos) * A(0, -pi / 2 + 0.22 * (1 - smooth((t - 24) / 2.6)), 0) * A(-lean, 0, 0)
		)
		bone.CFrame = rest
			* axis:Inverse()
			* A(
				pitch * (0.83 - 0.52 * weight),
				math.clamp(math.atan2(look.Z, math.max(1, look.X)), -0.48, 0.48),
				0
			)
			* axis
		idle:AdjustWeight(1 - weight, 0.07)
		run:AdjustWeight(weight, 0.07)
		run:AdjustSpeed(math.max(0.01, weight * 13.6 / native))
		if run.Length > 0 then
			local phase = math.floor(2 * run.TimePosition / run.Length)
			if phase ~= last and weight > 0.22 and d < 48 then
				dirt:Play()
				hit:Play()
			end
			last = phase
		end
		return pos
	end
end
return function(stage, scene, center)
	local actors = {}
	for i = 1, scene:GetAttribute("Count") do
		actors[i] = climber(stage, stage["Rider" .. i], i, scene:GetAttribute("Count"), center)
	end
	local chase = pursuit(stage.Bigfoot, scene, center)
	return function(t, ship)
		for _, update in actors do
			update(t, ship)
		end
		return chase(t, ship.Position)
	end
end
