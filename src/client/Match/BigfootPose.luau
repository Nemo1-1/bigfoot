--!strict
-- A post-Animator layer on the original skinned skeleton. Each observer solves
-- the same pose from the replicated walk clock and server action timestamps.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Dash = require(ReplicatedStorage.Shared.BigfootDash)
local Grab = require(ReplicatedStorage.Shared.BigfootGrab)
local V = Vector3.new
local r = math.rad
local TAU = math.pi * 2
local SIDES = { Right = 1, Left = -1 }
local Pose = { STRIDE = 10.4 } -- studs travelled between successive right contacts

export type Rig = {
	bones: { [string]: Bone },
	bind: { [string]: CFrame },
	restore: { [Bone]: CFrame },
	run: number,
	phase: number,
	heldPose: number?,
	recovery: number?,
	previous: Vector3?,
	direction: Vector3,
}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

function Pose.new(root: BasePart): Rig
	local rig: Rig =
		{ bones = {}, bind = {}, restore = {}, direction = -Vector3.zAxis, run = 0, phase = 0 }
	for _, bone in root:GetDescendants() do
		if bone:IsA("Bone") then
			rig.bones[bone.Name] = bone
			rig.bind[bone.Name] = root.CFrame:ToObjectSpace(bone.WorldCFrame)
		end
	end
	return rig
end

-- Remove our layer before Animator evaluates, including when it throttles a frame.
function Pose.reset(rig: Rig)
	for bone, transform in rig.restore do
		bone.Transform = transform
	end
	table.clear(rig.restore)
end

local function write(
	rig: Rig,
	name: string,
	rotation: CFrame,
	offset: Vector3,
	weight: number,
	additive: boolean?
)
	local bone = rig.bones[name]
	local space = rig.bind[name].Rotation
	local change = space:Inverse() * (CFrame.new(offset) * rotation) * space
	local base = bone.Transform
	rig.restore[bone] = rig.restore[bone] or base
	bone.Transform = base:Lerp(if additive then change * base else change, weight)
end

local function rotate(a: Vector3, b: Vector3): CFrame
	local axis = a:Cross(b)
	if axis.Magnitude < 1e-5 then
		return CFrame.identity
	end
	return CFrame.fromAxisAngle(axis.Unit, math.atan2(axis.Magnitude, a:Dot(b)))
end

-- Two-link IK in root space. Elbows bend out/back, knees bend forward.
-- Solve with measured bind lengths instead of scaling limbs to unreachable goals.
local function limb(
	rig: Rig,
	a: string,
	b: string,
	c: string,
	origin: Vector3,
	target: Vector3,
	pole: Vector3,
	parent: CFrame,
	endRotation: CFrame?,
	weight: number
)
	local upper = rig.bind[b].Position - rig.bind[a].Position
	local lower = rig.bind[c].Position - rig.bind[b].Position
	local l1, l2 = upper.Magnitude, lower.Magnitude
	local axis = (target - origin).Unit
	local length =
		math.clamp((target - origin).Magnitude, math.abs(l1 - l2) + 0.01, l1 + l2 - 0.006)
	local along = (l1 * l1 - l2 * l2 + length * length) / (2 * length)
	local bend = (pole - axis * pole:Dot(axis)).Unit
	local joint = axis * along + bend * math.sqrt(math.max(0, l1 * l1 - along * along))
	local upperRot = rotate(upper, joint)
	local lowerRot = rotate(upperRot * lower, axis * length - joint) * upperRot
	write(rig, a, parent:Inverse() * upperRot, Vector3.zero, weight)
	write(rig, b, upperRot:Inverse() * lowerRot, Vector3.zero, weight)
	write(
		rig,
		c,
		if endRotation then lowerRot:Inverse() * endRotation else CFrame.identity,
		Vector3.zero,
		weight
	)
end

-- Stance lasts 34% of a full gait cycle. During stance move the sole back
-- exactly as fast as the ground. Roll off the toe, fold the knee early, then
-- extend the leg in front before contact (negative Z is forward).
local function runFoot(phase: number, sign: number, direction: Vector3): (Vector3, number)
	local stance = 0.34
	local travel, height, pitch
	if phase < stance then
		local heel = 1 - smooth(phase / 0.07)
		local toe = smooth((phase - 0.21) / (stance - 0.21))
		travel = 1.58 - Pose.STRIDE * phase + 0.32 * toe
		height = 0.06 * heel + 0.48 * toe
		pitch = 10 * heel - 42 * toe
	else
		local t = (phase - stance) / (1 - stance)
		local fold = math.sin(math.pi * t ^ 0.78)
		travel = -1.636 + 3.216 * smooth((t - 0.18) / 0.72) - 0.39 * math.sin(TAU * t)
		height = 0.48 - 0.42 * smooth(t) + 0.65 * fold
		pitch = -42 - 5 * fold + 52 * smooth((t - 0.32) / 0.62)
	end
	return V(sign * 0.95, -3.97 + height, 0) + direction * travel, pitch
