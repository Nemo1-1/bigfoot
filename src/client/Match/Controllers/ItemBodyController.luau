--!strict
-- How the other survivors hold and use items: their arms follow the replicated look (ItemPitch)
-- and play the clips announced by Remotes.ItemEvent. Your own arms are drawn by ViewModel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Items = script.Parent.Parent.Items
local Clips = require(Items.Clips)
local Hinges = require(Items.Hinges)

local ItemBodyController = {}

local GRIP = CFrame.new(0, -1, 0) * CFrame.Angles(-math.pi / 2, 0, 0) -- same as Rig.hold
local RATE = 14

type Held = {
	model: Instance,
	grip: BasePart,
	weld: Weld,
	welds: { { weld: Weld, at: CFrame, part: string } },
	points: { [string]: Vector3 },
	hasCylinder: boolean,
	open: number,
}
type Body = {
	held: Held?,
	pitch: number,
	raise: number, -- 0 arms from the animation, 1 fully posed
	clip: { clip: Clips.Clip, at: number, time: number, name: string }?,
	pull: number, -- recoil, degrees
}

local localPlayer = Players.LocalPlayer
local bodies: { [Player]: Body } = {}
local posed: { [Motor6D]: Model } = {}

local function bodyOf(player: Player): Body
	local body = bodies[player]
	if not body then
		body = { held = nil, pitch = 0, raise = 0, clip = nil, pull = 0 } :: Body
		bodies[player] = body
	end
	return body
end

local function readHeld(character: Model): Held?
	local model = character:FindFirstChild("HeldItem")
	local grip = model and model:FindFirstChild("Grip")
	local weld = grip and grip:FindFirstChild("GripWeld")
	if not model or not grip or not grip:IsA("BasePart") or not weld or not weld:IsA("Weld") then
		return nil
	end
	local held: Held = {
		model = model,
		grip = grip,
		weld = weld,
		welds = {},
		points = {},
		hasCylinder = model:FindFirstChild("Revolver_3") ~= nil,
		open = 0,
	}
	for _, item in model:GetDescendants() do
		if item:IsA("Weld") and item.Name == "ItemWeld" and item.Parent then
			table.insert(held.welds, { weld = item, at = item.C0, part = item.Parent.Name })
		elseif item:IsA("Attachment") then
			held.points[item.Name] = item.Position
		end
	end
	return held
end

local function motor(torso: Instance, name: string): Motor6D?
	local found = torso:FindFirstChild(name)
	return if found and found:IsA("Motor6D") then found else nil
end

-- Points the arm's -Y along dir. right keeps the palm, and so the item, upright.
local function aimArm(
	joint: CFrame,
	shoulder: Motor6D,
	dir: Vector3,
	right: Vector3,
	share: number
): CFrame
	local up = -dir
	local side = right - up * right:Dot(up)
	side = if side.Magnitude > 0.01 then side.Unit else joint.LookVector
	local arm = CFrame.fromMatrix(Vector3.zero, side, up)
	local target = joint.Rotation:Inverse() * arm * shoulder.C1.Rotation
	shoulder.Transform = if share >= 1 then target else shoulder.Transform:Lerp(target, share)
	return joint * shoulder.Transform * shoulder.C1:Inverse()
end

