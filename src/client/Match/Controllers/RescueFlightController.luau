local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Actions = game:GetService("ContextActionService")
local Prompts = game:GetService("ProximityPromptService")
local Time = require(RS.Shared.RescueTimeline)
local Film = require(script.Parent.Parent.RescueFilm)
local player = Players.LocalPlayer
local step = "RescuePlayback"
local Controller = {}

local function outcome()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Extraction"
	gui.DisplayOrder = 55
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = player.PlayerGui
	local shade = Instance.new("Frame")
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Color3.fromRGB(7, 14, 20)
	shade.BackgroundTransparency = 1
	shade.Parent = gui
	local function label(text, y, size, color)
		local item = Instance.new("TextLabel")
		item.AnchorPoint = Vector2.new(0.5, 0.5)
		item.Position = UDim2.fromScale(0.5, y)
		item.Size = UDim2.fromScale(0.91, 0.112)
		item.BackgroundTransparency = 1
		item.TextColor3 = color
		item.TextTransparency = 1
		item.Text = text
		item.Font = Enum.Font.GothamBold
		item.TextScaled = true
		Instance.new("UITextSizeConstraint", item).MaxTextSize = size
		item.Parent = shade
		return item
	end
	local title = label("ESCAPED", 0.482, 65, Color3.fromRGB(242, 240, 222))
	local route = label("RELAY  07    /    AIR RESCUE", 0.377, 15, Color3.fromRGB(247, 167, 88))
	local saved = label("", 0.59, 19, Color3.fromRGB(202, 217, 222))
	return gui,
		function(t, count)
			local u = math.clamp(t / 0.73, 0, 1)
			shade.BackgroundTransparency = 1 - 0.68 * u
			route.TextTransparency = 1 - u
			title.TextTransparency = 1 - u * u
			saved.TextTransparency = 1 - math.clamp((t - 0.48) / 0.47, 0, 1)
			saved.Text = if count == 1
				then "1 survivor evacuated"
				else count .. " survivors evacuated"
		end
end

