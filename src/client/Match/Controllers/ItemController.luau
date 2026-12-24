--!strict
-- Your own hands: reads the buttons, asks the server (Remotes.ItemAction) and plays the first-
-- person side at once. The server's answer corrects ammo and stops what was not allowed.
--   LMB / R2  use        RMB / L2  aim, or parry with the shovel        R / D-pad down  reload
-- R stays with the truck and the radio unless a gun in hand has something to load.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ChronoSetup = require(ReplicatedStorage.Shared.ChronoSetup)
local ItemConfig = require(ReplicatedStorage.Shared.ItemConfig)
local Items = script.Parent.Parent.Items
local Effects = require(Items.Effects)
local FirstPerson = require(script.Parent.SurvivorFirstPersonController)
local Hud = require(Items.Hud)
local Rescue = require(script.Parent.Parent.Rescue)
local Sounds = require(Items.Sounds)
local ViewModel = require(Items.ViewModel)

local STEP = "ItemHands"
local USE, SECOND, RELOAD = "ItemUse", "ItemSecond", "ItemReload"
local AIM_INTERVAL = 0.1
local RUN_SPEED = 14
local PREDICTION = 0.6 -- seconds a local ammo count is trusted over the replicated one

local HELD: { [string]: string } = {
	FirstAidKit = "Healing",
	Bandage = "Healing",
	BearTrap = "Setting trap",
	Net = "Rigging net",
	WalkieTalkie = "",
}

local ItemController = {}

local player = Players.LocalPlayer
local action: RemoteEvent
local inventory: Instance
local item: Model? = nil
local readyAt = 0
local busyUntil = 0
local aiming = false
local holding = false
local guess: { count: number, at: number }? = nil
local sentPitch, sentAim, sentAt = 0, false, 0
local baseFov: number? = nil
local recoil, settle = Vector2.zero, Vector2.zero
local progress: { from: number, time: number, label: string }? = nil
local bound = false
local flashReady = true

local function number(model: Instance?, name: string): number
	local value = model and model:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function survivor(): Model?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		not character
		or not humanoid
		or humanoid.Health <= 0
		or character:GetAttribute("Role") == "Bigfoot"
		or character:GetAttribute("Hidden")
		or player:GetAttribute("TruckSeat")
		or player:GetAttribute("Escaped")
		or player:GetAttribute("InCutscene")
	then
		return nil
	end
	return character
end

local function selectedItem(): Model?
	local slot = inventory:FindFirstChild(tostring(player:GetAttribute("InventorySlot") or 0))
	return slot and slot:FindFirstChildOfClass("Model")
end

local function ammoIn(gun: Model): number
	local replicated = number(gun, "Ammo")
	if guess and os.clock() - guess.at < PREDICTION then
		return math.min(guess.count, replicated)
	end
	return replicated
end

local function reserveFor(kind: string): number
	local total = 0
	for _, slot in inventory:GetChildren() do
		local stack = slot:FindFirstChildOfClass("Model")
		local ammo = stack and ItemConfig.Ammo[stack.Name]
		if ammo and ammo.KIND == kind then
			total += number(stack, "Rounds")
		end
	end
	return total
end

-- What the server needs to rewind Bigfoot to the picture on this screen.
local function renderTime(): number?
	local chrono = ChronoSetup.get()
	local camera = workspace.CurrentCamera
	local best, near = nil, math.huge
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if character and character:GetAttribute("Role") == "Bigfoot" then
			local distance = (character:GetPivot().Position - camera.CFrame.Position).Magnitude
			if distance < near then
				best, near = character, distance
			end
		end
	end
	local entity = best and chrono.Holder.GetEntityFromModel(best)
	return if entity then chrono.Entity.GetTargetRenderTime(entity) else nil
end

local function ask(name: string)
	local camera = workspace.CurrentCamera
	action:FireServer(name, camera.CFrame.Position, camera.CFrame.LookVector, renderTime())
end

local function kick(gun: ItemConfig.Firearm)
	local ease = if aiming then 0.75 else 1
	local side = if math.random() < 0.5 then -1 else 1
	recoil += Vector2.new(
		side * gun.RECOIL_YAW * (0.4 + math.random() * 0.6),
		gun.RECOIL_PITCH * (0.85 + math.random() * 0.3)
	) * ease
	ViewModel.kick(gun.RECOIL_BACK, gun.RECOIL_PITCH * 2.2 * ease)
