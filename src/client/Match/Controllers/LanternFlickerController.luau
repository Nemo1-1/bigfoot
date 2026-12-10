--!strict
-- Fire-like flicker for lantern lights. Tag a PointLight "FireLight" (CollectionService) and
-- give it BaseBrightness / BaseRange attributes; its parent part is treated as the flame.
-- Purely visual and local to each client, so nothing is replicated. Only lights near the
-- camera are updated.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local TAG = "FireLight"
local MAX_DISTANCE = 200 -- studs from the camera; farther lanterns stay steady
local FLICKER_SPEED = 7 -- noise frequency of the slow sway
local JITTER_SPEED = 23 -- noise frequency of the fast crackle
local BRIGHTNESS_SWING = 0.32 -- share of the base brightness the flame can rise or fall
local RANGE_SWING = 0.08
local FLAME_SWING = 0.2 -- flame part transparency swing

type Entry = {
	light: PointLight,
	flame: BasePart?,
	brightness: number,
	range: number,
	flameTransparency: number,
	seed: number,
}

local LanternFlickerController = {}

local entries: { [PointLight]: Entry } = {}

local function numberAttribute(instance: Instance, name: string, fallback: number): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else fallback
end

local function add(instance: Instance)
	if not instance:IsA("PointLight") or entries[instance] then
		return
	end
	local parent = instance.Parent
	local flame = if parent and parent:IsA("BasePart") then parent else nil
	entries[instance] = {
		light = instance,
		flame = flame,
		brightness = numberAttribute(instance, "BaseBrightness", instance.Brightness),
		range = numberAttribute(instance, "BaseRange", instance.Range),
		flameTransparency = if flame then flame.Transparency else 0,
		seed = math.random() * 1000,
	}
end

local function remove(instance: Instance)
	if instance:IsA("PointLight") then
		entries[instance] = nil
	end
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local t = os.clock()
	for light, entry in entries do
		local flame = entry.flame
		local position = if flame then flame.Position else eye
		if (position - eye).Magnitude > MAX_DISTANCE then
			continue
		end
		-- Slow sway plus fast crackle, and now and then a short dip like a draught.
		local sway = math.noise(t * FLICKER_SPEED, entry.seed)
		local crackle = math.noise(t * JITTER_SPEED, entry.seed + 37.1) * 0.5
		local dip = math.min(0, math.noise(t * 1.3, entry.seed + 91.7) + 0.35) * 0.8
		local n = math.clamp(sway + crackle + dip, -1, 1)
		light.Brightness = entry.brightness * (1 + BRIGHTNESS_SWING * n)
		light.Range = entry.range * (1 + RANGE_SWING * n)
		if flame then
			flame.Transparency = math.clamp(entry.flameTransparency - FLAME_SWING * n, 0, 0.9)
		end
	end
end

-- Faulty electric lamps (tag "FaultyLight", any Light with BaseBrightness): steady most of
-- the time, then uneven stutters and short blackouts. The bulb part (the light's parent)
-- goes dull while the light is out. Lights switched off (Enabled = false) are left alone.
local FAULTY_TAG = "FaultyLight"

type Faulty = {
	light: Light,
	bulb: BasePart?,
	brightness: number,
	bulbMaterial: Enum.Material,
	nextEvent: number,
	outUntil: number,
	stutters: number,
	seed: number,
}

local faulty: { [Light]: Faulty } = {}

local function addFaulty(instance: Instance)
	if not instance:IsA("Light") or faulty[instance] then
		return
	end
	local parent = instance.Parent
	local bulb = if parent and parent:IsA("BasePart") then parent else nil
	faulty[instance] = {
		light = instance,
		bulb = bulb,
		brightness = numberAttribute(instance, "BaseBrightness", instance.Brightness),
		bulbMaterial = if bulb then bulb.Material else Enum.Material.Neon,
		nextEvent = os.clock() + math.random() * 3,
		outUntil = 0,
		stutters = 0,
		seed = math.random() * 1000,
	}
end

local function removeFaulty(instance: Instance)
	if instance:IsA("Light") then
		faulty[instance] = nil
	end
end

local function stepFaulty()
	local t = os.clock()
	for light, entry in faulty do
		if not light.Enabled then
			continue
		end
		if t >= entry.nextEvent then
			if entry.stutters > 0 then
				entry.stutters -= 1
				entry.outUntil = t + 0.03 + math.random() * 0.09
				entry.nextEvent = entry.outUntil + 0.04 + math.random() * 0.12
			elseif math.random() < 0.25 then
				entry.outUntil = t + 0.4 + math.random() * 1.4 -- a long blackout
				entry.nextEvent = entry.outUntil + 1 + math.random() * 5
			else
				entry.stutters = math.random(2, 6) -- a burst of quick blinks
				entry.nextEvent = t
			end
		end
		local out = t < entry.outUntil
		local hum = 1 + math.noise(t * 9, entry.seed) * 0.12
		light.Brightness = if out then entry.brightness * 0.04 else entry.brightness * hum
		local bulb = entry.bulb
		if bulb then
			bulb.Material = if out then Enum.Material.SmoothPlastic else entry.bulbMaterial
		end
	end
end

function LanternFlickerController.start()
	for _, instance in CollectionService:GetTagged(TAG) do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)
	RunService.Heartbeat:Connect(step)
	for _, instance in CollectionService:GetTagged(FAULTY_TAG) do
		addFaulty(instance)
	end
	CollectionService:GetInstanceAddedSignal(FAULTY_TAG):Connect(addFaulty)
	CollectionService:GetInstanceRemovedSignal(FAULTY_TAG):Connect(removeFaulty)
	RunService.Heartbeat:Connect(stepFaulty)
end

return LanternFlickerController
