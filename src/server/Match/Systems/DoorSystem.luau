--!strict
-- DoorSystem: building doors, gates and hatches open and close with a ProximityPrompt.
--
-- A door is a Model with attribute Openable = true plus, written once in Studio:
--   * HingeOffset (CFrame): the hinge in the space of the model's PrimaryPart (a point on the
--     hinge line, UpVector = hinge axis). It travels with the model, so a copied or moved
--     cabinet keeps opening the right way;
--     OpenAngle (number): how far the door stands open in the place (degrees, about the axis);
--     SwingAngle (number): the angle it opens to (degrees, signed);
--   * or SlideOffset (Vector3) for drawers and sliding doors: the offset when open, in the
--     space of the PrimaryPart.
-- Older doors may carry world-space HingeCFrame / SlideVector instead; they still work but
-- break when the model is moved, so new doors use the offsets.
-- Doors without these (vehicle doors, the escape gate) are ignored.
-- Two leaves of a double door (same parent, vertical hinges, closed leaves meeting between
-- the hinges) share one prompt and move together.
-- PromptLabel (string, optional) sets the prompt's object text (Fridge, Drawer...).
-- Locked = true keeps a door shut (the key system clears it via DoorSystem.setLocked).
-- MasterKey in any inventory slot opens building locks. Matching legacy Tools still work.
-- The server owns the state; the attribute Open on the model replicates it.

local RunService = game:GetService("RunService")

local MOVE_TIME = 0.35 -- seconds to swing open or shut
local COOLDOWN = 0.5
local PROMPT_DISTANCE = 7
local EXTRA_REACH = 6 -- slack over the prompt distance for lag
local PAIR_TOLERANCE = 2 -- studs of slack when matching the two leaves of a double door

type Door = {
	model: Model,
	parts: { BasePart },
	closed: { [BasePart]: CFrame },
	pose: (t: number) -> CFrame, -- transform from the closed pose, t in [0, 1] of the way open
	open: boolean,
	t: number,
	group: { Door }, -- leaves that move together (just this door for a single one)
	hinge: CFrame?, -- world hinge at build time (nil for sliding doors)
	width: number, -- reach of the leaf from its hinge line (0 for sliding doors)
	closedCentre: Vector3,
	lastUse: number,
	prompt: ProximityPrompt?,
}

local DoorSystem = {}

local doors: { [Model]: Door } = {}
local moving: { [Door]: number } = {} -- door -> target t

local function numberAttr(inst: Instance, name: string, fallback: number): number
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else fallback
end

-- World hinge of a door: HingeOffset relative to the PrimaryPart, else the old HingeCFrame.
local function hingeOf(model: Model): CFrame?
	local offset = model:GetAttribute("HingeOffset")
	local primary = model.PrimaryPart
	if typeof(offset) == "CFrame" and primary then
		return primary.CFrame * offset
	end
	local h = model:GetAttribute("HingeCFrame")
	return if typeof(h) == "CFrame" then h else nil
end

-- World slide of a door: SlideOffset relative to the PrimaryPart, else the old SlideVector.
local function slideOf(model: Model): Vector3?
	local offset = model:GetAttribute("SlideOffset")
	local primary = model.PrimaryPart
	if typeof(offset) == "Vector3" and primary then
		return primary.CFrame:VectorToWorldSpace(offset)
	end
	local v = model:GetAttribute("SlideVector")
	return if typeof(v) == "Vector3" then v else nil
end

local function isHatch(door: Door): boolean
	local h = door.hinge
	return h ~= nil and math.abs(h.UpVector.Y) < 0.9
end

local function updatePrompt(door: Door)
	local lead = door.group[1]
	local prompt = lead.prompt
	if not prompt then
		return
	end
	local locked = false
	for _, leaf in lead.group do
		if leaf.model:GetAttribute("Locked") == true then
			locked = true
		end
	end
	prompt.ActionText = if locked then "Locked" elseif lead.open then "Close" else "Open"
end

local function apply(door: Door, t: number)
	local transform = door.pose(t)
	for _, part in door.parts do
		local base = door.closed[part]
		if base and part.Parent then
			part.CFrame = transform * base
		end
	end
end

