local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Run = game:GetService("RunService")
local Input = game:GetService("UserInputService")
local Prompts = game:GetService("ProximityPromptService")
local Actions = game:GetService("ContextActionService")
local Route = require(RS.Shared.TruckRoute)
local Film = require(script.Parent.Parent.TruckFilm)
local player = Players.LocalPlayer
local step = "TruckDeparture"
local Controller = {}
function Controller.start()
	local remote = RS:WaitForChild("TruckEscape")
	local gui = Instance.new("ScreenGui")
	gui.Name = "Boarding"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.Size = UDim2.new(1, 0, 0, 44)
	hint.Position = UDim2.fromScale(0, 0.73)
	hint.TextColor3 = Color3.fromRGB(248, 236, 210)
	hint.TextStrokeTransparency = 0.3
	hint.Font = Enum.Font.AmaticSC
	hint.TextSize = 34
	hint.Parent = gui
	local active = nil
	local beforeSeat = nil
	local function seatChanged()
		local seat = player:GetAttribute("TruckSeat")
		hint.Visible = seat ~= nil and not active
		hint.Text = if seat == 1
			then "Y  ·  Start escape       T  ·  Get out"
			else "T  ·  Get out"
		if seat and beforeSeat == nil then
			beforeSeat = Prompts.Enabled
			Prompts.Enabled = false
			Actions:BindActionAtPriority(
				"TruckSeated",
				function()
					return Enum.ContextActionResult.Sink
				end,
				false,
				4000,
				Enum.KeyCode.Space,
				Enum.KeyCode.Q,
				Enum.KeyCode.X,
				Enum.KeyCode.C,
				Enum.KeyCode.F,
				Enum.KeyCode.G
			)
			task.spawn(function()
				player:RequestStreamAroundAsync(Vector3.new(845, 30, 483), 4)
			end)
		elseif not seat and beforeSeat ~= nil then
			Prompts.Enabled = beforeSeat
			beforeSeat = nil
			Actions:UnbindAction("TruckSeated")
		end
	end
	player:GetAttributeChangedSignal("TruckSeat"):Connect(seatChanged)
	seatChanged()
	Input.InputBegan:Connect(function(key, processed)
		if active or processed or not player:GetAttribute("TruckSeat") then
			return
		end
		if key.KeyCode == Enum.KeyCode.Y then
			remote:FireServer("Drive")
		elseif key.KeyCode == Enum.KeyCode.T then
			remote:FireServer("Exit")
		end
	end)

	local function play(scene)
		if scene.Name ~= "TruckDeparture" or active then
			return
		end
		active = scene
		local char = player.Character
		local watching = player:GetAttribute("TruckSeat") ~= nil
		local previousCutscene = player:GetAttribute("InCutscene")
		local cam = workspace.CurrentCamera
		local oldFov, oldType, oldFocus = cam.FieldOfView, cam.CameraType, cam.Focus
		local saved = {}
		local stage
		local function finish()
			if active ~= scene then
				return
			end
			active = nil
			Run:UnbindFromRenderStep(step)
			if stage then
				stage:Destroy()
			end
			if watching then
				for _, screen in saved do
					if screen.Parent then
						screen.Enabled = true
					end
				end
				if cam == workspace.CurrentCamera then
					cam.FieldOfView, cam.CameraType, cam.Focus = oldFov, oldType, oldFocus
				end
				player:SetAttribute("InCutscene", previousCutscene)
			end
			seatChanged()
		end
		local function start()
			if
				not scene:WaitForChild("EscapePickup", 2) or not scene:WaitForChild("Bigfoot", 2)
			then
				finish()
				return
			end
			local clock = scene:GetAttribute("Start")
			if not clock or not scene.Parent then
				finish()
				return
			end
			for i = 1, 4 do
				local name = "Rider" .. i
				if scene:GetAttribute(name) then
					local rider = scene:WaitForChild(name, 1)
					if rider then
						rider:WaitForChild("Head", 1)
					end
				end
			end
			if not scene.Parent then
				finish()
				return
			end
			if watching then
				hint.Visible = false
				player:SetAttribute("InCutscene", true)
				for _, name in { "Inventory", "SurvivorReticle", "Repair", "HideHint" } do
					local screen = player.PlayerGui:FindFirstChild(name)
					if screen and screen.Enabled then
						table.insert(saved, screen)
						screen.Enabled = false
					end
				end
			end
			stage = scene:Clone()
			stage.Name = "EscapeStage"
			stage.Parent = workspace
			local sample = Film(stage, scene, watching)
			Run:BindToRenderStep(step, Enum.RenderPriority.Camera.Value + 5, function()
				local t = workspace:GetServerTimeNow() - clock
				if
					t >= Route.finish
					or not scene.Parent
					or (
						watching
						and (
							char ~= player.Character
							or not player:GetAttribute("TruckSeat")
							or workspace.CurrentCamera ~= cam
						)
					)
				then
					finish()
					return
				end
				local ok, err = pcall(sample, t)
				if not ok then
					finish()
					warn(err)
				end
			end)
		end
		local ok, err = xpcall(start, debug.traceback)
		if not ok then
			finish()
			warn(err)
		end
	end
	RS.ChildAdded:Connect(play)
	local existing = RS:FindFirstChild("TruckDeparture")
	if existing then
		play(existing)
	end
end
return Controller