end

local function body(rig: Rig, weight: number, direction: Vector3, dash: number?, grab: number?)
	local phase = rig.phase
	local cycle = phase * TAU
	local contact = (phase % 0.5) * 2
	local compression = (1 + math.cos(TAU * (contact - 0.27))) / 2
	local recoil = math.exp(-((contact - 0.24) / 0.17) ^ 2)
	local swing = math.cos(cycle - 0.19)
	local pelvis = CFrame.Angles(0, r(11 * swing), r(4 * math.sin(cycle)))
	local offset = V(0.13 * math.sin(cycle + 0.5), -0.34 - 0.34 * compression, 0)
	local lean = -21 - 5 * recoil
	local twist = -15 * swing
	local roll = -4 * math.sin(cycle)
	local load, flight, follow, hit, lift = 0, 0, 0, 0, 0
	if dash then
		load = smooth(dash / Dash.WINDUP)
		flight = math.clamp((dash - Dash.WINDUP) / Dash.TRAVEL, 0, 1)
		follow = Dash.sweep(flight)
		hit = smooth((flight - 0.72) / 0.28)
		pelvis = CFrame.Angles(0, r(-10 * load + 21 * follow), 0)
		offset = V(
			0.26 * load + 0.06 * follow,
			-0.24 - 0.79 * load + 0.7 * math.sin(math.pi * flight) - 0.13 * hit,
			0.38 * load - 0.81 * follow
		)
		lean, twist, roll =
			-14 - 18 * load - 6 * hit, 30 * load - 84 * follow, 7 * load - 15 * follow
	elseif grab then
		lift = Grab.lift(grab)
		pelvis = CFrame.Angles(0, r(-6), 0)
		offset = V(0.16, -1.52 + 1.24 * lift, -0.38 + 0.38 * lift)
		lean, twist, roll = -66 + 71 * lift, 16 - 27 * lift, -10 + 19 * lift
	end

	write(rig, "Root", CFrame.identity, offset, weight)
	write(rig, "Hips", pelvis, Vector3.zero, weight)
	local function pos(name: string): Vector3
		return rig.bind[name].Position
	end
	local function around(centre: string, child: string, rotation: CFrame): Vector3
		return rotation * (pos(child) - pos(centre))
	end
	-- Spread the twist over the spine. Keep the head looking down the attack line.
	local spine = CFrame.fromOrientation(r(lean * 0.55), r(twist * 0.34), r(roll * 0.4))
	local mid = CFrame.fromOrientation(r(lean * 0.82), r(twist * 0.7), r(roll * 0.75))
	local chest = CFrame.fromOrientation(r(lean), r(twist), r(roll))
	local head = CFrame.Angles(r(lean * 0.24), r(twist * 0.2), r(roll * 0.35))
	write(rig, "Spine", pelvis:Inverse() * spine, Vector3.zero, weight)
	write(rig, "Spine1", spine:Inverse() * mid, Vector3.zero, weight)
	write(rig, "Spine2", mid:Inverse() * chest, Vector3.zero, weight)
	write(rig, "Neck", chest:Inverse() * head, Vector3.zero, weight)
	write(rig, "Head", CFrame.Angles(r(-lean * 0.12), 0, 0), Vector3.zero, weight)
	local hips = pos("Hips") + offset
	local thorax = hips
		+ around("Hips", "Spine", pelvis)
		+ around("Spine", "Spine1", spine)
		+ around("Spine1", "Spine2", mid)
	for side, sign in SIDES do
		local hip = hips + around("Hips", side .. "UpLeg", pelvis)
		local shoulderWidth = V(0.14 * sign, 0, 0)
		local shoulder = thorax + around("Spine2", side .. "Arm", chest) + chest * shoulderWidth
		write(rig, side .. "Shoulder", CFrame.identity, shoulderWidth, weight)
		local foot, pitch, hand
		if dash then
			local push = smooth(flight / 0.42)
			if sign == 1 then
				foot = V(
					1.12,
					-3.97 + 0.45 * math.sin(math.pi * load) + 1.44 * math.sin(math.pi * flight),
					0.17 + 1.85 * load - 3.38 * smooth(flight)
				)
				pitch = -38 * math.sin(math.pi * flight)
				hand = shoulder + V(0.88, -2.12, -1.48 * load + 3.2 * follow)
			else
				foot = V(
					-1.12,
					-3.97 + 0.92 * math.sin(math.pi * flight),
					0.17 + 1.70 * push - 0.6 * hit
				)
				pitch = -38 * push + 32 * hit
				hand = (shoulder + V(-2.3, -1.28, 1.15)):Lerp(Dash.hand(flight), push)
			end
		elseif grab then
			foot = V(sign * 1.17, -3.97, -sign * 0.52)
			pitch = 0
			hand = if sign == 1
				then Grab.hand(grab)
				else shoulder + V(-1.26, -1.25 - 0.7 * lift, 1.55 - 3.4 * lift)
		else
			foot, pitch = runFoot((phase + (if sign == 1 then 0 else 0.5)) % 1, sign, direction)
			local arm = sign * math.cos(cycle - 0.35)
			local lag = sign * math.cos(cycle - 0.74)
			hand = shoulder
				+ V(
					sign * (0.58 + 0.39 * arm),
					-2.1 - 0.28 * lag + 0.42 * arm * arm,
					1.5 * arm - 0.32
				)
		end
		limb(
			rig,
			side .. "UpLeg",
			side .. "Leg",
			side .. "Foot",
			hip,
			foot,
			V(sign * 0.18, 0, -1),
			pelvis,
			CFrame.Angles(r(pitch), 0, 0),
			weight
		)
		limb(
			rig,
			side .. "Arm",
			side .. "ForeArm",
			side .. "Hand",
			shoulder,
			hand,
			V(sign * 0.75, -0.5, 1),
			chest,
			nil,
			weight
		)
	end
