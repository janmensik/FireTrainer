-- Automatický průchod scénáři podle ReplicatedStorage.TestPlan (jen v testovacím sestavení)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local remotes = RS:WaitForChild("Remotes")
local branches = RS:WaitForChild("WaterBranches")
local char = player.Character or player.CharacterAdded:Wait()
local hum = char:WaitForChild("Humanoid")
local hrp = char:WaitForChild("HumanoidRootPart")
local function log(...) print("TEST|", ...) end
local function check(name, ok, info) log(if ok then "OK  " else "FAIL", name, info or "") end
task.wait(4)
local active = workspace:WaitForChild("ActiveScenario")
local cas = workspace:WaitForChild("CAS")
local car = active:WaitForChild("ScenarioCar")
local bp, road = workspace.Baseplate, active:WaitForChild("RoadSurface")
check("vozovka nad terenem", road.Position.Y + road.Size.Y / 2 > bp.Position.Y + bp.Size.Y / 2, `teren {bp.Position.Y + bp.Size.Y / 2}`)
check("spawn mimo CAS", (hrp.Position - Vector3.new(-23, 3, 26)).Magnitude < 8, tostring(hrp.Position))

local function damage() -- poškození od posledního volání
	local d = srv:InvokeServer("damage")
	return math.floor(d * 10 + 0.5) / 10
end
srv:InvokeServer("heal")

local function goto(pos)
	srv:InvokeServer("tp", pos + Vector3.new(0, 3.2, 0))
	task.wait(0.5)
end
local function walk(pos)
	for _ = 1, 4 do
		hum:MoveTo(pos)
		if hum.MoveToFinished:Wait() then break end
		log("INFO chuze se zastavila", hrp.Position, "cil", pos, hum:GetState().Name)
	end
	task.wait(0.3)
end
local visible = {}
local pps = game:GetService("ProximityPromptService")
pps.PromptShown:Connect(function(q) visible[q] = true end)
pps.PromptHidden:Connect(function(q) visible[q] = nil end)
local function press(part)
	local p = part:FindFirstChildOfClass("ProximityPrompt")
	local c = workspace.CurrentCamera
	c.CameraType = Enum.CameraType.Scriptable
	local away = (hrp.Position - part.Position) * Vector3.new(1, 0, 1)
	c.CFrame = CFrame.lookAt(hrp.Position + away.Unit * 6 + Vector3.new(0, 4, 0), part.Position)
	task.wait(0.6)
	local shown = visible[p]
	p:InputHoldBegin() task.wait(p.HoldDuration + 0.25) p:InputHoldEnd() task.wait(0.4)
	if not shown then log("INFO vyzva se nezobrazila:", part.Name) end
	c.CameraType = Enum.CameraType.Custom
end
local function equip(name)
	hum:UnequipTools() task.wait(0.2)
	local t = player.Backpack:FindFirstChild(name)
	if t then hum:EquipTool(t) task.wait(0.3) end
	return t
end
local function socket(id)
	for _, s in game:GetService("CollectionService"):GetTagged("WaterSocket") do
		if s:GetAttribute("SocketId") == id then return s end
	end
end
local function find(suffix)
	for _, s in game:GetService("CollectionService"):GetTagged("WaterSocket") do
		if string.find(s:GetAttribute("SocketId"), suffix) then return s end
	end
end

