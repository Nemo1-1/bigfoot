--!strict
-- BigfootMovement accepts only ("Crouch" | "Run", held). The server owns the stance,
-- stamina and sprint permission. The client applies direction and slow multipliers.
-- Crouching lowers the collision box (HumanoidRootPart) so Bigfoot fits through house
-- doors: the box gets shorter and HipHeight grows by the same amount, so the root centre (and
-- the welded body meshes) stay at the same height and only the box top comes down.
-- The hitboxes follow the attribute (BigfootHitboxSystem), the animations and speed are client side
-- (BigfootMotionController, as for walking).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Movement = require(ReplicatedStorage.Shared.BigfootMovementConfig)
local Status = require(script.Parent.BigfootStatusSystem)

local CROUCH_ATTRIBUTE = "Crouching"
local MOVING_SPEED = 2 -- horizontal studs/s, same cutoff as the survivor
local UPDATE_INTERVAL = 0.1
local MAX_REQUESTS_PER_SECOND = 10
local HEADROOM_SLACK = 0.1 -- studs: ceilings this close above the standing box still block it

type State = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	centre: number, -- root centre above the feet (HipHeight + half the box)
	crouching: boolean,
	wantRun: boolean,
	stamina: number,
	exhausted: boolean,
	lastSpend: number,
	requests: number,
	requestWindow: number,
}

local BigfootMovementSystem = {}

local states: { [Player]: State } = {}
local remote: RemoteEvent

local function blocked(state: State): boolean
	local character = state.character
	return state.root.Anchored
		or character:GetAttribute("Dashing") == true
		or character:GetAttribute("Grabbing") == true
		or not Status.canAct(character)
end

local function canSprint(state: State): boolean
	return state.wantRun and not state.exhausted and not state.crouching and not blocked(state)
end

local function publish(state: State)
	local character = state.character
	character:SetAttribute("Sprinting", canSprint(state))
	character:SetAttribute("Stamina", math.round(state.stamina * 10) / 10)
	character:SetAttribute("Exhausted", state.exhausted)
end

local function spend(state: State, amount: number)
	state.stamina = math.max(0, state.stamina - amount)
	state.lastSpend = os.clock()
	state.exhausted = state.stamina <= 0
end

-- Called on the server before starting a dash. No request from a client carries a cost.
function BigfootMovementSystem.trySpend(player: Player, amount: number): boolean
	local state = states[player]
	if
		not state
		or state.character ~= player.Character
		or state.humanoid.Health <= 0
		or state.exhausted
		or state.crouching
		or not (amount > 0 and amount <= state.stamina)
		or blocked(state)
	then
		return false
	end
	spend(state, amount)
	publish(state)
	return true
end

local function update(dt: number)
	local clock = os.clock()
	for player, state in states do
		local character = state.character
		if player.Character ~= character or not character.Parent or not state.root.Parent then
			states[player] = nil
			continue
		end
		local velocity = state.root.AssemblyLinearVelocity
		local moving = velocity.X ^ 2 + velocity.Z ^ 2 > MOVING_SPEED ^ 2
		if moving and canSprint(state) then
			spend(state, Movement.STAMINA_RUN_PER_SECOND * dt)
		elseif clock - state.lastSpend >= Movement.STAMINA_REGEN_DELAY then
			state.stamina = math.min(
				Movement.MAX_STAMINA,
				state.stamina + Movement.STAMINA_REGEN_PER_SECOND * dt
			)
			if state.stamina >= Movement.STAMINA_EXHAUSTED_UNTIL then
				state.exhausted = false
			end
		end
		publish(state)
	end
end

local function setHeight(state: State, height: number)
	local root = state.root
	local size = root.Size
	if math.abs(size.Y - height) < 1e-3 then
		return
	end
	-- Shrink or grow the box around its centre, and move the hip so the centre stays put.
	local cf = root.CFrame
	root.Size = Vector3.new(size.X, height, size.Z)
	root.CFrame = cf
	state.humanoid.HipHeight = state.centre - height / 2
end

-- True when the standing box would hit something solid above the crouched one.
local function blockedAbove(state: State): boolean
	local root = state.root
	local standing = Config.Bigfoot.ROOT_HEIGHT
	local crouched = Config.Bigfoot.CROUCH_ROOT_HEIGHT
	local extra = standing - crouched
	if extra <= 0 then
		return false
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { state.character }
	params.RespectCanCollide = true
	-- The slab between the crouched box top and the standing box top.
	local slab = root.CFrame * CFrame.new(0, crouched / 2 + extra / 2 + HEADROOM_SLACK / 2, 0)
	local size = Vector3.new(root.Size.X - 0.2, extra + HEADROOM_SLACK, root.Size.Z - 0.2)
	return #workspace:GetPartBoundsInBox(slab, size, params) > 0
end

local function setCrouch(state: State, on: boolean): boolean
	if on == state.crouching then
		return true
	end
	if not on and blockedAbove(state) then
		return false
	end
	state.crouching = on
	setHeight(state, if on then Config.Bigfoot.CROUCH_ROOT_HEIGHT else Config.Bigfoot.ROOT_HEIGHT)
	state.character:SetAttribute(CROUCH_ATTRIBUTE, on)
	return true
end

local function onRequest(player: Player, action: unknown, value: unknown)
	local state = states[player]
	if not state or state.character ~= player.Character or typeof(value) ~= "boolean" then
		return
	end
	-- Never drop a release on rate limit or leave Shift latched through a stun.
	if action == "Run" and not value then
		state.wantRun = false
		state.character:SetAttribute("Sprinting", false)
		return
	end
	local clock = os.clock()
	if clock - state.requestWindow > 1 then
		state.requestWindow = clock
		state.requests = 0
	end
	state.requests += 1
	if state.requests > MAX_REQUESTS_PER_SECOND or state.humanoid.Health <= 0 then
		return
	end
	if action == "Run" then
		state.wantRun = value
	elseif action ~= "Crouch" then
		return
	elseif blocked(state) or not setCrouch(state, value) then
		-- The client will retry once there is room to stand or the action ends.
		remote:FireClient(player, "Rejected", "Crouch")
		return
	end
	publish(state)
end

-- Called by BigfootCharacterSystem once the Bigfoot character is built.
function BigfootMovementSystem.track(player: Player, character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") then
		return
	end
	local state: State = {
		character = character,
		humanoid = humanoid,
		root = root,
		centre = humanoid.HipHeight + root.Size.Y / 2,
		crouching = false,
		wantRun = false,
		stamina = Movement.MAX_STAMINA,
		exhausted = false,
		lastSpend = -math.huge,
		requests = 0,
		requestWindow = 0,
	}
	states[player] = state
	setHeight(state, Config.Bigfoot.ROOT_HEIGHT)
	character:SetAttribute(CROUCH_ATTRIBUTE, false)
	publish(state)
	humanoid.Died:Once(function()
		if states[player] == state then
			character:SetAttribute("Sprinting", false)
			states[player] = nil
		end
	end)
end

function BigfootMovementSystem.init()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	remote = Instance.new("RemoteEvent")
	remote.Name = "BigfootMovement"
	remote.Parent = remotes
end

function BigfootMovementSystem.start()
	remote.OnServerEvent:Connect(onRequest)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed >= UPDATE_INTERVAL then
			update(elapsed)
			elapsed = 0
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return BigfootMovementSystem
