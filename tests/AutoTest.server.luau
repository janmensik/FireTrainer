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
local FireService = require(Simulation.FireService)
local HoseService = require(Simulation.HoseService)
local IncidentService = require(Simulation.IncidentService)
local TransformerService = require(Simulation.TransformerService)
local RadioService = require(Simulation.RadioService)
local RadioCatalog = require(RS.Shared.RadioCatalog)
local StagingService = require(Simulation.StagingService)
local FULL = 1e6
local last = FULL
-- Test více hráčů spuštěný pluginem DvaHraci: až skončí všichni, vrátí celý výpis do editoru a test ukončí
local lines, finished = {}, {}
local function report(player, text)
	local studio = game:GetService("StudioTestService")
	if studio:GetTestArgs() ~= "DvaHraci" then
		return
	end
	table.insert(lines, player.Name .. " " .. text)
	if text == "HOTOVO" or string.sub(text, 1, 11) == "FAIL skript" then
		finished[player.UserId] = true
	end
	for _, p in game:GetService("Players"):GetPlayers() do
		if not finished[p.UserId] then
			return
		end
	end
	studio:EndTest(table.concat(lines, "\n"))
end
task.delay(600, function() -- zaseknutý test nesmí zůstat viset
	local studio = game:GetService("StudioTestService")
	if studio:GetTestArgs() == "DvaHraci" then
		table.insert(lines, "FAIL test se do 10 minut nedokoncil")
		studio:EndTest(table.concat(lines, "\n"))
	end
end)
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
		TransformerService.CheckCas()
	end
	if cmd == "service" then
		-- Postaví vůz přivolané složky na místo bez hovoru a jízdy (a = Id z RadioCatalog)
		RadioService.Send(RadioCatalog.FindService(a), true)
	end
	if cmd == "unitsec" then
		-- Předurčená jednotka vyjede za a sekund od přivolání
		require(RS.Shared.Config).Incident.UNIT_SEC = a
	end
	if cmd == "water" then
		-- Voda na ohnisko bez hadic (a = ohnisko, b = sekundy roztříštěného proudu 150 l/min)
		for _ = 1, b * 10 do
			FireService.ApplyWaterToPart(a, "Fog", 150, 0.1, player)
			task.wait(0.1)
		end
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
		report(player, a)
	elseif cmd == "kill" then
		hum.Health = 0
	end
	return true
end