local function ground(p) return Vector3.new(p.X, 0, p.Z) end
local function testIce()
	check("benzin: jen benzinove dily", car:FindFirstChild("SpillFire") and car:FindFirstChild("Motor") and not car:FindFirstChild("LpgMultivalve") and not car:FindFirstChild("EvBatteryFire") and not car:FindFirstChild("Stridac"))
	goto(ground(cas.WheelChockSpot.Position) + Vector3.new(-3, 0, 0)) press(cas.WheelChockSpot)
	check("kliny", cas:GetAttribute("ChocksPlaced") == true)

	-- Vystroj a tri stavy IDP
	local function stav()
		task.wait(0.6)
		local v = char:FindFirstChild("Vystroj")
		return v and v:GetAttribute("StavIDP"), v
	end
	local s0, v0 = stav()
	check("oblecen hasic bez IDP", s0 == "Bez" and v0:FindFirstChild("Skorepina") and not v0:FindFirstChild("IDP_Lahev"), hum.RigType.Name)
	goto(ground(cas.Locker_PPE.Position) + Vector3.new(-4, 0, 0)) press(cas.Locker_PPE)
	local s1, v1 = stav()
	check("IDP na zadech, maska na prsou", s1 == "NaZadech" and v1:FindFirstChild("IDP_Lahev") and not v1:FindFirstChild("Kukla"))
	local air = player:GetAttribute("ScbaAirBar")
	task.wait(1.5)
	check("bez masky se vzduch nespotrebovava", player:GetAttribute("ScbaAirBar") == air)
	remotes.ToggleScbaMask:FireServer()
	local s2, v2 = stav()
	check("maska nasazena, dycha z IDP", s2 == "Pouziva" and v2:FindFirstChild("Kukla") and v2:FindFirstChild("IDP_Lahev"))
	task.wait(1.5)
	check("s maskou vzduch ubyva", player:GetAttribute("ScbaAirBar") < air, player:GetAttribute("ScbaAirBar"))
	remotes.ToggleScbaMask:FireServer()
	check("maska sejmuta", (stav()) == "NaZadech")
	press(cas.Locker_PPE)
	check("IDP odlozen", (stav()) == "Bez")
	goto(ground(cas.Shutter_Hoses.Position) + Vector3.new(-4, 0, 0)) press(cas.Shutter_Hoses)
	check("hadice ze skrine", player.Backpack:FindFirstChild("HadiceB") and player.Backpack:FindFirstChild("Proudnice"))

	goto(ground(cas.Outlet_B1.Position) + Vector3.new(-1, 0, 4))
	equip("HadiceB") press(cas.Outlet_B1)
	check("hadice B na vytlaku", cas.Outlet_B1:GetAttribute("ConnectedHoseId") ~= "")
	local dp = Vector3.new(-10, 0, 3)
	walk(Vector3.new(-10, 0, 22)) walk(dp)
	equip("Rozdelovac")
	remotes.PlaceEquipment:FireServer("Rozdelovac", CFrame.new(dp + Vector3.new(0, 0, -3)))
	task.wait(0.5)
	local inl = find("_IN$")
	check("rozdelovac polozen", inl ~= nil)
	equip("HadiceB") press(inl)
	check("B do rozdelovace", inl:GetAttribute("ConnectedHoseId") ~= "")
	local outL = find("Distributor_%d+_L$")
	walk(ground(outL.Position) + Vector3.new(-2, 0, -2))
	equip("HadiceC") press(outL)
	check("hadice C na rozdelovaci", outL:GetAttribute("ConnectedHoseId") ~= "")
	walk(Vector3.new(-11, 0, -9))
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	local he = find("HOSE_END")
	check("konec C polozen", he ~= nil)
	local noz = equip("Proudnice") press(he)
	check("proudnice pripojena", noz:GetAttribute("AttachedSocketId") ~= "")
	walk(ground(outL.Position) + Vector3.new(-2, 0, -2)) press(outL)
	check("ventil rozdelovace otevren", outL:GetAttribute("ValveOpen") == true)
	for _, c in { { "MainPower", true }, { "Rpm", 800 }, { "PtoActive", true }, { "VacuumAuto", true }, { "TankValveOpen", true }, { "DischargeB1Open", true }, { "Rpm", 1700 } } do remotes.UpdatePumpControl:FireServer(c[1], c[2]) end
	for _ = 1, 80 do if (branches:GetAttribute("PumpPressureBar") or 0) > 6 then break end task.wait(0.1) end -- zavodnění chvíli trvá
	task.wait(0.5)
	check("cerpadlo tlak", branches:GetAttribute("PumpPressureBar") > 6, `{branches:GetAttribute("PumpPressureBar")} bar`)

	local cam = workspace.CurrentCamera
	local target, bind
	bind = RunService.RenderStepped:Connect(function()
		local h = noz:FindFirstChild("Handle")
		if target and h then
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt(h.Position + Vector3.new(0, 2, 0), target.Position)
		end
	end)
	local function spray(node, pat, limit)
		remotes.UpdateNozzleControl:FireServer("Pattern", pat)
		target = node
		local t0, f0 = os.clock(), node:GetAttribute("Fuel")
		remotes.UpdateNozzleControl:FireServer("Open", true)
		while node:GetAttribute("Active") and os.clock() - t0 < limit do
			task.wait(0.1)
			if limit > 10 and os.clock() - t0 > 8 and node:GetAttribute("Fuel") >= f0 and node:GetAttribute("Heat") > 500 then
				local rc = RaycastParams.new()
				rc.FilterDescendantsInstances = { char, car.EngineFire, car.CabinFire, car.SpillFire }
				local o = noz.Handle.Position
				local h = workspace:Raycast(o, node.Position - o, rc)
				log("INFO proud nezasahuje", node.Name, "z", o, "prekazka", h and h.Instance.Name, h and (h.Position - node.Position).Magnitude)
				break
			end
		end
		local s = string.format("%s: %.1fs palivo %.0f->%.0f teplo %.0f tlak %.1f", pat, os.clock() - t0, f0, node:GetAttribute("Fuel"), node:GetAttribute("Heat"), noz:GetAttribute("EffectivePressure"))
		remotes.UpdateNozzleControl:FireServer("Open", false) task.wait(0.3)
		target = nil
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		return not node:GetAttribute("Active"), s
	end
	walk(Vector3.new(-6, 0, -18.5))
	local d = (he.Position - hrp.Position).Magnitude
	check("hadice jde s proudnici", d < 8, string.format("konec hadice %.1f studu od hasice", d))
	local ok, s = spray(car.EngineFire, "Compact", 6)
	check("zavrena kapota chrani motor", not ok and car.EngineFire:GetAttribute("Fuel") > 99, s)
	hum:UnequipTools()
	goto(ground(car.Hood.Position) + Vector3.new(-5, 0, 0)) press(car.Hood)
	check("kapota bez Halliganu nejde otevrit", car.Hood:GetAttribute("IsOpen") ~= true)
	if car.Hood:GetAttribute("IsOpen") ~= true then
		goto(ground(cas.Shutter_Tech.Position) + Vector3.new(4, 0, 0)) press(cas.Shutter_Tech)
		check("Halligan z rolety", equip("Halligan") ~= nil)
		goto(ground(car.Hood.Position) + Vector3.new(-5, 0, 0)) press(car.Hood)
	end
	check("kapota otevrena", car.Hood:GetAttribute("IsOpen") == true)
	goto(Vector3.new(-9, 0, -14))
	equip("Proudnice") task.wait(0.6)
	check("vzdalena proudnice se odpoji nebo zustane u konce", noz:GetAttribute("AttachedSocketId") == "" or (he.Position - hrp.Position).Magnitude < 8)
	if noz:GetAttribute("AttachedSocketId") == "" then
		log("INFO proudnice odpojena, pripojuji znovu")
		local e2 = find("HOSE_END") walk(ground(e2.Position) + Vector3.new(-1, 0, 0)) press(e2)
	end
	walk(Vector3.new(-6, 0, -18.5))
	ok, s = spray(car.EngineFire, "Compact", 120) check("motor uhasen", ok, s)
	walk(Vector3.new(-4.2, 0, -18.8))
	ok, s = spray(car.CabinFire, "Fog", 120) check("kabina uhasena", ok, s)
	ok, s = spray(car.SpillFire, "Fog", 120) check("palivo uhaseno mlhou", ok, s)
	walk(Vector3.new(-9, 0, -72)) task.wait(0.5)
	check("hadice C konci na 20 m (56 studs)", (he.Position - outL.Position).Magnitude < 57, string.format("%.1f studu", (he.Position - outL.Position).Magnitude))
	bind:Disconnect() cam.CameraType = Enum.CameraType.Custom
	task.wait(12)
	local re = false
	for _, n in { car.EngineFire, car.CabinFire, car.SpillFire } do re = re or n:GetAttribute("Active") end
	check("ohen se nevratil", not re)
	log("INFO nadrz", math.floor(branches:GetAttribute("TankLevelLiters")))
