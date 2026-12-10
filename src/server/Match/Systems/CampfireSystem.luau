--!strict
-- CampfireSystem: burnt-out campfires that a survivor lights with E.
--
-- In the map:
--   * the flame core is a BasePart tagged "Campfire" with a ProximityPrompt inside it (directly
--     or in an Attachment raised above the fire, so the prompt stays on screen in first person);
--   * every ParticleEmitter, Light, Fire and Sound in the campfire model starts disabled and
--     turns on when the fire is lit; an emitter named "IgniteBurst" fires a one-off burst;
--   * a part in the model with a Color3 attribute LitColor (and an optional string attribute
--     LitMaterial) changes to it when lit, e.g. the ember bed starting to glow.
-- The server owns the state; the attribute Lit on the core part replicates it.

local CollectionService = game:GetService("CollectionService")

local TAG = "Campfire"
local EXTRA_REACH = 6 -- slack over the prompt distance for lag
local BURST_COUNT = 30

local CampfireSystem = {}

local lit: { [BasePart]: boolean } = {}

local function rootOf(core: BasePart): Instance
	return core:FindFirstAncestorWhichIsA("Model") or core
end

local function promptOf(core: Instance): ProximityPrompt?
	for _, d in core:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			return d
		end
	end
	return nil
end

local function setLit(core: BasePart, on: boolean)
	lit[core] = on
	core:SetAttribute("Lit", on)
	for _, d in rootOf(core):GetDescendants() do
		if d:IsA("ParticleEmitter") then
			if d.Name == "IgniteBurst" then
				if on then
					d:Emit(BURST_COUNT)
				end
			else
				d.Enabled = on
			end
		elseif d:IsA("Light") or d:IsA("Fire") then
			d.Enabled = on
		elseif d:IsA("Sound") then
			if on then
				d:Play()
			else
				d:Stop()
			end
		elseif d:IsA("BasePart") then
			local litColor = d:GetAttribute("LitColor")
			if typeof(litColor) == "Color3" then
				if d:GetAttribute("UnlitColor") == nil then
					d:SetAttribute("UnlitColor", d.Color)
					d:SetAttribute("UnlitMaterial", d.Material.Name)
				end
				local unlitColor = d:GetAttribute("UnlitColor")
				local material = if on
					then d:GetAttribute("LitMaterial")
					else d:GetAttribute("UnlitMaterial")
				d.Color = if on
					then litColor
					elseif typeof(unlitColor) == "Color3" then unlitColor
					else d.Color
				if typeof(material) == "string" then
					local ok, value = pcall(function()
						return (Enum.Material :: any)[material]
					end)
					if ok and value then
						d.Material = value
					end
				end
			end
		end
	end
	local prompt = promptOf(core)
	if prompt then
		prompt.Enabled = not on
	end
end

local function hook(core: Instance)
	if not core:IsA("BasePart") or lit[core] ~= nil then
		return
	end
	local prompt = promptOf(core)
	if not prompt then
		return
	end
	setLit(core, core:GetAttribute("Lit") == true)
	prompt.Triggered:Connect(function(player: Player)
		if lit[core] then
			return
		end
		local character = player.Character
		if not character or character:GetAttribute("Role") == "Bigfoot" then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart")
		if not (humanoid and humanoid.Health > 0 and root and root:IsA("BasePart")) then
			return
		end
		-- The prompt already checks distance on the server; re-check against the character anyway.
		if
			(root.Position - core.Position).Magnitude
			> prompt.MaxActivationDistance + EXTRA_REACH
		then
			return
		end
		setLit(core, true)
	end)
end

function CampfireSystem.isLit(core: BasePart): boolean
	return lit[core] == true
end

function CampfireSystem.init() end

function CampfireSystem.start()
	for _, core in CollectionService:GetTagged(TAG) do
		hook(core)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(hook)
end

return CampfireSystem
