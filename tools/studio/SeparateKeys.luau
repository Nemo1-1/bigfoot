-- One-time layout change for the original 37-item display in Match.
assert(
	game.PlaceId == 86918137298700 and not game:GetService("RunService"):IsRunning(),
	"Match Edit only"
)
local d = workspace.DevTools
local storage = game.ServerStorage
local backups = storage.Backups
local bundle = d.Keys
local ignition, master = d.IgnitionKey, d.MasterKey
local labels = {}
for _, obj in d:GetChildren() do
	if obj.Name == "Label" then
		local label = obj:FindFirstChildWhichIsA("TextLabel", true)
		if label then
			labels[label.Text] = obj
		end
	end
end
local sign = assert(labels["17   KEYS"], "Missing old label")
assert(not backups:FindFirstChild("OriginalKeySet"), "Already prepared")
assert(
	storage.ItemAssets:FindFirstChild("Keys")
		and labels["36   IGNITION KEY"]
		and labels["37   MASTER KEY"],
	"Check key models and labels"
)
local folder = Instance.new("Folder")
folder.Name = "OriginalKeySet"
folder.Parent = backups
local original = sign:Clone()
original.Parent = folder
for _, item in { ignition, master } do
	folder:SetAttribute(item.Name, item:GetPivot())
end
local pivot = bundle:GetPivot()
bundle.Parent = folder
local library = Instance.new("Folder")
library.Name = "Library"
library.Parent = folder
storage.ItemAssets.Keys.Parent = library
for _, name in { "36   IGNITION KEY", "37   MASTER KEY" } do
	labels[name].Parent = folder
end
sign.SurfaceGui.TextLabel.Text = "IGNITION KEY   /   MASTER KEY"
for _, item in { ignition, master } do
	local y = item:GetPivot().Y
	local pose = pivot * CFrame.new(if item == ignition then -0.27 else 0.27, y - pivot.Y, 0)
	item:PivotTo(pose)
end
