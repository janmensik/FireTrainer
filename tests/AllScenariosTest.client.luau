-- Kompletní automatický test všech 13 scénářů a variant (allscenarios.project.json)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local player = Players.LocalPlayer

-- Ztlumit veškerý zvuk během automatických testů
local function muteSound(s)
	if s:IsA("Sound") then
		s.Volume = 0
		s:GetPropertyChangedSignal("Volume"):Connect(function()
			if s.Volume ~= 0 then s.Volume = 0 end
		end)
	end
end
for _, root in ipairs({ workspace, SoundService, player }) do
	for _, d in ipairs(root:GetDescendants()) do muteSound(d) end
	root.DescendantAdded:Connect(muteSound)
end
local srv = RS:WaitForChild("AutoTestServer")
local stream = RS:WaitForChild("TrafoTestServer")
local remotes = RS:WaitForChild("Remotes")
local radio = RS:WaitForChild("Radio")
local Shared = RS:WaitForChild("Shared")
local ScenarioCatalog = require(Shared.ScenarioCatalog)
local EquipmentCatalog = require(Shared.EquipmentCatalog)
local RadioCatalog = require(Shared.RadioCatalog)
local cam = workspace.CurrentCamera

local passed, failed = 0, 0
local function log(...) print("TEST|", ...) end
local function check(name, ok, info)
	if ok then
		passed += 1
		log("OK  ", name, info or "")
	else
		failed += 1
		log("FAIL", name, info or "")
	end
end
local function waitFor(limit, fn)
	local t0 = os.clock()
	while os.clock() - t0 < limit do
		if fn() then return true end
		task.wait(0.1)
	end
	return false
end
local function set(inst, name, v) srv:InvokeServer("set", inst, name, v) end
local function tp(x, z, y) srv:InvokeServer("tp", Vector3.new(x, y or 3.4, z)) task.wait(0.35) end
local function rule(id)
	for _, e in RS.IncidentLog:GetChildren() do
		if string.find(e.Name, id, 1, true) then return true end
	end
	return false
end
local function heard(name) return radio:GetAttribute(name) == true end
local function report(...)
	remotes.RadioAction:FireServer(...)
	task.wait(0.4)
	waitFor(10, function() return radio:GetAttribute("Busy") ~= true end)
end
local function press(prompt)
	if not prompt or not prompt.Parent then return false end
	local spot = prompt.Parent.Position
	local hrp = player.Character and player.Character.PrimaryPart
	local dir = if hrp then (hrp.Position - spot) * Vector3.new(1, 0, 1) else Vector3.new(0, 0, -1)
	local side = if dir.Magnitude > 0.5 then dir.Unit else Vector3.new(0, 0, -1)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(spot + side * 5 + Vector3.new(0, 3, 0), spot)
	task.wait(0.35)
	prompt:InputHoldBegin()
	task.wait(prompt.HoldDuration + 0.35)
	prompt:InputHoldEnd()
	task.wait(0.45)
	cam.CameraType = Enum.CameraType.Custom
	return true
end
local function secureCas(cf, secured)
	srv:InvokeServer("stage", cf)
	task.wait(0.3)
	local cas = workspace:FindFirstChild("CAS")
	if cas then
		for _, n in ipairs({ "ChocksPlaced", "HandbrakeSet", "BeaconsOn" }) do
			set(cas, n, secured ~= false)
		end
	end
	task.wait(0.4)
end
local function closeRoad(zPlus, zMinus)
	srv:InvokeServer("hold", "Kuzel")
	task.wait(0.25)
	for _, spot in ipairs({ { -6, zMinus }, { -10, zMinus }, { 6, zPlus }, { 10, zPlus } }) do
		tp(spot[1], spot[2])
		remotes.PlaceEquipment:FireServer("Kuzel", CFrame.new(spot[1], 0, spot[2]))
		task.wait(0.25)
	end
	srv:InvokeServer("hold", nil)
end
local function setScba(on)
	set(player, "HasSCBA", on)
	set(player, "ScbaMaskOn", on)
	set(player, "ScbaAirBar", if on then 250 else 0)
end
local function extinguishAll(model)
	for _, node in ipairs(model:GetChildren()) do
		if node:HasTag("FireNode") then
			set(node, "Fuel", 0)
			set(node, "Heat", 20)
			set(node, "Active", false)
		end
	end
end
local function runSection(title, fn)
	log("=== " .. title .. " ===")
	local ok, err = xpcall(fn, debug.traceback)
	if not ok then
		check(title .. ": neocekavana chyba", false, tostring(err))
	end
end

local function loadScenario(id, variant, modelName)
	remotes.SelectScenario:FireServer(id, variant)
	local ok = waitFor(6, function()
		local m = workspace.ActiveScenario:FindFirstChild(modelName)
		return m ~= nil and (variant == nil or variant == "Standard" or m:GetAttribute("Variant") == variant or m:GetAttribute("DriveType") == variant)
	end)
	task.wait(0.8)
	return ok, workspace.ActiveScenario:FindFirstChild(modelName)
end

