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
		MAX_STAMINA = 100,
		INVENTORY_SLOTS = 4,
	}),

	Bigfoot = table.freeze({
		MAX_HEALTH = 1000,
		-- Charged swing: damage by how long the attack was held.
		SWING_DAMAGE = table.freeze({ 20, 30, 40 }),
		REGEN_PER_SECOND = 2, -- TODO: tune in playtests
		REGEN_DELAY_SECONDS = 8, -- no regen this long after taking damage

		-- Speed equals the survivors' (✅ docs/Механики.md). Survivors use the Roblox
		-- default of 16 until their own speed is set; keep both in sync.
		WALK_SPEED = 16,
		BACK_SPEED_MULT = 0.6, -- walking backwards
		SIDE_SPEED_MULT = 0.4, -- strafing

		-- Invisible boxes welded to HumanoidRootPart. OFFSET is from the root's centre.
		HITBOXES = table.freeze({
			Body = table.freeze({
				SIZE = Vector3.new(6.5, 10, 4.5),
				OFFSET = Vector3.new(0, -1.5, 0),
			}),
			Head = table.freeze({
				SIZE = Vector3.new(3.2, 3.2, 3.2),
				OFFSET = Vector3.new(0, 5.4, -1.5),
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
		BIGFOOT_USER_IDS = table.freeze({
			8723460505, -- Ne_MOoon
		}),
		SHOW_HITBOXES = false, -- draw hitboxes as translucent boxes
		-- Bigfoot camera starts in third person (V switches to first person, hold Alt to orbit).
		BIGFOOT_THIRD_PERSON = true,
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
