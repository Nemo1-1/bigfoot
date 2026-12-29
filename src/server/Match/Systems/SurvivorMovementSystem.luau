--!strict
-- Survivor movement on the server: stamina, walk/run/crouch speed and the checks for dash,
-- dive and vault. The client plays the animations and moves its own character (it owns the
-- physics); the server owns the resources: it decides the WalkSpeed, spends stamina and keeps
-- the cooldowns. Requests come through ReplicatedStorage.Remotes.SurvivorMovement.
--
-- Replicated on the character (attributes):
--   Stamina (number), MoveMode ("Walk" | "Run" | "Crouch"), Exhausted (bool),
--   DashReadyAt / DiveReadyAt / VaultReadyAt (server time, workspace:GetServerTimeNow()).
-- Read from the character: Carrying (set by the inventory system; blocks dash and dive).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local VaultProbe = require(ReplicatedStorage.Shared.VaultProbe)

type MovementAction = Types.MovementAction
type MoveMode = Types.MoveMode

local S = Config.Survivor
local TICK = 0.1 -- seconds between stamina updates
local MOVING_SPEED = 2 -- horizontal studs/s that count as moving
local MAX_REQUESTS_PER_SECOND = 20
local VAULT_TOLERANCE = 2 -- extra reach, the server sees the character slightly late

type State = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	stamina: number,
	wantRun: boolean,
	crouch: boolean,
	exhausted: boolean,
	lastSpend: number,
	readyAt: { [string]: number },
	requests: number,
	requestWindow: number,
}

local SurvivorMovementSystem = {}

local states: { [Player]: State } = {}
local remote: RemoteEvent

local function now(): number
	return workspace:GetServerTimeNow()
end

local function grounded(state: State): boolean
	return state.humanoid.FloorMaterial ~= Enum.Material.Air
end

-- "Carrying" is set on the character by the inventory system while a large part is held.
local function isCarrying(character: Model): boolean
	local value = character:GetAttribute("Carrying")
	return value ~= nil and value ~= false
end

local function spend(state: State, amount: number)
	state.stamina = math.max(state.stamina - amount, 0)
	state.lastSpend = os.clock()
	if state.stamina <= 0 then
		state.exhausted = true
	end
end

local function mode(state: State, moving: boolean): MoveMode
	if state.crouch then
		return "Crouch"
	end
	if state.wantRun and not state.exhausted and state.stamina > 0 and moving then
		return "Run"
	end
	return "Walk"
end

local function speedFor(moveMode: MoveMode): number
	return if moveMode == "Run"
		then S.RUN_SPEED
		elseif moveMode == "Crouch" then S.CROUCH_SPEED
		else S.WALK_SPEED
end

local ACTIONS: { [string]: { cost: number, cooldown: number } } = {
	Dash = { cost = S.DASH_COST, cooldown = S.DASH_COOLDOWN },
	Dive = { cost = S.DIVE_COST, cooldown = S.DIVE_COOLDOWN },
	Vault = { cost = S.VAULT_COST, cooldown = S.VAULT_COOLDOWN },
}

