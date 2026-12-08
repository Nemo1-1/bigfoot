--!strict
-- Bigfoot crouch on the server. The client asks through ReplicatedStorage.Remotes.BigfootMovement
-- ("Crouch", on); the server owns the state and replicates it in the character's Crouching
-- attribute. Crouching lowers the collision box (HumanoidRootPart) so Bigfoot fits through house
-- doors: the box gets shorter and HipHeight grows by the same amount, so the root centre (and
-- the welded body meshes) stay at the same height and only the box top comes down.
-- The hitboxes follow the attribute (BigfootHitboxSystem), the animations and speed are client side
-- (BigfootMotionController, as for walking).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CROUCH_ATTRIBUTE = "Crouching"
local MAX_REQUESTS_PER_SECOND = 10
local HEADROOM_SLACK = 0.1 -- studs: ceilings this close above the standing box still block it

type State = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	centre: number, -- root centre above the feet (HipHeight + half the box)
	crouching: boolean,
	requests: number,
	requestWindow: number,
}

local BigfootMovementSystem = {}

local states: { [Player]: State } = {}
local remote: RemoteEvent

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
	if not state or action ~= "Crouch" or typeof(value) ~= "boolean" then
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
	if not setCrouch(state, value) then
		-- Low ceiling: Bigfoot stays crouched; the client resyncs from the attribute.
		remote:FireClient(player, "Rejected", "Crouch")
	end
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
		requests = 0,
		requestWindow = 0,
	}
	states[player] = state
	setHeight(state, Config.Bigfoot.ROOT_HEIGHT)
	character:SetAttribute(CROUCH_ATTRIBUTE, false)
	humanoid.Died:Once(function()
		if states[player] == state then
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
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return BigfootMovementSystem
