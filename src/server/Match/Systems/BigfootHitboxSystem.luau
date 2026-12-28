--!strict
-- Bigfoot hitboxes: invisible boxes welded to HumanoidRootPart (sizes in Config.Bigfoot.HITBOXES,
-- and CROUCH_HITBOXES while the character's Crouching attribute is true).
-- checkHit() validates a hit the way the attacker saw it: Chrono rewinds Bigfoot's root to the
-- attacker's render time, so lag does not make hits miss or land on empty air.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ChronoSetup = require(ReplicatedStorage.Shared.ChronoSetup)
local Config = require(ReplicatedStorage.Shared.Config)

local HITBOX_PREFIX = "Hitbox_"
local CROUCH_ATTRIBUTE = "Crouching"

type Spec = { SIZE: Vector3, OFFSET: Vector3 }

local BigfootHitboxSystem = {}

local function specs(crouching: boolean): { [string]: Spec }
	return if crouching then Config.Bigfoot.CROUCH_HITBOXES else Config.Bigfoot.HITBOXES
end

-- Puts every box at its place for the current pose. The weld is switched off while the box
-- moves, so the WeldConstraint keeps the new offset.
local function place(character: Model, root: BasePart)
	local crouching = character:GetAttribute(CROUCH_ATTRIBUTE) == true
	for name, spec in specs(crouching) do
		local box = character:FindFirstChild(HITBOX_PREFIX .. name)
		if box and box:IsA("BasePart") then
			local weld = box:FindFirstChildOfClass("WeldConstraint")
			if weld then
				weld.Enabled = false
			end
			box.Size = spec.SIZE
			box.CFrame = root.CFrame * CFrame.new(spec.OFFSET)
			if weld then
				weld.Enabled = true
			end
		end
	end
end

function BigfootHitboxSystem.attach(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		warn("[BigfootHitbox] no HumanoidRootPart in", character:GetFullName())
		return
	end
	for name in Config.Bigfoot.HITBOXES do
		local box = Instance.new("Part")
		box.Name = HITBOX_PREFIX .. name
		box.Anchored = false
		box.CanCollide = false
		box.CanTouch = false
		box.CanQuery = true
		box.Massless = true
		box.CastShadow = false
		box.Transparency = if Config.Test.SHOW_HITBOXES then 0.7 else 1
		box.Color = Color3.fromRGB(255, 60, 60)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = box
		weld.Parent = box
		box.Parent = character
	end
	place(character, root)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid:AddTag("BigfootTarget")
	end
	character:GetAttributeChangedSignal(CROUCH_ATTRIBUTE):Connect(function()
		place(character, root)
	end)
end

-- Bigfoot's root where the attacker saw it. renderTime comes from the attacker's client:
-- Entity.GetTargetRenderTime(target). Without it, or without history, the current pose.
function BigfootHitboxSystem.rootAt(character: Model, renderTime: number?): CFrame?
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	if renderTime then
		local chrono = ChronoSetup.get()
		local entity = chrono.Holder.GetEntityFromModel(character)
		local rewindTo = entity
			and chrono.ServerClock.ToServerTime(
				entity,
				renderTime,
				Config.Bigfoot.HITBOX_MAX_REWIND
			)
		local wasAt = rewindTo and chrono.Entity.GetAt(entity, rewindTo)
		if typeof(wasAt) == "CFrame" then
			return wasAt
		end
	end
	return root.CFrame
end

-- Distance along a unit direction to the first face of a box, or nil. 0 when starting inside.
local function enterBox(box: CFrame, size: Vector3, origin: Vector3, direction: Vector3): number?
	local from, along = box:PointToObjectSpace(origin), box:VectorToObjectSpace(direction)
	local near, far = 0, math.huge
	for _, axis in { "X", "Y", "Z" } do
		local o, d = (from :: any)[axis] :: number, (along :: any)[axis] :: number
		local half = (size :: any)[axis] / 2
		if math.abs(d) < 1e-6 then
			if math.abs(o) > half then
				return nil
			end
		else
			local a, b = (-half - o) / d, (half - o) / d
			near, far = math.max(near, math.min(a, b)), math.min(far, math.max(a, b))
			if near > far then
				return nil
			end
		end
	end
	return near
end

local HEAD_PRIORITY = 1 -- studs: a line that enters both boxes this close together hits the head

-- Tests a line against the hitboxes in the pose from rootAt(). Returns "Head" / "Body" and the
-- distance. The pose (standing or crouching) is the current one, not rewound.
function BigfootHitboxSystem.raycast(
	character: Model,
	origin: Vector3,
	direction: Vector3,
	length: number,
	renderTime: number?
): (string?, number)
	local root = BigfootHitboxSystem.rootAt(character, renderTime)
	if not root then
		return nil, length
	end
	local pose = specs(character:GetAttribute(CROUCH_ATTRIBUTE) == true)
	local function enter(name: string): number?
		local spec = pose[name]
		return enterBox(root * CFrame.new(spec.OFFSET), spec.SIZE, origin, direction)
	end
	local head, body = enter("Head"), enter("Body")
	if head and head <= length and (not body or head <= body + HEAD_PRIORITY) then
		return "Head", head
	elseif body and body <= length then
		return "Body", body
	end
	return nil, length
end

-- Returns the hit box name ("Body"/"Head") if hitPos was inside Bigfoot's hitbox at the moment
-- the attacker saw it.
function BigfootHitboxSystem.checkHit(
	character: Model,
	hitPos: Vector3,
	renderTime: number?
): string?
	local rootCFrame = BigfootHitboxSystem.rootAt(character, renderTime)
	if not rootCFrame then
		return nil
	end
	local slack = Config.Bigfoot.HITBOX_TOLERANCE
	local pose = specs(character:GetAttribute(CROUCH_ATTRIBUTE) == true)
	-- Head first, so a headshot is reported as Head even where the boxes touch.
	for _, name in { "Head", "Body" } do
		local spec = pose[name]
		local localPos = (rootCFrame * CFrame.new(spec.OFFSET)):PointToObjectSpace(hitPos)
		local half = spec.SIZE / 2
		if
			math.abs(localPos.X) <= half.X + slack
			and math.abs(localPos.Y) <= half.Y + slack
			and math.abs(localPos.Z) <= half.Z + slack
		then
			return name
		end
	end
	return nil
end

return BigfootHitboxSystem
