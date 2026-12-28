--!strict
-- The item in your own hands. First person draws a copy of the item rig and two arms under the
-- camera; the character's real arms and the server's held copy are hidden for you only.
-- Everything is posed in code each frame: pose + clip + sway + bob + recoil.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Clips = require(script.Parent.Clips)
local Hinges = require(script.Parent.Hinges)

local ViewModel = {}

local ARM = Vector3.new(0.48, 2, 0.48)
local SHOULDER = Vector3.new(0.62, -1.9, 0.3) -- camera space, mirrored for the left arm
local POCKET = Vector3.new(-0.5, -1.2, -0.45)
local HOLSTER_TIME = 0.14
local EQUIP_TIME = 0.32
local AIM_RATE = 11
local BLEND_RATE = 9
local STRIDE = 7 -- studs per stride, same as the camera bob

type Piece = { part: BasePart, offset: CFrame }
type View = {
	name: string,
	model: Model,
	arms: Model,
	right: BasePart,
	left: BasePart,
	pieces: { Piece },
	points: { [string]: Vector3 },
	scale: number,
	hasCylinder: boolean,
	prop: BasePart,
}
type Playing = { clip: Clips.Clip, at: number, time: number, name: string }

export type Motion = {
	speed: number,
	running: boolean,
	grounded: boolean,
	visible: boolean,
	flashlight: boolean,
	aiming: boolean,
	loaded: boolean, -- false hides the rounds
}

local player = Players.LocalPlayer
local view: View? = nil
local wanted: string? = nil
local playing: Playing? = nil
local lastBase = CFrame.identity
local aim, run, blocked, phase, bob = 0, 0, 0, 0, 0
local swayX, swayY = 0, 0
local lastLook = CFrame.identity
local back, backSpeed, tip, tipSpeed = 0, 0, 0, 0
local fromPose: { p: Vector3, r: Vector3 } = { p = Vector3.zero, r = Vector3.zero }
local shownPose = fromPose
local blendAt = 0
local hiddenParts: { [BasePart]: boolean } = {}

local function approach(value: number, target: number, rate: number, dt: number): number
	return value + (target - value) * (1 - math.exp(-rate * dt))
end

