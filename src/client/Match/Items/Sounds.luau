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

local LIST: { [string]: { volume: number, far: number } } = {
	revolver_shot = { volume = 0.85, far = 450 },
	shotgun_shot = { volume = 0.85, far = 550 },
	dry_fire = { volume = 0.5, far = 30 },
	revolver_open = { volume = 0.5, far = 35 },
	revolver_close = { volume = 0.6, far = 40 },
	round_in = { volume = 0.4, far = 25 },
	shotgun_open = { volume = 0.6, far = 40 },
	shotgun_close = { volume = 0.8, far = 45 },
	shell_in = { volume = 0.45, far = 25 },
	equip = { volume = 0.35, far = 25 },
	holster = { volume = 0.3, far = 25 },
	hit_dirt = { volume = 0.7, far = 110 },
	hit_wood = { volume = 0.7, far = 110 },
	hit_metal = { volume = 0.5, far = 130 },
	hit_stone = { volume = 0.7, far = 120 },
	hit_flesh = { volume = 0.85, far = 120 },
	swing_light = { volume = 0.4, far = 40 },
	swing_heavy = { volume = 0.5, far = 50 },
	parry = { volume = 0.85, far = 140 },
	shovel_break = { volume = 0.85, far = 90 },
	spray = { volume = 0.6, far = 60 },
	shutter = { volume = 0.6, far = 45 },
	flash_ready = { volume = 0.35, far = 15 },
	bandage = { volume = 0.4, far = 25 },
	trap_set = { volume = 0.6, far = 45 },
	trap_snap = { volume = 0.85, far = 220 },
	pin_pull = { volume = 0.5, far = 25 },
	smoke_hiss = { volume = 0.7, far = 120 },
	radio_click = { volume = 0.4, far = 40 },
	radio_static = { volume = 0.35, far = 45 },
	ear_ring = { volume = 0.4, far = 10 },
}

local bank: { [string]: Sound } = {}
for name, id in ids do
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = "rbxassetid://" .. id
	sound.Parent = SoundService
	bank[name] = sound
end

task.spawn(function()
	local sounds = {}
	for _, sound in bank do
		table.insert(sounds, sound)
	end
	game:GetService("ContentProvider"):PreloadAsync(sounds)
end)

local onset: { [string]: number } = {
	holster = 0.18,
	shutter = 0.29,
	radio_click = 0.08,
	trap_set = 0.06,
}

function Sounds.make(name: string, parent: Instance): Sound
	local entry = LIST[name]
	local sound = bank[name]:Clone()
	sound.Volume = entry.volume
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = entry.far / 14
	sound.RollOffMaxDistance = entry.far
	sound.PlaybackSpeed = 0.98 + math.random() * 0.04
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
	if not bank[name].IsLoaded then
		-- A missed transient must never play late over the next action.
		if host then
			host:Destroy()
		else
			sound:Destroy()
		end
		return nil
	end
	sound.TimePosition = onset[name] or 0
	sound:Play()
	sound.Ended:Once(function()
		(host or sound):Destroy()
	end)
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
