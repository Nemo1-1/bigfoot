--!strict
-- Starts Chrono on the client (must mirror ReplicationSystem on the server).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ChronoSetup = require(ReplicatedStorage.Shared.ChronoSetup)

local ReplicationController = {}

function ReplicationController.init()
	ChronoSetup.start()
end

return ReplicationController
