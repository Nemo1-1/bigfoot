--!strict
local Targets = require(game.ReplicatedStorage.Shared.RepairTargets)
local Config = require(game.ReplicatedStorage.Shared.Config)
local Station = {}

local function canUse(player: Player, base: BasePart, position: Vector3, reach: number): boolean
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local human = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not human or not root or not root:IsA("BasePart") then
		return false
	end
	return human.Health > 0
		and not char:GetAttribute("Hidden")
		and char:GetAttribute("Role") ~= "Bigfoot"
		and not player:GetAttribute("Escaped")
		and Targets.inside(base, root.Position)
		and (root.Position - position).Magnitude <= reach
end

function Station.start()
	local hut = workspace:FindFirstChild("Relay07")
	if not hut then
		return
	end
	local base = Targets.body(hut)
	if not base then
		return
	end
	local switch = hut.Switch_Node.Switch
	local off = switch.CFrame
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "LightsPrompt"
	prompt.ObjectText = "Lights"
	prompt.MaxActivationDistance = 5
	prompt.RequiresLineOfSight = false
	prompt.Parent = switch
	local function set(on: boolean)
		hut:SetAttribute("LightsOn", on)
		switch.CFrame = if on then off * CFrame.Angles(-0.44, 0, 0) else off
		prompt.ActionText = if on then "Turn off" else "Turn on"
		hut.CeilingLamp_Node.CeilingLamp.Bulb.PointLight.Enabled = on
		hut.TaskLamp_Node.TaskLamp.Bulb.PointLight.Enabled = on
	end
	set(false)
	local nextUse = 0
	prompt.Triggered:Connect(function(player)
		if
			os.clock() > nextUse
			and canUse(player, base, switch.Position, prompt.MaxActivationDistance)
		then
			nextUse = os.clock() + 0.25
			set(not hut:GetAttribute("LightsOn"))
		end
	end)

	local mic = base:FindFirstChild("Mount_Microphone")
	if not mic or not mic:IsA("Attachment") then
		return
	end
	local call = Instance.new("ProximityPrompt")
	call.Name = "RescuePrompt"
	call.ActionText = "Call helicopter"
	call.ObjectText = "Rescue radio"
	call.MaxActivationDistance = 6
	call.RequiresLineOfSight = false
	local function refresh()
		call.Enabled = hut:GetAttribute("Ready") == true
			and workspace:GetAttribute("RescueETA") == nil
	end
	hut:GetAttributeChangedSignal("Ready"):Connect(refresh)
	refresh()
	call.Parent = mic
	call.Triggered:Connect(function(player)
		if not hut:GetAttribute("Ready") or workspace:GetAttribute("RescueETA") then
			return
		end
		if canUse(player, base, mic.WorldPosition, call.MaxActivationDistance) then
			-- Keep the call visible to survivors even when the hut streams out.
			workspace:SetAttribute(
				"RescueETA",
				workspace:GetServerTimeNow() + Config.Match.RESCUE_WINDOW_SECONDS
			)
			refresh()
		end
	end)
end
return Station
