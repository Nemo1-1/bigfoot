-- Run in Match Edit after changing item copy or the display models.
local items = require(game.StarterPlayer.StarterPlayerScripts.Client.ItemText:Clone())
local text = game:GetService("TextService")
local count = 0
for _, model in workspace.DevTools:GetChildren() do
	if model:IsA("Model") and game.ServerStorage.ItemAssets:FindFirstChild(model.Name) then
		local row = assert(items[model.Name], model.Name)
		local bounds = Vector2.new(704, 1000)
		assert(text:GetTextSize(row[1], 52, Enum.Font.GothamBold, bounds).Y <= 71, model.Name)
		assert(text:GetTextSize(row[2], 34, Enum.Font.Gotham, bounds).Y <= 189, model.Name)
		count += 1
	end
end
assert(count >= 37, "Missing display items")
return count
