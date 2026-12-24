--!strict
-- How items sit in the hands and how they move. Pure data plus sampling, no instances.
-- First person: studs and degrees in camera space, relative to the grip of the item.
-- Third person: the arms are aimed from the replicated look, clips add an angle on top.
--
-- A clip is normalised to 0..1; the action event brings its real length.
--   item  { t, position, rotation }     moves the whole item about the grip
--   left  { t, point, offset }          where the left hand goes: a rig point or "Pocket"
--   open  { t, share }                  hinged parts (cylinder, barrels): 0 closed, 1 open
--   arm   { t, pitch, yaw }             right arm of the character, seen by the others
--   prop  "Round" | "Shell"             what the left hand carries until the last touch

export type ItemKey = { t: number, p: Vector3, r: Vector3 }
export type LeftKey = { t: number, at: string, o: Vector3 }
export type OpenKey = { t: number, v: number }
export type ArmKey = { t: number, pitch: number, yaw: number }
export type Clip = {
	item: { ItemKey }?,
	left: { LeftKey }?,
	open: { OpenKey }?,
	arm: { ArmKey }?,
	prop: string?,
	propUntil: number?,
	loaded: boolean?, -- false hides the rounds in the weapon while the clip holds
	hold: boolean?, -- stay in the last key until the next clip or a stop
}

export type Pose = {
	LENGTH: number, -- longest side of the item in the first-person view, studs
	HIP: CFrame,
	RUN: CFrame,
	AIM: CFrame?, -- for items without an Aim point
	AIM_DISTANCE: number?,
	LEFT: boolean, -- the left hand rests on the LeftHand point
	BODY: { pitch: number, follow: number, grip: CFrame }, -- third person
}

local Clips = {}

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end
local function k(t: number, p: Vector3, r: Vector3): ItemKey
	return { t = t, p = p, r = r }
end
local function l(t: number, at: string, o: Vector3?): LeftKey
	return { t = t, at = at, o = o or Vector3.zero }
end
local function o(t: number, value: number): OpenKey
	return { t = t, v = value }
end
local function a(t: number, pitch: number, yaw: number): ArmKey
	return { t = t, pitch = pitch, yaw = yaw }
end
local function turn(x: number, y: number, z: number): CFrame
	return CFrame.fromOrientation(math.rad(x), math.rad(y), math.rad(z))
end

local ZERO = Vector3.zero

local LOWERED = CFrame.new(-0.12, -0.16, 0.12) * turn(-18, 34, 12)
local GUN_BODY = { pitch = 0, follow = 1, grip = CFrame.identity }
local HAND_BODY = { pitch = -38, follow = 0.35, grip = turn(38, 0, 0) }

