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

local dummy: Model? = nil
local held: { [Model]: BasePart } = {}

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
	if dummy and dummy.Parent and alive(dummy) then
		table.insert(list, dummy)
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
	if kind ~= "Blind" and character ~= dummy then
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

local function step()
	for character, root in held do
		if not character.Parent or not root.Parent then
			held[character] = nil
			continue
		end
		local humanoid = alive(character)
		if not humanoid or BigfootStatusSystem.canAct(character) then
			held[character] = nil
			root.Anchored = false
		end
	end
end

function BigfootStatusSystem.start()
	if RunService:IsStudio() and workspace:GetAttribute("ItemPlaytest") == true then
		local spawnDummy = require(script.Parent.Parent.BigfootDummy)
		dummy = spawnDummy()
	end
	RunService.Heartbeat:Connect(step)
end

return BigfootStatusSystem
