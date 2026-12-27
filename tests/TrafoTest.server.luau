-- Serverová část testu trafostanice (trafo.project.json): zkrátí čekání a za test drží páku hasicího přístroje
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS:WaitForChild("Shared").Config)
Config.Trafo.UTILITY_SEC = 3
Config.Trafo.SWITCH_SEC = 6
local Simulation = game:GetService("ServerScriptService").Server.Simulation
local NozzleServerService = require(Simulation.NozzleServerService)
local f = Instance.new("RemoteFunction")
f.Name = "TrafoTestServer"
f.OnServerInvoke = function(player, origin, dir, pattern, seconds)
	-- Proud ze zadaného místa stejným výpočtem jako ze skutečné proudnice
	for _ = 1, seconds * 10 do
		NozzleServerService.ApplyStream(origin, dir, pattern, 150, 6, 0.1, player, player.Character)
		task.wait(0.1)
	end
end
f.Parent = RS
