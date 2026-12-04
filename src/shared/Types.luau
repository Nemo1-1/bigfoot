--!strict
-- Shared type definitions. Types that cross the client/server boundary
-- (remote payloads, profile schema) live here so both sides agree.

export type Role = "Bigfoot" | "Survivor"

-- Survivor movement: what the client asks the server for (Remotes.SurvivorMovement), and
-- the mode the server replicates in the character's MoveMode attribute.
export type MovementAction = "Run" | "Crouch" | "Dash" | "Dive" | "Vault"
export type MoveMode = "Walk" | "Run" | "Crouch"

export type MatchPhase = "Waiting" | "Intro" | "HeadStart" | "Hunt" | "Dawn" | "Results"

export type PlayerProfile = {
	version: number,
	coins: number,
	-- Matches played since this player was last Bigfoot (drives the selection weight).
	matchesSinceBigfoot: number,
	bigfootTokens: number,
	photoCards: { [string]: boolean },
}

return nil
