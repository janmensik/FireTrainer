-- Pomocná serverová část automatického testu (jen v testovacím sestavení)
local RS = game:GetService("ReplicatedStorage")
local f = Instance.new("RemoteFunction")
f.Name = "AutoTestServer"
f.Parent = RS
f.OnServerInvoke = function(player, cmd, a)
	local char = player.Character
	if cmd == "tp" then
		char:PivotTo(CFrame.new(a))
	elseif cmd == "heal" then
		char.Humanoid.MaxHealth = 1e6
		char.Humanoid.Health = 1e6
	end
	return true
end