end

local cam = workspace.CurrentCamera
local noz, target
RunService.RenderStepped:Connect(function()
	local h = noz and noz:FindFirstChild("Handle")
	if target and h then
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(h.Position + Vector3.new(0, 2, 0), target.Position)
	end
end)
local function open(node, pat)
	remotes.UpdateNozzleControl:FireServer("Pattern", pat)
	target = node
	remotes.UpdateNozzleControl:FireServer("Open", true)
end
local function close()
	remotes.UpdateNozzleControl:FireServer("Open", false)
	task.wait(0.3)
	target = nil
	cam.CameraType = Enum.CameraType.Custom
end
local function waitFor(limit, fn)
	local t0 = os.clock()
	while os.clock() - t0 < limit do
		if fn() then return true, os.clock() - t0 end
		task.wait(0.1)
	end
	return false, limit
end
local function set(inst, name, v) srv:InvokeServer("set", inst, name, v) end
local function load(id, var)
	hum:UnequipTools()
	remotes.SelectScenario:FireServer(id, var)
	task.wait(2)
	active = workspace:WaitForChild("ActiveScenario")
	cas = workspace:WaitForChild("CAS")
	car = active:FindFirstChild("ScenarioCar")
end
-- Voda až k proudnici; rozdělovač a konec vedení C podle scénáře
local function water(dp, ends)
	goto(ground(cas.WheelChockSpot.Position) + (ground(cas.WheelChockSpot.Position) - ground(cas:GetPivot().Position)).Unit * 3)
	press(cas.WheelChockSpot)
	for _, t in { "HadiceB", "HadiceC", "Rozdelovac", "Proudnice", "Halligan", "PPV", "Termokamera" } do remotes.EquipGear:FireServer(t) end
	task.wait(0.5)
	local b1 = cas.Outlet_B1
	local out = (ground(b1.Position) - ground(cas:GetPivot().Position)).Unit
	goto(ground(b1.Position) + out * 3) equip("HadiceB") press(b1)
	goto(dp + Vector3.new(0, 0, 3.5)) equip("Rozdelovac")
	remotes.PlaceEquipment:FireServer("Rozdelovac", CFrame.new(dp)) task.wait(0.5)
	local inl, outL = find("_IN$"), find("Distributor_%d+_L$")
	equip("HadiceB") press(inl)
	goto(ground(outL.Position) + Vector3.new(-2, 0, -2)) equip("HadiceC") press(outL)
	for n, e in ends do
		if n > 1 then
			goto(ground(find("HOSE_END").Position) + Vector3.new(-1.5, 0, 0))
			equip("HadiceC") press(find("HOSE_END"))
			check("vedeni prodlouzeno dalsi hadici", find("HOSE_END") == nil)
		end
		goto(e) task.wait(0.4)
		remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	end
	local he = find("HOSE_END")
	goto(ground(he.Position) + Vector3.new(-1.5, 0, 0))
	noz = equip("Proudnice") press(he)
	remotes.SocketAction:FireServer(outL:GetAttribute("SocketId"), "ToggleValve") task.wait(0.3)
	if not outL:GetAttribute("ValveOpen") then
		goto(ground(outL.Position) + Vector3.new(-2, 0, -2)) press(outL) goto(ground(he.Position) + Vector3.new(-1.5, 0, 0)) press(he)
	end
	for _, c in { { "MainPower", true }, { "Rpm", 800 }, { "PtoActive", true }, { "VacuumAuto", true }, { "TankValveOpen", true }, { "DischargeB1Open", true }, { "Rpm", 1700 } } do remotes.UpdatePumpControl:FireServer(c[1], c[2]) end
	for _ = 1, 80 do if (branches:GetAttribute("PumpPressureBar") or 0) > 6 then break end task.wait(0.1) end -- zavodnění chvíli trvá
	task.wait(0.6)
	check("voda na proudnici", outL:GetAttribute("ValveOpen") and noz:GetAttribute("EffectivePressure") > 5, string.format("%.1f bar", noz:GetAttribute("EffectivePressure")))
	return he
end

local function reattach()
	local e = find("HOSE_END")
	goto(ground(e.Position) + Vector3.new(-1.5, 0, 0)) equip("Proudnice") task.wait(0.5)
	if noz:GetAttribute("AttachedSocketId") == "" then press(e) end
end

local function mask(on)
	if player:GetAttribute("HasSCBA") ~= true then remotes.EquipGear:FireServer("SCBA") task.wait(0.4) end
	if (player:GetAttribute("ScbaMaskOn") == true) ~= on then remotes.ToggleScbaMask:FireServer() task.wait(0.6) end
end

