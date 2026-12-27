--!strict
-- Stats, input rules and model rigs for usable items (docs/Предметы.md).
-- APPROVED values come from docs/Механики.md. Values marked TEMP have no team decision yet:
-- tune them in playtests, then drop the mark. Replicated to clients: nothing secret here,
-- and the server never trusts a client copy.
--
-- Rig points (GRIP, Muzzle, ...) are fractions of the model's bounding box, measured from its
-- centre in the mesh axes. FORWARD / UP say which mesh axes are the front and the top of the
-- item. They hold for any scale, so a better model only needs new fractions.

export type Rig = {
	GRIP: Vector3,
	FORWARD: Vector3,
	UP: Vector3,
	POINTS: { [string]: Vector3 }?,
}

local FRONT, BACK = -Vector3.zAxis, Vector3.zAxis
local RIGHT, UP = Vector3.xAxis, Vector3.yAxis

local ItemConfig = {}

-- Rules shared by everything that controls Bigfoot.
ItemConfig.Control = table.freeze({
	IMMUNITY = 10, -- APPROVED: seconds without control after a stun, blind or trap ends
	HEADSHOT_MULTIPLIER = 2, -- APPROVED
})

ItemConfig.EQUIP_TIME = 0.4 -- TEMP: seconds before a freshly drawn item can be used
ItemConfig.MAX_ORIGIN_DRIFT = 5 -- studs the client's camera may be from the server's head
ItemConfig.MAX_PITCH = 1.45 -- radians
ItemConfig.PLACE_REACH = 8 -- TEMP: studs from the head to where a trap goes

export type Firearm = {
	DAMAGE: number, -- per pellet
	MAGAZINE: number,
	AMMO: string,
	COOLDOWN: number,
	SPEED: number,
	GRAVITY: number,
	RANGE: number,
	PATTERN: { Vector2 },
	RELOAD_OPEN: number,
	RELOAD_ROUND: number,
	RELOAD_CLOSE: number,
	RECOIL_PITCH: number,
	RECOIL_YAW: number,
	RECOIL_BACK: number,
	AIM_FOV: number,
}

ItemConfig.Firearms = {
	Revolver = {
		DAMAGE = 30, -- APPROVED
		MAGAZINE = 6, -- APPROVED
		AMMO = "Pistol",
		COOLDOWN = 0.45, -- TEMP
		SPEED = 900, -- TEMP, studs/s
		GRAVITY = 40, -- TEMP, studs/s^2
		RANGE = 400, -- TEMP
		PATTERN = { Vector2.zero },
		RELOAD_OPEN = 0.8, -- TEMP
		RELOAD_ROUND = 0.42, -- TEMP, per round
		RELOAD_CLOSE = 0.55, -- TEMP
		RECOIL_PITCH = 2.6, -- degrees
		RECOIL_YAW = 0.7,
		RECOIL_BACK = 0.16, -- studs
		AIM_FOV = 52,
	},
	Shotgun = {
		DAMAGE = 15, -- APPROVED total of 120 = 8 pellets
		MAGAZINE = 2, -- APPROVED
		AMMO = "Shotgun",
		COOLDOWN = 0.6, -- TEMP
		SPEED = 700, -- TEMP
		GRAVITY = 60, -- TEMP
		RANGE = 160, -- TEMP
		-- Degrees off the aim line: one in the centre and a ring of seven. Fixed, so the shooter,
		-- the server and the other players all draw the same shot.
		PATTERN = {
			Vector2.new(0, 0),
			Vector2.new(2.1, 0),
			Vector2.new(1.31, 1.64),
			Vector2.new(-0.47, 2.05),
			Vector2.new(-1.89, 0.91),
			Vector2.new(-1.89, -0.91),
			Vector2.new(-0.47, -2.05),
			Vector2.new(1.31, -1.64),
		},
		RELOAD_OPEN = 0.75, -- TEMP
		RELOAD_ROUND = 0.6, -- TEMP
		RELOAD_CLOSE = 0.55, -- TEMP
		RECOIL_PITCH = 6,
		RECOIL_YAW = 1.4,
		RECOIL_BACK = 0.34,
		AIM_FOV = 58,
	},
} :: { [string]: Firearm }

-- Ammunition in a slot. ROUNDS is what one pickup holds, STACK what one slot holds.
ItemConfig.Ammo = {
	AmmoPistol = { KIND = "Pistol", ROUNDS = 6, STACK = 12 }, -- APPROVED
	AmmoShotgun = { KIND = "Shotgun", ROUNDS = 2, STACK = 4 }, -- APPROVED
	ShotgunShell = { KIND = "Shotgun", ROUNDS = 1, STACK = 4 },
} :: { [string]: { KIND: string, ROUNDS: number, STACK: number } }