end

function Pose.step(rig: Rig, character: Model, root: BasePart, walk: AnimationTrack?, dt: number)
	if not rig.bones.LeftHand or not rig.bones.RightToe then
		return
	end
	local now = workspace:GetServerTimeNow()
	local d = character:GetAttribute("Dashing") and character:GetAttribute("DashStartedAt")
	local g = character:GetAttribute("Grabbing") and character:GetAttribute("GrabStartedAt")
	local dash = if typeof(d) == "number" then math.max(0, now - d) else nil
	local grab = if typeof(g) == "number" then math.max(0, now - g) else nil
	local world = root.AssemblyLinearVelocity
	-- Other clients can receive position-only snapshots from Chrono.
	if rig.previous and world.Magnitude < 0.1 and dt > 0 then
		local measured = (root.Position - rig.previous) / dt
		if measured.Magnitude < 35 then
			world = measured
		end
	end
	rig.previous = root.Position
	local velocity = root.CFrame:VectorToObjectSpace(world) * V(1, 0, 1)
	local speed = velocity.Magnitude
	-- Keep the previous foot path through a reversal, contracting through the
	-- passing stance instead of flipping the leg to the opposite side.
	if speed > 1 and not dash and not grab then
		rig.direction = rig.direction:Lerp(velocity.Unit, 1 - math.exp(-18 * dt))
	end
	local working = dash ~= nil or grab ~= nil
	local running = not working
		and character:GetAttribute("Sprinting")
		and not character:GetAttribute("Crouching")
	local target = if running then smooth((speed - 9) / 6) else 0
	rig.run += (target - rig.run) * (1 - math.exp(-14 * dt))
	if walk and walk.Length > 0 then
		rig.phase = walk.TimePosition / walk.Length
	else
		rig.phase = (rig.phase + dt * speed / Pose.STRIDE) % 1
	end
	if grab then
		rig.heldPose = grab
		rig.recovery = now
	elseif dash then
		rig.heldPose = nil
	end
	-- Keep the standing silhouette underneath every overlay, even at zero speed.
	if not character:GetAttribute("Crouching") then
		for side, sign in SIDES do
			write(
				rig,
				side .. "Shoulder",
				CFrame.Angles(0, 0, r(sign * 4)),
				V(sign * 0.15, 0, 0),
				1,
				true
			)
		end
	end
	if working then
		local weight = if dash
			then smooth(dash / 0.12) * (1 - smooth(
				(dash - Dash.WINDUP - Dash.TRAVEL) / Dash.RECOVERY
			))
			else smooth((grab or 0) / 0.14)
		body(rig, weight, -Vector3.zAxis, dash, grab)
	elseif rig.heldPose and rig.recovery and now - rig.recovery < 0.27 then
		body(rig, 1 - smooth((now - rig.recovery) / 0.27), -Vector3.zAxis, nil, rig.heldPose)
	elseif rig.run > 0.01 then
		body(rig, rig.run, rig.direction, nil, nil)
	end
end

return Pose