Clips.poses = {
	Revolver = {
		LENGTH = 1.45,
		HIP = CFrame.new(0.42, -0.5, -1.02) * turn(2, 3, 0),
		RUN = LOWERED,
		AIM_DISTANCE = 1.3,
		LEFT = true,
		BODY = GUN_BODY,
	},
	Shotgun = {
		LENGTH = 3.6,
		HIP = CFrame.new(0.42, -0.5, -0.82) * turn(2, 5, 0),
		RUN = CFrame.new(-0.2, -0.12, 0.08) * turn(-14, 40, 14),
		AIM_DISTANCE = 1.1,
		LEFT = true,
		BODY = { pitch = -6, follow = 1, grip = turn(6, 0, 0) },
	},
	Knife = {
		LENGTH = 1.35,
		HIP = CFrame.new(0.5, -0.52, -0.98) * turn(28, 20, -12),
		RUN = CFrame.new(0, -0.14, 0.12) * turn(-24, 10, 0),
		LEFT = false,
		BODY = { pitch = -28, follow = 0.6, grip = turn(42, 0, 0) },
	},
	Shovel = {
		LENGTH = 3.3,
		HIP = CFrame.new(0.5, -0.62, -0.85) * turn(26, 26, -8),
		RUN = CFrame.new(-0.05, -0.18, 0.05) * turn(-12, 14, 8),
		LEFT = true,
		BODY = { pitch = -42, follow = 0.4, grip = turn(62, 24, 0) },
	},
	PepperSpray = {
		LENGTH = 0.68,
		HIP = CFrame.new(0.42, -0.44, -1.02) * turn(0, 4, 0),
		RUN = LOWERED,
		AIM = CFrame.new(0.16, -0.32, -1.08),
		LEFT = false,
		BODY = GUN_BODY,
	},
	Camera = {
		LENGTH = 0.85,
		HIP = CFrame.new(0.42, -0.42, -1.05) * turn(-6, 8, 0),
		RUN = CFrame.new(0, -0.18, 0.1) * turn(-24, 8, 0),
		AIM = CFrame.new(0.2, -0.06, -0.62),
		LEFT = true,
		BODY = { pitch = -8, follow = 1, grip = turn(8, 0, 0) },
	},
	BangGun = {
		LENGTH = 1.2,
		HIP = CFrame.new(0.44, -0.52, -0.98) * turn(3, 4, 0),
		RUN = LOWERED,
		AIM = CFrame.new(0.1, -0.44, -1.05),
		LEFT = false,
		BODY = GUN_BODY,
	},
	FirstAidKit = {
		LENGTH = 0.78,
		HIP = CFrame.new(0.5, -0.36, -1.1) * turn(4, 12, 0),
		RUN = CFrame.new(0, -0.1, 0.05) * turn(8, 0, 6),
		LEFT = false,
		BODY = { pitch = -72, follow = 0, grip = turn(72, 0, 0) },
	},
	Bandage = {
		LENGTH = 0.3,
		HIP = CFrame.new(0.42, -0.5, -1) * turn(10, 0, 0),
		RUN = LOWERED,
		LEFT = false,
		BODY = HAND_BODY,
	},
	BearTrap = {
		LENGTH = 1.5,
		HIP = CFrame.new(0.46, -0.62, -1.15) * turn(24, 18, -10),
		RUN = CFrame.new(0, -0.14, 0.1) * turn(-10, 0, 0),
		LEFT = false,
		BODY = HAND_BODY,
	},
	Net = {
		LENGTH = 0.95,
		HIP = CFrame.new(0.32, -0.58, -1.12) * turn(8, 70, 0),
		RUN = CFrame.new(0, -0.14, 0.1),
		LEFT = false,
		BODY = HAND_BODY,
	},
	SmokeGrenade = {
		LENGTH = 0.55,
		HIP = CFrame.new(0.46, -0.5, -1) * turn(6, 0, -6),
		RUN = LOWERED,
		LEFT = false,
		BODY = HAND_BODY,
	},
	WalkieTalkie = {
		LENGTH = 0.78,
		HIP = CFrame.new(0.42, -0.48, -0.98) * turn(8, 188, 0),
		RUN = CFrame.new(0, -0.16, 0.08),
		LEFT = false,
		BODY = { pitch = -30, follow = 0.2, grip = turn(-30, 180, 0) },
	},
	FlareGun = {
		LENGTH = 0.95,
		HIP = CFrame.new(0.42, -0.5, -1.02) * turn(3, 4, 0),
		RUN = LOWERED,
		LEFT = false,
		BODY = GUN_BODY,
	},
} :: { [string]: Pose }

-- Loot and repair parts: carried low, out of the way.
Clips.defaultPose = {
	LENGTH = 0.85,
	HIP = CFrame.new(0.46, -0.56, -1.12) * turn(6, 24, 0),
	RUN = CFrame.new(0, -0.14, 0.08),
	LEFT = false,
	BODY = HAND_BODY,
} :: Pose

function Clips.pose(name: string): Pose
	return Clips.poses[name] or Clips.defaultPose
end

-- The gun is tipped up and rolled so the left hand reaches the cylinder.
local REV_P, REV_R = v(-0.14, 0.12, 0.1), v(28, 14, 32)
local SG_P, SG_R = v(-0.12, 0.12, 0.02), v(-10, 12, 14)
local PUSH = v(0, 0, 0.09)