export type Melee = {
	DAMAGE: number,
	WINDUP: number,
	COOLDOWN: number,
	RANGE: number,
	ARC: number,
}

ItemConfig.Melee = {
	-- WINDUP: seconds from the click to the hit. ARC: half-width of the swing in degrees.
	Knife = { DAMAGE = 18, WINDUP = 0.14, COOLDOWN = 0.5, RANGE = 6, ARC = 14 }, -- DAMAGE APPROVED, rest TEMP
	Shovel = { DAMAGE = 15, WINDUP = 0.32, COOLDOWN = 1, RANGE = 7.5, ARC = 24 }, -- DAMAGE APPROVED, rest TEMP
} :: { [string]: Melee }

ItemConfig.Parry = table.freeze({
	STUN = 1, -- APPROVED
	DURABILITY = 3, -- APPROVED: parries before the shovel breaks
	WINDOW = 0.55, -- TEMP: seconds the block is up
	COOLDOWN = 1.3, -- TEMP
	FACING = 0.35, -- TEMP: dot between the look and the attacker
})

ItemConfig.PepperSpray = table.freeze({
	CHARGES = 3, -- APPROVED
	BLIND = 4, -- APPROVED
	RANGE = 11, -- TEMP: "at close range"
	HALF_ANGLE = 14, -- TEMP, degrees
	DURATION = 0.7, -- TEMP: length of one burst
	COOLDOWN = 1.1, -- TEMP
})

ItemConfig.Camera = table.freeze({
	BLIND = 2, -- APPROVED
	SLOW = 0.3, -- APPROVED: 30% slower
	SLOW_TIME = 3, -- APPROVED
	FLASH_RANGE = 45, -- TEMP
	PHOTO_RANGE = 90, -- TEMP: a photo still counts further than the flash reaches
	HALF_ANGLE = 17, -- TEMP: Bigfoot must be this close to the centre of the frame
	COOLDOWN = 4, -- TEMP: flash recharge
	AIM_FOV = 42,
	RAISE_TIME = 0.3, -- TEMP: how long the camera must be at the eyes first
})

ItemConfig.BangGun = table.freeze({
	STUN = 3, -- APPROVED
	KNOCKBACK = 15, -- APPROVED, studs
	SPAWN_CHANCE = 0.5, -- APPROVED: one at most per match
	RANGE = 10, -- TEMP
	HALF_ANGLE = 9, -- TEMP
	KNOCK_TIME = 0.35, -- TEMP
	COOLDOWN = 8, -- TEMP: winding the spring back
})

ItemConfig.Medical = {
	-- HEAL / TIME APPROVED by the task of 2026-12-24. An interrupted kit keeps what is left.
	FirstAidKit = { HEAL = 50, TIME = 5 },
	Bandage = { HEAL = 20, TIME = 3 },
} :: { [string]: { HEAL: number, TIME: number } }

ItemConfig.BearTrap = table.freeze({
	HOLD = 4, -- APPROVED
	DAMAGE = 30, -- APPROVED
	PLACE_TIME = 1.4, -- TEMP
	RADIUS = 2.6, -- TEMP
})

ItemConfig.Net = table.freeze({
	HOLD = 6, -- APPROVED
	PLACE_TIME = 1.8, -- TEMP
	WIRE = 8, -- TEMP: tripwire length in studs
	HEIGHT = 9.5, -- TEMP: how high the net hangs, above Bigfoot (~8.6)
	RADIUS = 2.4, -- TEMP: distance from the wire that counts as a hit
})

ItemConfig.SmokeGrenade = table.freeze({
	DURATION = 15, -- APPROVED
	RADIUS = 13, -- TEMP
	FUSE = 1.4, -- TEMP
	THROW_TIME = 0.55, -- TEMP: pin, wind-up, release
	THROW_SPEED = 46, -- TEMP
})

ItemConfig.WalkieTalkie = table.freeze({
	STATIC_RANGE = 45, -- TEMP: how far the crackle carries, Bigfoot included
})

