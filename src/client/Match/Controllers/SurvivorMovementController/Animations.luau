--!strict
-- Survivor (R6) animations from the "35+ General Movement Animations Pack", uploaded
-- 2026-12-03 with Use granted to the universe. All ids, including the variants not used yet:
-- assets/models/Survivor/anim/published_ids.json.
-- `native` = ground speed (studs/s) at which the clip plays at 1x; playback scales from it
-- but never above MAX_PLAYBACK. Set to the Config speeds so every clip keeps the pack's
-- original tempo (2026-12-03: the user found faster playback too quick and jerky).

export type Clip = {
	id: number,
	looped: boolean,
	native: number?,
}

local function clip(id: number, looped: boolean, native: number?): Clip
	return table.freeze({ id = id, looped = looped, native = native })
end

return table.freeze({
	-- Roblox's own R6 idle and fall (the pack has none).
	Idle = clip(180435571, true),
	Fall = clip(180436148, true),

	Walk = clip(95045308585386, true, 10), -- Walk1: the user's pick (2026-12-04), Walk2 felt flat
	WalkLeft = clip(108788334218814, true, 8),
	WalkRight = clip(76407390806822, true, 8),
	WalkStop = clip(78742408718420, false),
	Run = clip(134027390912830, true, 18), -- Run3: matches 18 studs/s almost without sliding
	CrouchIdle = clip(88534593574292, true),
	CrouchWalk = clip(124225813380531, true, 6),
	Climb = clip(75871000683529, true, 8),

	Jump = clip(72383077447944, false),
	LandSoft = clip(132871359516532, false), -- Land3
	LandMedium = clip(136303819352226, false), -- Land2
	LandHeavy = clip(91882990669574, false), -- Land1
	RollLeft = clip(94908849118726, false),
	RollRight = clip(80202091463579, false),

	DashLeft = clip(85435246739546, false), -- LeftDash1
	DashRight = clip(75083103160903, false), -- RightDash1
	DashBack = clip(101031690549715, false),
	DashForward = clip(72721042522592, false), -- DashSwing
	DiveForward = clip(83426046395637, false),
	DiveLeft = clip(111292130717492, false),
	DiveRight = clip(127412488949918, false),
	VaultLow = clip(97125543940387, false), -- Vault2, quick hop
	VaultHigh = clip(122380691033257, false), -- Vault1, hands on top
})
