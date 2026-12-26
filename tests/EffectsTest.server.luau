-- Serverová část testu EffectsTest (jen v testovacím sestavení): polévá ohnisko vodou bez stavby vedení
local RS = game:GetService("ReplicatedStorage")
local FireService = require(game:GetService("ServerScriptService"):WaitForChild("Server"):WaitForChild("Simulation"):WaitForChild("FireService"))
local f = Instance.new("RemoteFunction")
f.Name = "EffectsTestServer"
f.Parent = RS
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
