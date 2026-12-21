local Rotors = require(script.Parent.RescueRotors)
local Cast = require(script.Parent.RescueCast)
local CF, V, A = CFrame.new, Vector3.new, CFrame.Angles
local pi = math.pi
local function ease(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Flight coordinates: X along the escape corridor, Z toward the open door.
local function flight(t, center)
	local u = math.max(0, 8.65 - t)
	local inbound = u * u / (u + 3.8)
	local out = math.max(0, t - 17.82)
	local advance = 36 * (out - 2.6 * (1 - math.exp(-out / 2.6)))
	local cruise = ease(out / 5.7)
	local bank = ease((t - 3.7) / 2.6) - ease((t - 6.42) / 2.25)
	local flare = ease((t - 5.47) / 1.9) - ease((t - 7.37) / 1.6)
	local pitch = -0.127 * (1 - ease((t - 4.12) / 2.45))
		+ 0.105 * flare
		- 0.19 * ease(out / 1.48)
		+ 0.115 * cruise
	local yaw = 0.36 * (1 - ease((t - 3.45) / 4.9)) + 0.16 * cruise
	local roll = -0.151 * bank + 0.112 * (ease(out / 1.9) - cruise) + 0.012 * math.sin(t * 1.57)
	local pos = center
		+ V(
			-1.49 - 51 * inbound + advance + 0.14 * math.sin(t * 1.23),
			5 / 0.28
				+ inbound * 6.52
				+ 0.18 * math.sin(2 * t)
				+ 3 * ease(out / 1.84)
				+ advance * 0.243,
			-5.39 + 17 * inbound - advance * 0.16 * cruise + 0.14 * math.cos(t * 1.55)
		)
	return CF(pos) * A(0, yaw, 0) * A(roll, 0, pitch + 0.009 * math.sin(t * 1.82))
end

local function shot(t, center, air, beast, count)
	local subject = air + V(0, 4, 0)
	local eye, aim, fov
	if t < 3.08 then
		-- A01: compressed approach, opening out as the pilot banks.
		eye = center + V(15, 7 + t, 23 + 2 * t)
		aim = subject + V(0, -2, 0)
		fov = 11 + 5 * ease(t / 3)
	elseif t < 5.65 then
		local u = ease((t - 3.08) / 2.57)
		eye = center + V(-6.35 + u * 1.7, 5.93, 9.45)
		aim = center + V(-0.65, 4.19 + 0.47 * u, 1.47)
		fov = 27 + count * 3.6
	elseif t < 9.11 then
		local u = ease((t - 5.65) / 3.46)
		eye = center + V(34 - 14 * u, 10 + u * 6, 49 - 6 * u)
		aim = (center + V(0, 5, 0)):Lerp(subject, 0.68)
		fov = 42 - 3 * u
	elseif t < 11.91 then
		local u = ease((t - 9.11) / 2.8)
		eye = center + V(10 - u * 2, 11.4 - u, 16)
		aim = center + V(0, 12.8 - 7.8 * u, 1)
		fov = 54 - 19 * u
	elseif t < 15 then
		local u = ease((t - 11.91) / 3.09)
		eye = center + V(-16 + 6 * u, 9 + 10 * u, 9 + 3 * u)
		aim = center + V(-(count - 1) * 0.79, 7 + 12.6 * u, 1)
		fov = 38 + count * 2 - 8 * u
	elseif t < 20.04 then
		local u = ease((t - 15) / 5.04)
		eye = center + V(8 + u * 13, 20 + u * 7, 22 + u * 24)
		aim = air + V(1, 3.1, 1)
		fov = 32 + u * 13
	elseif t < 26.17 then
		-- A06: let the machine cross frame, then pull focus down through the clearing.
		local follow = math.min(t, 21.82)
		local lead = flight(follow, center).Position + V(6, 4, 0)
		local pan = ease((t - 21.84) / 2.24)
		local zoom = ease((t - 22.61) / 2.56)
		eye = center + V(74, 52, 31)
		aim = lead:Lerp(beast + V(0, 1, 0), pan)
		fov = 42 - 36.6 * zoom
	else
		-- A07: the last tilt has a locked tripod position.
		eye = center + V(26, -62.6, -17.6)
		local tilt = ease((t - 30.26) / 3.49)
		local heading = V(1, 0, 0.06)
		local angle = 0.262 + 0.044 * ease((t - 26.17) / 1.36) + 1.119 * tilt
		aim = eye + (heading.Unit * math.cos(angle) + Vector3.yAxis * math.sin(angle)) * 26
		fov = 56 - 9 * tilt
	end
	return eye, aim, fov
end

-- Crew silhouette behind the windshield, in the original GLB frame (-X forward).
local function pilot(ship)
	local base = ship:GetPivot()
	local function part(offset, size, colour, round, angle)
		local p = Instance.new("Part")
		p.Name = "FlightCrew"
		p.Anchored = true
		p.CanQuery = false
		p.CanCollide = false
		p.CanTouch = false
		p.Size = size
		p.Color = colour
		p.Material = Enum.Material.SmoothPlastic
		if round then
			p.Shape = Enum.PartType.Ball
		end
		p.CFrame = base * CF(offset) * (angle or CF())
		p.Parent = ship
	end
	local suit = Color3.fromRGB(52, 68, 76)
	local trim = Color3.fromRGB(22, 32, 43)
	local shell = Color3.fromRGB(220, 218, 190)
	part(V(-6.56, 3.23, -1.78), V(1.04, 1.91, 1.63), suit, false, A(0, 0, 0.11))
	part(V(-6.74, 4.73, -1.78), V(1.45, 1.51, 1.48), shell, true)
	part(V(-7.16, 4.73, -1.78), V(0.91, 0.86, 1.35), trim, true)
	for _, s in { -1, 1 } do
		part(V(-6.66, 4.61, -1.78 + s * 0.67), V(0.52, 0.65, 0.24), trim, true)
		part(V(-7.07, 3.03, -1.78 + s * 0.81), V(0.55, 1.53, 0.55), suit, false, A(0, 0, -0.74))
		part(
			V(-7.13, 3.42, -1.78 + s * 0.49),
			V(0.12, 1.15, 0.18),
			Color3.fromRGB(193, 84, 32),
			false,
			A(0, 0, 0.11)
		)
	end
end

local function loop(parent, id, rate)
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. id
	s.Volume = 0
	s.PlaybackSpeed = rate
	s.Looped = true
	s.RollOffMinDistance = 32
	s.RollOffMaxDistance = 425
	s.Parent = parent
	s:Play()
	return s
end

return function(stage, scene, cam)
	local center = scene:GetAttribute("Center")
	local count = scene:GetAttribute("Count")
	local ship = stage.Rescue07
	pilot(ship)
	local spin = Rotors(stage, ship)
	local actors = Cast(stage, scene, center)
	local body = ship.Airframe_Node.Airframe
	local engine = loop(body, "80317022777602", 1.41)
	local wind = loop(body, "97357579003831", 1.64)
	local lamp = Instance.new("PointLight")
	lamp.Color = Color3.fromRGB(255, 212, 167)
	lamp.Range = 11
	lamp.Brightness = 0.51
	lamp.Parent = ship.InteriorLight_Node.InteriorLight
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Bottom
	spot.Angle = 68
	spot.Range = 44
	spot.Brightness = 1.35
	spot.Parent = ship.Hoist_Node.Hoist
	local edge = Instance.new("Attachment")
	edge.Position = V(4, 8, 5)
	edge.Parent = stage.Bigfoot.PrimaryPart
	local rim = Instance.new("PointLight")
	rim.Range = 23
	rim.Color = Color3.fromRGB(173, 205, 255)
	rim.Brightness = 1.68
	rim.Parent = edge
	local bar = Instance.new("Part")
	bar.Name = "RescueRail"
	bar.Anchored = true
	bar.CanCollide = false
	bar.CanQuery = false
	bar.CanTouch = false
	bar.Material = Enum.Material.Metal
	bar.Color = Color3.fromRGB(53, 62, 67)
	bar.Size = V(5.55, 0.2, 0.22)
	bar.Parent = stage
	local door = {}
	for _, key in { "SlidingDoor", "SlidingDoorGlass" } do
		local part = ship[key .. "_Node"][key]
		door[part] = ship:GetPivot():ToObjectSpace(part.CFrame)
		part.Parent = stage
	end
	return function(t)
		local air = flight(t, center)
		rim.Brightness = 1.36 + 1.9 * math.exp(-((t - 24.8) ^ 2))
		local pivot = air * A(0, pi, 0)
		ship:PivotTo(pivot)
		bar.CFrame = air * CF(1.49, 6.05, 5.51)
		local close = ease((t - 15.52 - 0.54 * (count - 1)) / 1.14)
		for part, rest in door do
			part.CFrame = pivot * CF(-1.86 * ship:GetScale() * close, 0, 0) * rest
		end
		-- Already at flight RPM on entry. No artificial engine start in mid-air.
		spin(pivot, t, 1)
		local beast = actors(t, air)
		local eye, aim, fov = shot(t, center, air.Position, beast, count)
		local view = cam.ViewportSize
		local aspect = view.X / math.max(1, view.Y)
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(eye, aim)
		cam.Focus = CF(aim)
		cam.FieldOfView = math.clamp(
			math.deg(2 * math.atan(math.tan(math.rad(fov / 2)) * math.max(1, 1.44 / aspect))),
			5,
			104
		)
		local fade = ease(t / 1.1) * (1 - ease((t - 25) / 6))
		engine.Volume = fade * (0.42 + 0.085 * math.sin(t * 2 * pi * 11.3))
		engine.PlaybackSpeed = 1.44 - 0.18 * ease((t - 21) / 1.26)
		wind.Volume = fade * (0.53 + 0.1 * math.cos(t * 2 * pi * 11.3))
	end
end
