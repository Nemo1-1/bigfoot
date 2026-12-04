--!strict
-- Finds a low obstacle right in front of a character that can be vaulted over.
-- Shared so the client (deciding to vault) and the server (validating it) use one rule.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

export type Vault = {
	height: number, -- obstacle top above the feet
	start: Vector3, -- root position when the vault starts
	over: Vector3, -- root position at the top of the arc
	landing: Vector3, -- root position after landing
	duration: number,
}

local VaultProbe = {}

local MAX_THICKNESS = 4 -- thicker than this is a platform to climb, not a fence to vault
local SCAN_BEYOND = 6

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else Vector3.zero
end

-- `extraReach` widens the search (the server sees the character a little late).
function VaultProbe.find(character: Model, extraReach: number?): Vault?
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true

	local origin = root.Position
	local forward = flat(root.CFrame.LookVector)
	if forward == Vector3.zero then
		return nil
	end
	local reach = Config.Survivor.VAULT_REACH + (extraReach or 0)
	local ground = workspace:Raycast(origin, Vector3.new(0, -12, 0), params)
	if not ground then
		return nil
	end
	local feet = ground.Position.Y
	local rootHeight = origin.Y - feet
	local survivor = Config.Survivor

	-- Front face at knee height, close enough to reach.
	local knee = Vector3.new(origin.X, feet + 1, origin.Z)
	local front = workspace:Raycast(knee, forward * reach, params)
	if not front or front.Normal.Y > 0.5 then
		return nil
	end
	-- A wall is too tall: something blocks the path just above the vault height.
	local high = Vector3.new(origin.X, feet + survivor.VAULT_MAX_HEIGHT + 0.5, origin.Z)
	if workspace:Raycast(high, forward * (reach + 1), params) then
		return nil
	end
	-- Top surface just past the front face.
	local topProbe = front.Position
		+ forward * 0.4
		+ Vector3.new(0, survivor.VAULT_MAX_HEIGHT + 1, 0)
	local top =
		workspace:Raycast(topProbe, Vector3.new(0, -(survivor.VAULT_MAX_HEIGHT + 1), 0), params)
	if not top then
		return nil
	end
	local height = top.Position.Y - feet
	if height < survivor.VAULT_MIN_HEIGHT or height > survivor.VAULT_MAX_HEIGHT then
		return nil
	end
	-- Back face: scan towards the player from beyond the obstacle.
	local midY = feet + height * 0.5
	local far = Vector3.new(front.Position.X, midY, front.Position.Z) + forward * SCAN_BEYOND
	local back = workspace:Raycast(far, -forward * SCAN_BEYOND, params)
	if not back then
		return nil
	end
	local thickness = (back.Position - front.Position):Dot(forward)
	if thickness > MAX_THICKNESS then
		return nil
	end
	-- Somewhere to land, not much lower than where we stand.
	local landingXZ = back.Position + forward * 1.6
	local landGround = workspace:Raycast(
		Vector3.new(landingXZ.X, feet + height + 2, landingXZ.Z),
		Vector3.new(0, -(height + 8), 0),
		params
	)
	if not landGround or landGround.Position.Y < feet - 4 then
		return nil
	end
	-- The body must pass over the top without hitting anything.
	local overY = feet + height + rootHeight * 0.75
	local clearFrom = Vector3.new(origin.X, overY + 0.5, origin.Z)
	local clearTo = Vector3.new(landingXZ.X, overY + 0.5, landingXZ.Z)
	if workspace:Raycast(clearFrom, clearTo - clearFrom, params) then
		return nil
	end

	local mid = (front.Position + back.Position) / 2
	return {
		height = height,
		start = origin,
		over = Vector3.new(mid.X, overY, mid.Z),
		landing = Vector3.new(landingXZ.X, landGround.Position.Y + rootHeight, landingXZ.Z),
		-- The clips' own lengths (Vault1 / Vault2), so they play at their original tempo.
		duration = if height > 2.6 then 1.38 else 0.67,
	}
end

return VaultProbe