local function testLpg()
	load("Car", "LPG")
	check("LPG: jen dily LPG", car:FindFirstChild("LpgMultivalve") and not car:FindFirstChild("SpillFire") and not car:FindFirstChild("EvBatteryFire") and not car:FindFirstChild("ChargingPost"))
	local tank, node = car.LpgMultivalve, car.LpgTankFire
	water(Vector3.new(-10, 0, 0), { Vector3.new(-9, 0, -16) })
	local t1 = tank:GetAttribute("SurfaceTemp") task.wait(5)
	local rate = (tank:GetAttribute("SurfaceTemp") - t1) / 5
	check("nadrz se ohriva", rate > 0.2 and rate < 0.6, string.format("%.2f C/s, ted %.0f C", rate, tank:GetAttribute("SurfaceTemp")))
	walk(Vector3.new(-6, 0, -18.5))
	set(tank, "SurfaceTemp", 100) task.wait(0.8)
	check("pojistny ventil otevren", tank:GetAttribute("ReliefOpen") == true and tank.ReliefJet.JetFlame.Enabled)
	local at = hrp.Position
	damage() task.wait(2) local side = damage()
	goto(Vector3.new(4, 0, -13.5)) damage() task.wait(2) local jet = damage()
	check("vysleh zrani za autem, ne z boku", jet > 25 and side < 5, `za autem {jet}, z boku {side}`)
	goto(at - Vector3.new(0, 3.2, 0)) equip("Proudnice") task.wait(0.5)
	reattach() walk(Vector3.new(-6, 0, -18.5))
	open(tank, "Fog")
	local ok, t = waitFor(40, function() return not tank:GetAttribute("ReliefOpen") end)
	check("mlha nadrz ochladi, ventil se zavre", ok, string.format("%.1f s, %.0f C", t, tank:GetAttribute("SurfaceTemp")))
	check("mlha plamen plynu nezhasi", node:GetAttribute("Active") == true)
	open(node, "Compact")
	ok, t = waitFor(30, function() return not node:GetAttribute("Active") end)
	check("kompaktni proud plamen srazi", ok, string.format("%.1f s", t)) close()
	check("tvori se vybusny oblak", (waitFor(6, function() return tank:GetAttribute("GasCloud") > 0.2 end)))
	set(car.CabinFire, "Heat", 520) set(car.CabinFire, "Fuel", 85) set(car.CabinFire, "Active", true)
	damage()
	ok, t = waitFor(25, function() return node:GetAttribute("Active") end)
	check("oblak od pozaru vybuchl", ok, string.format("%.1f s, poskozeni %.0f", t, damage()))
	hum:UnequipTools()
	set(tank, "SurfaceTemp", 190) goto(Vector3.new(-0.3, 0, -19.2)) press(tank)
	check("roztaveny ventil nejde zavrit", car:GetAttribute("GasValveClosed") ~= true)
	set(tank, "SurfaceTemp", 60) task.wait(0.4) damage()
	equip("Proudnice") task.wait(0.4)
	reattach() walk(Vector3.new(-0.3, 0, -19.2))
	open(tank, "Shield") task.wait(0.8) target = nil task.wait(0.1) damage() press(tank) local shielded = damage()
	check("ventil uzavren pod vodni clonou", car:GetAttribute("GasValveClosed") == true and shielded < 25, `poskozeni {shielded}, prutok {noz:GetAttribute("EffectiveFlow")}, od ventilu {math.floor((hrp.Position - tank.Position).Magnitude * 10) / 10}`)
	close()
	ok, t = waitFor(15, function() return not node:GetAttribute("Active") end)
	check("po uzavreni plyn dohori", ok, string.format("%.1f s", t))
	walk(Vector3.new(-4.2, 0, -18.8)) open(car.CabinFire, "Fog")
	ok, t = waitFor(60, function() return not car.CabinFire:GetAttribute("Active") end) close()
	check("kabina uhasena", ok, string.format("%.1f s", t))
	-- Roztržení nádrže bez chlazení
	load("Car", "LPG") tank = car.LpgMultivalve
	goto(Vector3.new(4, 0, -4)) damage() set(tank, "SurfaceTemp", 225) task.wait(1)
	local near = damage()
	check("nechlazena nadrz se roztrhne", car:GetAttribute("TankRuptured") == true and near > 35, `poskozeni v 15 studech {near}`)
	load("Car", "LPG") tank = car.LpgMultivalve
	goto(Vector3.new(4, 0, 22)) damage() set(tank, "SurfaceTemp", 225) task.wait(1)
	check("v bezpecne vzdalenosti bez zraneni", damage() < 1)
end

local function testEv()
	load("Car", "EV")
	check("EV: jen elektricke dily", car:FindFirstChild("EvBatteryFire") and car:FindFirstChild("Stridac") and not car:FindFirstChild("EngineFire") and not car:FindFirstChild("SpillFire") and not car:FindFirstChild("Motor") and not car:FindFirstChild("LpgMultivalve") and not car:FindFirstChild("Vyfuk"))
	local bat = car.EvBatteryFire
	water(Vector3.new(-10, 0, 0), { Vector3.new(-9, 0, -16) })
	walk(Vector3.new(-6.5, 0, -22))
	mask(false) damage() task.wait(2) local toxic = damage()
	mask(true)
	damage() task.wait(2) local masked = damage()
	check("toxicky kour jen bez masky", toxic > masked + 3, `bez masky {toxic}, s maskou {masked}`)
	open(bat, "Fog") task.wait(2) local shock = damage() close()
	check("haseni pripojeneho vozidla dava sok", shock > 20, `poskozeni {shock}`)
	hum:UnequipTools()
	goto(Vector3.new(9.5, 0, -17.5)) press(car.ChargingPlug)
	check("konektor je pri nabijeni zamceny", car:GetAttribute("EvPluggedIn") == true)
	press(car.ChargerStop) check("stanice vypnuta", car:GetAttribute("EvChargerOn") == false)
	press(car.ChargingPlug) check("kabel odpojen", car:GetAttribute("EvPluggedIn") == false)
	goto(Vector3.new(-1, 0, -28.5)) press(car.HvDisconnect)
	check("odpojovac HV pod zavrenou kapotou neni pristupny", car:GetAttribute("EvHvDisabled") ~= true)
	equip("Halligan") press(car.Hood) hum:UnequipTools() task.wait(0.3) press(car.HvDisconnect)
	check("HV cast odpojena po otevreni kapoty", car:GetAttribute("EvHvDisabled") == true)
	reattach()
	walk(Vector3.new(-6.5, 0, -22))
	damage() open(bat, "Fog")
	local ok, t = waitFor(150, function() return bat:GetAttribute("Heat") < 110 end)
	check("po odpojeni haseni bez soku", damage() / t < 10, "")
	close()
	check("baterie ochlazena na 110", ok, string.format("%.1f s", t))
	ok, t = waitFor(30, function() return bat:GetAttribute("Active") end)
	check("nedochlazena baterie znovu vzplane", ok, string.format("%.1f s", t))
	open(bat, "Fog") ok, t = waitFor(150, function() return bat:GetAttribute("Heat") < 50 end) close()
	check("baterie pod 60", ok, string.format("%.1f s", t))
	ok, t = waitFor(40, function() return car:GetAttribute("BatteryStable") end)
	check("baterie stabilni po sledovani", ok and not bat:GetAttribute("Active"), string.format("%.1f s, %.0f C", t, bat:GetAttribute("Heat")))
	mask(false) remotes.EquipGear:FireServer("SCBA") -- IDP zpět do skříně
