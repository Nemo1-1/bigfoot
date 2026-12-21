--!strict
local Targets = {}
Targets.counts = { EscapePickup = 9, Relay07 = 7 }
function Targets.body(target: Instance): BasePart?
	local node = if target.Name == "Relay07" then "Base" else "Body"
	local group = target:FindFirstChild(node .. "_Node")
	local part = group and group:FindFirstChild(node)
	return if part and part:IsA("BasePart") then part else nil
end

function Targets.inside(base: BasePart, position: Vector3): boolean
	local p = base.CFrame:PointToObjectSpace(position) / base.Size.X
	return math.abs(p.X) < 0.45 and math.abs(p.Z) < 0.61 and p.Y > 0 and p.Y < 0.64
end
return Targets
