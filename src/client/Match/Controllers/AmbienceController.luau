--!strict
-- Forest ambience, local to each player (2D sounds in SoundService).
-- Wind loops all the time; on top of it a night layer and a morning layer crossfade with
-- the time of day (Lighting.ClockTime, driven by the server's DayNightCycle).
-- Both layers play 30% quieter than the wind so they don't grate on the ears.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local WIND_ID = "rbxassetid://97357579003831" -- Wind Sounds: Strong Wind Through Swedish Forest
local NIGHT_ID = "rbxassetid://7274920568" -- Night Forest Ambience Sound
local MORNING_ID = "rbxassetid://9116971178" -- Morning Forest Birds 3 (Pro Sound Effects)

local WIND_VOLUME = 0.5
local LAYER_VOLUME = WIND_VOLUME * 0.7 -- day/night layers: 30% quieter
local FADE_RATE = 0.6 -- 1/s, how fast volumes follow their targets

-- Clock hours of the day/night crossfade: fully night before DAWN_START, fully day from
-- DAWN_END to DUSK_START, fully night again after DUSK_END.
local DAWN_START, DAWN_END = 5, 7
local DUSK_START, DUSK_END = 18, 20

local AmbienceController = {}

local function makeLoop(name: string, id: string, parent: Instance): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = id
	sound.Looped = true
	sound.Volume = 0
	sound.Parent = parent
	return sound
end

-- 1 = day, 0 = night, smooth in between.
local function dayAmount(clock: number): number
	if clock >= DAWN_END and clock <= DUSK_START then
		return 1
	elseif clock > DAWN_START and clock < DAWN_END then
		return (clock - DAWN_START) / (DAWN_END - DAWN_START)
	elseif clock > DUSK_START and clock < DUSK_END then
		return 1 - (clock - DUSK_START) / (DUSK_END - DUSK_START)
	end
	return 0
end

function AmbienceController.start()
	local folder = Instance.new("Folder")
	folder.Name = "Ambience"
	folder.Parent = SoundService
	local wind = makeLoop("Wind", WIND_ID, folder)
	local night = makeLoop("Night", NIGHT_ID, folder)
	local morning = makeLoop("Morning", MORNING_ID, folder)
	wind:Play()
	night:Play()
	morning:Play()

	RunService.Heartbeat:Connect(function(dt)
		local day = dayAmount(Lighting.ClockTime)
		local k = 1 - math.exp(-FADE_RATE * dt)
		wind.Volume += (WIND_VOLUME - wind.Volume) * k
		night.Volume += ((1 - day) * LAYER_VOLUME - night.Volume) * k
		morning.Volume += (day * LAYER_VOLUME - morning.Volume) * k
	end)
end

return AmbienceController