local function promptPart(model: Model, parts: { BasePart }): BasePart
	for _, name in { "Handle", "DoorKnob", "DoorHandle", "Latch" } do
		local p = model:FindFirstChild(name, true)
		if p and p:IsA("BasePart") then
			return p
		end
	end
	local best = parts[1]
	for _, p in parts do
		if p.Size.Magnitude > best.Size.Magnitude then
			best = p
		end
	end
	return best
end

-- Reads a door model; nil if it is not an annotated door.
local function build(model: Model): Door?
	if doors[model] or model:GetAttribute("Openable") ~= true then
		return nil
	end
	local hinge = hingeOf(model)
	local slide = slideOf(model)
	if hinge == nil and slide == nil then
		return nil
	end
	local parts: { BasePart } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			table.insert(parts, d)
		end
	end
	if #parts == 0 then
		return nil
	end

	local closed: { [BasePart]: CFrame } = {}
	local pose: (t: number) -> CFrame
	local startOpen = false
	if typeof(hinge) == "CFrame" then
		local pivot = hinge.Position
		local axis = hinge.UpVector
		local openAngle = numberAttr(model, "OpenAngle", 0)
		local swing = numberAttr(model, "SwingAngle", 90)
		local function around(deg: number): CFrame
			return CFrame.new(pivot)
				* CFrame.fromAxisAngle(axis, math.rad(deg))
				* CFrame.new(-pivot)
		end
		local undo = around(-openAngle)
		for _, p in parts do
			closed[p] = undo * p.CFrame
		end
		startOpen = math.abs(openAngle) > 15
		pose = function(t: number): CFrame
			return around(swing * t)
		end
	else
		local offset = slide :: Vector3
		for _, p in parts do
			closed[p] = p.CFrame
		end
		pose = function(t: number): CFrame
			return CFrame.new(offset * t)
		end
	end

	local width, centre = 0, Vector3.zero
	for _, p in parts do
		centre += closed[p].Position
	end
	centre /= #parts
	if typeof(hinge) == "CFrame" then
		for _, p in parts do
			local v = closed[p].Position - hinge.Position
			local perp = (v - hinge.UpVector * v:Dot(hinge.UpVector)).Magnitude
			width = math.max(width, perp + 0.4)
		end
	end

	local door: Door = {
		model = model,
		parts = parts,
		closed = closed,
		pose = pose,
		open = startOpen,
		t = if startOpen then 1 else 0,
		group = {},
		hinge = hinge,
		width = width,
		closedCentre = centre,
		lastUse = 0,
		prompt = nil,
	}
	door.group = { door }
	doors[model] = door
	return door
end

local function isLeafPair(a: Door, b: Door): boolean
	if a.model.Parent ~= b.model.Parent then
		return false
	end
	local ha = a.hinge
	local hb = b.hinge
	if ha == nil or hb == nil then
		return false
	end
	if math.abs(ha.UpVector.Y) < 0.9 or math.abs(hb.UpVector.Y) < 0.9 then
		return false
	end
	local span = Vector3.new(hb.X - ha.X, 0, hb.Z - ha.Z)
	if math.abs(span.Magnitude - (a.width + b.width)) > PAIR_TOLERANCE then
		return false
	end
	-- Closed, both leaves must lie along the line between the hinges.
	local dir = span.Unit
	for _, leaf in { a, b } do
		local v = leaf.closedCentre - ha.Position
		local flat = Vector3.new(v.X, 0, v.Z)
		if (flat - dir * flat:Dot(dir)).Magnitude > PAIR_TOLERANCE then
			return false
		end
	end
	return true
end

local function hasKey(player: Player, door: Model): boolean
	local truck = workspace:FindFirstChild("EscapePickup")
	if truck and door:IsDescendantOf(truck) then
		return false
	end
	local inventory = player:FindFirstChild("Inventory")
	if inventory and player.Character and player.Character:GetAttribute("Role") ~= "Bigfoot" then
		for _, slot in inventory:GetChildren() do
			local key = slot:FindFirstChild("MasterKey")
			if key and key:IsA("Model") then
				return true
			end
		end
	end
	local keyId = door:GetAttribute("KeyId")
	if typeof(keyId) ~= "string" or keyId == "IgnitionKey" then
		return false
	end
	for _, container in { player.Character, player:FindFirstChildOfClass("Backpack") } do
		if container then
			for _, item in container:GetChildren() do
				if item:IsA("Tool") and item:GetAttribute("KeyId") == keyId then
					return true
				end
			end
		end
	end
	return false
