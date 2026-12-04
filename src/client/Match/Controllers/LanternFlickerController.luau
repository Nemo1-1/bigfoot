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

function LanternFlickerController.start()
	for _, instance in CollectionService:GetTagged(TAG) do
		add(instance)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)
	RunService.Heartbeat:Connect(step)
end

return LanternFlickerController