end

local function testGarage()
	load("Garage", "Standard")
	local g = active.ScenarioGarage
	local zone, door, win = g.CompartmentZone, g.MainDoor, g.BackWindow
	-- 1. otevření z osy vrat
	goto(Vector3.new(20, 0, -13)) damage() press(door) task.wait(2.2)
	local front = damage()
	check("backdraft pri otevreni v ose zrani", zone:GetAttribute("BackdraftHappened") == true and front > 40, `poskozeni {front}`)
	-- 2. otevření ze strany
	load("Garage", "Standard") g = active.ScenarioGarage zone, door, win = g.CompartmentZone, g.MainDoor, g.BackWindow
	goto(Vector3.new(26, 0, -15.2)) damage() press(door) task.wait(2.2)
	local aside = damage()
	check("backdraft mimo osu nezrani", zone:GetAttribute("BackdraftHappened") == true and aside < 2, `poskozeni {aside}`)
	-- 3. nejdřív odvětrat oknem
	load("Garage", "Standard") g = active.ScenarioGarage zone, door, win = g.CompartmentZone, g.MainDoor, g.BackWindow
	remotes.ConfirmCasStaging:FireServer(CFrame.new(4, 0, 12) * CFrame.Angles(0, math.pi, 0)) task.wait(1)
	cas = workspace.CAS
	remotes.EquipGear:FireServer("Halligan") task.wait(0.3)
	goto(Vector3.new(24, 0, -41)) press(win)
	check("okno bez Halliganu nejde", win:GetAttribute("IsOpen") ~= true)
	equip("Halligan") press(win)
	check("okno prorazeno", win:GetAttribute("IsOpen") == true)
	local ok, t = waitFor(70, function() return zone:GetAttribute("BackdraftRisk") < 0.3 end)
	check("odvetrani snizilo riziko", ok, string.format("%.0f s", t))
	hum:UnequipTools() goto(Vector3.new(26, 0, -15.2)) press(door) task.wait(2.2)
	check("po odvetrani bez backdraftu", door:GetAttribute("IsOpen") == true and not zone:GetAttribute("BackdraftHappened"))
	local he = water(Vector3.new(12, 0, -6), { Vector3.new(19, 0, -14), Vector3.new(20, 0, -20) })
	mask(true)
	walk(Vector3.new(20.5, 0, -22.5)) damage() task.wait(2)
	log("INFO v garazi s maskou, poskozeni za 2 s", damage(), "kour", zone:GetAttribute("SmokeDensity"))
	for n, from in { GarageCarFire = Vector3.new(20.5, 0, -22.5), TireRackFire = Vector3.new(22.5, 0, -26) } do
		walk(from)
		open(g[n], "Fog")
		ok, t = waitFor(120, function() return not g[n]:GetAttribute("Active") end) close()
		check(n .. " uhasen", ok, string.format("%.1f s, palivo %.0f, poskozeni %.0f", t, g[n]:GetAttribute("Fuel"), damage()))
	end
	hum:UnequipTools()
	walk(Vector3.new(18, 0, -30)) press(g.Victim)
	check("osoba nalozena", g.Victim:FindFirstChild("CarryWeld") ~= nil and hum.WalkSpeed < 12)
	walk(Vector3.new(20, 0, -25)) walk(Vector3.new(20, 0, -9))
	check("osoba vynesena ven", g.Victim:GetAttribute("Rescued") == true and g.Victim.Position.Z > -16 and hum.WalkSpeed >= 16, tostring(g.Victim.Position))
	local s0 = zone:GetAttribute("SmokeDensity")
	goto(Vector3.new(20, 0, -10)) equip("PPV") remotes.PlaceEquipment:FireServer("PPV", CFrame.new(20, 0, -14)) task.wait(0.8)
	press(active.PlacedPPV.PrimaryPart)
	ok, t = waitFor(20, function() return zone:GetAttribute("SmokeDensity") < 0.05 end)
	check("PPV vycistil garaz", ok, string.format("kour %.2f -> %.2f za %.1f s", s0, zone:GetAttribute("SmokeDensity"), t))
end