end

local function fire(gun: Model, spec: ItemConfig.Firearm)
	local ammo = ammoIn(gun)
	if ammo <= 0 then
		readyAt = os.clock() + 0.25
		ask("Use")
		ViewModel.play("Dry", 0.2)
		Sounds.play("dry_fire")
		if reserveFor(spec.AMMO) > 0 then
			Hud.message("Press R to reload")
		else
			Hud.message("No ammo")
		end
		return
	end
	readyAt = os.clock() + spec.COOLDOWN
	guess = { count = ammo - 1, at = os.clock() }
	ask("Use")
	local camera = workspace.CurrentCamera.CFrame
	local muzzle = ViewModel.muzzleFrame() or camera * CFrame.new(0.4, -0.3, -1.6)
	Effects.muzzle(muzzle, gun.Name)
	Effects.shoot(gun.Name, camera.Position, camera.LookVector, muzzle.Position)
	Sounds.play(if gun.Name == "Shotgun" then "shotgun_shot" else "revolver_shot")
	kick(spec)
end

local function swing(tool: Model, spec: ItemConfig.Melee)
	readyAt = os.clock() + spec.COOLDOWN
	busyUntil = readyAt
	action:FireServer("Use")
	ViewModel.play("Swing", spec.COOLDOWN)
	Sounds.play(if tool.Name == "Shovel" then "swing_heavy" else "swing_light")
	task.delay(spec.WINDUP, function()
		if item == tool and survivor() then
			ask("Impact")
		end
	end)
end

local function takePhoto(tool: Model)
	if workspace:GetServerTimeNow() < number(tool, "FlashReadyAt") then
		return
	end
	if not aiming or ViewModel.aimShare() < 0.93 then
		Hud.message("Look through the lens first")
		return
	end
	readyAt = os.clock() + ItemConfig.Camera.COOLDOWN
	flashReady = false
	ask("Use")
	ViewModel.play("Shutter", 0.35)
	local camera = workspace.CurrentCamera.CFrame
	Effects.flash(camera.Position, camera.LookVector)
	Sounds.play("shutter")
	Hud.shutter()
end

local function useBegin()
	local tool = item
	local character = survivor()
	if not tool or not character then
		return
	end
	local name = tool.Name
	if name == "FlareGun" then
		Rescue.tryFire(inventory, player:GetAttribute("InventorySlot") :: number)
		return
	end
	local clock = os.clock()
	if clock < readyAt or clock < busyUntil then
		return
	end
	if ItemConfig.Firearms[name] then
		fire(tool, ItemConfig.Firearms[name])
	elseif ItemConfig.Melee[name] then
		swing(tool, ItemConfig.Melee[name])
	elseif name == "PepperSpray" then
		ask("Use")
		if number(tool, "Charges") <= 0 then
			readyAt = clock + 0.3
			ViewModel.play("Dry", 0.2)
			Sounds.play("dry_fire")
			return
		end
		readyAt = clock + ItemConfig.PepperSpray.COOLDOWN
		local time = ItemConfig.PepperSpray.DURATION
		ViewModel.play("Spray", time + 0.15)
		Effects.spray(function()
			local frame = ViewModel.muzzleFrame()
			if not frame or item ~= tool or not survivor() then
				return nil
			end
			local camera = workspace.CurrentCamera.CFrame
			local target = camera.Position + camera.LookVector * ItemConfig.PepperSpray.RANGE
			return CFrame.lookAt(frame.Position, target)
		end, time)
	elseif name == "Camera" then
		takePhoto(tool)
	elseif name == "BangGun" then
		if workspace:GetServerTimeNow() < number(tool, "SpringReadyAt") then
			return
		end
		readyAt = clock + ItemConfig.BangGun.COOLDOWN
		ask("Use")
		ViewModel.play("Bang", 0.9)
		ViewModel.kick(0.12, 5)
		Sounds.play("spring_bang")
	elseif name == "SmokeGrenade" then
		local time = ItemConfig.SmokeGrenade.THROW_TIME
		readyAt = clock + time + 0.4
		ask("Use")
		ViewModel.play("Throw", time)
		task.delay(time * 0.35, function()
			if item == tool then
				Sounds.play("pin_pull")
			end
		end)
	elseif HELD[name] then
		holding = true
		readyAt = clock + 0.3
		ask("Use")
		if name == "WalkieTalkie" then
			ViewModel.play("Talk", 0.25)
			Sounds.play("radio_click")
		end
	end
