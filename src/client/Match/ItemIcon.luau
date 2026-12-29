--!strict
-- Show the broad side, even for thin keys or a rifle lying flat.
return function(icon: ViewportFrame, item: Model?)
	icon.Visible = false
	icon.CurrentCamera = nil
	icon:ClearAllChildren()
	if not item or not item:FindFirstChildWhichIsA("BasePart", true) then
		return
	end
	local model = item:Clone()
	local _, size = model:GetBoundingBox()
	local longest = math.max(size.X, size.Y, size.Z)
	if longest <= 0 then
		model:Destroy()
		return
	end
	model:ScaleTo(model:GetScale() * 3 / longest)
	local box, bounds = model:GetBoundingBox()
	model:PivotTo(box:ToObjectSpace(model:GetPivot()))

	local front = if bounds.X <= math.min(bounds.Y, bounds.Z)
		then Vector3.xAxis
		elseif bounds.Y <= bounds.Z then Vector3.yAxis
		else Vector3.zAxis
	local up = if front == Vector3.yAxis then Vector3.zAxis else Vector3.yAxis
	local view = CFrame.lookAt(Vector3.zero, -front, up)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local slim = math.min(bounds.X + bounds.Y, bounds.Y + bounds.Z, bounds.X + bounds.Z) < 1.5
	local tilt = if slim then -0.62 else -0.18
	camera.CFrame = view
		* CFrame.Angles(-0.12, 0.16, tilt)
		* CFrame.new(0, 0, if slim then 5.9 else 7.3)
	camera.Parent = icon
	icon.CurrentCamera = camera
	model.Parent = icon
	icon.Visible = true
end