-- Hadice po 20 m, prodloužení další hadicí, zvednutí konce
local hoseList = {}
remotes.HoseSync.OnClientEvent:Connect(function(l) hoseList = l end)
local M = 2.8 -- studs na metr
local function testHoses()
	load("Car", "ICE")
	for _, t in { "HadiceB", "HadiceC", "Rozdelovac", "Proudnice" } do remotes.EquipGear:FireServer(t) end
	task.wait(0.5)
	local b1 = cas.Outlet_B1
	goto(ground(b1.Position) + Vector3.new(0, 0, 3)) equip("HadiceB") press(b1)
	check("vyzva u spojky", b1:FindFirstChildOfClass("ProximityPrompt").ActionText ~= "Připojit / Ventil", b1:FindFirstChildOfClass("ProximityPrompt").ActionText)
	walk(Vector3.new(-3, 0, 60)) walk(Vector3.new(-3, 0, 95))
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	local e = find("HOSE_END")
	local d = ((e.Position - b1.Position) * Vector3.new(1, 0, 1)).Magnitude / M
	check("jedna hadice B konci na 20 m", d <= 20.05 and d > 18.5, string.format("%.1f m, vedeni %d", d, hoseList[1].Sections))
	goto(ground(e.Position) + Vector3.new(-1.5, 0, 0)) equip("HadiceC") press(e)
	check("hadici C na B pripojit nejde", find("HOSE_END") == e)
	equip("HadiceB") press(e)
	check("dalsi hadice B pripojena", hoseList[1].Sections == 2 and find("HOSE_END") == nil)
	walk(Vector3.new(-3, 0, 125)) walk(Vector3.new(-3, 0, 150))
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	e = find("HOSE_END")
	d = ((e.Position - b1.Position) * Vector3.new(1, 0, 1)).Magnitude / M
	check("dve hadice konci na 40 m", d <= 40.05 and d > 37, string.format("%.1f m, spojka v %.1f m", d, hoseList[1].Joints[1] / M))
	hum:UnequipTools() goto(ground(e.Position) + Vector3.new(-1.5, 0, 0)) press(e)
	check("konec jde znovu zvednout", hoseList[1].CarrierUserId == player.UserId)
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.4)
end

local function testTraffic()
	load("Car", "ICE")
	set(RS.Traffic, "Enabled", true)
	local T = RS.Traffic
	local function carIn(dir, from, to)
		for _, c in T:GetChildren() do
			local s = c:GetAttribute("Z") * dir
			if c:GetAttribute("Dir") == dir and s > from and s < to then return c end
		end
	end
	hum:UnequipTools() goto(Vector3.new(-23, 0, -60))
	local ok, t = waitFor(75, function() return carIn(1, -200, -100) end)
	check("auta jezdi", ok, string.format("prvni za %.0f s", t))
	local c = carIn(1, -200, -100)
	check("rychlost bez majaku", c and c:GetAttribute("V") > 30, c and c:GetAttribute("V"))
	waitFor(20, function() return c:GetAttribute("Z") > -85 end)
	damage()
	srv:InvokeServer("tp", Vector3.new(-10.9, 3.2, c:GetAttribute("Z") + 11)) task.wait(1)
	check("nahle vstoupeni pred auto = srazka", damage() > 20 and math.abs(hrp.Position.X) > 13, tostring(hrp.Position))
	-- Hasič stojí v pruhu dost daleko: auto zastaví
	goto(Vector3.new(-10.9, 0, -30)) damage()
	ok = waitFor(60, function() local q = carIn(1, -60, -30) return q and q:GetAttribute("V") < 0.5 end)
	check("ridic pred hasicem zastavi", ok and damage() < 1)
	goto(Vector3.new(-17, 0, -30))
	ok = waitFor(15, function() local q = carIn(1, -60, 20) return q and q:GetAttribute("V") > 5 end)
	check("po uvolneni jede dal", ok)
	-- Majáky zpomalí
	goto(ground(cas.WheelChockSpot.Position) + Vector3.new(-3, 0, 0)) press(cas.WheelChockSpot)
	goto(Vector3.new(-23, 0, -45)) task.wait(3)
	local fast = false
	for _, q in T:GetChildren() do fast = fast or q:GetAttribute("V") > 21 end
	check("majaky provoz zpomali", not fast)
	for _, n in { "Kuzel", "Paska" } do remotes.EquipGear:FireServer(n) end task.wait(0.4)
	goto(Vector3.new(-17, 0, -60)) equip("Kuzel")
	remotes.PlaceEquipment:FireServer("Kuzel", CFrame.new(-7, 0, -60)) task.wait(0.4)
	check("jeden kuzel nestaci", T:GetAttribute("ClosedPlus") == false)
	remotes.PlaceEquipment:FireServer("Kuzel", CFrame.new(-12.5, 0, -60)) task.wait(0.4)
	check("dva kuzely smer uzavrou", T:GetAttribute("ClosedPlus") == true)
	ok, t = waitFor(90, function() local q = carIn(1, -100, -62) return q and q:GetAttribute("V") < 0.2 end)
	check("auto pred kuzely zastavi", ok, string.format("%.0f s", t))
	waitFor(25, function() local n = 0 for _, q in T:GetChildren() do if q:GetAttribute("Dir") == 1 and q:GetAttribute("V") < 0.2 then n += 1 end end return n > 1 end)
	cam.CameraType = Enum.CameraType.Scriptable cam.CFrame = CFrame.lookAt(Vector3.new(4, 9, -44), Vector3.new(-10, 1, -74))
	log("FOTO kolona") task.wait(8) cam.CameraType = Enum.CameraType.Custom
	-- Druhý směr páskou
	goto(Vector3.new(17, 0, 45)) equip("Paska")
	remotes.PlaceEquipment:FireServer("Paska", CFrame.new(13, 0, 45)) task.wait(0.3)
	remotes.PlaceEquipment:FireServer("Paska", CFrame.new(3, 0, 45)) task.wait(0.4)
	check("paska natazena", active:FindFirstChild("DeployedTape") ~= nil)
	check("paska uzavre druhy smer", T:GetAttribute("ClosedMinus") == true)
	ok = waitFor(60, function() local q = carIn(-1, -100, -47) return q and q:GetAttribute("V") < 0.2 end)
	check("auto pred paskou zastavi", ok)
	cam.CameraType = Enum.CameraType.Scriptable cam.CFrame = CFrame.lookAt(Vector3.new(-6, 7, 36), Vector3.new(9, 2, 52))
	log("FOTO paska") task.wait(8) cam.CameraType = Enum.CameraType.Custom
	hum:UnequipTools()
	for _, q in active:GetChildren() do
		if q.Name == "DeployedCone" and q.PrimaryPart.Position.X < -10 then goto(ground(q.PrimaryPart.Position) + Vector3.new(-3, 0, 0)) press(q.PrimaryPart) break end
	end
	check("kuzel jde sebrat, smer se otevre", T:GetAttribute("ClosedPlus") == false)
	goto(Vector3.new(-23, 0, -60))
	ok = waitFor(15, function() local q = carIn(1, -100, -30) return q and q:GetAttribute("V") > 3 end)
	check("kolona se rozjede", ok)
	set(T, "Enabled", false)