local function pose(
	player: Player,
	character: Model,
	body: Body,
	dt: number,
	active: { [Motor6D]: Model }
)
	local torso = character:FindFirstChild("Torso")
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if
		not torso
		or not root
		or not root:IsA("BasePart")
		or not humanoid
		or humanoid.Health <= 0
	then
		return
	end
	local name = character:GetAttribute("HeldItem")
	local held = body.held
	if not held or held.model.Parent ~= character then
		held = readHeld(character)
		body.held = held
		body.clip = nil
		if held and typeof(name) == "string" then
			held.weld.C0 = GRIP * Clips.pose(name).BODY.grip
			ItemBodyController.play(player, "Equip", 0.32)
		end
	end
	-- Vaults, dives and rolls own the arms.
	local wants = held ~= nil and typeof(name) == "string" and not humanoid.PlatformStand
	body.raise += ((if wants then 1 else 0) - body.raise) * (1 - math.exp(-RATE * dt))
	if not held or typeof(name) ~= "string" or body.raise < 0.02 then
		return
	end
	local shoulder = motor(torso, "Right Shoulder")
	local rootJoint = motor(root, "RootJoint")
	if not shoulder or not rootJoint then
		return
	end

	local spec = Clips.pose(name).BODY
	local clip = body.clip
	local addPitch, addYaw, open = 0, 0, 0
	local t = 1
	if clip then
		t = math.clamp((os.clock() - clip.at) / clip.time, 0, 1)
		addPitch, addYaw = Clips.arm(clip.clip, t)
		open = Clips.open(clip.clip, t)
		if t >= 1 and not clip.clip.hold then
			body.clip, clip = nil, nil
		end
	end
	local look = character:GetAttribute("ItemPitch")
	body.pitch += ((if typeof(look) == "number" then look else 0) - body.pitch) * (1 - math.exp(
		-RATE * dt
	))
	body.pull *= math.exp(-9 * dt)
	-- A camera is raised to the eyes, guns are already on the aim line.
	local raised = if character:GetAttribute("ItemAiming") == true and name == "Camera"
		then 26
		else 0
	local pitch = body.pitch * spec.follow + math.rad(spec.pitch + addPitch + body.pull + raised)
	local frame = root.CFrame.Rotation * CFrame.Angles(0, math.rad(addYaw), 0)
	local dir = (frame * CFrame.Angles(math.clamp(pitch, -1.5, 2.6), 0, 0)).LookVector

	-- This frame's torso, not last frame's (see FlashlightController).
	local trunk = root.CFrame * rootJoint.C0 * rootJoint.Transform * rootJoint.C1:Inverse()
	local arm = aimArm(trunk * shoulder.C0, shoulder, dir, frame.RightVector, body.raise)
	active[shoulder] = character

	if open ~= held.open then
		held.open = open
		for _, piece in held.welds do
			piece.weld.C0 = Hinges.offset(name, piece.part, held.points, open, held.hasCylinder, 1)
				* piece.at
		end
	end

	-- Left hand: on the fore-end, or wherever the clip sends it. The flashlight keeps its arm.
	local left = motor(torso, "Left Shoulder")
	if not left or character:GetAttribute("FlashlightOn") == true then
		return
	end
	local grip = arm * held.weld.C0
	local function resolve(at: string, offset: Vector3): Vector3
		if at == "Pocket" then
			return trunk * Vector3.new(-1.1, -1.2, -0.5)
		elseif at == "Grip" then
			return grip.Position + trunk:VectorToWorldSpace(offset * 0.8)
		end
		return grip * ((held.points[at] or Vector3.zero) + offset)
	end
	local target = if clip then Clips.left(clip.clip, t, resolve) else nil
	if not target and Clips.pose(name).LEFT and held.points.LeftHand then
		target = grip * held.points.LeftHand
	end
	if target then
		local joint = trunk * left.C0
		local delta = target - joint.Position
		if delta.Magnitude > 0.1 then
			aimArm(joint, left, delta.Unit, trunk.RightVector, body.raise)
			active[left] = character
		end
	end
end

-- Plays a clip on another survivor.
function ItemBodyController.play(player: Player, name: string, time: number)
	local character = player.Character
	local item = character and character:GetAttribute("HeldItem")
	local clip = if typeof(item) == "string" then Clips.get(item, name) else nil
	if clip then
		bodyOf(player).clip =
			{ clip = clip, at = os.clock(), time = math.max(time, 0.01), name = name }
	end
end

local function step(dt: number)
	local active: { [Motor6D]: Model } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if
			player ~= localPlayer
			and character
			and character:GetAttribute("Role") ~= "Bigfoot"
			and (bodies[player] or character:GetAttribute("HeldItem"))
		then
			pose(player, character, bodyOf(player), dt, active)
		end
	end
	for shoulder, character in posed do
		if
			not active[shoulder]
			and shoulder.Parent
			and not (
				shoulder.Name == "Left Shoulder"
				and character:GetAttribute("FlashlightOn") == true
			)
		then
			shoulder.Transform = CFrame.identity
		end
	end
	posed = active
end

function ItemBodyController.start()
	local event = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ItemEvent") :: RemoteEvent
	event.OnClientEvent:Connect(function(kind: string, player: Player, a: any, b: any)
		if player == localPlayer or not player then
			return
		end
		if kind == "Action" then
			ItemBodyController.play(player, a, b)
		elseif kind == "Stop" then
			bodyOf(player).clip = nil
		elseif kind == "Shot" then
			bodyOf(player).pull += if a == "Shotgun" then 26 else 15
		elseif kind == "Flash" then
			ItemBodyController.play(player, "Shutter", 0.35)
		elseif kind == "Parried" then
			ItemBodyController.play(player, "Parried", 0.4)
		elseif kind == "Radio" then
			if a then
				ItemBodyController.play(player, "Talk", 0.25)
			else
				bodyOf(player).clip = nil
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		bodies[player] = nil
	end)
	RunService.PreSimulation:Connect(step)
end

return ItemBodyController