local GENERIC: { [string]: Clip } = {
	Equip = {
		item = {
			k(0, v(0.1, -0.75, 0.35), v(-52, 18, 0)),
			k(0.7, v(0, 0.03, -0.02), v(4, 0, 0)),
			k(1, ZERO, ZERO),
		},
		arm = { a(0, -55, 0), a(1, 0, 0) },
	},
	Holster = {
		item = { k(0, ZERO, ZERO), k(1, v(0.1, -0.8, 0.35), v(-55, 18, 0)) },
		hold = true,
	},
	Dry = {
		item = { k(0, ZERO, ZERO), k(0.35, v(0, -0.012, 0.01), v(-1.4, 0, 0)), k(1, ZERO, ZERO) },
	},
	Inspect = { item = { k(0, ZERO, ZERO), k(1, ZERO, ZERO) } },
	Heal = {
		item = {
			k(0, ZERO, ZERO),
			k(0.12, v(-0.36, 0.08, -0.02), v(18, 32, 22)),
			k(0.32, v(-0.3, 0.02, 0.05), v(24, 28, 40)),
			k(0.52, v(-0.4, 0.1, -0.02), v(14, 36, 10)),
			k(0.72, v(-0.3, 0.02, 0.05), v(24, 28, 40)),
			k(0.9, v(-0.36, 0.08, -0.02), v(18, 32, 22)),
			k(1, ZERO, ZERO),
		},
		left = {
			l(0, "Pocket"),
			l(0.12, "Grip", v(-0.62, -0.06, -0.06)),
			l(0.32, "Grip", v(-0.54, 0.04, 0.02)),
			l(0.52, "Grip", v(-0.66, -0.12, -0.08)),
			l(0.72, "Grip", v(-0.54, 0.04, 0.02)),
			l(0.9, "Grip", v(-0.62, -0.06, -0.06)),
			l(1, "Pocket"),
		},
		arm = {
			a(0, 0, 0),
			a(0.12, 22, 34),
			a(0.32, 12, 40),
			a(0.52, 24, 32),
			a(0.72, 12, 40),
			a(1, 0, 0),
		},
	},
	Place = {
		item = {
			k(0, ZERO, ZERO),
			k(0.3, v(-0.22, -0.22, -0.18), v(-34, 6, 0)),
			k(0.55, v(-0.26, -0.3, -0.24), v(-42, 0, 6)),
			k(0.8, v(-0.22, -0.3, -0.22), v(-38, 8, -6)),
			k(1, v(-0.22, -0.7, -0.3), v(-60, 6, 0)),
		},
		left = {
			l(0, "Pocket"),
			l(0.3, "Grip", v(-0.5, 0, -0.18)),
			l(0.8, "Grip", v(-0.42, 0.06, -0.26)),
			l(1, "Pocket"),
		},
		arm = { a(0, 0, 0), a(0.3, -14, 18), a(1, -30, 18) },
	},
	Throw = {
		-- Pin (left hand), wind up, throw at the end: the server lets go at t = 1.
		item = {
			k(0, ZERO, ZERO),
			k(0.3, v(-0.24, 0.1, 0.02), v(6, 22, 10)),
			k(0.45, v(-0.2, 0.1, 0.02), v(6, 22, 6)),
			k(0.75, v(0.16, 0.34, 0.5), v(58, -10, 0)),
			k(1, v(-0.12, 0.2, -0.5), v(-42, 8, 0)),
		},
		left = {
			l(0, "Pocket"),
			l(0.3, "Grip", v(-0.12, 0.2, -0.02)),
			l(0.45, "Grip", v(-0.5, 0.12, 0)),
			l(0.7, "Pocket"),
			l(1, "Pocket"),
		},
		arm = { a(0, 0, 0), a(0.4, 20, 30), a(0.75, 120, -10), a(1, 48, 6) },
	},
}