end

local function useEnd()
	if not holding then
		return
	end
	holding = false
	action:FireServer("Release")
	if item and item.Name == "WalkieTalkie" then
		ViewModel.stop()
		Sounds.play("radio_click")
	end
end

local function canAim(name: string): boolean
	return ItemConfig.Firearms[name] ~= nil
		or name == "Camera"
		or name == "PepperSpray"
		or name == "BangGun"
end

local function parry()
	local clock = os.clock()
	if clock < readyAt or clock < busyUntil then
		return
	end
	readyAt = clock + ItemConfig.Parry.COOLDOWN
	busyUntil = clock + ItemConfig.Parry.WINDOW
	action:FireServer("Parry")
	ViewModel.play("Parry", ItemConfig.Parry.WINDOW)
	Sounds.play("swing_light")
end

-- True when the reload key belongs to the gun right now.
local function tryReload(): boolean
	local gun = item
	local spec = gun and ItemConfig.Firearms[gun.Name]
	if not gun or not spec or not survivor() or Rescue.atMicrophone then
		return false
	end
	if ammoIn(gun) >= spec.MAGAZINE or reserveFor(spec.AMMO) <= 0 then
		return false
	end
	local clock = os.clock()
	if clock >= busyUntil and clock >= readyAt then
		busyUntil = clock + 0.4 -- until the server's ReloadOpen arrives
		action:FireServer("Reload")
	end
	return true
end

local SINK, PASS = Enum.ContextActionResult.Sink, Enum.ContextActionResult.Pass

local function onInput(name: string, state: Enum.UserInputState): Enum.ContextActionResult
	local tool = item
	if state == Enum.UserInputState.Begin then
		if not tool or not survivor() then
			return PASS
		end
		if name == USE then
			useBegin()
			return SINK
		elseif name == SECOND then
			if tool.Name == "Shovel" then
				parry()
			elseif canAim(tool.Name) then
				aiming = true
			else
				return PASS
			end
			return SINK
		end
		return if tryReload() then SINK else PASS
	elseif state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel then
		if name == USE then
			useEnd()
		elseif name == SECOND then
			aiming = false
		end
	end
	return PASS
end

local function bind(tool: Model?)
	local wanted = tool ~= nil and (ItemConfig.Hints[tool.Name] ~= nil or tool.Name == "FlareGun")
	if bound then
		ContextActionService:UnbindAction(USE)
		ContextActionService:UnbindAction(SECOND)
		ContextActionService:UnbindAction(RELOAD)
		bound = false
	end
	if not wanted or not tool then
		return
	end
	bound = true
	local name = tool.Name
	local gun = ItemConfig.Firearms[name] ~= nil
	ContextActionService:BindAction(
		USE,
		onInput,
		true,
		Enum.UserInputType.MouseButton1,
		Enum.KeyCode.ButtonR2
	)
	ContextActionService:SetTitle(USE, "Use")
	local second = name == "Shovel" or canAim(name)
	ContextActionService:BindAction(
		SECOND,
		onInput,
		second,
		Enum.UserInputType.MouseButton2,
		Enum.KeyCode.ButtonL2
	)
	if second then
		ContextActionService:SetTitle(SECOND, if name == "Shovel" then "Parry" else "Aim")
	end
	ContextActionService:BindAction(RELOAD, onInput, gun, Enum.KeyCode.R, Enum.KeyCode.DPadDown)
	if gun then
		ContextActionService:SetTitle(RELOAD, "Reload")
	end
end

