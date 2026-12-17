--!strict
-- LightSwitchSystem: wall switches turn groups of lights on and off.
--
-- In the map:
--   * a switch is a BasePart tagged "LightSwitch" with a ProximityPrompt child
--     and a string attribute Group;
--   * a light is a Light instance (SpotLight/PointLight) or a bulb BasePart
--     tagged "SwitchLight" with the same Group. A bulb may carry Color3
--     attributes OnColor / OffColor.
-- At the start of a match each group is on with chance START_ON_CHANCE, otherwise off,
-- so survivors never know in advance which buildings are lit.
-- The server owns the on/off state; clients only see the replicated result.

local CollectionService = game:GetService("CollectionService")

local SWITCH_TAG = "LightSwitch"
local LIGHT_TAG = "SwitchLight"
local COOLDOWN_SECONDS = 0.4 -- one switch cannot be toggled faster than this
local EXTRA_REACH = 6 -- slack over the prompt distance for lag
local START_ON_CHANCE = 0.4 -- share of light groups that start the match switched on

local rng = Random.new()

local LightSwitchSystem = {}

local groupState: { [string]: boolean } = {}
local lastToggle: { [Instance]: number } = {}

local function groupOf(inst: Instance): string?
	local g = inst:GetAttribute("Group")
	if typeof(g) == "string" then
		return g
	end
	return nil
end

local function applyTo(inst: Instance, on: boolean)
	if inst:IsA("Light") then
		inst.Enabled = on
	elseif inst:IsA("BasePart") then
		inst.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		local onColor = inst:GetAttribute("OnColor")
		local offColor = inst:GetAttribute("OffColor")
		if typeof(onColor) == "Color3" and typeof(offColor) == "Color3" then
			inst.Color = if on then onColor else offColor
		end
	end
end

local function setGroup(group: string, on: boolean)
	groupState[group] = on
	for _, inst in CollectionService:GetTagged(LIGHT_TAG) do
		if groupOf(inst) == group then
			applyTo(inst, on)
		end
	end
	for _, sw in CollectionService:GetTagged(SWITCH_TAG) do
		if groupOf(sw) == group then
			sw:SetAttribute("On", on)
			local prompt = sw:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt.ActionText = if on then "Выключить" else "Включить"
			end
		end
	end
end

local function hookSwitch(sw: Instance)
	local group = groupOf(sw)
	local prompt = sw:FindFirstChildOfClass("ProximityPrompt")
	if not group or not prompt or not sw:IsA("BasePart") then
		return
	end
	if groupState[group] == nil then
		groupState[group] = rng:NextNumber() < START_ON_CHANCE
	end
	prompt.Triggered:Connect(function(player: Player)
		local now = os.clock()
		if now - (lastToggle[sw] or 0) < COOLDOWN_SECONDS then
			return
		end
		-- The prompt already checks distance on the server; re-check against the character anyway.
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (root and root:IsA("BasePart")) then
			return
		end
		if (root.Position - sw.Position).Magnitude > prompt.MaxActivationDistance + EXTRA_REACH then
			return
		end
		lastToggle[sw] = now
		setGroup(group, not groupState[group])
	end)
end

-- Public API for other systems (e.g. a power outage caused by Bigfoot).
function LightSwitchSystem.setGroup(group: string, on: boolean)
	setGroup(group, on)
end

function LightSwitchSystem.isOn(group: string): boolean
	return groupState[group] == true
end

function LightSwitchSystem.init()
	for _, sw in CollectionService:GetTagged(SWITCH_TAG) do
		local g = groupOf(sw)
		if g and groupState[g] == nil then
			groupState[g] = rng:NextNumber() < START_ON_CHANCE
		end
	end
end

function LightSwitchSystem.start()
	for _, sw in CollectionService:GetTagged(SWITCH_TAG) do
		hookSwitch(sw)
	end
	for group, on in groupState do
		setGroup(group, on)
	end
	CollectionService:GetInstanceAddedSignal(SWITCH_TAG):Connect(hookSwitch)
	CollectionService:GetInstanceAddedSignal(LIGHT_TAG):Connect(function(inst: Instance)
		local g = groupOf(inst)
		if g then
			applyTo(inst, groupState[g] == true)
		end
	end)
end

return LightSwitchSystem
