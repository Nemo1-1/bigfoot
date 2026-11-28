--!strict
-- Chrono (custom physics replication + lag compensation, https://github.com/Parihsz/Chrono).
-- The config must be identical on server and client and applied before chrono.Start(),
-- so both sides call ChronoSetup.start() from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local chrono = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("chrono")) :: any

local ChronoSetup = {}

function ChronoSetup.start()
	-- No HTTP version check from live servers.
	chrono.Config.SetConfig("CHECK_NEW_VERSION", false)
	chrono.Start()
end

function ChronoSetup.get(): any
	return chrono
end

return ChronoSetup
