--!strict
-- Tunable gameplay values, as decided in docs/Механики.md.
-- Replicated to clients: nothing secret here, and the server never trusts a
-- client-reported value from this file. Change numbers only by team agreement.

return table.freeze({
	Match = table.freeze({
		MIN_PLAYERS = 3,
		MAX_PLAYERS = 6,
		HEAD_START_SECONDS = 120,
		DAWN_SECONDS = 15 * 60,
		RESCUE_WINDOW_SECONDS = 30, -- TODO: tune in playtests
	}),

	Survivor = table.freeze({
		MAX_HEALTH = 100,
		MAX_STAMINA = 130,
		INVENTORY_SLOTS = 4,
		PICKUP_RANGE = 9,

		-- Movement (SurvivorMovementSystem / SurvivorMovementController). TODO: tune in playtests
		-- Slow on purpose: at these speeds the R6 pack clips play at their original tempo.
		WALK_SPEED = 10,
		CROUCH_SPEED = 6,
		RUN_SPEED = 18,
		STAMINA_RUN_PER_SECOND = 12, -- spent while actually running
		STAMINA_REGEN_PER_SECOND = 12,
		STAMINA_REGEN_DELAY = 1.5, -- seconds after the last spend before regen starts
		STAMINA_EXHAUSTED_UNTIL = 30, -- at 0 stamina running is locked until it refills to this

		DASH_COST = 20, -- Q: short side/back step
		DASH_COOLDOWN = 1.2,
		DASH_SPEED = 22,
		DASH_TIME = 0.3,

		DIVE_COST = 25, -- X while running: dive forward or to the side
		DIVE_COOLDOWN = 2,
		DIVE_SPEED = 24, -- studs/s for DIVE_TIME seconds, then the body stays down
		DIVE_TIME = 0.45,

		VAULT_COST = 10, -- Space in front of a low obstacle
		VAULT_COOLDOWN = 0.6,
		VAULT_MIN_HEIGHT = 1.2, -- lower than this is just stepped over
		VAULT_MAX_HEIGHT = 4,
		VAULT_REACH = 3.5, -- how close the obstacle must be

		HARD_LANDING_SPEED = 80, -- fall speed (studs/s) for a roll; a normal jump lands at ~53
	}),

	Bigfoot = table.freeze({
		MAX_HEALTH = 1000,
		-- Charged swing: damage by how long the attack was held.
		SWING_DAMAGE = table.freeze({ 20, 30, 40 }),
		REGEN_PER_SECOND = 2, -- TODO: tune in playtests
		REGEN_DELAY_SECONDS = 8, -- no regen this long after taking damage

		-- Speed equals the survivors' (✅ docs/Механики.md): keep in sync with Survivor.WALK_SPEED.
		WALK_SPEED = 10,
		BACK_SPEED_MULT = 0.6, -- walking backwards
		SIDE_SPEED_MULT = 0.4, -- strafing
		-- Crouch (C): slower, lower, fits through house doors (2026-12-06, Ne_MOoon).
		-- Crouch walks are the original sneak clips (~3.8 studs/s at normal playback).
		CROUCH_SPEED = 4.5,
		-- Collision box (HumanoidRootPart) height standing / crouching. Bigfoot is ~8.6 studs
		-- tall; crouched, the box top is ~5.9 studs above the feet, under 6.5-stud doors.
		ROOT_HEIGHT = 4,
		CROUCH_ROOT_HEIGHT = 2.4,

		-- Invisible boxes welded to HumanoidRootPart. OFFSET is from the root's centre
		-- (the root centre stays 4.67 studs above the feet, standing or crouching).
		HITBOXES = table.freeze({
			Body = table.freeze({
				SIZE = Vector3.new(4.3, 6.7, 3),
				OFFSET = Vector3.new(0, -1, 0),
			}),
			Head = table.freeze({
				SIZE = Vector3.new(2.1, 2.1, 2.1),
				OFFSET = Vector3.new(0, 3.6, -1),
			}),
		}),
		-- Sneak pose: back ~4.3 studs above the feet, head ~3.2 studs ahead of the root.
		CROUCH_HITBOXES = table.freeze({
			Body = table.freeze({
				SIZE = Vector3.new(4.3, 4.4, 4.2),
				OFFSET = Vector3.new(0, -2.4, -1),
			}),
			Head = table.freeze({
				SIZE = Vector3.new(2.1, 2.1, 2.1),
				OFFSET = Vector3.new(0.2, -0.7, -3.3),
			}),
		}),
		-- Extra slack when checking a rewound hit, to absorb snapshot interpolation error.
		HITBOX_TOLERANCE = 0.5,
		-- How far back (seconds) a hit may be rewound with Chrono lag compensation.
		HITBOX_MAX_REWIND = 0.5,
	}),

	-- Developer switches for playtests. Turn off before release.
	Test = table.freeze({
		-- These players spawn as Bigfoot; everyone else stays a normal character.
		-- Empty table = nobody is forced to be Bigfoot.
		-- To play as Bigfoot again, add your UserId, e.g. 8723460505 (Ne_MOoon).
		BIGFOOT_USER_IDS = table.freeze({} :: { number }),
		SHOW_HITBOXES = false, -- draw hitboxes as translucent boxes
		-- Bigfoot camera starts in first person (V switches to third person, hold Alt to orbit).
		BIGFOOT_THIRD_PERSON = false,
		-- Let players join the Match place directly (Team Test, direct links) without a
		-- lobby admission ticket. MatchServer only admits lobby room members otherwise.
		ALLOW_DIRECT_JOIN = true,
	}),

	Weapons = table.freeze({
		PISTOL_DAMAGE = 30,
	}),

	Data = table.freeze({
		AUTOSAVE_INTERVAL = 60,
	}),
})
