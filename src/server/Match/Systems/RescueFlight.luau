local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Storage = game:GetService("ServerStorage")
local Rules = require(RS.Shared.RescueRules)
local Time = require(RS.Shared.RescueTimeline)
local Flight = {}

local function double(model)
	local old = model.Archivable
	model.Archivable = true
	local copy = model:Clone()
	model.Archivable = old
	local library = copy:FindFirstChild("AnimSaves")
	if library then
		if library:FindFirstChild("Bigfoot_WalkForward") then
			local walk = library.Bigfoot_WalkForward
			copy:SetAttribute("Stride", walk:GetAttribute("GroundSpeed"))
			copy:SetAttribute("Walk", walk:GetAttribute("AnimationId"))
			copy:SetAttribute("Idle", library.Bigfoot_Idle:GetAttribute("AnimationId"))
		end
		library:Destroy()
	end
	for _, obj in copy:GetDescendants() do
		if
			obj:IsA("LuaSourceContainer")
			or obj:IsA("Tool")
			or obj:IsA("Sound")
			or obj:IsA("Light")
			or obj:IsA("BillboardGui")
			or obj:IsA("ForceField")
		then
			obj:Destroy()
		elseif obj:IsA("BasePart") then
			obj.CanCollide = false
			obj.CanQuery = false
			obj.CanTouch = false
		end
	end
	copy.PrimaryPart = copy.HumanoidRootPart
	copy.PrimaryPart.Anchored = true
	copy.Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	copy.Humanoid.EvaluateStateMachine = false
	return copy
end

local function depart(template)
	local scene = Instance.new("Folder")
	scene.Name = "RescueDeparture"
	local seats = {}
	local function play()
		local center = workspace:GetAttribute("RescueDeck").Position + Vector3.yAxis * 0.2
		scene:SetAttribute("Center", center)
		-- Sample the actual terrain once. The receiving client may still be streaming the clearing.
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { workspace.Terrain }
		for i = 0, 25 do
			local hit = workspace:Raycast(
				center + Vector3.new(41 + i * 2, 0, -12),
				Vector3.new(0, -190, 0),
				params
			)
			scene:SetAttribute("Ground" .. i, hit and hit.Position.Y - center.Y or -64)
		end
		local ship = template:Clone()
		for _, p in ship:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = true
				p.CanCollide = false
				p.CanTouch = false
				p.CanQuery = false
			end
		end
		ship.Parent = scene
		local beast = double(Storage.Characters.Bigfoot)
		beast.Parent = scene
		local shooter = workspace:GetAttribute("FlareShooter")
		local roster = Players:GetPlayers()
		table.sort(roster, function(a, b)
			if a == b then
				return false
			end
			if a.UserId == shooter or b.UserId == shooter then
				return a.UserId == shooter
			end
			return a.UserId < b.UserId
		end)
		for _, p in roster do
			local ch = p.Character
			local root = ch and ch:FindFirstChild("HumanoidRootPart")
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			if
				root
				and hum
				and hum.Health > 0
				and Rules.onDeck(root.Position)
				and not ch:GetAttribute("Hidden")
				and not ch:GetAttribute("Grabbed")
				and ch:GetAttribute("Role") ~= "Bigfoot"
				and not p:GetAttribute("Escaped")
				and not p:GetAttribute("TruckSeat")
			then
				local actor = double(ch)
				local shield = Instance.new("ForceField")
				shield.Visible = false
				shield.Parent = ch
				table.insert(
					seats,
					{ p = p, root = root, shield = shield, anchored = root.Anchored }
				)
				actor.Name = "Rider" .. #seats
				scene:SetAttribute(actor.Name, p.UserId)
				actor.Parent = scene
				root.Anchored = true

				if #seats == Time.capacity then
					break
				end
			end
		end
		if #seats == 0 then
			return
		end
		scene:SetAttribute("Count", #seats)
		local start = workspace:GetServerTimeNow() + 1.65
		scene:SetAttribute("Start", start)
		scene.Parent = RS
		task.wait(math.max(0, start + Time.results - workspace:GetServerTimeNow()))
		local count = 0
		for _, seat in seats do
			local ch = seat.p.Character
			if
				ch
				and seat.root.Parent == ch
				and ch:FindFirstChildOfClass("Humanoid")
				and ch.Humanoid.Health > 0
			then
				seat.p:SetAttribute("Escaped", true)
				count += 1
			end
		end
		scene:SetAttribute("Saved", count)
		workspace:SetAttribute("RescuePhase", "Departed")
		task.wait(math.max(0, start + Time.finish - workspace:GetServerTimeNow()))
	end
	local ok, err = xpcall(play, debug.traceback)
	scene:Destroy()
	for _, seat in seats do
		seat.shield:Destroy()
		if seat.root.Parent then
			seat.root.Anchored = seat.anchored
		end
	end
	if not ok then
		warn(err)
	end
end

function Flight.start()
	local template = workspace:FindFirstChild("Rescue07")
	if not template then
		return
	end
	template.Parent = Storage
	local active = false
	workspace:GetAttributeChangedSignal("RescuePhase"):Connect(function()
		if active or workspace:GetAttribute("RescuePhase") ~= "FlareFired" then
			return
		end
		active = true
		depart(template)
		active = false
	end)
end
return Flight
