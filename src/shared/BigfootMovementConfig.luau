--!strict
local survivor = require(script.Parent.Config).Survivor

-- Both roles pay the same per second. Bigfoot's larger reserve lasts longer.
return table.freeze({
	RUN_SPEED = 20,
	MAX_STAMINA = math.round(survivor.MAX_STAMINA * 1.4),
	STAMINA_RUN_PER_SECOND = survivor.STAMINA_RUN_PER_SECOND,
	STAMINA_REGEN_PER_SECOND = survivor.STAMINA_REGEN_PER_SECOND,
	STAMINA_REGEN_DELAY = survivor.STAMINA_REGEN_DELAY,
	STAMINA_EXHAUSTED_UNTIL = survivor.STAMINA_EXHAUSTED_UNTIL,
})
