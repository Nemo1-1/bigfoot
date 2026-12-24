--!strict
-- Smoke grenade: a thrown body on server physics, then a tagged "SmokeCloud" part. Every client
-- draws the cloud from its attributes (Radius, StartedAt, EndsAt), so late joiners see it too.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventorySystem = require(script.Parent.Parent.Systems.InventorySystem)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local Session = require(script.Parent.Session)

local Smoke = {}

local TAG = "SmokeCloud"

local function cloud(position: Vector3)
	local rules = ItemConfig.SmokeGrenade
	local now = workspace:GetServerTimeNow()
	local part = Instance.new("Part")
	part.Name = "SmokeCloud"
	part.Size = Vector3.one * 0.2
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	part.Transparency = 1
	part.Position = position
	part:SetAttribute("Radius", rules.RADIUS)
	part:SetAttribute("StartedAt", now)
	part:SetAttribute("EndsAt", now + rules.DURATION)
	part:AddTag(TAG)
	part.Parent = workspace
	-- A few extra seconds let the last puffs fade on the clients.
	task.delay(rules.DURATION + 5, function()
		part:Destroy()
	end)
end

-- True when a cloud stands between two points. For Bigfoot's senses and future abilities.
function Smoke.blocks(from: Vector3, to: Vector3): boolean
	local now = workspace:GetServerTimeNow()
	local along = to - from
	for _, part in CollectionService:GetTagged(TAG) do
		if part:IsA("BasePart") and now < (part:GetAttribute("EndsAt") :: number) then
			local t = if along.Magnitude < 0.01
				then 0
				else math.clamp((part.Position - from):Dot(along) / along:Dot(along), 0, 1)
			if
				(from + along * t - part.Position).Magnitude
				< part:GetAttribute("Radius") :: number
			then
				return true
			end
		end
	end
	return false
end

local function launch(item: Model, character: Model, origin: Vector3, direction: Vector3)
	InventorySystem.take(item, workspace)
	item:RemoveTag("PickupItem")
	local box, size = item:GetBoundingBox()
	local body = Instance.new("Part")
	body.Name = "DropCollider"
	body.Transparency = 1
	body.Size = size:Max(Vector3.one * 0.2)
	body.CustomPhysicalProperties = PhysicalProperties.new(2, 0.6, 0.35)
	body.CFrame = box
	for _, part in item:GetDescendants() do
		if part:IsA("BasePart") then
			local joint = Instance.new("WeldConstraint")
			joint.Part0, joint.Part1 = body, part
			joint.Parent = body
			part.Anchored = false
			part.CanCollide = false
			part.Massless = true
		end
	end
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and part.CanCollide then
			local ignore = Instance.new("NoCollisionConstraint")
			ignore.Part0, ignore.Part1 = body, part
			ignore.Parent = body
		end
	end
	body.Anchored = true
	body.Parent = item
	body.CFrame = CFrame.new(origin)
	body.Anchored = false
	body:SetNetworkOwner(nil)
	local throw = (direction + Vector3.yAxis * 0.18).Unit
	body.AssemblyLinearVelocity = throw * ItemConfig.SmokeGrenade.THROW_SPEED
	body.AssemblyAngularVelocity = Vector3.new(7, 3, -5)
	task.delay(ItemConfig.SmokeGrenade.FUSE, function()
		if body.Parent then
			cloud(body.Position + Vector3.yAxis * 1.5)
			task.wait(ItemConfig.SmokeGrenade.DURATION)
		end
		InventorySystem.consume(item)
	end)
end

function Smoke.throw(session: Session.Session, origin: unknown, direction: unknown)
	local item = session.item
	local player = session.player
	if not item or not Session.aim(player, origin, direction) then
		return
	end
	local job = Session.begin(session, "Throw")
	if not job then
		return
	end
	Session.emitOthers("Action", player, "Throw", ItemConfig.SmokeGrenade.THROW_TIME)
	if not Session.wait(session, job, ItemConfig.SmokeGrenade.THROW_TIME) then
		return
	end
	-- Let go along the current look: the wind-up leaves time to turn.
	local character, _, root, head = Session.actor(player)
	Session.finish(session, job)
	if not character or not root or not head then
		return
	end
	local pitch = character:GetAttribute("ItemPitch")
	local look = (root.CFrame.Rotation * CFrame.Angles(
		if typeof(pitch) == "number" then pitch else 0,
		0,
		0
	)).LookVector
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local hand = head.Position + root.CFrame.RightVector * 0.6
	local wall = workspace:Raycast(hand, look * 1.6, params)
	launch(item, character, hand + look * (if wall then 0.2 else 1.3), look)
end

return Smoke