end

local function photos()
	load("Car", "ICE")
	for _, t in { "HadiceB", "HadiceC", "Rozdelovac", "Proudnice" } do remotes.EquipGear:FireServer(t) end
	task.wait(0.5)
	local dp = Vector3.new(-20, 0, 20)
	goto(dp + Vector3.new(0, 0, 5)) equip("Rozdelovac") task.wait(0.5)
	cam.CameraType = Enum.CameraType.Scriptable
	local h = char.Rozdelovac.Handle.Position
	cam.CFrame = CFrame.lookAt(h + Vector3.new(1.5, 1.6, -3), h) log("FOTO v ruce") task.wait(7)
	remotes.PlaceEquipment:FireServer("Rozdelovac", CFrame.new(dp)) task.wait(0.5)
	cam.CFrame = CFrame.lookAt(dp + Vector3.new(1.9, 2.4, -2.6), dp + Vector3.new(0, 0.35, 0)) log("FOTO rozdelovac zepredu") task.wait(8)
	local outL = find("Distributor_%d+_L$")
	local inl = find("_IN$")
	goto(ground(cas.Outlet_B1.Position) + Vector3.new(0, 0, 3)) equip("HadiceB") press(cas.Outlet_B1)
	walk(Vector3.new(-8, 0, 30)) walk(dp + Vector3.new(0, 0, 4)) press(inl)
	goto(dp + Vector3.new(-3, 0, -2)) equip("HadiceC") press(outL)
	walk(dp + Vector3.new(-1, 0, -34)) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.4)
	press(find("HOSE_END")) walk(dp + Vector3.new(4, 0, -60)) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.4)
	hum:UnequipTools() goto(dp + Vector3.new(-3, 0, -2)) press(outL)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(dp + Vector3.new(-2.2, 3, 3.4), dp + Vector3.new(0, 0.3, 0)) log("FOTO rozdelovac s hadicemi") task.wait(8)
	cam.CFrame = CFrame.lookAt(dp + Vector3.new(3, 3, -29), dp + Vector3.new(-1, 0, -34)) log("FOTO spojka") task.wait(8)
	cam.CFrame = CFrame.lookAt(dp + Vector3.new(-16, 16, 18), dp + Vector3.new(4, 0, -10)) log("FOTO vedeni") task.wait(8)
	cam.CameraType = Enum.CameraType.Custom
end

-- Po zahájení z úvodního menu dostane hráč novou postavu
local function refreshCharacter()
	char = player.Character or player.CharacterAdded:Wait()
	hum, hrp = char:WaitForChild("Humanoid"), char:WaitForChild("HumanoidRootPart")
	srv:InvokeServer("heal")
end

local function testMenu()
	local state, roles = RS:WaitForChild("SimulationState"), RS:WaitForChild("RoleAssignments")
	local menu = player.PlayerGui:WaitForChild("StartMenuGui")
	check("menu je po pripojeni otevrene", menu.Enabled and state:GetAttribute("Phase") == "Lobby")
	local function backpack() return game:GetService("StarterGui"):GetCoreGuiEnabled(Enum.CoreGuiType.Backpack) end
	check("lista vybaveni nezakryva menu", not backpack())
	check("role se neprideluje sama", player:GetAttribute("Role") == nil)
	log("FOTO uvodni menu") task.wait(6)
	remotes.SelectRole:FireServer("VZ") task.wait(0.4)
	check("funkce velitele", roles:GetAttribute("VZ") == player.Name)
	remotes.LobbyAction:FireServer("LeaveRole") task.wait(0.4)
	check("funkci jde uvolnit", player:GetAttribute("Role") == nil and roles:GetAttribute("VZ") == "")
	remotes.LobbyAction:FireServer("Pick", "House", "Standard") task.wait(0.4)
	local old = char
	remotes.LobbyAction:FireServer("Start")
	check("start vytvori novou postavu", waitFor(10, function() return player.Character ~= nil and player.Character ~= old end))
	refreshCharacter() task.wait(1.5)
	active = workspace:WaitForChild("ActiveScenario")
	check("zasah bezi v dome", state:GetAttribute("Phase") == "Running" and active:FindFirstChild("ScenarioHouse") ~= nil)
	check("menu se zavrelo", not menu.Enabled)
	check("lista vybaveni se vratila", backpack())
	check("role doplnena pri startu", player:GetAttribute("Role") ~= nil, player:GetAttribute("Role"))
	check("nastup u mista prijezdu", (hrp.Position - Vector3.new(-23, 3, 26)).Magnitude < 9, tostring(hrp.Position))
end