local function updateReadout(tool: Model?)
	if not tool then
		Hud.readout("", "", "", false)
		return
	end
	local name = tool.Name
	local hint = ItemConfig.Hints[name] or ""
	local gun = ItemConfig.Firearms[name]
	local now = workspace:GetServerTimeNow()
	if gun then
		local ammo, reserve = ammoIn(tool), reserveFor(gun.AMMO)
		local unit = if gun.AMMO == "Shotgun" then "shells" else "rounds"
		Hud.readout(`{ammo} / {gun.MAGAZINE}`, `{reserve} {unit} in the pack`, hint, ammo == 0)
	elseif ItemConfig.Ammo[name] then
		local spec = ItemConfig.Ammo[name]
		local unit = if spec.KIND == "Shotgun" then "shotgun shells" else "pistol rounds"
		Hud.readout(`{number(tool, "Rounds")} / {spec.STACK}`, unit, "", false)
	elseif name == "PepperSpray" then
		local charges = number(tool, "Charges")
		Hud.readout(`{charges} / {ItemConfig.PepperSpray.CHARGES}`, "charges", hint, charges == 0)
	elseif name == "Shovel" then
		local left = number(tool, "Durability")
		Hud.readout(`{left} / {ItemConfig.Parry.DURABILITY}`, "parries left", hint, left <= 1)
	elseif ItemConfig.Medical[name] then
		Hud.readout(`{math.ceil(number(tool, "HealLeft"))} HP`, "", hint, false)
	elseif name == "Camera" then
		local wait = number(tool, "FlashReadyAt") - now
		Hud.readout(
			"",
			if wait > 0 then `Flash charging {math.ceil(wait)} s` else "Flash ready",
			hint,
			false
		)
	elseif name == "BangGun" then
		local wait = number(tool, "SpringReadyAt") - now
		Hud.readout(
			"",
			if wait > 0 then `Winding up {math.ceil(wait)} s` else "Loaded",
			hint,
			false
		)
	else
		Hud.readout("", "", hint, false)
	end
end

local function change(tool: Model?)
	item = tool
	guess = nil
	aiming, holding = false, false
	progress = nil
	Hud.progress(nil)
	readyAt = os.clock() + ItemConfig.EQUIP_TIME
	busyUntil = 0
	bind(tool)
	Sounds.play(if tool then "equip" else "holster")
end

local function applyRecoil(dt: number)
	if recoil.Magnitude < 1e-3 and settle.Magnitude < 1e-3 then
		return
	end
	local up = recoil * (1 - math.exp(-32 * dt))
	recoil -= up
	settle += up * 0.6
	local down = settle * (1 - math.exp(-5 * dt))
	settle -= down
	local turn = up - down
	FirstPerson.addLook(math.rad(turn.X), math.rad(turn.Y))
end

local function applyFov(camera: Camera, tool: Model?)
	local share = ViewModel.aimShare()
	local target: number? = nil
	if tool then
		local gun = ItemConfig.Firearms[tool.Name]
		target = if gun
			then gun.AIM_FOV
			elseif tool.Name == "Camera" then ItemConfig.Camera.AIM_FOV
			else nil
	end
	if target and share > 0.01 then
		local base = baseFov or camera.FieldOfView
		baseFov = base
		camera.FieldOfView = base + (target - base) * share
	elseif baseFov then
		camera.FieldOfView = baseFov
		baseFov = nil
	end
end

