-- Pomocná serverová část automatického testu (jen v testovacím sestavení)
local RS = game:GetService("ReplicatedStorage")
local f = Instance.new("RemoteFunction")
f.Name = "AutoTestServer"
f.Parent = RS
local event = Instance.new("RemoteEvent")
event.Name = "TestLog"
event.Parent = RS
local EquipmentService = require(game:GetService("ServerScriptService").Server.Core.EquipmentService)
local EquipmentCatalog = require(RS.Shared.EquipmentCatalog)
local Simulation = game:GetService("ServerScriptService").Server.Simulation
local HoseService = require(Simulation.HoseService)
local IncidentService = require(Simulation.IncidentService)
local StagingService = require(Simulation.StagingService)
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
	elseif cmd == "stage" then
		-- Postaví CAS na místo bez jízdy (a = střed vozu na vozovce) a vyhodnotí ji jako po zařazení P
		if HoseService.IsCasConnected() then
			return false
		end
		StagingService.FinishStaging(StagingService.PlaceCAS(a))
		IncidentService.CheckCas()
	end
	if cmd == "hold" then
		-- Vymění nesenou věc za jinou (a = nil: prázdné ruce) bez chůze k CAS
		for _, item in EquipmentCatalog.Items do
			EquipmentService.Return(player, item.Id)
		end
		return a == nil or EquipmentService.Take(player, a)
	end
	if cmd == "log" then
		event:FireAllClients(player.Name .. " " .. a)
	elseif cmd == "kill" then
		hum.Health = 0
	end
	return true
end