local function testHouse()
	load("House", "Standard")
	local h = active.ScenarioHouse
	local origin = h.FloorGround.CFrame
	local function at(x, z, y) -- místní souřadnice domu, výška podlahy pod hráčem
		local p = origin:PointToWorldSpace(Vector3.new(x, 0, z))
		return Vector3.new(p.X, y or 0, p.Z)
	end
	local GROUND, UPPER = 0.4, 9.6
	local panel = player.PlayerGui.ObjectiveGui:FindFirstChildOfClass("Frame")
	check("panel ukolu je videt", waitFor(2, function() return panel.Visible end))

	-- Obhlídka ze čtyř stran a vypnutí energií
	for _, p in { at(-7, 19), at(-20, 0), at(4, -18), at(20, 0) } do goto(p) task.wait(0.4) end
	check("obhlidka domu", h:GetAttribute("SurveyDone") == true, h:GetAttribute("SurveySeen"))
	goto(at(-19, 5)) press(h.GasBox)
	goto(at(19, 4)) press(h.PowerBox) task.wait(0.4)
	check("plyn a elektrina vypnute", h:GetAttribute("EnergyDone") == true)

	-- Žebřík k oknu ložnice: výstup po vlastních a vstup oknem
	remotes.EquipGear:FireServer("Halligan") remotes.EquipGear:FireServer("Zebrik") task.wait(0.4)
	mask(true)
	goto(at(9, 20)) equip("Zebrik")
	remotes.PlaceEquipment:FireServer("Zebrik", CFrame.new(at(9, 15))) task.wait(0.8)
	local ladder = h:FindFirstChild("PlacedLadder")
	check("zebrik postaven", ladder ~= nil)
	log("FOTO zebrik") task.wait(4)
	equip("Halligan")
	local top = 0
	hum:MoveTo(at(9, 11))
	waitFor(7, function() top = math.max(top, hrp.Position.Y) return hrp.Position.Y > 10.5 end)
	check("vystup po zebriku", waitFor(1.5, function() return h:GetAttribute("LadderDone") == true end), string.format("nejvys %.1f", top))
	press(h.WindowBedFront)
	check("okno loznice prorazeno", h.WindowBedFront:GetAttribute("IsOpen") == true)
	hum:MoveTo(at(9, 6))
	local inside = waitFor(6, function() return origin:PointToObjectSpace(hrp.Position).Z < 9 and hrp.Position.Y > 11 end)
	check("vstup oknem do patra", inside, tostring(origin:PointToObjectSpace(hrp.Position)))

	-- Osoba z patra po schodech ven
	goto(at(-1, 13.5)) equip("Halligan") press(h.HouseDoor)
	check("dvere vypaceny", h.HouseDoor:GetAttribute("IsOpen") == true)
	hum:UnequipTools()
	walk(at(-1, 8)) walk(at(1.95, 5.5)) walk(at(1.95, -8))
	check("vystup po schodech", hrp.Position.Y > UPPER + 1, tostring(origin:PointToObjectSpace(hrp.Position)))
	check("vstup do domu", h:GetAttribute("EntryDone") == true)
	walk(at(-1.8, -8.5)) walk(at(-1.8, 6)) walk(at(6.5, 6)) walk(at(7.6, 4.5)) press(h.Victim)
	check("osoba nalozena", h.Victim:FindFirstChild("CarryWeld") ~= nil)
	walk(at(6.5, 6)) walk(at(-1.8, 6)) walk(at(-1.8, -8.5)) walk(at(1.95, -8)) walk(at(1.95, 5.5)) walk(at(-1, 8)) walk(at(-1, 24))
	check("osoba vynesena z domu", waitFor(2, function() return h:GetAttribute("RescueDone") == true end), tostring(h.Victim.Position))

	-- Hašení: přízemí ode dveří, pak patro
	remotes.ConfirmCasStaging:FireServer(CFrame.new(4, 0, 12) * CFrame.Angles(0, math.pi, 0)) task.wait(1)
	cas = workspace.CAS
	water(Vector3.new(12, 0, -10), { at(-1, 16), at(-1, 8, GROUND) })
	local spots = {
		{ "KitchenFire", { at(-1, 4, GROUND), at(-5.5, 4, GROUND) } },
		{ "SofaFire", { at(-1, 4, GROUND), at(-1, 7, GROUND), at(6, 7, GROUND), at(8, 1.5, GROUND) } }, -- mlha dostříkne 10 studs
		{ "ChildRoomFire", { at(-1, 7, GROUND), at(1.95, 5.5, GROUND), at(1.95, -8, UPPER), at(-1.8, -8.5, UPPER), at(-1.8, 6, UPPER), at(-5.5, 6, UPPER) } },
	}
	for _, spot in spots do
		for _, p in spot[2] do walk(p) end
		damage() open(h[spot[1]], "Fog")
		local ok, t = waitFor(120, function() return not h[spot[1]]:GetAttribute("Active") end) close()
		check(spot[1] .. " uhasen", ok, string.format("%.1f s, poskozeni %.0f", t, damage()))
	end
	check("vsechna ohniska uhasena", waitFor(3, function() return h:GetAttribute("FiresDone") == true end), h:GetAttribute("FiresLeft"))
	check("zasah splnen", h:GetAttribute("AllDone") == true)
end

local ALL = {
	MENU = testMenu, DUM = testHouse,
	FOTO = photos, HADICE = testHoses, PROVOZ = testTraffic, GARAZ = testGarage, LPG = testLpg, EV = testEv,
	BENZIN = function() load("Car", "ICE") testIce() end,
}
set(RS:WaitForChild("Traffic"), "Enabled", false)
for _, name in string.split(RS:WaitForChild("TestPlan").Value, " ") do
	local t = { name, ALL[name] }
	log("== " .. t[1])
	noz = nil
	local ok, err = xpcall(t[2], debug.traceback)
	if not ok then log("FAIL skript", err) end
	target = nil
	cam.CameraType = Enum.CameraType.Custom
end
log("HOTOVO")