local function sendAim(camera: Camera)
	local clock = os.clock()
	if aiming == sentAim and clock - sentAt < AIM_INTERVAL then
		return
	end
	local pitch = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))
	if aiming ~= sentAim or math.abs(pitch - sentPitch) > 0.03 then
		sentAim, sentPitch, sentAt = aiming, pitch, clock
		action:FireServer("Aim", pitch, aiming)
	end
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local character = survivor()
	if not camera then
		return
	end
	if not character then
		if item then
			change(nil)
		end
		if ViewModel.current() then
			ViewModel.clear()
		end
		-- A cutscene owns the camera now: forget the zoom instead of writing to it.
		if player:GetAttribute("InCutscene") then
			baseFov = nil
		else
			applyFov(camera, nil)
		end
		recoil, settle = Vector2.zero, Vector2.zero
		Hud.show(false)
		return
	end
	Hud.show(true)
	local tool = selectedItem()
	if tool ~= item then
		change(tool)
	end
	ViewModel.equip(if tool then tool.Name else nil)

	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local velocity = if root and root:IsA("BasePart")
		then root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
		else Vector3.zero
	-- Vaults, dives and dashes need the body's own arms.
	local acrobatics = humanoid ~= nil and humanoid.PlatformStand
	local lens = tool ~= nil and tool.Name == "Camera" and ViewModel.aimShare() > 0.86
	local gun = tool and ItemConfig.Firearms[tool.Name]
	applyRecoil(dt)
	ViewModel.update(dt, camera, {
		speed = velocity.Magnitude,
		running = velocity.Magnitude > RUN_SPEED,
		grounded = humanoid ~= nil and humanoid.FloorMaterial ~= Enum.Material.Air,
		-- The raised flare gun of the rescue has its own model.
		visible = not acrobatics and not lens and camera:FindFirstChild("SignalPistol") == nil,
		flashlight = character:GetAttribute("FlashlightOn") == true,
		aiming = aiming,
		loaded = gun == nil or tool == nil or ammoIn(tool) > 0,
	})
	applyFov(camera, tool)
	if tool then
		sendAim(camera)
	end

	local charge = 1
	if tool and tool.Name == "Camera" then
		local wait = number(tool, "FlashReadyAt") - workspace:GetServerTimeNow()
		charge = 1 - math.clamp(wait / ItemConfig.Camera.COOLDOWN, 0, 1)
		if charge >= 1 and os.clock() >= readyAt and not flashReady then
			flashReady = true
			Sounds.play("flash_ready")
		elseif not flashReady then
			charge = math.min(charge, 0.99)
		end
	end
	Hud.viewfinder(lens, charge)
	updateReadout(tool)
	local active = progress
	if active then
		local share = (os.clock() - active.from) / active.time
		if share >= 1.15 then
			progress = nil
			Hud.progress(nil)
		else
			Hud.progress(share, active.label)
		end
	end
end

local function onEvent(kind: string, who: Player, a: any, b: any)
	if who ~= player then
		return
	end
	local tool = item
	if kind == "Message" then
		Hud.message(a)
		-- A refused hold action leaves nothing running.
		holding = false
	elseif kind == "Action" and tool then
		local name, time = a :: string, b :: number
		ViewModel.play(name, time)
		busyUntil = os.clock() + time + 0.15
		local sounds = Sounds.RELOAD[tool.Name]
		if sounds and sounds[name] then
			local delayed = if name == "ReloadRound" then 0.62 else 0.4
			task.delay(time * delayed, function()
				if item == tool then
					Sounds.play(sounds[name])
				end
			end)
		elseif name == "Heal" then
			Sounds.play("bandage")
		elseif name == "Place" then
			Sounds.play("trap_set")
		end
		if name == "ReloadClose" then
			busyUntil = os.clock() + time
		end
		if HELD[tool.Name] then
			progress = { from = os.clock(), time = time, label = HELD[tool.Name] }
			-- Let go before the answer came back.
			if not holding then
				action:FireServer("Release")
			end
		end
	elseif kind == "Stop" then
		busyUntil = 0
		progress = nil
		Hud.progress(nil)
		if a ~= "Talk" or not holding then
			ViewModel.stop()
		end
	elseif kind == "Photo" then
		Hud.photo(a, b)
	elseif kind == "Parried" then
		ViewModel.play("Parried", 0.4)
		ViewModel.kick(0.2, 4)
		busyUntil = 0
	end
end

function ItemController.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	action = remotes:WaitForChild("ItemAction") :: RemoteEvent
	inventory = player:WaitForChild("Inventory")
	Hud.start()
	local event = remotes:WaitForChild("ItemEvent") :: RemoteEvent
	event.OnClientEvent:Connect(onEvent)
	local function equip()
		action:FireServer("Equip", player:GetAttribute("InventorySlot") or 0)
	end
	player:GetAttributeChangedSignal("InventorySlot"):Connect(equip)
	equip()
	game:GetService("UserInputService").WindowFocusReleased:Connect(function()
		aiming = false
		useEnd()
	end)
	-- After the camera (+1) and the flare gun of the rescue (+5).
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 6, step)
end

return ItemController