local SPECIFIC: { [string]: { [string]: Clip } } = {
	Revolver = {
		ReloadOpen = {
			item = {
				k(0, ZERO, ZERO),
				k(0.35, REV_P, REV_R),
				-- Muzzle up and a jab: the spent cases fall out.
				k(0.62, REV_P + v(0, 0.08, 0.02), REV_R + v(34, 0, -6)),
				k(0.72, REV_P + v(0, 0.13, 0.02), REV_R + v(38, 0, -6)),
				k(1, REV_P, REV_R),
			},
			left = {
				l(0, "LeftHand"),
				l(0.3, "Breech", v(-0.2, -0.06, 0)),
				l(0.6, "Breech", v(-0.24, 0, -0.14)),
				l(0.72, "Breech", v(-0.24, 0, 0.02)),
				l(1, "Pocket"),
			},
			open = { o(0, 0), o(0.28, 0), o(0.45, 1), o(1, 1) },
			arm = { a(0, 0, 0), a(0.35, -18, 26), a(0.7, 14, 26), a(1, -18, 26) },
			hold = true,
		},
		ReloadRound = {
			item = {
				k(0, REV_P, REV_R),
				k(0.55, REV_P, REV_R),
				k(0.7, REV_P + v(0, -0.02, -0.025), REV_R + v(-2, 0, 3)),
				k(1, REV_P, REV_R),
			},
			left = {
				l(0, "Pocket"),
				l(0.5, "Breech", v(-0.22, 0.04, 0.3)),
				l(0.72, "Breech", v(-0.2, 0.02, 0.16)),
				l(1, "Pocket"),
			},
			prop = "Round",
			propUntil = 0.72,
			open = { o(0, 1), o(1, 1) },
			arm = { a(0, -18, 26), a(1, -18, 26) },
			hold = true,
		},
		ReloadClose = {
			item = {
				k(0, REV_P, REV_R),
				k(0.32, REV_P + v(0.03, 0, 0), REV_R + v(0, 0, -20)),
				k(0.45, REV_P + v(0.06, 0.01, 0), REV_R + v(0, -4, -34)),
				k(1, ZERO, ZERO),
			},
			left = {
				l(0, "Pocket"),
				l(0.3, "Breech", v(-0.26, 0, 0)),
				l(0.45, "Breech", v(-0.16, -0.02, 0)),
				l(1, "LeftHand"),
			},
			open = { o(0, 1), o(0.3, 1), o(0.45, 0), o(1, 0) },
			arm = { a(0, -18, 26), a(1, 0, 0) },
		},
	},
	Shotgun = {
		ReloadOpen = {
			item = {
				k(0, ZERO, ZERO),
				k(0.4, SG_P + v(0, 0.04, 0), SG_R + v(10, 0, 0)),
				k(0.62, SG_P + v(0, -0.02, 0), SG_R + v(-8, 0, 0)),
				k(1, SG_P, SG_R),
			},
			left = {
				l(0, "LeftHand"),
				l(0.62, "LeftHand", v(0, -0.18, 0)),
				l(1, "Pocket"),
			},
			open = { o(0, 0), o(0.35, 0), o(0.62, 1), o(1, 1) },
			arm = { a(0, 0, 0), a(1, -20, 14) },
			hold = true,
		},
		ReloadRound = {
			item = {
				k(0, SG_P, SG_R),
				k(0.55, SG_P, SG_R),
				k(0.7, SG_P + v(0, -0.02, -0.03), SG_R + v(-2.5, 0, 0)),
				k(1, SG_P, SG_R),
			},
			left = {
				l(0, "Pocket"),
				l(0.5, "Breech", v(-0.1, 0.1, 0.3)),
				l(0.72, "Breech", v(-0.1, 0.02, 0.1)),
				l(1, "Pocket"),
			},
			prop = "Shell",
			propUntil = 0.72,
			open = { o(0, 1), o(1, 1) },
			arm = { a(0, -20, 14), a(1, -20, 14) },
			hold = true,
		},
		ReloadClose = {
			item = {
				k(0, SG_P, SG_R),
				k(0.32, SG_P + v(0, 0.03, 0.02), SG_R + v(8, 0, 0)),
				k(0.45, SG_P + PUSH, SG_R + v(17, 0, -4)),
				k(1, ZERO, ZERO),
			},
			left = {
				l(0, "Pocket"),
				l(0.25, "LeftHand", v(0, -0.2, 0)),
				l(0.45, "LeftHand"),
				l(1, "LeftHand"),
			},
			open = { o(0, 1), o(0.25, 1), o(0.45, 0), o(1, 0) },
			arm = { a(0, -20, 14), a(1, 0, 0) },
		},
	},
	Knife = {
		-- The hit lands at WINDUP / COOLDOWN = 0.28.
		Swing = {
			item = {
				k(0, ZERO, ZERO),
				k(0.13, v(0.2, 0.18, 0.2), v(20, -34, -16)),
				k(0.28, v(-0.26, 0.12, -0.42), v(-18, 26, 34)),
				k(0.45, v(-0.66, -0.12, -0.12), v(-30, 62, 48)),
				k(1, ZERO, ZERO),
			},
			arm = { a(0, 0, 0), a(0.13, 70, -28), a(0.28, 34, 14), a(0.45, 2, 48), a(1, 0, 0) },
		},
	},
	Shovel = {
		-- The hit lands at 0.32.
		Swing = {
			item = {
				k(0, ZERO, ZERO),
				k(0.2, v(0.16, 0.2, 0.02), v(26, -34, -10)),
				k(0.32, v(-0.2, 0.2, -0.34), v(-34, 18, 22)),
				k(0.5, v(-0.55, -0.26, -0.1), v(-58, 48, 36)),
				k(1, ZERO, ZERO),
			},
			arm = { a(0, 0, 0), a(0.2, 110, -20), a(0.32, 44, 10), a(0.5, 0, 36), a(1, 0, 0) },
		},
		Parry = {
			item = {
				k(0, ZERO, ZERO),
				k(0.22, v(-0.34, 0.34, -0.1), v(8, 52, 62)),
				k(0.75, v(-0.34, 0.32, -0.08), v(8, 52, 60)),
				k(1, ZERO, ZERO),
			},
			arm = { a(0, 0, 0), a(0.22, 54, 34), a(0.75, 54, 34), a(1, 0, 0) },
		},
		Parried = {
			item = {
				k(0, v(-0.34, 0.34, -0.1), v(8, 52, 62)),
				k(0.2, v(-0.24, 0.22, 0.24), v(22, 40, 74)),
				k(1, ZERO, ZERO),
			},
			arm = { a(0, 54, 34), a(0.2, 40, 20), a(1, 0, 0) },
		},
	},
	PepperSpray = {
		Spray = {
			item = {
				k(0, ZERO, ZERO),
				k(0.12, v(-0.05, 0.05, -0.16), v(3, 2, 0)),
				k(0.8, v(-0.05, 0.05, -0.15), v(4, 2, 0)),
				k(1, ZERO, ZERO),
			},
			arm = { a(0, 0, 0), a(0.12, 4, 0), a(1, 0, 0) },
		},
	},
	Camera = {
		Shutter = {
			item = {
				k(0, ZERO, ZERO),
				k(0.15, v(0, -0.014, 0.008), v(-1.6, 0, 1)),
				k(0.5, v(0, 0.004, 0), v(0.5, 0, 0)),
				k(1, ZERO, ZERO),
			},
			arm = { a(0, 0, 0), a(0.2, -3, 0), a(1, 0, 0) },
		},
	},
	BangGun = {
		Bang = {
			item = {
				k(0, ZERO, ZERO),
				k(0.07, v(0.02, 0.05, 0.16), v(13, 2, 0)),
				k(0.3, v(0, -0.03, 0.06), v(-4, 0, 0)),
				k(1, ZERO, ZERO),
			},
			open = { o(0, 0), o(0.08, 1), o(0.3, 0.9), o(1, 0) },
			arm = { a(0, 0, 0), a(0.07, 26, 0), a(1, 0, 0) },
		},
	},
	WalkieTalkie = {
		Talk = {
			item = {
				k(0, ZERO, ZERO),
				k(1, v(-0.28, 0.2, 0.16), v(10, 18, 14)),
			},
			arm = { a(0, 0, 0), a(1, 62, 36) },
			hold = true,
		},
	},
}

