--!strict
-- Starts Chrono on the server. Player characters are registered automatically
-- (PLAYER_REPLICATION = "AUTOMATIC"), which also keeps their position history
-- for lag-compensated hit checks (see BigfootHitboxSystem).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ChronoSetup = require(ReplicatedStorage.Shared.ChronoSetup)

local ReplicationSystem = {}

function ReplicationSystem.init()
	ChronoSetup.start()
end

return ReplicationSystem
