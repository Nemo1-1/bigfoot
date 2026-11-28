--!strict
-- Bigfoot hitboxes: invisible boxes welded to HumanoidRootPart (sizes in Config.Bigfoot.HITBOXES).
-- checkHit() validates a hit the way the attacker saw it: Chrono rewinds Bigfoot's root to the
-- attacker's render time, so lag does not make hits miss or land on empty air.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ChronoSetup = require(ReplicatedStorage.Shared.ChronoSetup)
local Config = require(ReplicatedStorage.Shared.Config)

local HITBOX_PREFIX = "Hitbox_"

local BigfootHitboxSystem = {}

function BigfootHitboxSystem.attach(character: Model)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		warn("[BigfootHitbox] no HumanoidRootPart in", character:GetFullName())
		return
	end
	for name, spec in Config.Bigfoot.HITBOXES do
		local box = Instance.new("Part")
		box.Name = HITBOX_PREFIX .. name
		box.Size = spec.SIZE
		box.CFrame = root.CFrame * CFrame.new(spec.OFFSET)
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
end

-- Returns the hit box name ("Body"/"Head") if hitPos was inside Bigfoot's hitbox at the moment
-- the attacker saw it. renderTime comes from the attacker's client: Entity.GetTargetRenderTime(target).
function BigfootHitboxSystem.checkHit(
	character: Model,
	hitPos: Vector3,
	renderTime: number?
): string?
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local rootCFrame = root.CFrame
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
			rootCFrame = wasAt
		end
	end
	local slack = Config.Bigfoot.HITBOX_TOLERANCE
	-- Head first, so a headshot is reported as Head even where the boxes touch.
	for _, name in { "Head", "Body" } do
		local spec = Config.Bigfoot.HITBOXES[name]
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