local function tryAction(state: State, action: string): boolean
	local rule = ACTIONS[action]
	if not rule or state.humanoid.Health <= 0 or state.character:GetAttribute("Grabbed") then
		return false
	end
	if now() < (state.readyAt[action] or 0) or state.stamina < rule.cost then
		return false
	end
	if action == "Dive" and state.character:GetAttribute("MoveMode") ~= "Run" then
		return false
	end
	-- A large escape part in the hands (set by the inventory system) rules out dash and dive;
	-- walking, running and vaulting stay allowed.
	if (action == "Dash" or action == "Dive") and isCarrying(state.character) then
		return false
	end
	if action ~= "Vault" and not grounded(state) then
		return false
	end
	if action == "Vault" then
		-- The obstacle must really be there (server's view of the character, a little late).
		if not VaultProbe.find(state.character, VAULT_TOLERANCE) then
			return false
		end
	end
	spend(state, rule.cost)
	state.readyAt[action] = now() + rule.cooldown
	state.character:SetAttribute(action .. "ReadyAt", state.readyAt[action])
	return true
end

local function onRequest(player: Player, action: unknown, value: unknown)
	local state = states[player]
	if not state or typeof(action) ~= "string" then
		return
	end
	-- Rate limit.
	local clock = os.clock()
	if clock - state.requestWindow > 1 then
		state.requestWindow = clock
		state.requests = 0
	end
	state.requests += 1
	if state.requests > MAX_REQUESTS_PER_SECOND then
		return
	end

	local request = action :: MovementAction
	if request == "Run" then
		if typeof(value) == "boolean" then
			state.wantRun = value
			if value then
				state.crouch = false
			end
		end
	elseif request == "Crouch" then
		if typeof(value) == "boolean" then
			state.crouch = value
			if value then
				state.wantRun = false
			end
		end
	elseif request == "Dash" or request == "Dive" or request == "Vault" then
		if not tryAction(state, request) then
			-- Tell the client so it can resync its prediction.
			remote:FireClient(player, "Rejected", request)
		end
	end
end

local function track(player: Player, character: Model)
	if character:GetAttribute("Role") == "Bigfoot" then
		states[player] = nil
		return
	end
	local humanoid = character:WaitForChild("Humanoid", 10)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or not root or not root:IsA("BasePart") then
		return
	end
	if player.Character ~= character then
		return
	end
	local state: State = {
		character = character,
		humanoid = humanoid,
		root = root,
		stamina = S.MAX_STAMINA,
		wantRun = false,
		crouch = false,
		exhausted = false,
		lastSpend = 0,
		readyAt = {},
		requests = 0,
		requestWindow = 0,
	}
	states[player] = state
	humanoid.WalkSpeed = S.WALK_SPEED
	character:SetAttribute("Stamina", state.stamina)
	character:SetAttribute("MoveMode", "Walk")
	character:SetAttribute("Exhausted", false)
	humanoid.Died:Once(function()
		if states[player] == state then
			states[player] = nil
		end
	end)
end

local function update(dt: number)
	for player, state in states do
		if not state.character.Parent then
			states[player] = nil
			continue
		end
		local velocity = state.root.AssemblyLinearVelocity
		local moving = Vector3.new(velocity.X, 0, velocity.Z).Magnitude > MOVING_SPEED
		local moveMode = mode(state, moving)
		if moveMode == "Run" then
			spend(state, S.STAMINA_RUN_PER_SECOND * dt)
		elseif os.clock() - state.lastSpend >= S.STAMINA_REGEN_DELAY then
			state.stamina = math.min(state.stamina + S.STAMINA_REGEN_PER_SECOND * dt, S.MAX_STAMINA)
		end
		if state.exhausted and state.stamina >= S.STAMINA_EXHAUSTED_UNTIL then
			state.exhausted = false
		end
		-- Keep showing Run while the key is held and the player only paused for a moment.
		local shown: MoveMode = if moveMode == "Walk"
				and state.wantRun
				and not state.exhausted
				and not state.crouch
			then "Run"
			else moveMode
		local speed = speedFor(shown)
		if state.humanoid.WalkSpeed ~= speed then
			state.humanoid.WalkSpeed = speed
		end
		local character = state.character
		if character:GetAttribute("MoveMode") ~= shown then
			character:SetAttribute("MoveMode", shown)
		end
		local rounded = math.floor(state.stamina * 10 + 0.5) / 10
		if character:GetAttribute("Stamina") ~= rounded then
			character:SetAttribute("Stamina", rounded)
		end
		if character:GetAttribute("Exhausted") ~= state.exhausted then
			character:SetAttribute("Exhausted", state.exhausted)
		end
	end
end

function SurvivorMovementSystem.init()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	remote = Instance.new("RemoteEvent")
	remote.Name = "SurvivorMovement"
	remote.Parent = remotes
end

function SurvivorMovementSystem.start()
	remote.OnServerEvent:Connect(onRequest)
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			track(player, character)
		end)
		if player.Character then
			task.spawn(track, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= TICK then
			update(acc)
			acc = 0
		end
	end)
end

return SurvivorMovementSystem