end

local function toggle(lead: Door, player: Player, anchor: BasePart)
	local now = os.clock()
	if now - lead.lastUse < COOLDOWN then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	if (root.Position - anchor.Position).Magnitude > PROMPT_DISTANCE + EXTRA_REACH then
		return
	end
	lead.lastUse = now
	for _, leaf in lead.group do
		if leaf.model:GetAttribute("Locked") == true then
			if hasKey(player, leaf.model) then
				for _, other in lead.group do
					other.model:SetAttribute("Locked", false)
				end
				break
			end
			updatePrompt(lead)
			return
		end
	end
	DoorSystem.setOpen(lead.model, not lead.open)
end

-- Gives a door (or a double door) its prompt. Call on the group's first leaf.
local function attachPrompt(lead: Door)
	-- Snap every leaf to the exact pose for the shared starting state.
	for _, leaf in lead.group do
		leaf.open = lead.open
		leaf.t = lead.t
		apply(leaf, leaf.t)
		leaf.model:SetAttribute("Open", leaf.open)
	end

	local anchor = promptPart(lead.model, lead.parts)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DoorPrompt"
	local label = lead.model:GetAttribute("PromptLabel")
	prompt.ObjectText = if typeof(label) == "string"
		then label
		elseif isHatch(lead) then "Hatch"
		elseif lead.model.Name:find("Gate") then "Gate"
		elseif lead.model.Name:find("Cabinet") then "Cabinet"
		else "Door"
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor
	lead.prompt = prompt
	updatePrompt(lead)

	prompt.Triggered:Connect(function(player: Player)
		toggle(lead, player, anchor)
	end)
	for _, leaf in lead.group do
		leaf.model:GetAttributeChangedSignal("Locked"):Connect(function()
			updatePrompt(lead)
		end)
	end
end

-- Public API -------------------------------------------------------------

-- Opens or closes a door; both leaves of a double door move together.
function DoorSystem.setOpen(model: Model, open: boolean)
	local door = doors[model]
	if not door then
		return
	end
	for _, leaf in door.group do
		if leaf.open ~= open then
			leaf.open = open
			leaf.model:SetAttribute("Open", open)
			moving[leaf] = if open then 1 else 0
		end
	end
	updatePrompt(door)
end

function DoorSystem.isOpen(model: Model): boolean
	local door = doors[model]
	return door ~= nil and door.open
end

function DoorSystem.setLocked(model: Model, locked: boolean)
	model:SetAttribute("Locked", locked)
end

function DoorSystem.init() end

function DoorSystem.start()
	local found: { Door } = {}
	for _, d in workspace:GetDescendants() do
		if d:IsA("Model") then
			local door = build(d)
			if door then
				table.insert(found, door)
			end
		end
	end
	-- Pair the leaves of double doors.
	local paired: { [Door]: boolean } = {}
	for i, a in found do
		if not paired[a] then
			for j = i + 1, #found do
				local b = found[j]
				if not paired[b] and #a.group < 2 and isLeafPair(a, b) then
					paired[b] = true
					table.insert(a.group, b)
					b.group = a.group
				end
			end
			attachPrompt(a)
		end
	end

	workspace.DescendantAdded:Connect(function(d: Instance)
		if d:IsA("Model") and d:GetAttribute("Openable") == true then
			task.defer(function()
				local door = build(d)
				if door then
					attachPrompt(door)
				end
			end)
		end
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		for door, target in moving do
			local step = dt / MOVE_TIME
			if door.t < target then
				door.t = math.min(door.t + step, target)
			else
				door.t = math.max(door.t - step, target)
			end
			-- ease in-out for the swing
			local s = door.t * door.t * (3 - 2 * door.t)
			apply(door, s)
			if door.t == target then
				moving[door] = nil
			end
		end
	end)
end

return DoorSystem
