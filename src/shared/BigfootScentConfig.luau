--!strict
-- A single snapshot when the hunt begins. Times use workspace:GetServerTimeNow().
export type Footprint = {
	frame: CFrame,
	time: number,
	wounded: boolean,
}

return table.freeze({
	HISTORY = 10,
	DURATION = 7,
	COOLDOWN = 30,
})