function Controller.start()
	local active
	local function play(scene)
		if scene.Name ~= "RescueDeparture" or active then
			return
		end
		local count = scene:GetAttribute("Count")
		local start = scene:GetAttribute("Start")
		if not count or not start then
			return
		end
		local cast = {}
		for i = 1, count do
			local user = Players:GetPlayerByUserId(scene:GetAttribute("Rider" .. i))
			if user then
				cast[user] = true
			end
		end
		if not cast[player] then
			return
		end
		active = scene
		local cam = workspace.CurrentCamera
		local char = player.Character
		local previous = player:GetAttribute("InCutscene")
		local cameraType, focus, fov, cf = cam.CameraType, cam.Focus, cam.FieldOfView, cam.CFrame
		local prompts = Prompts.Enabled
		local depth = Lighting:FindFirstChild("DepthOfField")
		local far, color = Lighting.FogEnd, Lighting.FogColor
		local oldDepth = depth and depth.Enabled
		local screens, hidden = {}, {}
		local stage, gui, owned
		local function clear()
			if active ~= scene then
				return
			end
			active = nil
			Run:UnbindFromRenderStep(step)
			if stage then
				stage:Destroy()
			end
			if gui then
				gui:Destroy()
			end
			if not owned then
				return
			end
			Actions:UnbindAction(step)
			Prompts.Enabled = prompts
			Lighting.FogEnd = far
			Lighting.FogColor = color
			if depth and depth.Parent then
				depth.Enabled = oldDepth
			end
			for screen in screens do
				if screen.Parent then
					screen.Enabled = true
				end
			end
			for p, before in hidden do
				if p.Parent then
					p.LocalTransparencyModifier = before
				end
			end
			if workspace.CurrentCamera == cam then
				cam.CameraType, cam.Focus, cam.FieldOfView, cam.CFrame = cameraType, focus, fov, cf
			end
			player:SetAttribute("InCutscene", previous)
		end
		local function setup()
			task.spawn(function()
				player:RequestStreamAroundAsync(
					scene:GetAttribute("Center") + Vector3.new(50, -60, -12),
					4
				)
			end)
			-- A Folder can arrive a frame before its descendants, including the Humanoid.
			local function ready(model)
				return model
					and model.PrimaryPart
					and model:FindFirstChild("Humanoid")
					and model:FindFirstChild("HumanoidRootPart")
					and model:FindFirstChild("Head")
					and model:FindFirstChildWhichIsA("Motor6D", true)
					and (
						model.Humanoid.RigType ~= Enum.HumanoidRigType.R6
						or (model:FindFirstChild("Left Leg") and model:FindFirstChild("Right Arm"))
					)
			end
			local function assembled()
				local ship = scene:FindFirstChild("Rescue07")
				local beast = scene:FindFirstChild("Bigfoot")
				if
					not ship
					or not beast
					or not beast:FindFirstChild("Humanoid")
					or not beast:FindFirstChildWhichIsA("Bone", true)
					or not beast.PrimaryPart
				then
					return false
				end
				local meshes = 0
				for _, obj in ship:GetDescendants() do
					if obj:IsA("MeshPart") then
						meshes += 1
					end
				end
				if meshes < 20 then
					return false
				end
				for i = 1, count do
					if not ready(scene:FindFirstChild("Rider" .. i)) then
						return false
					end
				end
				return true
			end
			repeat
				Run.Heartbeat:Wait()
				if not scene.Parent or workspace:GetServerTimeNow() > start + 5 then
					clear()
					return
				end
			until assembled() and workspace:GetServerTimeNow() >= start - 0.24
			if not scene.Parent or player.Character ~= char then
				clear()
				return
			end
			stage = scene:Clone()
			stage.Name = "AirStage"
			-- Keep doubles off the playable deck until the first cut.
			for _, obj in stage:GetChildren() do
				if obj:IsA("Model") then
					obj:PivotTo(CFrame.new(0, -200, 0))
				end
			end
			stage.Parent = workspace
			local sample = Film(stage, scene, cam)
			local results
			gui, results = outcome()
			Run:BindToRenderStep(step, Enum.RenderPriority.Camera.Value + 9, function()
				local t = workspace:GetServerTimeNow() - start
				if
					not scene.Parent
					or t >= Time.finish
					or player.Character ~= char
					or (char and char:FindFirstChild("Humanoid") and char.Humanoid.Health <= 0)
					or workspace.CurrentCamera ~= cam
					or not char
					or not char.Parent
				then
					clear()
					return
				end
				if t < 0 then
					return
				end
				local ok, err = pcall(function()
					if not owned then
						owned = true
						player:SetAttribute("InCutscene", true)
						Prompts.Enabled = false
						Lighting.FogEnd = math.max(far, 770)
						if color.R < 0.15 then
							Lighting.FogColor = Color3.fromRGB(39, 53, 71)
						end
						Actions:BindActionAtPriority(
							step,
							function()
								return Enum.ContextActionResult.Sink
							end,
							false,
							5500,
							Enum.UserInputType.Keyboard,
							Enum.UserInputType.MouseButton1,
							Enum.UserInputType.MouseButton2,
							Enum.UserInputType.Gamepad1
						)
						if depth then
							depth.Enabled = false
						end
						for _, name in
							{ "Inventory", "SurvivorReticle", "Repair", "HideHint", "Boarding" }
						do
							local guiItem = player.PlayerGui:FindFirstChild(name)
							if guiItem and guiItem.Enabled then
								screens[guiItem] = true
								guiItem.Enabled = false
							end
						end
						for user in cast do
							if user.Character then
								for _, p in user.Character:GetDescendants() do
									if p:IsA("BasePart") or p:IsA("Decal") then
										hidden[p] = p.LocalTransparencyModifier
										p.LocalTransparencyModifier = 1
									end
								end
							end
						end
					end
					sample(t)
					if t >= Time.results then
						results(t - Time.results, scene:GetAttribute("Saved") or count)
					end
				end)
				if not ok then
					clear()
					warn(err)
				end
			end)
		end
		local ok, err = xpcall(setup, debug.traceback)
		if not ok then
			clear()
			warn(err)
		end
	end
	RS.ChildAdded:Connect(play)
	local existing = RS:FindFirstChild("RescueDeparture")
	if existing then
		play(existing)
	end
end
return Controller
