--!strict
-- Survivor flashlight: F toggles it, it sits in the left hand and points where the camera looks.
-- The model is ServerStorage.ItemAssets.Flashlight (the cleaned Toolbox "Advanced Flashlight",
-- lens along Handle -X). Its SpotLight (Handle.LightOrigin) and Beam set range, cone and colour.
-- Requests come through ReplicatedStorage.Remotes.Flashlight:
--   ("Toggle")            switch on / off
--   ("Aim", pitch)        camera pitch in radians, so other players see the arm move
-- Replicated on the character (attributes): FlashlightOn (bool), FlashlightPitch (number).
-- The arm itself is posed on every client by FlashlightController.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local TOGGLE_COOLDOWN = 0.25 -- seconds between switches
local AIM_MIN_INTERVAL = 0.05 -- the client sends at most 10 per second, this leaves room for lag
local MAX_PITCH = 1.3 -- radians, a bit under straight up / down
local MODEL_NAME = "HeldFlashlight"
-- The handle sits in the hand with the lens pointing out of the arm (arm -Y = handle -X).
local GRIP = CFrame.new(0, -1, 0) * CFrame.Angles(0, 0, math.pi / 2)

type State = {
	lastToggle: number,
	lastAim: number,
}

local FlashlightSystem = {}

local remote: RemoteEvent
local template: Model?
local upgrade: Model?
local states: { [Player]: State } = {}

local function stateFor(player: Player): State
	local state = states[player]
	if not state then
		state = { lastToggle = 0, lastAim = 0 }
		states[player] = state
	end
	return state
end

local function survivorCharacter(player: Player): Model?
	local character = player.Character
	if
		not character
		or character:GetAttribute("Role") == "Bigfoot"
		or character:GetAttribute("Grabbed")
	then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character
end

local function turnOff(character: Model)
	local held = character:FindFirstChild(MODEL_NAME)
	if held then
		held:Destroy()
	end
	character:SetAttribute("FlashlightOn", false)
end

local function turnOn(player: Player, character: Model)
	local arm = character:FindFirstChild("Left Arm")
	-- Set by the server when the player equips the purchased replacement.
	local selected = if player:GetAttribute("FlashlightUpgrade") == true and upgrade
		then upgrade
		else template
	if not selected or not arm or not arm:IsA("BasePart") then
		return
	end
	local held = selected:Clone()
	held.Name = MODEL_NAME
	local handle = held:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		held:Destroy()
		return
	end
	if selected == upgrade then
		for _, part in held:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = false
				part.CanCollide = false
				part.CanTouch = false
				part.CanQuery = false
				part.Massless = true
			elseif part:IsA("SpotLight") then
				part.Brightness = 13
				part.Angle = 65
			end
		end
	end
	held:PivotTo(arm.CFrame * GRIP)
	local weld = Instance.new("Weld")
	weld.Part0 = arm
	weld.Part1 = handle
	weld.C0 = GRIP
	weld.Parent = handle
	held.Parent = character
	character:SetAttribute("FlashlightOn", true)
end

local function onRequest(player: Player, action: unknown, value: unknown)
	local character = survivorCharacter(player)
	if not character then
		return
	end
	local state = stateFor(player)
	local t = os.clock()
	if action == "Toggle" then
		if t - state.lastToggle < TOGGLE_COOLDOWN or character:GetAttribute("Hidden") == true then
			return
		end
		state.lastToggle = t
		if character:GetAttribute("FlashlightOn") == true then
			turnOff(character)
		else
			turnOn(player, character)
		end
	elseif action == "Aim" then
		if typeof(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
			return
		end
		if t - state.lastAim < AIM_MIN_INTERVAL then
			return
		end
		state.lastAim = t
		character:SetAttribute("FlashlightPitch", math.clamp(value, -MAX_PITCH, MAX_PITCH))
	end
end

-- Public API: put the light away (e.g. when the survivor hides under a bed).
function FlashlightSystem.forceOff(character: Model)
	if character:GetAttribute("FlashlightOn") == true then
		turnOff(character)
	end
end

function FlashlightSystem.init()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	remote = Instance.new("RemoteEvent")
	remote.Name = "Flashlight"
	remote.Parent = remotes

	local assets = ServerStorage:FindFirstChild("ItemAssets")
	local found = assets and assets:FindFirstChild("Flashlight")
	local pro = assets and assets:FindFirstChild("FlashlightPro")
	if
		pro
		and pro:IsA("Model")
		and pro:FindFirstChild("Handle")
		and pro:FindFirstChildWhichIsA("SpotLight", true)
	then
		upgrade = pro
	end
	if found and found:IsA("Model") then
		template = found
	else
		warn("[FlashlightSystem] ServerStorage.ItemAssets.Flashlight is missing")
	end
end

function FlashlightSystem.start()
	remote.OnServerEvent:Connect(onRequest)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return FlashlightSystem
