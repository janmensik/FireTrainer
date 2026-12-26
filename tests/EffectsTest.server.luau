-- Serverová část testu EffectsTest (jen v testovacím sestavení): polévá ohnisko vodou bez stavby vedení
local RS = game:GetService("ReplicatedStorage")
local FireService = require(game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Simulation"):WaitForChild("FireService"))
local f = Instance.new("RemoteFunction")
f.Name = "EffectsTestServer"
f.Parent = RS
-- Plný proud z daného místa: vrátí délku dráhy. S ohniskem skončí, jakmile zhasne
local g = Instance.new("RemoteFunction")
g.Name = "JetTestServer"
g.Parent = RS
local Nozzle = require(game:GetService("ServerScriptService").Server.Simulation:WaitForChild("NozzleServerService"))
g.OnServerInvoke = function(player, origin, dir, pattern, lpm, bar, seconds, node)
	local t0, last, dist = os.clock(), os.clock(), 0
	repeat
		task.wait(0.1)
		local now = os.clock()
		dist = Nozzle.ApplyStream(origin, dir, pattern, lpm, bar, now - last, nil, player.Character)
		last = now
	until os.clock() - t0 >= seconds or (node and (not node:IsDescendantOf(workspace) or node:GetAttribute("Active") ~= true))
	return dist
end
f.OnServerInvoke = function(_, part, pattern, lpm, seconds)
	local t0, last = os.clock(), os.clock()
	while os.clock() - t0 < seconds do
		task.wait(0.1)
		local now = os.clock()
		FireService.ApplyWaterToPart(part, pattern, lpm, now - last, nil)
		last = now
	end
	return true
end