local function run()
	-- 1. Menu, vysílačka & vybavení CAS
	runSection("MENU & CAS", function()
		local menu = player.PlayerGui:WaitForChild("StartMenuGui")
		local missing = {}
		for _, info in ipairs(ScenarioCatalog.List) do
			if not menu:FindFirstChild("Scenario_" .. info.Id .. "_" .. info.Variant, true) then
				table.insert(missing, info.Id .. "_" .. info.Variant)
			end
		end
		check("menu: vsech 17 variant ma tlacitko", #ScenarioCatalog.List == 17 and #missing == 0, string.format("%d/%d %s", #ScenarioCatalog.List - #missing, #ScenarioCatalog.List, table.concat(missing, ", ")))

		local radioGui = player.PlayerGui:WaitForChild("RadioGui")
		check("radio: Displej je ScrollingFrame", radioGui:FindFirstChild("Displej", true) ~= nil and radioGui:FindFirstChild("Displej", true):IsA("ScrollingFrame"))
		check("radio: SituaceSeznam je ScrollingFrame", radioGui:FindFirstChild("SituaceSeznam", true) ~= nil and radioGui:FindFirstChild("SituaceSeznam", true):IsA("ScrollingFrame"))

		local restricted = {}
		for _, item in ipairs(EquipmentCatalog.Items) do
			if item.Scenario ~= nil then table.insert(restricted, item.Id) end
		end
		check("CAS: vsechno vybaveni je shodne pro vsechny scenare", #restricted == 0, table.concat(restricted, ", "))
		local ucp = EquipmentCatalog.Find("Ucpavka")
		check("CAS: pocet rychloucpavek je 1", ucp ~= nil and ucp.Count == 1, ucp and tostring(ucp.Count) or "nil")
	end)

	-- 2. House / Standard
	runSection("HOUSE STANDARD", function()
		local ok, house = loadScenario("House", "Standard", "ScenarioHouse")
		check("house: nacten", ok and house ~= nil)
		if not house then return end
		secureCas(CFrame.new(-4, 0, 20), true)
		check("house: CasDone po zajisteni", waitFor(2, function() return house:GetAttribute("CasDone") == true end))
		set(house, "PowerOn", false) set(house, "GasOn", false)
		check("house: EnergyDone po vypnuti energii", waitFor(2, function() return house:GetAttribute("EnergyDone") == true end))
		setScba(true)
		local upper = house:FindFirstChild("ZoneUpper")
		if upper then
			tp(upper.Position.X, upper.Position.Z, upper.Position.Y)
			check("house: LadderDone pri postupu do patra s IDP", waitFor(2, function() return house:GetAttribute("LadderDone") == true end))
		end
		local ground = house:FindFirstChild("ZoneGround")
		if ground then
			tp(ground.Position.X, ground.Position.Z, ground.Position.Y)
			check("house: EntryDone s IDP a vzduchem", waitFor(2, function() return house:GetAttribute("EntryDone") == true end))
		end
		extinguishAll(house)
		check("house: FiresDone po uhaseni", waitFor(2, function() return house:GetAttribute("FiresDone") == true end))
	end)

	-- 3. House / FVE
	runSection("HOUSE FVE", function()
		local ok, house = loadScenario("House", "FVE", "ScenarioHouse")
		check("house FVE: nacten s FveBox a FveFire", ok and house ~= nil and house:FindFirstChild("FveBox") ~= nil and house:FindFirstChild("FveFire") ~= nil)
		if not house then return end
		srv:InvokeServer("heal")
		set(house, "PowerOn", false) set(house, "GasOn", false)
		task.wait(0.4)
		check("house FVE: EnergyDone neni splneno bez vypnuti stridace", house:GetAttribute("EnergyDone") ~= true)
		local fveFire = house.FveFire
		local fromClose = fveFire.Position + Vector3.new(0, 0, 8)
		stream:InvokeServer(fromClose, (fveFire.Position - fromClose).Unit, "Compact", 1)
		check("house FVE: kompaktni proud vyvola HOUSE_FVE_SHOCK", rule("HOUSE_FVE_SHOCK"))
		set(house, "FveOff", true)
		check("house FVE: EnergyDone po vypnuti vseho", waitFor(2, function() return house:GetAttribute("EnergyDone") == true end))
	end)

	-- 4. Car / ICE
	runSection("CAR ICE", function()
		local ok, car = loadScenario("Car", "ICE", "ScenarioCar")
		check("car ICE: nacten s CarBattery12v", ok and car ~= nil and car:FindFirstChild("CarBattery12v") ~= nil and car:FindFirstChild("SpillFire") ~= nil)
		if not car then return end
		secureCas(CFrame.new(-4, 0, 14), true)
		closeRoad(42, -56)
		check("car ICE: RoadDone", waitFor(3, function() return car:GetAttribute("RoadDone") == true end))
		local hood = car:FindFirstChild("Hood")
		if hood then
			srv:InvokeServer("hold", "Halligan") task.wait(0.2)
			tp(hood.Position.X, hood.Position.Z - 4)
			press(hood:FindFirstChildOfClass("ProximityPrompt"))
			task.wait(0.3)
		end
		local bat = car:FindFirstChild("CarBattery12v")
		if bat then
			tp(bat.Position.X, bat.Position.Z - 2.5)
			press(bat:FindFirstChildOfClass("ProximityPrompt"))
			check("car ICE: Battery12vDone", waitFor(2, function() return car:GetAttribute("Battery12vDone") == true end))
		end
		extinguishAll(car)
		check("car ICE: FiresDone", waitFor(2, function() return car:GetAttribute("FiresDone") == true end))
	end)

	-- 5. Car / LPG
	runSection("CAR LPG", function()
		local ok, car = loadScenario("Car", "LPG", "ScenarioCar")
		check("car LPG: nacten s LpgMultivalve a CarBattery12v", ok and car ~= nil and car:FindFirstChild("LpgMultivalve") ~= nil and car:FindFirstChild("CarBattery12v") ~= nil)
		if not car then return end
		local hood = car:FindFirstChild("Hood")
		if hood then
			srv:InvokeServer("hold", "Halligan") task.wait(0.2)
			tp(hood.Position.X, hood.Position.Z - 4)
			press(hood:FindFirstChildOfClass("ProximityPrompt"))
			task.wait(0.3)
		end
		local bat = car:FindFirstChild("CarBattery12v")
		if bat then
			tp(bat.Position.X, bat.Position.Z - 2.5)
			press(bat:FindFirstChildOfClass("ProximityPrompt"))
			check("car LPG: Battery12vDone", waitFor(2, function() return car:GetAttribute("Battery12vDone") == true end))
		end
		local tank = car.LpgMultivalve
		set(tank, "GasLeft", 0)
		set(tank, "SurfaceTemp", 40)
		check("car LPG: TankDone a GasDone po vyhoreni", waitFor(2, function() return car:GetAttribute("TankDone") == true and car:GetAttribute("GasDone") == true end))
	end)

	-- 6. Car / EV
	runSection("CAR EV", function()
		local ok, car = loadScenario("Car", "EV", "ScenarioCar")
		check("car EV: nacten s ChargingPost, HvDisconnect a CarBattery12v", ok and car ~= nil and car:FindFirstChild("ChargingPost") ~= nil and car:FindFirstChild("HvDisconnect") ~= nil and car:FindFirstChild("CarBattery12v") ~= nil)
		if not car then return end
		local stop = car:FindFirstChild("ChargerStop")
		if stop then tp(stop.Position.X - 2, stop.Position.Z) press(stop:FindFirstChildOfClass("ProximityPrompt")) end
		local plug = car:FindFirstChild("ChargingPlug")
		if plug then tp(plug.Position.X + 2, plug.Position.Z) press(plug:FindFirstChildOfClass("ProximityPrompt")) end
		check("car EV: ChargerDone", waitFor(2, function() return car:GetAttribute("ChargerDone") == true end))
		local hood = car:FindFirstChild("Hood")
		if hood then
			srv:InvokeServer("hold", "Halligan") task.wait(0.2)
			tp(hood.Position.X, hood.Position.Z - 4)
			press(hood:FindFirstChildOfClass("ProximityPrompt"))
			task.wait(0.3)
		end
		local hv = car:FindFirstChild("HvDisconnect")
		if hv then tp(hv.Position.X, hv.Position.Z - 2.5) press(hv:FindFirstChildOfClass("ProximityPrompt")) end
		local bat = car:FindFirstChild("CarBattery12v")
		if bat then tp(bat.Position.X, bat.Position.Z - 2.5) press(bat:FindFirstChildOfClass("ProximityPrompt")) end
		check("car EV: HvDone a Battery12vDone", waitFor(2, function() return car:GetAttribute("HvDone") == true and car:GetAttribute("Battery12vDone") == true end))
	end)

	-- 7. Garage / Standard
	runSection("GARAGE STANDARD", function()
		local ok, garage = loadScenario("Garage", "Standard", "ScenarioGarage")
		check("garage Standard: nactena s osobou", ok and garage ~= nil and garage:FindFirstChild("Victim") ~= nil)
		if not garage then return end
		local lw = garage:FindFirstChild("WallLeft")
		check("garage Standard: nezasahuje do silnice", lw ~= nil and (lw.Position.X - lw.Size.X / 2) > 14.8)
		closeRoad(42, -56)
		check("garage Standard: RoadDone", waitFor(3, function() return garage:GetAttribute("RoadDone") == true end))
	end)

	-- 8. Garage / FireOnly
	runSection("GARAGE FIREONLY", function()
		local ok, garage = loadScenario("Garage", "FireOnly", "ScenarioGarage")
		check("garage FireOnly: nactena bez osoby", ok and garage ~= nil and garage:FindFirstChild("Victim") == nil)
		if not garage then return end
		closeRoad(42, -56)
		check("garage FireOnly: RoadDone", waitFor(3, function() return garage:GetAttribute("RoadDone") == true end))
	end)

	-- 9. Garage / Acetylen
	runSection("GARAGE ACETYLEN", function()
		local ok, garage = loadScenario("Garage", "Acetylen", "ScenarioGarage")
		check("garage Acetylen: nactena s lahvi", ok and garage ~= nil and garage:FindFirstChild("AcetyleneBottle") ~= nil)
		if not garage then return end
		local bottle = garage.AcetyleneBottle
		local win = garage:FindFirstChild("BackWindow")
		if win then
			set(win, "IsOpen", true)
			win.CanCollide = false
			win.CanQuery = false
			win.Transparency = 1
		end
		set(bottle, "SurfaceTemp", 130)
		local before = bottle:GetAttribute("SurfaceTemp")
		local fromOut = Vector3.new(bottle.Position.X, bottle.Position.Y + 1.5, (win and win.Position.Z or bottle.Position.Z) - 8)
		stream:InvokeServer(fromOut, (bottle.Position - fromOut).Unit, "Fog", 2)
		check("garage Acetylen: chlazeni skrz zadni okno bez otevreni vrat", (bottle:GetAttribute("SurfaceTemp") or 999) < before, string.format("%.1f -> %.1f", before, bottle:GetAttribute("SurfaceTemp") or 0))
		secureCas(CFrame.new(-4, 0, 20), true)
		closeRoad(42, -56)
		tp(25, -14) task.wait(0.4)
		tp(25, -42) task.wait(0.4)
		set(garage, "WaterDone", true)
		extinguishAll(garage)
		set(garage, "BottleDone", false)
		report("Status", "02")
		report("Survey", "Garage", false)
		report("Status", "03")
		report("Status", "04")
		check("garage Acetylen: radio 04 odmitnuto bez BottleDone", not heard("Reported_04"))
		set(bottle, "SurfaceTemp", 35)
		set(garage, "BottleDone", true)
		local zone = garage:FindFirstChild("CompartmentZone")
		if zone then set(zone, "SmokeDensity", 0.05) end
		check("garage Acetylen: AllDone bez DoorDone a EntryDone", waitFor(4, function() return garage:GetAttribute("AllDone") == true end))
	end)

	-- 10. Incident
	runSection("INCIDENT", function()
		local ok, site = loadScenario("Incident", "Standard", "ScenarioIncident")
		check("incident: nacten s ADR tabulkou a znackou 8", ok and site ~= nil and site:FindFirstChild("AdrPlate", true) ~= nil and site:FindFirstChild("AdrDiamond", true) ~= nil)
		if not site then return end
		secureCas(CFrame.new(-4, 0, 180), false)
		check("incident: DistanceDone false bez zajisteni CAS", site:GetAttribute("DistanceDone") ~= true)
		secureCas(CFrame.new(-4, 0, 180), true)
		check("incident: DistanceDone true se zajistenou CAS", waitFor(2, function() return site:GetAttribute("DistanceDone") == true end))
		report("Status", "02")
		report("Survey", "Spill", true)
		check("incident: radio Survey odmitnuto pred IdentifyDone", not heard("Reported_Survey"))
		local adr = site:FindFirstChild("AdrPlate", true)
		if adr then remotes.BinocularsSpot:FireServer(adr) end
		check("incident: IdentifyDone dalekohledem", waitFor(2, function() return site:GetAttribute("IdentifyDone") == true end))
		local center = site.PrimaryPart.Position
		local deconAt = center + Vector3.new(0, 0, 50)
		srv:InvokeServer("hold", "Dekontaminace") task.wait(0.2)
		tp(deconAt.X, deconAt.Z)
		remotes.PlaceEquipment:FireServer("Dekontaminace", CFrame.new(deconAt.X, 0, deconAt.Z))
		check("incident: DeconBuilt", waitFor(2, function() return site:GetAttribute("DeconBuilt") == true end))
		srv:InvokeServer("heal") setScba(false)
		tp(center.X + 8, center.Z + 8) task.wait(0.8)
		check("incident: INCIDENT_NO_MASK bez IDP", rule("INCIDENT_NO_MASK"))
		local decon = site:FindFirstChild("DeconStation")
		local inlet = decon and decon:FindFirstChild("DeconInlet")
		local basin = decon and decon.PrimaryPart and decon.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
		if inlet and basin then
			set(site, "DeconWaterForce", true)
			task.wait(0.35)
			tp(deconAt.X, deconAt.Z)
			press(basin)
			check("incident: DeconDone s vodou", waitFor(2, function() return site:GetAttribute("DeconDone") == true end))
		end
	end)

	-- 11. Trafo
	runSection("TRAFO", function()
		local ok, site = loadScenario("Trafo", "Standard", "ScenarioTrafo")
		check("trafo: nacten pod napetim", ok and site ~= nil and site:GetAttribute("PowerOn") == true)
		if not site then return end
		secureCas(CFrame.new(4, 0, 66), true)
		check("trafo: CasDone >= 30 m zajisteno", waitFor(2, function() return site:GetAttribute("CasDone") == true end))
		srv:InvokeServer("heal")
		local fire = site:FindFirstChild("TrafoFire")
		if fire then
			local from = Vector3.new(12, 4, -14)
			stream:InvokeServer(from, (fire.Position - from).Unit, "Fog", 0.5)
			check("trafo: voda pod napetim vyvola TRAFO_WATER_LIVE", rule("TRAFO_WATER_LIVE"))
		end
		set(site, "PowerOn", false)
		local oil = site:FindFirstChild("OlejFire")
		if oil then
			local from = oil.Position + Vector3.new(-6, 4, 0)
			stream:InvokeServer(from, (oil.Position - from).Unit, "Compact", 0.5)
			check("trafo: kompaktni proud na olej vyvola LIQUID_BOILOVER", rule("LIQUID_BOILOVER"))
		end
	end)

	-- 12. GasPipe
	runSection("GASPIPE", function()
		local ok, site = loadScenario("GasPipe", "Standard", "ScenarioGasPipe")
		check("gaspipe: nacten bez GasShutoff a s PipeCrack", ok and site ~= nil and site:FindFirstChild("GasShutoff") == nil and site:FindFirstChild("PipeCrack") ~= nil)
		if not site then return end
		local pole = site:FindFirstChild("WindPole")
		check("gaspipe: vetrny rukav mimo silnici", pole ~= nil and pole.Position.X > 14.8)
		secureCas(CFrame.new(4, 0, 120), true)
		check("gaspipe: CasUpwind a CasDone", waitFor(2, function() return site:GetAttribute("CasUpwind") == true and site:GetAttribute("CasDone") == true end))
		srv:InvokeServer("hold", "DetektorPlynu")
		setScba(true)
		local leak = site.PrimaryPart.Position
		tp(leak.X + 4, leak.Z + 4) task.wait(0.8)
		check("gaspipe: detektor meri % DMV a MaskDone", (player:GetAttribute("GasLel") or 0) > 0 and site:GetAttribute("MeasureDone") == true and site:GetAttribute("MaskDone") == true)
		local pbox = site:FindFirstChild("PowerBox")
		local door = site:FindFirstChild("HomeDoor")
		if pbox then tp(pbox.Position.X - 3, pbox.Position.Z) press(pbox:FindFirstChildOfClass("ProximityPrompt")) end
		if door then tp(door.Position.X - 3, door.Position.Z) press(door:FindFirstChildOfClass("ProximityPrompt")) end
		check("gaspipe: SafetyDone", waitFor(2, function() return site:GetAttribute("SafetyDone") == true end))
		srv:InvokeServer("service", "Gas")
		check("gaspipe: GasTechHere po prijezdu vozu", waitFor(3, function() return site:GetAttribute("GasTechHere") == true end))
		local gasVan = workspace.ActiveScenario:FindFirstChild("Gas")
		local closePrompt = gasVan and gasVan.PrimaryPart and gasVan.PrimaryPart:FindFirstChild("GasClosePrompt")
		check("gaspipe: GasClosePrompt na voze plynaren", closePrompt ~= nil)
		if closePrompt then
			tp(gasVan.PrimaryPart.Position.X + 4, gasVan.PrimaryPart.Position.Z)
			press(closePrompt)
			check("gaspipe: ValveDone po uzavreni u vozu plynaren", waitFor(2, function() return site:GetAttribute("ValveDone") == true and site:GetAttribute("Leaking") == false end))
		end
	end)

	-- 13. Factory / Amoniak
	runSection("FACTORY AMONIAK", function()
		local ok, fac = loadScenario("Factory", "Amoniak", "ScenarioFactory")
		check("amoniak: nacten s ChillerUnit, PipeBreak, ValveWheel, Drain1 a bez Drain2", ok and fac ~= nil and fac:FindFirstChild("ChillerUnit") ~= nil and fac:FindFirstChild("PipeBreak") ~= nil and fac:FindFirstChild("ValveWheel") ~= nil and fac:FindFirstChild("Drain1") ~= nil and fac:FindFirstChild("Drain2") == nil)
		if not fac then return end
		local pole = fac:FindFirstChild("WindPole")
		check("amoniak: vetrny rukav mimo silnici", pole ~= nil and pole.Position.X > 14.8)
		secureCas(CFrame.new(4, 0, 130), true)
		check("amoniak: CasUpwind a CasDone", waitFor(2, function() return fac:GetAttribute("CasUpwind") == true and fac:GetAttribute("CasDone") == true end))
		local cbtn = fac:FindFirstChild("CentralStopBtn")
		if cbtn then tp(cbtn.Position.X - 3, cbtn.Position.Z) press(cbtn:FindFirstChildOfClass("ProximityPrompt")) end
		check("amoniak: PowerDone a PbzAlive pri CENTRAL STOP", waitFor(2, function() return fac:GetAttribute("PowerDone") == true and fac:GetAttribute("PbzAlive") == true end))
		local drain = fac:FindFirstChild("Drain1")
		if drain then
			srv:InvokeServer("hold", "Ucpavka") task.wait(0.2)
			tp(drain.Position.X, drain.Position.Z)
			press(drain:FindFirstChildOfClass("ProximityPrompt"))
			check("amoniak: DrainsDone s 1 ucpavkou", waitFor(2, function() return fac:GetAttribute("DrainsDone") == true end))
		end
		local cloud = fac:FindFirstChild("AmmoniaCloud")
		if cloud then
			setScba(true)
			tp(cloud.Position.X - 6, cloud.Position.Z) task.wait(0.6)
			check("amoniak: GasLel reaguje u mraku", (player:GetAttribute("GasLel") or 0) > 0 and fac:GetAttribute("MaskDone") == true)
			local c0 = cloud:GetAttribute("Concentration")
			local from = cloud.Position + Vector3.new(-10, 0, 0)
			stream:InvokeServer(from, (cloud.Position - from).Unit, "Fog", 2)
			check("amoniak: mlha snizuje koncentraci", (cloud:GetAttribute("Concentration") or 100) < c0, string.format("%.1f -> %.1f", c0 or 0, cloud:GetAttribute("Concentration") or 0))
		end
		local valve = fac:FindFirstChild("AmmoniaValve")
		local vp = valve and valve:FindFirstChildOfClass("ProximityPrompt")
		if vp then
			tp(valve.Position.X - 3, valve.Position.Z)
			press(vp)
			check("amoniak: ventil jde zavrit", waitFor(2, function() return fac:GetAttribute("ValveDone") == true end))
			press(vp)
			check("amoniak: ventil jde znovu otevrit", waitFor(2, function() return fac:GetAttribute("ValveDone") == false end))
			press(vp)
			check("amoniak: ventil jde znovu zavrit (2)", waitFor(2, function() return fac:GetAttribute("ValveDone") == true end))
		end
		if cloud then set(cloud, "Concentration", 0) end
		check("amoniak: KnockdownDone", waitFor(2, function() return fac:GetAttribute("KnockdownDone") == true end))
		report("Status", "02")
		report("Survey", "Ammonia", false)
		report("Status", "03")
		report("Status", "04")
		check("amoniak: radio 02 -> Survey -> 03 -> 04 funguje", heard("Reported_02") and heard("Reported_Survey") and heard("Reported_03") and heard("Reported_04"))
		local center = fac.PrimaryPart.Position
		local deconAt = center + Vector3.new(0, 0, 68)
		srv:InvokeServer("hold", "Dekontaminace") task.wait(0.2)
		tp(deconAt.X, deconAt.Z)
		remotes.PlaceEquipment:FireServer("Dekontaminace", CFrame.new(deconAt.X, 0, deconAt.Z))
		check("amoniak: DeconBuilt", waitFor(2, function() return fac:GetAttribute("DeconBuilt") == true end))
		local decon = fac:FindFirstChild("DeconStation")
		local inlet = decon and decon:FindFirstChild("DeconInlet")
		local basin = decon and decon.PrimaryPart and decon.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
		if inlet and basin then
			set(fac, "DeconWaterForce", true)
			task.wait(0.35)
			tp(deconAt.X, deconAt.Z)
			press(basin)
			check("amoniak: DeconDone s vodou", waitFor(2, function() return fac:GetAttribute("DeconDone") == true end))
		end
	end)

	-- 14. Factory / FalesnyPoplach
	runSection("FACTORY FALESNY POPLACH EPS", function()
		local ok, fac = loadScenario("Factory", "FalesnyPoplach", "ScenarioFactory")
		check("EPS: nacten bez PipeBreak a bez AmmoniaCloud", ok and fac ~= nil and fac:FindFirstChild("PipeBreak") == nil and fac:FindFirstChild("AmmoniaCloud") == nil)
		if not fac then return end
		check("EPS: GasLel je 0", (player:GetAttribute("GasLel") or 0) == 0)
		secureCas(CFrame.new(4, 0, -2), true)
		check("EPS: CasDone pri odstupu >= 10 m", waitFor(2, function() return fac:GetAttribute("CasDone") == true end))
		local eps = fac:FindFirstChild("EpsPanel")
		local sensor = fac:FindFirstChild("SensorCheck")
		if eps then tp(eps.Position.X - 3, eps.Position.Z) press(eps:FindFirstChildOfClass("ProximityPrompt")) end
		check("EPS: EpsChecked", waitFor(2, function() return fac:GetAttribute("EpsChecked") == true end))
		if sensor then tp(sensor.Position.X - 2, sensor.Position.Z) press(sensor:FindFirstChildOfClass("ProximityPrompt")) end
		check("EPS: SurveyDone", waitFor(2, function() return fac:GetAttribute("SurveyDone") == true end))
		if eps then tp(eps.Position.X - 3, eps.Position.Z) press(eps:FindFirstChildOfClass("ProximityPrompt")) end
		check("EPS: ResetDone a AllDone", waitFor(2, function() return fac:GetAttribute("ResetDone") == true and fac:GetAttribute("AllDone") == true end))
		local profile = RadioCatalog.Current()
		local steps = RadioCatalog.Steps(profile)
		check("EPS: text predani ve vysilacce", steps[3] ~= nil and steps[3].Text == "Předání uživateli objektu (58)", steps[3] and steps[3].Text or "nil")
	end)

	-- 15. Factory / Chlor (ML L.16)
	runSection("FACTORY CHLOR", function()
		local ok, fac = loadScenario("Factory", "Chlor", "ScenarioFactory")
		check("chlor: nacten s ChlorineDrum, ChlorinePool, ChlorineCloud, AdminDoor a WindPole", ok and fac ~= nil and fac:FindFirstChild("ChlorineDrum") ~= nil and fac:FindFirstChild("ChlorinePool") ~= nil and fac:FindFirstChild("ChlorineCloud") ~= nil and fac:FindFirstChild("AdminDoor") ~= nil and fac:FindFirstChild("WindPole") ~= nil)
		if not fac then return end
		secureCas(CFrame.new(4, 0, 130), true)
		check("chlor: CasUpwind a CasDone", waitFor(2, function() return fac:GetAttribute("CasUpwind") == true and fac:GetAttribute("CasDone") == true end))
		local pool = fac:FindFirstChild("ChlorinePool")
		if pool then
			local from = pool.Position + Vector3.new(-6, 4, 0)
			stream:InvokeServer(from, (pool.Position - from).Unit, "Fog", 0.5)
			check("chlor: voda na louzi vyvola CHLORINE_WATER_POOL", rule("CHLORINE_WATER_POOL"))
		end
		local cloud = fac:FindFirstChild("ChlorineCloud")
		if cloud then
			local from = cloud.Position + Vector3.new(-10, 0, 0)
			stream:InvokeServer(from, (cloud.Position - from).Unit, "Fog", 0.5)
			check("chlor: mlha bez ucpane vpusti vyvola CHLORINE_DRAIN_POLLUTION", rule("CHLORINE_DRAIN_POLLUTION"))
		end
		local drain = fac:FindFirstChild("Drain1")
		if drain then
			srv:InvokeServer("hold", "Ucpavka") task.wait(0.2)
			tp(drain.Position.X, drain.Position.Z)
			press(drain:FindFirstChildOfClass("ProximityPrompt"))
			check("chlor: DrainsDone s 1 ucpavkou", waitFor(2, function() return fac:GetAttribute("DrainsDone") == true end))
		end
		local admin = fac:FindFirstChild("AdminDoor")
		if admin then
			tp(admin.Position.X - 3, admin.Position.Z)
			press(admin:FindFirstChildOfClass("ProximityPrompt"))
			check("chlor: ShelterDone (horni patra)", waitFor(2, function() return fac:GetAttribute("ShelterDone") == true end))
		end
		local leak = fac:FindFirstChild("ChlorineLeak")
		if leak then
			srv:InvokeServer("hold", "TesniciKlin") task.wait(0.2)
			tp(leak.Position.X - 3, leak.Position.Z)
			press(leak:FindFirstChildOfClass("ProximityPrompt"))
			check("chlor: LeakStopped tesnicim klinem", waitFor(2, function() return fac:GetAttribute("LeakStopped") == true end))
		end
		if cloud then
			check("chlor: SurveyDone neni splneno pred stitkem a detektorem", fac:GetAttribute("SurveyDone") ~= true)
			local placard = fac:FindFirstChild("ChlorinePlacard")
			if placard then remotes.BinocularsSpot:FireServer(placard) end
			check("chlor: PlacardSeen dalekohledem (SurveyDone jeste false)", waitFor(2, function() return fac:GetAttribute("PlacardSeen") == true end) and fac:GetAttribute("SurveyDone") ~= true)
			srv:InvokeServer("hold", "DetektorPlynu")
			setScba(true)
			tp(cloud.Position.X - 6, cloud.Position.Z) task.wait(0.8)
			check("chlor: detektor ppm Cl2 + GasMeasured + SurveyDone + MaskDone", player:GetAttribute("GasUnit") == "ppm Cl2" and (player:GetAttribute("GasLel") or 0) > 0 and fac:GetAttribute("GasMeasured") == true and fac:GetAttribute("SurveyDone") == true and fac:GetAttribute("MaskDone") == true)
			set(cloud, "Concentration", 0)
			check("chlor: KnockdownDone", waitFor(2, function() return fac:GetAttribute("KnockdownDone") == true end))
		end
		report("Status", "02")
		report("Survey", "Chlorine", false)
		report("Status", "03")
		report("Status", "04")
		check("chlor: radio 02 -> Survey -> 03 -> 04 funguje", heard("Reported_02") and heard("Reported_Survey") and heard("Reported_03") and heard("Reported_04"))
		local center = fac.PrimaryPart.Position
		local deconAt = center + Vector3.new(0, 0, 92)
		srv:InvokeServer("hold", "Dekontaminace") task.wait(0.2)
		tp(deconAt.X, deconAt.Z)
		remotes.PlaceEquipment:FireServer("Dekontaminace", CFrame.new(deconAt.X, 0, deconAt.Z))
		check("chlor: DeconBuilt (30 m)", waitFor(2, function() return fac:GetAttribute("DeconBuilt") == true end))
		local decon = fac:FindFirstChild("DeconStation")
		local basin = decon and decon.PrimaryPart and decon.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
		if basin then
			set(fac, "DeconWaterForce", true) task.wait(0.35)
			tp(deconAt.X, deconAt.Z)
			press(basin)
			check("chlor: DeconDone s vodou", waitFor(2, function() return fac:GetAttribute("DeconDone") == true end))
		end
	end)

	-- 16. Factory / Prach (ML P.34)
	runSection("FACTORY PRACH", function()
		local ok, fac = loadScenario("Factory", "Prach", "ScenarioFactory")
		check("prach: nacten s DustSilo a ohnisky DustFire", ok and fac ~= nil and fac:FindFirstChild("DustSilo") ~= nil and fac:FindFirstChild("DustFloorFire") ~= nil and fac:FindFirstChild("DustDuctFire") ~= nil and fac:FindFirstChild("DustSiloFire") ~= nil)
		if not fac then return end
		secureCas(CFrame.new(4, 0, 50), true)
		check("prach: CasDone >= 25 m", waitFor(2, function() return fac:GetAttribute("CasDone") == true end))
		local cbtn = fac:FindFirstChild("CentralStopBtn")
		if cbtn then tp(cbtn.Position.X - 3, cbtn.Position.Z) press(cbtn:FindFirstChildOfClass("ProximityPrompt")) end
		check("prach: PowerDone (CENTRAL STOP)", waitFor(2, function() return fac:GetAttribute("PowerDone") == true end))
		local floorFire = fac:FindFirstChild("DustFloorFire")
		if floorFire then
			local from = floorFire.Position + Vector3.new(-6, 2, 0)
			stream:InvokeServer(from, (floorFire.Position - from).Unit, "Compact", 0.5)
			check("prach: kompaktni proud vyvola DUST_EXPLOSION_STREAM", rule("DUST_EXPLOSION_STREAM"))
			local h0 = floorFire:GetAttribute("Heat") or 0
			stream:InvokeServer(from, (floorFire.Position - from).Unit, "Fog", 1.5)
			check("prach: mlha bezpecne srazi teplotu ohniska", (floorFire:GetAttribute("Heat") or 999) < h0, string.format("%.1f -> %.1f", h0, floorFire:GetAttribute("Heat") or 0))
		end
		extinguishAll(fac)
		check("prach: FiresDone po uhaseni vsech 3 ohnisek", waitFor(2, function() return fac:GetAttribute("FiresDone") == true end))
		local silo = fac:FindFirstChild("DustSilo")
		if silo then
			srv:InvokeServer("hold", "Termokamera") task.wait(0.2)
			tp(silo.Position.X - 6, silo.Position.Z)
			check("prach: ThermalDone termokamerou u sila", waitFor(2, function() return fac:GetAttribute("ThermalDone") == true end))
		end
		report("Status", "02")
		report("Survey", "DustFire", false)
		report("Status", "03")
		report("Status", "04")
		check("prach: radio 02 -> Survey -> 03 -> 04 funguje", heard("Reported_02") and heard("Reported_Survey") and heard("Reported_03") and heard("Reported_04"))
	end)

	-- 17. Crash / BezZraneni + RoofBox
	runSection("CRASH BEZ ZRANENI", function()
		local ok, site = loadScenario("Crash", "BezZraneni", "ScenarioCrash")
		check("crash bez zraneni: nacten s autem, stromem a olejem", ok and site ~= nil and site:FindFirstChild("CrashCar") ~= nil and site:FindFirstChild("CrashTree") ~= nil and site:FindFirstChild("OilSpill") ~= nil)
		if not site then return end
		local cas = workspace:FindFirstChild("CAS")
		local roofBox = cas and cas:FindFirstChild("RoofBox")
		check("roofbox: CAS ma stresni bednu s tagem CAS_Shutter", roofBox ~= nil and roofBox:HasTag("CAS_Shutter") and roofBox:GetAttribute("Side") == "RoofBox")
		check("roofbox: Sorbent, Smetak a Nositka jsou v EquipmentCatalog pod RoofBox",
			EquipmentCatalog.Find("Sorbent") ~= nil and EquipmentCatalog.Find("Sorbent").Side == "RoofBox"
			and EquipmentCatalog.Find("Smetak") ~= nil and EquipmentCatalog.Find("Smetak").Side == "RoofBox"
			and EquipmentCatalog.Find("Nositka") ~= nil and EquipmentCatalog.Find("Nositka").Side == "RoofBox")
		secureCas(CFrame.new(6, 0, 12), true)
		srv:InvokeServer("hold", "Kuzel")
		task.wait(0.25)
		for _, spot in ipairs({ { 6, 40 }, { 10, 40 } }) do
			tp(spot[1], spot[2])
			remotes.PlaceEquipment:FireServer("Kuzel", CFrame.new(spot[1], 0, spot[2]))
			task.wait(0.25)
		end
		srv:InvokeServer("hold", nil)
		local traffic = RS:FindFirstChild("Traffic")
		check("crash bez zraneni: RoadDone jen s pravym pruhem a CAS", waitFor(2, function()
			return site:GetAttribute("RoadDone") == true
				and traffic ~= nil
				and traffic:GetAttribute("ClosedMinus") == true
				and traffic:GetAttribute("ClosedPlus") ~= true
		end))
		local steamPart = site:FindFirstChild("RadiatorSteam")
		local carForTemp = site:FindFirstChild("CrashCar")
		local hoodForTemp = carForTemp and carForTemp:FindFirstChild("Hood")
		check("crash bez zraneni: tepelna stopa chladice a kapoty pro termokameru",
			steamPart ~= nil and steamPart:HasTag("ThermalHeatSource") and (steamPart:GetAttribute("SurfaceTemp") or 0) >= 90
			and hoodForTemp ~= nil and (hoodForTemp:GetAttribute("SurfaceTemp") or 0) >= 60)
		local car = site:FindFirstChild("CrashCar")
		if car then
			tp(car:GetPivot().Position.X - 4, car:GetPivot().Position.Z) task.wait(0.5)
			check("crash bez zraneni: SurveyDone", waitFor(2, function() return site:GetAttribute("SurveyDone") == true end))
			set(car, "VehicleChocked", true)
			check("crash bez zraneni: ChockDone", waitFor(2, function() return site:GetAttribute("ChockDone") == true end))
		end
		local batt = site:FindFirstChild("CarBattery12v")
		if batt then set(batt, "Disconnected", true) end
		check("crash bez zraneni: BatteryDone", waitFor(2, function() return site:GetAttribute("BatteryDone") == true end))
		local spill = site:FindFirstChild("OilSpill")
		local spillCore = spill and spill:FindFirstChild("OilSpillCore")
		if spillCore then
			local pr = spillCore:FindFirstChildOfClass("ProximityPrompt")
			srv:InvokeServer("hold", "Sorbent") task.wait(0.2)
			tp(spillCore.Position.X, spillCore.Position.Z + 3.2)
			press(pr)
			check("crash bez zraneni: CoverDone sorbentem", waitFor(2, function() return site:GetAttribute("CoverDone") == true end))
			srv:InvokeServer("hold", "Smetak") task.wait(0.2)
			press(pr)
			check("crash bez zraneni: CleanupDone smetakem", waitFor(2, function() return site:GetAttribute("CleanupDone") == true end))
		end
		check("crash bez zraneni: AllDone", waitFor(2, function() return site:GetAttribute("AllDone") == true end))
		report("Status", "02")
		report("Survey", "Crash", false)
		report("Status", "03")
		check("crash bez zraneni: radio 03 odmitnuto (predava se PČR 59)", not heard("Reported_03"))
	end)

	-- 18. Crash / SeZranenim
	runSection("CRASH SE ZRANENIM", function()
		local ok, site = loadScenario("Crash", "SeZranenim", "ScenarioCrash")
		check("crash se zranenim: nacten s dvermi a zranenym", ok and site ~= nil and site:FindFirstChild("CrashDoor") ~= nil and site:FindFirstChild("Victim") ~= nil)
		if not site then return end
		local car = site:FindFirstChild("CrashCar")
		local hasInterior = car ~= nil and (car:FindFirstChild("Volant") ~= nil or car:FindFirstChild("interior", true) ~= nil)
		check("crash se zranenim: kabina ma interier", hasInterior)
		local hoodPart = car and car:FindFirstChild("Hood")
		local bonnetMain = hoodPart and hoodPart:FindFirstChild("bonnet_dam.004")
		check("crash se zranenim: kapota neni pruhledna", not bonnetMain or bonnetMain.Transparency == 0)
		local victim = site:FindFirstChild("Victim")
		local vyprostit = victim and victim:FindFirstChild("Vyprostit")
		local nest = victim and victim:FindFirstChild("Nest")
		check("crash se zranenim: osoba je uvnitr zaklinena (Nest vypnuty)",
			victim ~= nil and victim:GetAttribute("Trapped") == true and nest ~= nil and not nest.Enabled)
		local door = site:FindFirstChild("CrashDoor")
		local doorPrompt = door and door:FindFirstChildOfClass("ProximityPrompt")
		if doorPrompt then
			srv:InvokeServer("hold", "Halligan") task.wait(0.2)
			tp(door.Position.X - 3, door.Position.Z)
			press(doorPrompt)
			check("crash se zranenim: varovani CRASH_UNSTABILIZED bez klinu", rule("CRASH_UNSTABILIZED"))
			check("crash se zranenim: DoorBreached Halliganem", waitFor(2, function() return site:GetAttribute("DoorBreached") == true end))
			check("crash se zranenim: po vypaceni jde jen Vyprostit (Nest jeste vypnuty)",
				vyprostit ~= nil and vyprostit.Enabled and nest ~= nil and not nest.Enabled)
		end
		if vyprostit and victim then
			srv:InvokeServer("hold", nil) task.wait(0.2)
			tp(victim.Position.X, victim.Position.Z + 3)
			press(vyprostit)
			check("crash se zranenim: osoba vyprostena a lze ji nest/tahnout",
				waitFor(2, function() return site:GetAttribute("Extricated") == true and victim:GetAttribute("Trapped") == false and nest ~= nil and nest.Enabled end))
		end
	end)

	log(string.format("SOUHRN: %d / %d OK (%d FAIL)", passed, passed + failed, failed))
end

task.wait(3)
local ok, err = xpcall(run, debug.traceback)
if not ok then log("FAIL skript", err) end
log("HOTOVO")