local function degrees(r: Vector3): CFrame
	return CFrame.fromOrientation(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
end

local function makeArms(): (Model, BasePart, BasePart)
	local arms = Instance.new("Model")
	arms.Name = "ViewArms"
	local character = player.Character
	local function arm(name: string): BasePart
		local part = Instance.new("Part")
		part.Name = name
		part.Size = ARM
		part.Anchored = true
		part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		part.CastShadow = false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		local own = character and character:FindFirstChild(name)
		if own and own:IsA("BasePart") then
			part.Color = own.Color
			part.Material = own.Material
		end
		part.Parent = arms
		return part
	end
	local right, left = arm("Right Arm"), arm("Left Arm")
	-- A Humanoid is what makes Roblox draw clothing on the arms.
	local humanoid = Instance.new("Humanoid")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.EvaluateStateMachine = false
	humanoid.Parent = arms
	if character then
		for _, class in { "Shirt", "BodyColors" } do
			local found = character:FindFirstChildOfClass(class :: any)
			if found then
				found:Clone().Parent = arms
			end
		end
	end
	return arms, right, left
end

local function build(name: string, camera: Camera): View?
	local rigs = ReplicatedStorage:FindFirstChild("ItemRigs")
	local source = rigs and rigs:FindFirstChild(name)
	if not source or not source:IsA("Model") then
		return nil
	end
	local model = source:Clone()
	local grip = model:FindFirstChild("Grip")
	if not grip or not grip:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	local pieces: { Piece } = {}
	local points: { [string]: Vector3 } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("Weld") and item.Name == "ItemWeld" and item.Part1 then
			local part, at = item.Part1, item.C0
			table.insert(pieces, { part = part, offset = at })
			local half = part.Size / 2
			local reach = at.XVector:Abs() * half.X
				+ at.YVector:Abs() * half.Y
				+ at.ZVector:Abs() * half.Z
			low, high = low:Min(at.Position - reach), high:Max(at.Position + reach)
		end
	end
	if #pieces == 0 then
		model:Destroy()
		return nil
	end
	local size = high - low
	local pose = Clips.pose(name)
	local longest = math.max(size.X, size.Y, size.Z, 0.01)
	local scale = math.min(1.06, math.max(pose.LENGTH, 1.6) / longest)
	for _, item in grip:GetChildren() do
		if item:IsA("Attachment") then
			points[item.Name] = item.Position * scale
		end
	end
	local hasCylinder = false
	for _, piece in pieces do
		local part = piece.part
		local at = piece.offset
		piece.offset = CFrame.new(at.Position * scale) * at.Rotation
		part.Size *= scale
		for _, child in part:GetDescendants() do
			if child:IsA("SpecialMesh") then
				child.Scale *= scale
			elseif child:IsA("JointInstance") then
				child:Destroy()
			end
		end
		part.Anchored = true
		hasCylinder = hasCylinder or part.Name == "Revolver_3"
	end
	grip.Anchored = true
	model.Name = "ViewItem"

	local prop = Instance.new("Part")
	prop.Name = "Round"
	prop.Shape = Enum.PartType.Cylinder
	prop.Material = Enum.Material.Metal
	prop.Anchored = true
	prop.CanCollide, prop.CanTouch, prop.CanQuery = false, false, false
	prop.CastShadow = false
	prop.Transparency = 1
	prop.Parent = model

	local arms, right, left = makeArms()
	arms.Parent = camera
	model.Parent = camera
	return {
		name = name,
		model = model,
		arms = arms,
		right = right,
		left = left,
		pieces = pieces,
		points = points,
		scale = scale,
		hasCylinder = hasCylinder,
		prop = prop,
	}
end

local function destroy()
	if view then
		view.model:Destroy()
		view.arms:Destroy()
		view = nil
	end
	playing = nil
end

-- What the survivor holds now; nil for empty hands. The old item is put away first.
function ViewModel.equip(name: string?)
	if name == wanted then
		return
	end
	wanted = name
	local current = view
	if current then
		ViewModel.play("Holster", HOLSTER_TIME)
	end
end

function ViewModel.current(): string?
	return wanted
end

function ViewModel.play(name: string, time: number)
	local current = view
	if not current then
		return
	end
	local clip = Clips.get(current.name, name)
	if clip then
		-- Start from the pose on screen, so clips never snap.
		fromPose = shownPose
		blendAt = os.clock()
		playing = { clip = clip, at = os.clock(), time = math.max(time, 0.01), name = name }
	end
end

function ViewModel.stop()
	if playing and playing.name ~= "Holster" then
		fromPose = shownPose
		blendAt = os.clock()
		playing = nil
	end
end

function ViewModel.isPlaying(name: string): boolean
	return playing ~= nil and playing.name == name and os.clock() - playing.at < playing.time
end

-- backwards in studs, up in degrees
function ViewModel.kick(distance: number, pitch: number)
	backSpeed += distance * 34
	tipSpeed += pitch * 30
end

function ViewModel.aimShare(): number
	return aim
end

-- World position of a rig point, for flashes and jets.
function ViewModel.point(name: string): Vector3?
	local current = view
	local point = current and current.points[name]
	return if current and point then lastBase * point else nil
end

function ViewModel.muzzleFrame(): CFrame?
	local position = ViewModel.point("Muzzle")
	return if position then CFrame.new(position) * lastBase.Rotation else nil
end

local function hideBody(active: boolean, leftShown: boolean)
	local character = player.Character
	local set: { [BasePart]: boolean } = {}
	if active and character then
		local function hide(root: Instance?)
			if not root then
				return
			end
			if root:IsA("BasePart") then
				set[root] = true
			end
			for _, part in root:GetDescendants() do
				if part:IsA("BasePart") then
					set[part] = true
				end
			end
		end
		hide(character:FindFirstChild("Right Arm"))
		hide(character:FindFirstChild("HeldItem"))
		if leftShown then
			hide(character:FindFirstChild("Left Arm"))
			hide(character:FindFirstChild("HeldFlashlight"))
		end
	end
	for part in hiddenParts do
		if not set[part] and part.Parent then
			part.LocalTransparencyModifier = 0
		end
	end
	for part in set do
		part.LocalTransparencyModifier = 1
	end
	hiddenParts = set
end

local function placeArm(hand: Vector3, side: number, camera: CFrame): CFrame
	local shoulder = Vector3.new(SHOULDER.X * side, SHOULDER.Y, SHOULDER.Z)
	local up = (shoulder - hand).Unit
	local right = Vector3.xAxis - up * up.X
	right = if right.Magnitude > 0.01 then right.Unit else Vector3.zAxis
	return camera * CFrame.fromMatrix(hand + up * (ARM.Y / 2 - 0.07), right, up)
end

local function spring(value: number, speed: number, dt: number): (number, number)
	-- Fixed small steps keep the spring stable at low frame rates.
	local steps = math.max(1, math.ceil(dt / 0.008))
	local h = dt / steps
	for _ = 1, steps do
		speed += (-260 * value - 26 * speed) * h
		value += speed * h
	end
	return value, speed
end

function ViewModel.update(dt: number, camera: Camera, motion: Motion)
	local clock = os.clock()
	local current = view
	local clip = playing
	if current and current.name ~= wanted then
		if not clip or clip.name ~= "Holster" or clock - clip.at >= clip.time then
			destroy()
			current, clip = nil, nil
		end
	end
	if not current and wanted then
		view = build(wanted, camera)
		current = view
		if current then
			shownPose = { p = Vector3.new(0.1, -0.75, 0.35), r = Vector3.new(-52, 18, 0) }
			ViewModel.play("Equip", EQUIP_TIME)
			clip = playing
			aim, back, backSpeed, tip, tipSpeed = 0, 0, 0, 0, 0
		end
	end
	if not current then
		hideBody(false, false)
		return
	end
	if clip and not clip.clip.hold and clock - clip.at >= clip.time then
		fromPose = shownPose
		blendAt = clock
		playing, clip = nil, nil
	end

	-- Slow blends ------------------------------------------------------------------------------
	local pose = Clips.pose(current.name)
	local busy = clip ~= nil and clip.name ~= "Equip" and clip.name ~= "Dry"
	aim = approach(aim, if motion.aiming then 1 else 0, AIM_RATE, dt)
	run = approach(
		run,
		if motion.running and not busy and not motion.aiming then 1 else 0,
		BLEND_RATE,
		dt
	)
	bob = approach(bob, if motion.grounded then math.clamp(motion.speed / 10, 0, 1.6) else 0, 8, dt)
	phase = (phase + dt * motion.speed / STRIDE * 2 * math.pi) % (2 * math.pi)
	back, backSpeed = spring(back, backSpeed, dt)
	tip, tipSpeed = spring(tip, tipSpeed, dt)

	-- Something right in front of the face: tuck the item in instead of poking through.
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { player.Character :: Instance }
	params.RespectCanCollide = true
	local wall = workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * 2, params)
	local near = if wall then math.clamp((2 - wall.Distance) / 1.1, 0, 1) else 0
	blocked = approach(blocked, near, 10, dt)

	local look = camera.CFrame.Rotation
	local turned = lastLook:ToObjectSpace(look)
	lastLook = look
	local pitch, yaw = turned:ToOrientation()
	local perSecond = 1 / math.max(dt, 1 / 240)
	swayX = approach(swayX, math.clamp(yaw * perSecond, -6, 6), 9, dt)
	swayY = approach(swayY, math.clamp(pitch * perSecond, -6, 6), 9, dt)

	-- Item frame -------------------------------------------------------------------------------
	local hip = pose.HIP
	local aimFrame = hip
	if pose.AIM then
		aimFrame = pose.AIM
	elseif pose.AIM_DISTANCE and current.points.Aim then
		aimFrame = CFrame.new(Vector3.new(0, 0, -pose.AIM_DISTANCE) - current.points.Aim)
	end
	local steady = 1 - aim * 0.82
	local base = hip:Lerp(aimFrame, aim)
	base *= CFrame.new():Lerp(pose.RUN, math.max(run, blocked * (1 - aim * 0.5)))
	base = CFrame.new(
		math.sin(phase) * 0.028 * bob * steady + swayX * 0.007 * steady,
		-math.abs(math.cos(phase)) * 0.03 * bob * steady
			- swayY * 0.006 * steady
			+ math.sin(clock * 1.6) * 0.004 * steady,
		back + blocked * 0.12
	) * base * CFrame.fromOrientation(
		math.rad(tip - swayY * 0.5 * steady),
		math.rad(swayX * 0.7 * steady),
		math.rad(swayX * 0.8 * steady + math.sin(phase) * 0.9 * bob * steady)
	)

	local t = if clip then math.clamp((clock - clip.at) / clip.time, 0, 1) else 1
	local p, r = Vector3.zero, Vector3.zero
	local open = 0
	if clip then
		p, r = Clips.item(clip.clip, t)
		open = Clips.open(clip.clip, t)
	end
	local blend = math.clamp((clock - blendAt) / 0.12, 0, 1)
	p, r = fromPose.p:Lerp(p, blend), fromPose.r:Lerp(r, blend)
	shownPose = { p = p, r = r }
	base = CFrame.new(p) * base * degrees(r)
	lastBase = camera.CFrame * base

	-- Parts ------------------------------------------------------------------------------------
	local visible = motion.visible
	local parts: { BasePart } = {}
	local frames: { CFrame } = {}
	local function put(part: BasePart, frame: CFrame)
		table.insert(parts, part)
		table.insert(frames, frame)
	end
	for _, piece in current.pieces do
		local part = piece.part
		local offset = Hinges.offset(
			current.name,
			part.Name,
			current.points,
			open,
			current.hasCylinder,
			current.scale
		)
		local gone = part.Name == "Revolver_2"
			and (not motion.loaded or (clip ~= nil and clip.clip.hold == true and open > 0.98))
		part.LocalTransparencyModifier = if visible and not gone then 0 else 1
		put(part, lastBase * offset * piece.offset)
	end

	local function resolve(at: string, offset: Vector3): Vector3
		if at == "Pocket" then
			return POCKET + offset
		elseif at == "Grip" then
			return hip.Position + offset
		end
		return base * ((current.points[at] or Vector3.zero) + offset)
	end
	local rest = if pose.LEFT
			and not motion.flashlight
			and current.points.LeftHand
		then base * current.points.LeftHand
		else nil
	local left = if clip then Clips.left(clip.clip, t, resolve) else nil
	left = left or rest
	-- The fist closes from below and behind, so it does not hide the item.
	local rightHand = base * Vector3.new(0, -0.11, 0.09)
	put(current.right, placeArm(rightHand, 1, camera.CFrame))
	put(current.left, placeArm(left or POCKET, -1, camera.CFrame))
	local shown = if visible then 0 else 1
	current.right.Transparency = shown
	current.left.Transparency = if left then shown else 1

	-- The round or shell carried by the left hand.
	local prop = current.prop
	local kind = clip and clip.clip.prop
	local carrying = kind ~= nil and left ~= nil and t < (clip :: Playing).clip.propUntil :: number
	prop.Transparency = if carrying and visible then 0 else 1
	if carrying and left then
		local shell = kind == "Shell"
		prop.Size = if shell
			then Vector3.new(0.2, 0.085, 0.085)
			else Vector3.new(0.13, 0.042, 0.042)
		prop.Color = if shell then Color3.fromRGB(150, 34, 28) else Color3.fromRGB(196, 158, 82)
		put(
			prop,
			camera.CFrame
				* CFrame.new(left + Vector3.new(0.1, 0.13, -0.06))
				* base.Rotation
				* CFrame.Angles(0, math.pi / 2, 0)
		)
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	hideBody(true, left ~= nil and visible)
end

-- Death, cutscenes, hiding: take the hands off the screen at once.
function ViewModel.clear()
	destroy()
	wanted = nil
	aim, run, blocked = 0, 0, 0
	hideBody(false, false)
end

return ViewModel