-- What the hint line shows. Everything the player reads is in English.
ItemConfig.Hints = {
	Revolver = "LMB  Fire    RMB  Aim    R  Reload",
	Shotgun = "LMB  Fire    RMB  Aim    R  Reload",
	Knife = "LMB  Slash",
	Shovel = "LMB  Swing    RMB  Parry",
	PepperSpray = "LMB  Spray",
	Camera = "RMB  Look through the lens    LMB  Take photo",
	BangGun = "LMB  Punch",
	FirstAidKit = "Hold LMB  Heal",
	Bandage = "Hold LMB  Heal",
	BearTrap = "Hold LMB  Set trap",
	Net = "Hold LMB  Rig net on a tree or wall",
	SmokeGrenade = "LMB  Throw",
	WalkieTalkie = "Hold LMB  Talk",
} :: { [string]: string }

ItemConfig.Rigs = {
	Revolver = {
		GRIP = Vector3.new(0, -0.118, -0.338),
		FORWARD = BACK,
		UP = UP,
		POINTS = {
			Muzzle = Vector3.new(0, 0.325, 0.5),
			Aim = Vector3.new(0, 0.523, -0.103),
			LeftHand = Vector3.new(0, -0.223, -0.293),
			Breech = Vector3.new(0, 0.268, -0.12), -- back of the cylinder
			Crane = Vector3.new(0, 0, -0.019), -- the cylinder swings out about it (Revolver_3)
		},
	},
	Shotgun = {
		GRIP = Vector3.new(0, 0.059, 0.224),
		FORWARD = Vector3.new(0, -0.134, -0.991),
		UP = Vector3.new(0, 0.991, -0.134),
		POINTS = {
			Muzzle = Vector3.new(0, -0.414, -0.5),
			Aim = Vector3.new(0, 0.52, 0.114),
			LeftHand = Vector3.new(0, -0.094, -0.095),
			Breech = Vector3.new(0, 0.33, 0.113),
			Hinge = Vector3.new(0, -0.35, 0.088), -- the barrels tip about it (Shotgun_2)
		},
	},
	Knife = {
		GRIP = Vector3.new(0, -0.019, -0.259),
		FORWARD = BACK,
		UP = UP,
		POINTS = { Tip = Vector3.new(0, 0.224, 0.5) },
	},
	Shovel = {
		GRIP = Vector3.new(0.262, 0.066, 0.28),
		FORWARD = Vector3.new(-0.574, 0, -0.819),
		UP = UP,
		POINTS = {
			LeftHand = Vector3.new(-0.039, 0.066, -0.045),
			Tip = Vector3.new(-0.432, -0.095, -0.47),
		},
	},
	PepperSpray = {
		GRIP = Vector3.new(0, -0.077, 0),
		FORWARD = RIGHT,
		UP = UP,
		POINTS = { Muzzle = Vector3.new(0.529, 0.392, 0) },
	},
	Camera = {
		GRIP = Vector3.new(0.3, -0.135, 0.33),
		FORWARD = Vector3.new(0.564, -0.387, -0.73),
		UP = Vector3.new(0.289, 0.913, -0.287),
		POINTS = {
			Muzzle = Vector3.new(0.281, 0.258, -0.21),
			LeftHand = Vector3.new(-0.25, -0.28, -0.364),
		},
	},
	FlareGun = {
		GRIP = Vector3.new(-0.294, -0.171, 0),
		FORWARD = RIGHT,
		UP = UP,
		POINTS = { Muzzle = Vector3.new(0.491, 0.353, 0) },
	},
	WalkieTalkie = { GRIP = Vector3.new(0, -0.25, 0), FORWARD = FRONT, UP = UP },
	FirstAidKit = { GRIP = Vector3.new(0, 0.453, 0), FORWARD = RIGHT, UP = UP },
	Bandage = { GRIP = Vector3.zero, FORWARD = FRONT, UP = UP },
	SmokeGrenade = { GRIP = Vector3.new(0, -0.033, 0), FORWARD = FRONT, UP = UP },
	BearTrap = { GRIP = Vector3.new(-0.155, -0.4, 0), FORWARD = FRONT, UP = UP },
	BangGun = {
		GRIP = Vector3.new(0, -0.28, 0.3),
		FORWARD = FRONT,
		UP = UP,
		POINTS = { Muzzle = Vector3.new(0, 0.2, -0.5) },
	},
} :: { [string]: Rig }

ItemConfig.DefaultRig = { GRIP = Vector3.zero, FORWARD = FRONT, UP = UP } :: Rig

-- Direction of one pellet. Client and server must agree, so both ask here.
function ItemConfig.spread(direction: Vector3, offset: Vector2): Vector3
	if offset.Magnitude == 0 then
		return direction
	end
	local up = if math.abs(direction.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local aim = CFrame.lookAt(Vector3.zero, direction, up)
	return (aim * CFrame.Angles(math.rad(offset.Y), math.rad(offset.X), 0)).LookVector
end

return ItemConfig
