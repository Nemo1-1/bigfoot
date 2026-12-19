-- One departure per match. The server owns the roster, gate and outcome.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Storage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local Doors = require(script.Parent.DoorSystem)
local Route = require(RS.Shared.TruckRoute)
local V = Vector3.new
local remote = Instance.new("RemoteEvent")
local Escape = {}
local seats = {
	{ "Driver", -0.65, 1.72 },
	{ "Passenger", -0.65, -1.72 },
	{ "Rear left", 1.86, 1.48 },
	{ "Rear right", 1.86, -1.48 },
}

local function breakGate(gate, position)
	local doors = gate:FindFirstChild("Doors") or gate
	local props = gate:FindFirstChild("Props") or gate
	local pieces = {}
	for name, side in { GateLeft = 1, GateRight = -1 } do
		local leaf = doors:FindFirstChild(name)
		if not leaf or not leaf:IsA("Model") then
			continue
		end
		for _, part in leaf:GetDescendants() do
			if part:IsA("BasePart") then
				part.CanCollide = false
			end
		end
		local pivot = leaf:GetPivot()
		local hinge = CFrame.new(pivot.Position + V(0, 0, side * 5.4))
		table.insert(pieces, { leaf, hinge, hinge:ToObjectSpace(pivot), side })
	end
	for _, part in props:GetChildren() do
		if not part:IsA("BasePart") or (part.Position - position).Magnitude > 12 then
			continue
		end
		if part.Name == "Sign" then
			local leaf = doors:FindFirstChild("GateLeft")
			part.CanCollide = false
			if leaf then
				part.Parent = leaf
			else
				part.Anchored = false
			end
		elseif part.Name == "Padlock" or part.Name == "Shackle" or part.Name == "ChainLink" then
			part.CanCollide = false
			part.Anchored = false
			part.AssemblyLinearVelocity = V(32, 15, math.random(-20, 20))
			part.AssemblyAngularVelocity = V(8, 3, 9)
			game:GetService("Debris"):AddItem(part, 3)
		end
	end
	local start = workspace:GetServerTimeNow()
	repeat
		local u = math.min(1, (workspace:GetServerTimeNow() - start) / 1.25)
		for _, piece in pieces do
			local leaf, hinge, offset, side = table.unpack(piece)
			local swing = 1 - (1 - math.min(1, u * 2.7)) ^ 3
			local fall = math.max(0, (u - 0.24) / 0.76)
			leaf:PivotTo(
				CFrame.new(4 * fall, -4.45 * fall ^ 2, side * fall)
					* hinge
					* CFrame.Angles(side * fall ^ 2 * 1.48, -side * swing * 1.72, 0)
					* offset
			)
		end
		RunService.Heartbeat:Wait()
	until u >= 1
end

local function copyActor(model)
	local old = model.Archivable
	model.Archivable = true
	local copy = model:Clone()
	model.Archivable = old
	for _, obj in copy:GetDescendants() do
		if
			obj:IsA("LuaSourceContainer")
			or obj:IsA("Tool")
			or obj:IsA("Sound")
			or obj:IsA("Light")
			or obj:IsA("BillboardGui")
		then
			obj:Destroy()
		elseif obj:IsA("BasePart") then
			obj.CanCollide = false
			obj.CanTouch = false
			obj.CanQuery = false
		end
	end
	copy.HumanoidRootPart.Anchored = true
	copy.Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	return copy
end

function Escape.init()
	remote.Name = "TruckEscape"
	remote.Parent = RS
end

