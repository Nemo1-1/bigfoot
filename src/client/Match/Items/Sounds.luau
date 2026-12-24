--!strict
-- Item sounds. play() at a part or a point in the world, or flat (nil) for the local player.

local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")

local ids = require(script.Parent.SoundIds)

local Sounds = {}

-- Which sound each step of a reload makes.
Sounds.RELOAD = {
	Revolver = {
		ReloadOpen = "revolver_open",
		ReloadRound = "round_in",
		ReloadClose = "revolver_close",
	},
	Shotgun = {
		ReloadOpen = "shotgun_open",
		ReloadRound = "shell_in",
		ReloadClose = "shotgun_close",
	},
} :: { [string]: { [string]: string } }

-- Stand-ins that ship with Roblox or are already used in this project.
local THUD = "rbxassetid://9113524242"
local STEP = "rbxasset://sounds/action_footsteps_plastic.mp3"
local LAND = "rbxasset://sounds/action_jump_land.mp3"
local JUMP = "rbxasset://sounds/action_jump.mp3"
local WIND = "rbxasset://sounds/action_falling.ogg"
local SPLASH = "rbxasset://sounds/impact_water.mp3"
local HAMMER = "rbxassetid://116627489699928"

type Entry = {
	volume: number,
	far: number, -- studs at which it fades out
	id: string,
	speed: number,
	length: number?, -- seconds after which a longer stand-in is cut
	vary: number?,
}

local LIST: { [string]: Entry } = {
	revolver_shot = { volume = 1.6, far = 450, id = THUD, speed = 1.7 },
	shotgun_shot = { volume = 2, far = 550, id = THUD, speed = 1 },
	dry_fire = { volume = 0.5, far = 30, id = LAND, speed = 3 },
	revolver_open = { volume = 0.5, far = 35, id = STEP, speed = 2.2, length = 0.3 },
	revolver_close = { volume = 0.6, far = 40, id = LAND, speed = 2.4 },
	round_in = { volume = 0.4, far = 25, id = LAND, speed = 3.4 },
	shotgun_open = { volume = 0.6, far = 40, id = STEP, speed = 1.6, length = 0.35 },
	shotgun_close = { volume = 0.8, far = 45, id = LAND, speed = 1.8 },
	shell_in = { volume = 0.45, far = 25, id = LAND, speed = 2.8 },
	equip = { volume = 0.35, far = 25, id = JUMP, speed = 1.5, length = 0.35 },
	holster = { volume = 0.3, far = 25, id = JUMP, speed = 1.2, length = 0.35 },
	hit_dirt = { volume = 0.7, far = 110, id = LAND, speed = 1.1, vary = 0.15 },
	hit_wood = { volume = 0.7, far = 110, id = LAND, speed = 1.5, vary = 0.15 },
	hit_metal = { volume = 0.5, far = 130, id = HAMMER, speed = 1.6, length = 0.3, vary = 0.15 },
	hit_stone = { volume = 0.7, far = 120, id = LAND, speed = 1.9, vary = 0.15 },
	hit_flesh = { volume = 0.9, far = 120, id = THUD, speed = 1.25, vary = 0.12 },
	swing_light = { volume = 0.4, far = 40, id = JUMP, speed = 2, vary = 0.12 },
	swing_heavy = { volume = 0.5, far = 50, id = JUMP, speed = 1.1, vary = 0.1 },
	parry = { volume = 1.1, far = 140, id = HAMMER, speed = 1.2, length = 0.5 },
	shovel_break = { volume = 1, far = 90, id = THUD, speed = 2.1 },
	spray = { volume = 0.6, far = 60, id = WIND, speed = 2.6, length = 0.7 },
	shutter = { volume = 0.6, far = 45, id = LAND, speed = 2.9 },
	flash_ready = { volume = 0.35, far = 15, id = STEP, speed = 3, length = 0.15 },
	bandage = { volume = 0.4, far = 25, id = STEP, speed = 0.7 },
	trap_set = { volume = 0.6, far = 45, id = HAMMER, speed = 0.8, length = 0.5 },
	trap_snap = { volume = 1.4, far = 220, id = HAMMER, speed = 0.65, length = 0.6 },
	net_fall = { volume = 1, far = 140, id = SPLASH, speed = 0.8 },
	pin_pull = { volume = 0.5, far = 25, id = LAND, speed = 3.2 },
	smoke_hiss = { volume = 0.7, far = 120, id = WIND, speed = 1.5, length = 3 },
	radio_click = { volume = 0.4, far = 40, id = STEP, speed = 3.2, length = 0.12 },
	radio_static = { volume = 0.35, far = 45, id = WIND, speed = 3.4 },
	spring_bang = { volume = 1.3, far = 160, id = THUD, speed = 2.3 },
	ear_ring = { volume = 0.4, far = 10, id = WIND, speed = 5, length = 2 },
}

function Sounds.make(name: string, parent: Instance): Sound
	local entry = LIST[name]
	local own = ids[name] or 0
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = if own > 0 then "rbxassetid://" .. own else entry.id
	sound.Volume = entry.volume
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = entry.far / 14
	sound.RollOffMaxDistance = entry.far
	local vary = entry.vary or 0.04
	local speed = if own > 0 then 1 else entry.speed
	sound.PlaybackSpeed = speed * (1 + (math.random() * 2 - 1) * vary)
	sound.Parent = parent
	return sound
end

-- where: a part or attachment to follow, a point, or nil for a flat sound.
function Sounds.play(name: string, where: (Instance | Vector3)?): Sound?
	if not LIST[name] then
		return nil
	end
	local parent: Instance = SoundService
	local host: Attachment? = nil
	if typeof(where) == "Vector3" then
		local mark = Instance.new("Attachment")
		mark.Name = "ItemSound"
		mark.Parent = workspace.Terrain
		mark.WorldPosition = where
		parent, host = mark, mark
	elseif where then
		parent = where
	end
	local sound = Sounds.make(name, parent)
	local length = LIST[name].length
	local cut = if (ids[name] or 0) == 0 then length else nil
	sound:Play()
	if cut then
		task.delay(cut, function()
			sound:Stop()
			sound:Destroy()
		end)
	else
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	end
	Debris:AddItem(host or sound, 12)
	return sound
end

local SURFACES: { [string]: string } = {}
for sound, materials in
	{
		hit_wood = { "Wood", "WoodPlanks", "Cardboard" },
		hit_metal = { "Metal", "CorrodedMetal", "DiamondPlate", "Foil", "CorrugatedMetal" },
		hit_stone = {
			"Concrete",
			"Brick",
			"Cobblestone",
			"Rock",
			"Slate",
			"Granite",
			"Marble",
			"Basalt",
			"Limestone",
			"Pavement",
			"Asphalt",
			"Glass",
			"Plastic",
			"SmoothPlastic",
			"CeramicTiles",
			"RoofShingles",
			"ClayRoofTiles",
		},
	}
do
	for _, material in materials do
		SURFACES[material] = sound
	end
end

function Sounds.surface(material: string): string
	return SURFACES[material] or "hit_dirt"
end

return Sounds
