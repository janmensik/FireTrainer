-- Pomocná serverová část automatického testu (jen v testovacím sestavení)
local RS = game:GetService("ReplicatedStorage")
local f = Instance.new("RemoteFunction")
f.Name = "AutoTestServer"
f.Parent = RS
local event = Instance.new("RemoteEvent")
event.Name = "TestLog"
event.Parent = RS
local FULL = 1e6
local last = FULL
f.OnServerInvoke = function(player, cmd, a, b, c)
	local char = player.Character
	local hum = char.Humanoid
	if cmd == "tp" then
		char:PivotTo(CFrame.new(a))
	elseif cmd == "heal" then
		-- Bez samovolného léčení, aby šlo poškození měřit
		local regen = char:FindFirstChild("Health")
		if regen then
			regen:Destroy()
		end
		hum.MaxHealth = FULL
		hum.Health = FULL
		last = FULL
	elseif cmd == "damage" then
		local d = last - hum.Health
		last = hum.Health
		return d
	elseif cmd == "set" then
		a:SetAttribute(b, c)
	end
	if cmd == "log" then
		event:FireAllClients(player.Name .. " " .. a)
	elseif cmd == "kill" then
		hum.Health = 0
	end
	return true
end
