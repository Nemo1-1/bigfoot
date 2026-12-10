--!strict
-- IndoorLightingController: inside small buildings the outdoor fog and the sky's fill light
-- make far corners glow for no visible reason. While the camera is inside an indoor volume
-- this controller dims Lighting.Ambient / OutdoorAmbient and the Atmosphere haze (the glow),
-- so the room is lit by its own lamps (or by daylight through the windows).
-- The Atmosphere is global: thinning its Density indoors also clears the fog outside the
-- windows, so Density is only trimmed slightly and the fog stays visible from inside.
--
-- In the map: an invisible box part tagged "IndoorVolume" covering the room, with optional
-- number attributes AmbientScale (default 0.3), FogScale (Haze, default 0.15) and
-- DensityScale (default 0.85): the share of the outdoor value kept inside.
-- Purely visual and local to each player.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local TAG = "IndoorVolume"
local BLEND_RATE = 4 -- 1/s, how fast the look follows when stepping in or out
local DEFAULT_AMBIENT_SCALE = 0.3
local DEFAULT_FOG_SCALE = 0.15
local DEFAULT_DENSITY_SCALE = 0.85

local IndoorLightingController = {}

type Base = {
	ambient: Color3,
	outdoorAmbient: Color3,
	density: number?,
	haze: number?,
}

local function numberAttr(inst: Instance, name: string, fallback: number): number
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else fallback
end

local function inside(part: BasePart, point: Vector3): boolean
	local p = part.CFrame:PointToObjectSpace(point)
	local h = part.Size / 2
	return math.abs(p.X) <= h.X and math.abs(p.Y) <= h.Y and math.abs(p.Z) <= h.Z
end

function IndoorLightingController.init() end

function IndoorLightingController.start()
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local base: Base? = nil
	local blend = 0
	local ambientScale, fogScale, densityScale = 1, 1, 1

	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local volume: BasePart? = nil
		for _, inst in CollectionService:GetTagged(TAG) do
			if inst:IsA("BasePart") and inside(inst, eye) then
				volume = inst
				break
			end
		end
		if volume then
			ambientScale = numberAttr(volume, "AmbientScale", DEFAULT_AMBIENT_SCALE)
			fogScale = numberAttr(volume, "FogScale", DEFAULT_FOG_SCALE)
			densityScale = numberAttr(volume, "DensityScale", DEFAULT_DENSITY_SCALE)
		end
		local target = if volume then 1 else 0
		if blend == 0 and target == 0 then
			base = nil -- fully outside: leave Lighting alone so other scripts keep control
			return
		end
		if base == nil then
			base = {
				ambient = Lighting.Ambient,
				outdoorAmbient = Lighting.OutdoorAmbient,
				density = if atmosphere then atmosphere.Density else nil,
				haze = if atmosphere then atmosphere.Haze else nil,
			}
		end
		local b = base :: Base
		local step = BLEND_RATE * dt
		blend = if target > blend
			then math.min(target, blend + step)
			else math.max(target, blend - step)
		local k = 1 - blend * (1 - ambientScale)
		local f = 1 - blend * (1 - fogScale)
		local d = 1 - blend * (1 - densityScale)
		Lighting.Ambient = Color3.new(b.ambient.R * k, b.ambient.G * k, b.ambient.B * k)
		Lighting.OutdoorAmbient =
			Color3.new(b.outdoorAmbient.R * k, b.outdoorAmbient.G * k, b.outdoorAmbient.B * k)
		if atmosphere and b.density and b.haze then
			atmosphere.Density = b.density * d
			atmosphere.Haze = b.haze * f
		end
		if blend == 0 then
			-- Back outside: the exact original values are restored above (k = f = d = 1).
			base = nil
		end
	end)
end

return IndoorLightingController
