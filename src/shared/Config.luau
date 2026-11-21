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
	}),

	Weapons = table.freeze({
		PISTOL_DAMAGE = 30,
	}),

	Data = table.freeze({
		AUTOSAVE_INTERVAL = 60,
	}),
})
