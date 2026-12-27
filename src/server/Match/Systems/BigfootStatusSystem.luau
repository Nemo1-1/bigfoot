--!strict
-- Damage and control effects on Bigfoot: stun, blind, trap, slow. The server owns them; every
-- client reads the attributes on the character (times are workspace:GetServerTimeNow()):
--   StunUntil, TrapUntil (body anchored by the server), BlindUntil + BlindKind,
--   SlowUntil + SlowFactor (applied by BigfootMotionController), ImmuneUntil.
-- One immunity covers stuns, blinds and traps: Config.Control.IMMUNITY seconds after they end.
-- Bigfoot's future attacks must ask canAct() before they start.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)

export type Kind = "Stun" | "Blind" | "Trap"

local BigfootStatusSystem = {}

local held: { [Model]: BasePart } = {}
local pushes: { [Model]: { from: Vector3, to: Vector3, at: number, time: number } } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function timeOf(character: Model, name: string): number
	local value = character:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function alive(character: Model): (Humanoid?, BasePart?)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if
		character:GetAttribute("Role") ~= "Bigfoot"
		or not humanoid
		or humanoid.Health <= 0
		or not root
		or not root:IsA("BasePart")
	then
		return nil, nil
	end
	return humanoid, root
end

-- Living Bigfoot characters.
function BigfootStatusSystem.targets(): { Model }
	local list = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and alive(character) then
			table.insert(list, character)
		end
	end
	return list
end

function BigfootStatusSystem.isImmune(character: Model): boolean
	return now() < timeOf(character, "ImmuneUntil")
end

function BigfootStatusSystem.canAct(character: Model): boolean
	return now() >= math.max(timeOf(character, "StunUntil"), timeOf(character, "TrapUntil"))
end

function BigfootStatusSystem.damage(character: Model, amount: number, headshot: boolean?)
	local humanoid = alive(character)
	if not humanoid then
		return
	end
	local total = if headshot then amount * ItemConfig.Control.HEADSHOT_MULTIPLIER else amount
	character:SetAttribute("LastDamageAt", now())
	humanoid.Health = math.max(humanoid.Health - total, 0)
end

-- Returns false when Bigfoot is immune. detail names the blind ("Flash" / "Spray").
function BigfootStatusSystem.control(
	character: Model,
	kind: Kind,
	seconds: number,
	detail: string?
): boolean
	local _, root = alive(character)
	if not root or BigfootStatusSystem.isImmune(character) then
		return false
	end
	local ends = now() + seconds
	if kind == "Blind" then
		character:SetAttribute("BlindKind", detail or "Flash")
	end
	character:SetAttribute(kind .. "Until", ends)
	character:SetAttribute("ImmuneUntil", ends + ItemConfig.Control.IMMUNITY)
	if kind ~= "Blind" then
		held[character] = root
		root.AssemblyLinearVelocity = Vector3.zero
		root.Anchored = true
	end
	return true
end

-- The slow comes with a flash, so it shares its immunity: call it only after control() succeeded.
function BigfootStatusSystem.slow(character: Model, share: number, seconds: number)
	character:SetAttribute("SlowFactor", 1 - share)
	character:SetAttribute("SlowUntil", now() + seconds)
end

-- Slides a stunned Bigfoot along the ground, stopping short of walls and ledges.
function BigfootStatusSystem.push(
	character: Model,
	direction: Vector3,
	distance: number,
	seconds: number
)
	local root = held[character]
	local flat = direction * Vector3.new(1, 0, 1)
	if not root or flat.Magnitude < 1e-3 then
		return
	end
	flat = flat.Unit
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local half = math.max(root.Size.X, root.Size.Z) / 2
	local wall =
		workspace:Blockcast(root.CFrame, root.Size - Vector3.one * 0.2, flat * distance, params)
	local reach = if wall then math.max(wall.Distance - 0.2, 0) else distance
	local height = root.Position.Y
	local below = workspace:Raycast(root.Position, -Vector3.yAxis * 14, params)
	local above = if below then height - below.Position.Y else nil
	-- Follow the ground in short steps and stop where it falls away.
	local target = root.Position
	local steps = math.max(1, math.ceil(reach / 1.5))
	for i = 1, steps do
		local spot = root.Position + flat * (reach * i / steps)
		if above then
			local floor = workspace:Raycast(
				Vector3.new(spot.X, target.Y + half, spot.Z),
				-Vector3.yAxis * 18,
				params
			)
			if not floor or math.abs(floor.Position.Y + above - target.Y) > 3 then
				break
			end
			spot = Vector3.new(spot.X, floor.Position.Y + above, spot.Z)
		end
		target = spot
	end
	pushes[character] = { from = root.Position, to = target, at = os.clock(), time = seconds }
end

local function step()
	for character, root in held do
		if not character.Parent or not root.Parent then
			held[character], pushes[character] = nil, nil
			continue
		end
		local push = pushes[character]
		if push then
			local t = math.clamp((os.clock() - push.at) / push.time, 0, 1)
			local eased = 1 - (1 - t) ^ 3
			root.CFrame = CFrame.new(push.from:Lerp(push.to, eased)) * root.CFrame.Rotation
			if t >= 1 then
				pushes[character] = nil
			end
		end
		local humanoid = alive(character)
		if not humanoid or BigfootStatusSystem.canAct(character) then
			held[character], pushes[character] = nil, nil
			root.Anchored = false
		end
	end
end

function BigfootStatusSystem.start()
	RunService.Heartbeat:Connect(step)
end

return BigfootStatusSystem