function Escape.start()
	local car = workspace:FindFirstChild("EscapePickup")
	if not car then
		return
	end
	local body = car.Body_Node.Body
	-- The gate and its props may be ungrouped directly into ExitArea.
	local area = workspace.World.Buildings["3_Sawmill"].ExitArea
	local gate = area:FindFirstChild("ExitGate") or area
	local base = gate:FindFirstChild("Base")
	local gatePosition = if base and base:IsA("BasePart")
		then base.Position
		else area.Tunnel.Base.Position - V(6.5, 0, 0)
	local roster = {}
	local prompts = {}
	local leaving = false
	local function refresh()
		if leaving and not car:IsDescendantOf(workspace) then
			return
		end
		for i, prompt in prompts do
			prompt.Enabled = car:GetAttribute("Ready") == true and not leaving and not roster[i]
		end
	end
	local function release(i, escaped)
		local seat = roster[i]
		if not seat then
			return
		end
		roster[i] = nil
		seat.death:Disconnect()
		local p, root = seat.player, seat.root
		if root.Parent and root.Parent == p.Character then
			root.CFrame = if escaped
				then CFrame.new(gatePosition + V(40, 3, (i - 2.5) * 4)) * CFrame.Angles(
					0,
					-math.pi / 2,
					0
				)
				else seat.before
			root.Anchored = false
			seat.humanoid.Sit = false
			if escaped then
				p:SetAttribute("Escaped", true)
			end
		end
		p:SetAttribute("TruckSeat", nil)
		refresh()
	end
	local function depart()
		leaving = true
		refresh()
		for _, node in car:GetChildren() do
			if node:GetAttribute("Openable") then
				Doors.setOpen(node, false)
				node:SetAttribute("Locked", true)
			end
		end
		task.wait(0.48)
		if not roster[1] then
			leaving = false
			for _, node in car:GetChildren() do
				if node:GetAttribute("Openable") then
					node:SetAttribute("Locked", false)
				end
			end
			refresh()
			return
		end
		local scene = Instance.new("Folder")
		scene.Name = "TruckDeparture"
		scene:SetAttribute("Gate", gatePosition)
		scene:SetAttribute("Origin", body.Position)
		local beast = copyActor(Storage.Characters.Bigfoot)
		-- Keep the published clip ID. The editor library contains thousands of poses.
		beast:SetAttribute(
			"RunClip",
			beast.AnimSaves.Bigfoot_WalkForward:GetAttribute("AnimationId")
		)
		beast.AnimSaves:Destroy()
		beast.Parent = scene
		for i, seat in roster do
			local actor = copyActor(seat.root.Parent)
			actor.Name = "Rider" .. i
			scene:SetAttribute(actor.Name, seat.player.UserId)
			actor.Parent = scene
			-- Keep the original characters out of the shot, streaming the tunnel.
			seat.root.CFrame = CFrame.new(gatePosition + V(42, -16, (i - 2.5) * 4))
		end
		for _, obj in car:GetDescendants() do
			if obj:IsA("ProximityPrompt") then
				obj:Destroy()
			end
		end
		car.Parent = scene
		local start = workspace:GetServerTimeNow() + 1.1
		scene:SetAttribute("Start", start)
		scene.Parent = RS
		task.delay(
			math.max(0, start + Route.breach - workspace:GetServerTimeNow()),
			breakGate,
			gate,
			gatePosition
		)
		task.wait(math.max(0, start + Route.finish - workspace:GetServerTimeNow()))
		for i in roster do
			release(i, true)
		end
		scene:Destroy()
	end
	for i, spot in seats do
		local attachment = Instance.new("Attachment")
		attachment.Name = "Board" .. i
		attachment.Position = V(spot[2], 0, math.sign(spot[3]) * 4.25)
		attachment.Parent = body
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Get in"
		prompt.ObjectText = spot[1]
		prompt.KeyboardKeyCode = Enum.KeyCode.T
		prompt.UIOffset = Vector2.new(0, 68)
		prompt.MaxActivationDistance = 5
		prompt.RequiresLineOfSight = false
		prompt.Parent = attachment
		prompts[i] = prompt
		prompt.Triggered:Connect(function(p)
			local ch = p.Character
			local root = ch and ch:FindFirstChild("HumanoidRootPart")
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if
				leaving
				or roster[i]
				or p:GetAttribute("TruckSeat")
				or not car:GetAttribute("Ready")
				or not root
				or root.Anchored
				or not hum
				or hum.Health <= 0
				or ch:GetAttribute("Hidden")
				or ch:GetAttribute("Role") == "Bigfoot"
				or (root.Position - attachment.WorldPosition).Magnitude > 5.5
			then
				return
			end
			roster[i] = {
				player = p,
				root = root,
				humanoid = hum,
				before = root.CFrame,
				death = hum.Died:Once(function()
					release(i, false)
				end),
			}
			root.Anchored = true
			root.CFrame = body.CFrame
				* CFrame.new(spot[2], -0.24, spot[3])
				* CFrame.Angles(0, math.pi / 2, 0)
			hum.Sit = true
			p:SetAttribute("TruckSeat", i)
			refresh()
		end)
	end
	car:GetAttributeChangedSignal("Ready"):Connect(refresh)
	refresh()
	remote.OnServerEvent:Connect(function(p, action)
		local i = p:GetAttribute("TruckSeat")
		if leaving or not i or not roster[i] or roster[i].player ~= p then
			return
		end
		if action == "Exit" then
			release(i, false)
		elseif action == "Drive" and i == 1 and car:GetAttribute("Ready") then
			local ok, err = xpcall(depart, debug.traceback)
			if not ok then
				warn(err)
				for j in roster do
					release(j, false)
				end
			end
		end
	end)
	local function removing(ch)
		for i, seat in roster do
			if seat.root.Parent == ch then
				release(i, false)
			end
		end
	end
	local function watch(p)
		p.CharacterRemoving:Connect(removing)
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
end
return Escape