function Clips.get(item: string, name: string): Clip?
	local own = SPECIFIC[item]
	return own and own[name] or GENERIC[name]
end

local function ease(t: number): number
	return t * t * (3 - 2 * t)
end

-- The two keys around t and the eased share between them.
local function span(keys: { any }, t: number): (any, any, number)
	local last = keys[#keys]
	if t >= last.t then
		return last, last, 0
	end
	for i = 2, #keys do
		local nextKey = keys[i]
		if t < nextKey.t then
			local before = keys[i - 1]
			return before, nextKey, ease(math.clamp((t - before.t) / (nextKey.t - before.t), 0, 1))
		end
	end
	return last, last, 0
end

function Clips.item(clip: Clip, t: number): (Vector3, Vector3)
	if not clip.item then
		return ZERO, ZERO
	end
	local from, to, share = span(clip.item, t)
	return from.p:Lerp(to.p, share), from.r:Lerp(to.r, share)
end

function Clips.open(clip: Clip, t: number): number
	if not clip.open then
		return 0
	end
	local from, to, share = span(clip.open, t)
	return from.v + (to.v - from.v) * share
end

function Clips.arm(clip: Clip, t: number): (number, number)
	if not clip.arm then
		return 0, 0
	end
	local from, to, share = span(clip.arm, t)
	return from.pitch + (to.pitch - from.pitch) * share, from.yaw + (to.yaw - from.yaw) * share
end

-- resolve() turns a named point plus an offset into the caller's space.
function Clips.left(
	clip: Clip,
	t: number,
	resolve: (at: string, offset: Vector3) -> Vector3
): Vector3?
	if not clip.left then
		return nil
	end
	local from, to, share = span(clip.left, t)
	return resolve(from.at, from.o):Lerp(resolve(to.at, to.o), share)
end

return Clips
