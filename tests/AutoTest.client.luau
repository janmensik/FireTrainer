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
	p = part:FindFirstChild("Pripojit") or p -- nabídka připojení má přednost před výzvou spojky
	local shown = visible[p]
	p:InputHoldBegin() task.wait(p.HoldDuration + 0.25) p:InputHoldEnd() task.wait(0.4)
	if not shown then log("INFO vyzva se nezobrazila:", part.Name) end
	c.CameraType = Enum.CameraType.Custom
end
local function handOver(victim)
	srv:InvokeServer("service", "Ambulance")
	local bed = workspace.ActiveScenario:WaitForChild("Ambulance"):WaitForChild("Nositka")
	press(bed)
	check("osoba lezi na nositkach", (victim.Position - bed.Position).Magnitude < 1.5 and not victim:FindFirstChild("CarryWeld"))
	log("FOTO predani") task.wait(6)
end
-- Hasič nese jen jednu věc: co drží, vrátí se do CAS; proudnice na hadici zůstane ležet i s ní
local function empty()
	local cur = char:FindFirstChildOfClass("Tool")
	if not cur or (cur.Name == "Proudnice" and cur:GetAttribute("AttachedSocketId") ~= "") then
		remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	end
	srv:InvokeServer("hold", nil) task.wait(0.2)
end
local function equip(name)
	local cur = char:FindFirstChild(name)
	if cur then return cur end
	empty()
	local laid = name == "Proudnice" and game:GetService("CollectionService"):GetTagged("LaidNozzle")[1]
	if laid then
		srv:InvokeServer("tp", laid:GetPivot().Position + Vector3.new(-1.5, 3.2, 0)) task.wait(0.5)
		remotes.SocketAction:FireServer(laid:GetAttribute("AttachedSocketId"), "PickUpNozzle")
	else
		srv:InvokeServer("hold", name)
	end
	task.wait(0.5)
	return char:FindFirstChild(name)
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
	check("roleta otevre prehled", player.PlayerGui:FindFirstChild("CasLockerGui") ~= nil and not player.Backpack:FindFirstChild("HadiceB"))
	-- Hasič nese jen jednu věc: další kus dostane, až když předchozí vrátí
	local function carried(t) return char:FindFirstChild(t) or player.Backpack:FindFirstChild(t) end
	remotes.CasLocker:FireServer("Take", "HadiceB") task.wait(0.5)
	remotes.CasLocker:FireServer("Take", "HadiceC") task.wait(0.5)
	check("hadice ze skrine, druha vec uz ne", carried("HadiceB") ~= nil and carried("HadiceC") == nil)
	remotes.CasLocker:FireServer("Return", "HadiceB") task.wait(0.5)
	remotes.CasLocker:FireServer("Take", "HadiceC") task.wait(0.5)
	check("po vraceni jde vzit hadice C", carried("HadiceB") == nil and carried("HadiceC") ~= nil)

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
		local steam = false
		remotes.UpdateNozzleControl:FireServer("Open", true)
		while node:GetAttribute("Active") and os.clock() - t0 < limit do
			task.wait(0.1)
			local para = node:FindFirstChild("VodniPara")
			steam = steam or (para ~= nil and para.Enabled)
			if limit > 10 and os.clock() - t0 > 8 and node:GetAttribute("Fuel") >= f0 and node:GetAttribute("Heat") > 500 then
				local rc = RaycastParams.new()
				rc.FilterDescendantsInstances = { char, car.EngineFire, car.CabinFire, car.SpillFire }
				local o = noz.Handle.Position
				local h = workspace:Raycast(o, node.Position - o, rc)
				log("INFO proud nezasahuje", node.Name, "z", o, "prekazka", h and h.Instance.Name, h and (h.Position - node.Position).Magnitude)
				break
			end
		end
		local s = string.format("%s: %.1fs palivo %.0f->%.0f teplo %.0f tlak %.1f para %s", pat, os.clock() - t0, f0, node:GetAttribute("Fuel"), node:GetAttribute("Heat"), noz:GetAttribute("EffectivePressure"), if steam then "ano" else "NE")
		remotes.UpdateNozzleControl:FireServer("Open", false) task.wait(0.3)
		target = nil
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		return not node:GetAttribute("Active"), s
	end
	walk(Vector3.new(-6, 0, -18.5))
	local function count(id)
		local n = 0
		for _, e in RS.IncidentLog:GetChildren() do if string.find(e.Name, "_" .. id .. "$") then n += 1 end end
		return n
	end
	local function wearMask(on)
		if player:GetAttribute("HasSCBA") ~= true then remotes.EquipGear:FireServer("SCBA") task.wait(0.5) end
		if (player:GetAttribute("ScbaMaskOn") == true) ~= on then remotes.ToggleScbaMask:FireServer() task.wait(0.6) end
	end
	wearMask(true) srv:InvokeServer("damage") task.wait(3)
	local withMask = srv:InvokeServer("damage")
	wearMask(false) local smoke0 = count("FIRE_NO_SCBA") srv:InvokeServer("damage") task.wait(3)
	local noMask = srv:InvokeServer("damage")
	check("benzin bez masky je chyba a zranuje", noMask > withMask + 5 and count("FIRE_NO_SCBA") > 0, `bez masky {noMask}, s maskou {withMask}`)
	wearMask(true)
	local d = (he.Position - hrp.Position).Magnitude
	check("hadice jde s proudnici", d < 8, string.format("konec hadice %.1f studu od hasice", d))
	local ok, s = spray(car.EngineFire, "Compact", 6)
	check("zavrena kapota chrani motor", not ok and car.EngineFire:GetAttribute("Fuel") > 99, s)
	empty()
	goto(ground(car.Hood.Position) + Vector3.new(-5, 0, 0)) press(car.Hood)
	check("kapota bez Halliganu nejde otevrit", car.Hood:GetAttribute("IsOpen") ~= true)
	if car.Hood:GetAttribute("IsOpen") ~= true then
		goto(ground(cas.Shutter_Tech.Position) + Vector3.new(4, 0, 0)) press(cas.Shutter_Tech)
		remotes.CasLocker:FireServer("Take", "Halligan") task.wait(0.3)
		check("Halligan z rolety", equip("Halligan") ~= nil)
		goto(ground(car.Hood.Position) + Vector3.new(-5, 0, 0)) press(car.Hood)
	end
	check("kapota otevrena", car.Hood:GetAttribute("IsOpen") == true)
	goto(Vector3.new(-9, 0, -14))
	noz = equip("Proudnice") task.wait(0.6) -- položená a zvednutá proudnice je nový objekt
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
	empty()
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
	local function act(sock, action) remotes.SocketAction:FireServer(sock:GetAttribute("SocketId"), action) task.wait(0.5) end
	local b1 = cas.Outlet_B1
	local out = (ground(b1.Position) - ground(cas:GetPivot().Position)).Unit
	-- Každá cesta s jednou věcí: hadice B, rozdělovač k jejímu konci, hadice C, proudnice
	goto(ground(b1.Position) + out * 3) equip("HadiceB") act(b1, "AttachHose")
	goto(dp + Vector3.new(0, 0, 4)) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	equip("Rozdelovac")
	remotes.PlaceEquipment:FireServer("Rozdelovac", CFrame.new(dp)) task.wait(0.6)
	local inl, outL = find("_IN$"), find("Distributor_%d+_L$")
	if inl:GetAttribute("ConnectedHoseId") == "" then act(find("HOSE_END"), "PickUpEnd") act(inl, "AttachHose") end
	check("hadice B na vstupu rozdelovace", inl:GetAttribute("ConnectedHoseId") ~= "")
	goto(ground(outL.Position) + Vector3.new(-2, 0, -2)) equip("HadiceC") act(outL, "AttachHose")
	for n, e in ends do
		if n > 1 then
			goto(ground(find("HOSE_END").Position) + Vector3.new(-1.5, 0, 0))
			equip("HadiceC") act(find("HOSE_END"), "AttachHose")
			check("vedeni prodlouzeno dalsi hadici", find("HOSE_END") == nil)
		end
		goto(e) task.wait(0.4)
		remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	end
	goto(ground(outL.Position) + Vector3.new(-2, 0, -2)) act(outL, "ToggleValve")
	local he = find("HOSE_END")
	goto(ground(he.Position) + Vector3.new(-1.5, 0, 0))
	noz = equip("Proudnice") act(he, "AttachNozzle")
	for _, c in { { "MainPower", true }, { "Rpm", 800 }, { "PtoActive", true }, { "VacuumAuto", true }, { "TankValveOpen", true }, { "DischargeB1Open", true }, { "Rpm", 1700 } } do remotes.UpdatePumpControl:FireServer(c[1], c[2]) end
	for _ = 1, 80 do if (branches:GetAttribute("PumpPressureBar") or 0) > 6 then break end task.wait(0.1) end -- zavodnění chvíli trvá
	task.wait(0.6)
	check("voda na proudnici", outL:GetAttribute("ValveOpen") and noz:GetAttribute("EffectivePressure") > 5, string.format("%.1f bar", noz:GetAttribute("EffectivePressure")))
	return he
end

-- Kolikrát instruktor zapsal pravidlo do deníku od posledního načtení scénáře
local function rules(id)
	local n = 0
	for _, e in RS.IncidentLog:GetChildren() do if string.find(e.Name, "_" .. id .. "$") then n += 1 end end
	return n
end

-- Zvednutá proudnice je nový objekt, míření kamery proto potřebuje nový odkaz
local function reattach()
	local e = find("HOSE_END")
	goto(ground(e.Position) + Vector3.new(-1.5, 0, 0)) noz = equip("Proudnice") task.wait(0.5)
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
	if player:GetAttribute("HasSCBA") == true then remotes.EquipGear:FireServer("SCBA") task.wait(0.5) end -- nová láhev
	walk(Vector3.new(-6, 0, -18.5))
	mask(true) damage() task.wait(3) local masked = damage()
	mask(false) damage() task.wait(3) local bare = damage()
	check("LPG bez masky je chyba a zranuje", bare > masked + 5 and rules("FIRE_NO_SCBA") > 0, `bez masky {bare}, s maskou {masked}, zaznamu {rules("FIRE_NO_SCBA")}`)
	-- I z větší vzdálenosti, než kam sahá kouř
	goto(Vector3.new(-13, 0, -16)) reattach() damage() task.wait(2) local idle = damage()
	open(car.CabinFire, "Compact") task.wait(3) local far = damage() close()
	check("haseni bez masky zranuje i z dalky", far > idle + 3, `hasi {far}, stoji {idle}, od auta {math.floor((hrp.Position - car.CabinFire.Position).Magnitude)}`)
	mask(true) walk(Vector3.new(-6, 0, -18.5))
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
	check("krok chlazeni nadrze splneny", (waitFor(2, function() return car:GetAttribute("TankDone") == true end)))
	check("mlha plamen plynu nezhasi", node:GetAttribute("Active") == true)
	open(node, "Compact")
	ok, t = waitFor(30, function() return not node:GetAttribute("Active") end)
	check("kompaktni proud plamen srazi", ok, string.format("%.1f s", t)) close()
	check("tvori se vybusny oblak", (waitFor(6, function() return tank:GetAttribute("GasCloud") > 0.2 end)))
	set(car.CabinFire, "Heat", 520) set(car.CabinFire, "Fuel", 85) set(car.CabinFire, "Active", true)
	damage()
	ok, t = waitFor(25, function() return node:GetAttribute("Active") end)
	check("oblak od pozaru vybuchl", ok, string.format("%.1f s, poskozeni %.0f", t, damage()))
	empty()
	set(tank, "SurfaceTemp", 190) goto(Vector3.new(-0.3, 0, -19.2)) press(tank)
	check("roztaveny ventil nejde zavrit", car:GetAttribute("GasValveClosed") ~= true)
	set(tank, "SurfaceTemp", 60) task.wait(0.4) damage()
	equip("Proudnice") task.wait(0.4)
	reattach() walk(Vector3.new(-0.3, 0, -19.2))
	open(tank, "Shield") task.wait(0.8) target = nil task.wait(0.1) press(tank)
	check("ventil u horiciho plynu nejde zavrit a je to chyba", car:GetAttribute("GasValveClosed") ~= true and rules("LPG_VALVE_BURNING") > 0)
	close()
	set(tank, "SurfaceTemp", 60) set(tank, "GasLeft", 4)
	ok, t = waitFor(20, function() return car:GetAttribute("GasBurnedOut") == true and not node:GetAttribute("Active") end)
	check("plyn kontrolovane vyhori", ok, string.format("%.1f s", t))
	check("krok vyhoreni plynu splneny", (waitFor(2, function() return car:GetAttribute("GasDone") == true end)))
	check("prazdna nadrz nema vyzvu k zavreni", not tank:FindFirstChildOfClass("ProximityPrompt").Enabled)
	walk(Vector3.new(-4.2, 0, -18.8)) open(car.CabinFire, "Fog")
	ok, t = waitFor(60, function() return not car.CabinFire:GetAttribute("Active") end) close()
	check("kabina uhasena", ok, string.format("%.1f s", t))
	-- Omylem sražený plamen: nehořící únik se zastaví ventilem pod clonou
	load("Car", "LPG") tank, node = car.LpgMultivalve, car.LpgTankFire
	water(Vector3.new(-10, 0, 0), { Vector3.new(-9, 0, -16) })
	mask(true) reattach() walk(Vector3.new(-0.3, 0, -19.2))
	set(tank, "SurfaceTemp", 60)
	set(car.CabinFire, "Fuel", 0) set(car.EngineFire, "Fuel", 0) set(node, "Heat", 20) set(node, "Active", false) task.wait(0.6)
	open(tank, "Shield") task.wait(0.8) target = nil task.wait(0.1) damage() press(tank) local shielded = damage()
	check("nehorici unik: ventil uzavren pod vodni clonou", car:GetAttribute("GasValveClosed") == true and shielded < 25, `poskozeni {shielded}, prutok {noz:GetAttribute("EffectiveFlow")}, od ventilu {math.floor((hrp.Position - tank.Position).Magnitude * 10) / 10}`)
	close()
	check("po uzavreni unik skoncil", (waitFor(5, function() return node:GetAttribute("Leaking") == false end)))
	-- Roztržení nádrže bez chlazení
	load("Car", "LPG") tank = car.LpgMultivalve
	goto(Vector3.new(4, 0, -4)) damage() set(tank, "SurfaceTemp", 225) task.wait(1)
	local near = damage()
	check("nechlazena nadrz se roztrhne", car:GetAttribute("TankRuptured") == true and near > 35, `poskozeni v 15 studech {near}`)
	load("Car", "LPG") tank = car.LpgMultivalve
	goto(Vector3.new(4, 0, 22)) damage() set(tank, "SurfaceTemp", 225) task.wait(1)
	check("v bezpecne vzdalenosti bez zraneni", damage() < 1)
	mask(false) remotes.EquipGear:FireServer("SCBA") -- IDP zpět do skříně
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
	empty()
	goto(Vector3.new(9.5, 0, -17.5)) press(car.ChargingPlug)
	check("konektor je pri nabijeni zamceny", car:GetAttribute("EvPluggedIn") == true)
	press(car.ChargerStop) check("stanice vypnuta", car:GetAttribute("EvChargerOn") == false)
	press(car.ChargingPlug) check("kabel odpojen", car:GetAttribute("EvPluggedIn") == false)
	goto(Vector3.new(-1, 0, -28.5)) press(car.HvDisconnect)
	check("odpojovac HV pod zavrenou kapotou neni pristupny", car:GetAttribute("EvHvDisabled") ~= true)
	equip("Halligan") press(car.Hood) empty() task.wait(0.3) press(car.HvDisconnect)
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
	check("kroky elektromobilu splnene", (waitFor(2, function() return car:GetAttribute("ChargerDone") and car:GetAttribute("HvDone") and car:GetAttribute("BatteryDone") end)))
	mask(false) remotes.EquipGear:FireServer("SCBA") -- IDP zpět do skříně
end

local function testGarage()
	load("Garage", "Standard")
	local g = active.ScenarioGarage
	local zone, door, win = g.CompartmentZone, g.MainDoor, g.BackWindow
	-- 1. otevření z osy vrat
	goto(Vector3.new(20, 0, -13)) damage() press(door) task.wait(2.2)
	local front = damage()
	check("vrata bez zavodneneho proudu: jdou otevrit, ale je to chyba", door:GetAttribute("IsOpen") == true and rules("OPEN_NO_WATER") == 1, rules("OPEN_NO_WATER"))
	check("backdraft pri otevreni v ose zrani", zone:GetAttribute("BackdraftHappened") == true and front > 40, `poskozeni {front}`)
	-- 2. otevření ze strany
	load("Garage", "Standard") g = active.ScenarioGarage zone, door, win = g.CompartmentZone, g.MainDoor, g.BackWindow
	goto(Vector3.new(26, 0, -15.2)) damage() press(door) task.wait(2.2)
	local aside = damage()
	check("backdraft mimo osu nezrani", zone:GetAttribute("BackdraftHappened") == true and aside < 2, `poskozeni {aside}`)
	-- 3. nejdřív odvětrat oknem
	load("Garage", "Standard") g = active.ScenarioGarage zone, door, win = g.CompartmentZone, g.MainDoor, g.BackWindow
	srv:InvokeServer("stage", CFrame.new(4, 0, 12) * CFrame.Angles(0, math.pi, 0)) task.wait(1)
	cas = workspace.CAS
	goto(Vector3.new(24, 0, -41)) press(win)
	check("okno bez Halliganu nejde", win:GetAttribute("IsOpen") ~= true)
	equip("Halligan") press(win)
	check("okno prorazeno", win:GetAttribute("IsOpen") == true)
	local ok, t = waitFor(70, function() return zone:GetAttribute("BackdraftRisk") < 0.3 end)
	check("odvetrani snizilo riziko", ok, string.format("%.0f s", t))
	empty() goto(Vector3.new(26, 0, -15.2)) press(door) task.wait(2.2)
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
	empty()
	walk(Vector3.new(18, 0, -30)) press(g.Victim)
	check("osoba nalozena", g.Victim:FindFirstChild("CarryWeld") ~= nil and hum.WalkSpeed < 12)
	walk(Vector3.new(20, 0, -25)) walk(Vector3.new(20, 0, -9))
	check("venku ji hasic nese dal", g.Victim:GetAttribute("OutOfDanger") == true and g.Victim:GetAttribute("Rescued") ~= true and g.Victim:FindFirstChild("CarryWeld") ~= nil)
	walk(Vector3.new(26, 0, 12)) handOver(g.Victim)
	check("osoba predana zachrance", g.Victim:GetAttribute("Rescued") == true and hum.WalkSpeed >= 16, tostring(g.Victim.Position))
	check("po ventilaci bez vody byla otevreni zapsana jako chyba", rules("OPEN_NO_WATER") == 1, rules("OPEN_NO_WATER"))
	local s0 = zone:GetAttribute("SmokeDensity")
	goto(Vector3.new(20, 0, -10)) equip("PPV") remotes.PlaceEquipment:FireServer("PPV", CFrame.new(20, 0, -14)) task.wait(0.8)
	press(active.PlacedPPV.PrimaryPart)
	ok, t = waitFor(20, function() return zone:GetAttribute("SmokeDensity") < 0.05 end)
	check("PPV vycistil garaz", ok, string.format("kour %.2f -> %.2f za %.1f s", s0, zone:GetAttribute("SmokeDensity"), t))
	check("vsechny kroky garaze splnene", (waitFor(3, function() return g:GetAttribute("AllDone") == true end)))
end

-- Vrata se zavodněným proudem připraveným u nich: bez chyby
local function testDoorWater()
	load("Garage", "Standard")
	local g = active.ScenarioGarage
	srv:InvokeServer("stage", CFrame.new(4, 0, 12) * CFrame.Angles(0, math.pi, 0)) task.wait(1)
	cas = workspace.CAS
	mask(true)
	water(Vector3.new(12, 0, -6), { Vector3.new(22, 0, -10) })
	empty() goto(Vector3.new(26, 0, -15.2)) press(g.MainDoor) task.wait(0.5)
	check("vrata se zavodnenym proudem bez chyby", g.MainDoor:GetAttribute("IsOpen") == true and rules("OPEN_NO_WATER") == 0, rules("OPEN_NO_WATER"))
	task.wait(2)
	load("House", "Standard")
	local h = active.ScenarioHouse
	local function at(x, z) local p = h.FloorGround.CFrame:PointToWorldSpace(Vector3.new(x, 0, z)) return Vector3.new(p.X, 0, p.Z) end
	srv:InvokeServer("stage", CFrame.new(4, 0, 12) * CFrame.Angles(0, math.pi, 0)) task.wait(1)
	cas = workspace.CAS
	water(Vector3.new(12, 0, -10), { at(-1, 18) })
	goto(at(-1, 13.5)) equip("Halligan") press(h.HouseDoor)
	check("dvere domu se zavodnenym proudem bez chyby", h.HouseDoor:GetAttribute("IsOpen") == true and rules("OPEN_NO_WATER") == 0, rules("OPEN_NO_WATER"))
	local kitchen = h.KitchenFire
	reattach() walk(at(-1, 8)) walk(at(-1, 4)) walk(at(-5.5, 4))
	open(kitchen, "Fog") task.wait(2)
	local lpm = kitchen:GetAttribute("WaterLpm") or 0
	close()
	check("voda dopada na ohen v kuchyni", lpm > 0, `{lpm} l/min`)
	check("haseni pred zachranou osoby je chyba", rules("HOUSE_RESCUE_FIRST") > 0, `ohen {kitchen:GetAttribute("Heat")}`)
end

-- Hadice po 20 m, prodloužení další hadicí, zvednutí konce
local hoseList = {}
remotes.HoseSync.OnClientEvent:Connect(function(l) hoseList = l end)
local M = 2.8 -- studs na metr
local function testHoses()
	load("Car", "ICE")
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
	empty() goto(ground(e.Position) + Vector3.new(-1.5, 0, 0)) press(e)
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
	empty() goto(Vector3.new(-23, 0, -60))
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
	check("krok uzavreni silnice splneny", (waitFor(2, function() return car:GetAttribute("RoadDone") == true end)), car:GetAttribute("RoadClosed"))
	ok = waitFor(60, function() local q = carIn(-1, -100, -47) return q and q:GetAttribute("V") < 0.2 end)
	check("auto pred paskou zastavi", ok)
	cam.CameraType = Enum.CameraType.Scriptable cam.CFrame = CFrame.lookAt(Vector3.new(-6, 7, 36), Vector3.new(9, 2, 52))
	log("FOTO paska") task.wait(8) cam.CameraType = Enum.CameraType.Custom
	empty()
	for _, q in active:GetChildren() do
		if q.Name == "DeployedCone" and q.PrimaryPart.Position.X < -10 then goto(ground(q.PrimaryPart.Position) + Vector3.new(-3, 0, 0)) press(q.PrimaryPart) end
	end
	check("kuzel jde sebrat, smer se otevre", T:GetAttribute("ClosedPlus") == false)
	task.wait(3)
	check("pred jednim kuzelem auta dal stoji", carIn(1, -100, -62) ~= nil and carIn(1, -58, 0) == nil)
	for _, q in active:GetChildren() do
		if q.Name == "DeployedCone" then goto(ground(q.PrimaryPart.Position) + Vector3.new(0, 0, 3)) press(q.PrimaryPart) end
	end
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
	empty() goto(dp + Vector3.new(-3, 0, -2)) press(outL)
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
	check("lista vybaveni zustava skryta", not backpack())
	check("role doplnena pri startu", player:GetAttribute("Role") ~= nil, player:GetAttribute("Role"))
	check("nastup do kabiny CAS na zacatku silnice", waitFor(4, function() return hum.SeatPart ~= nil and hum.SeatPart.Name == "SedadloRidic" end), tostring(hrp.Position))
	check("CAS je teprve na ceste", state:GetAttribute("CasStaged") == false and workspace.CAS:GetPivot().Position.Z > 400)
	srv:InvokeServer("stage", CFrame.new(-4, 0, 10)) task.wait(1.5)
	check("postaveni CAS testem jizdu preskoci", state:GetAttribute("CasStaged") == true and hum.SeatPart == nil and (hrp.Position - workspace.CAS:GetPivot().Position).Magnitude < 14, tostring(hrp.Position))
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
	local order = {}
	for _, l in panel:GetChildren() do if l:IsA("TextLabel") then table.insert(order, l) end end
	table.sort(order, function(a, b) return a.Position.Y.Offset < b.Position.Y.Offset end)
	check("zachrana osoby je pred hasenim", string.find(order[8].Text, "Záchrana") ~= nil and string.find(order[9].Text, "Hašení") ~= nil, order[8].Text .. " / " .. order[9].Text)
	log("FOTO ukoly") task.wait(4)

	-- Obhlídka ze čtyř stran a vypnutí energií
	for _, p in { at(-7, 19), at(-20, 0), at(4, -18), at(20, 0) } do goto(p) task.wait(0.4) end
	check("obhlidka domu", h:GetAttribute("SurveyDone") == true, h:GetAttribute("SurveySeen"))
	goto(at(-19, 5)) press(h.GasBox)
	goto(at(19, 4)) press(h.PowerBox) task.wait(0.4)
	check("plyn a elektrina vypnute", h:GetAttribute("EnergyDone") == true)

	-- Žebřík k oknu ložnice: výstup po vlastních a vstup oknem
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
	check("dvere bez zavodneneho proudu jsou chyba", rules("OPEN_NO_WATER") == 1, rules("OPEN_NO_WATER"))
	empty()
	walk(at(-1, 8)) walk(at(1.95, 5.5)) walk(at(1.95, -8))
	check("vystup po schodech", hrp.Position.Y > UPPER + 1, tostring(origin:PointToObjectSpace(hrp.Position)))
	check("vstup do domu", h:GetAttribute("EntryDone") == true)
	walk(at(-1.8, -8.5)) walk(at(-1.8, 6)) walk(at(6.5, 6)) walk(at(7.6, 4.5)) press(h.Victim)
	check("osoba nalozena", h.Victim:FindFirstChild("CarryWeld") ~= nil)
	walk(at(6.5, 6)) walk(at(-1.8, 6)) walk(at(-1.8, -8.5)) walk(at(1.95, -8)) walk(at(1.95, 5.5)) walk(at(-1, 8)) walk(at(-1, 24))
	check("osoba vynesena z domu", waitFor(2, function() return h:GetAttribute("VictimOut") == true end) and h:GetAttribute("RescueDone") ~= true)
	walk(Vector3.new(17, 0, -98)) handOver(h.Victim)
	check("osoba predana zachrance", waitFor(2, function() return h:GetAttribute("RescueDone") == true end), tostring(h.Victim.Position))

	-- Hašení: přízemí ode dveří, pak patro
	srv:InvokeServer("stage", CFrame.new(4, 0, 12) * CFrame.Angles(0, math.pi, 0)) task.wait(1)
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
	check("haseni az po zachrane osoby je bez chyby", rules("HOUSE_RESCUE_FIRST") == 0, rules("HOUSE_RESCUE_FIRST"))
	check("bez odvetrani zasah nekonci", h:GetAttribute("AllDone") ~= true and h:GetAttribute("AirDone") ~= true)
	empty() goto(at(0, 20)) equip("PPV") remotes.PlaceEquipment:FireServer("PPV", CFrame.new(at(0, 16))) task.wait(0.8)
	press(active.PlacedPPV.PrimaryPart)
	check("dum odvetrany", waitFor(30, function() return h:GetAttribute("AirDone") == true end), h:GetAttribute("Smoke"))
	check("zasah splnen", waitFor(3, function() return h:GetAttribute("AllDone") == true end))
end

local function testIncident()
	load("Incident", "Standard")
	local site = active.ScenarioIncident
	local o = ground(site.PrimaryPart.Position)
	check("nehoda je na konci silnice", o.Z < -100, tostring(o))
	check("CAS po prijezdu je moc blizko", waitFor(2, function() return site:GetAttribute("CasDistance") > 0 end) and site:GetAttribute("DistanceDone") ~= true, `{site:GetAttribute("CasDistance")} m`)
	cam.CameraType = Enum.CameraType.Scriptable
	for name, view in {
		nehoda = { Vector3.new(-26, 16, 26), Vector3.new(0, 2, -4) },
		zepredu = { Vector3.new(-18, 9, -42), Vector3.new(0, 2, -8) },
		ibc = { Vector3.new(11, 7, 28), Vector3.new(2, 1, 15) },
		okoli = { Vector3.new(-40, 60, 60), Vector3.new(15, 0, -20) },
	} do
		cam.CFrame = CFrame.lookAt(o + view[1], o + view[2]) log("FOTO " .. name) task.wait(6)
	end
	srv:InvokeServer("service", "Ambulance")
	local van = active:WaitForChild("Ambulance"):GetPivot()
	for name, view in {
		zzs_zepredu = { Vector3.new(-13, 7, -17), Vector3.new(0, 3.5, 0) },
		zzs_zezadu = { Vector3.new(9, 7, 20), Vector3.new(0, 3.5, 4) },
		zzs_bok = { Vector3.new(-19, 5, 1), Vector3.new(0, 3.8, 1) },
	} do
		cam.CFrame = CFrame.lookAt(van.Position * Vector3.new(1, 0, 1) + van:VectorToWorldSpace(view[1]), van.Position * Vector3.new(1, 0, 1) + van:VectorToWorldSpace(view[2])) log("FOTO " .. name) task.wait(6)
	end
	cam.CameraType = Enum.CameraType.Custom
	-- Přední část CAS (-Z) od nehody, záď k ní
	srv:InvokeServer("stage", CFrame.new(-4, 0, 175) * CFrame.Angles(0, math.pi, 0)) task.wait(1)
	cas = workspace.CAS
	check("CAS v odstupu, na navetrne strane, zadi k uniku", site:GetAttribute("DistanceDone") and site:GetAttribute("UpwindDone") and site:GetAttribute("RearDone"), `{site:GetAttribute("CasDistance")} m`)
	local function ring(radius, last)
		empty() task.wait(0.3)
		for i = 0, last do
			local a = i / 14 * 2 * math.pi
			local p = o + Vector3.new(math.cos(a), 0, math.sin(a)) * radius
			goto(p + Vector3.new(math.cos(a), 0, math.sin(a)) * 4)
			if i == 0 then equip("Paska") end
			remotes.PlaceEquipment:FireServer("Paska", CFrame.new(p)) task.wait(0.3)
		end
		task.wait(0.5)
	end
	ring(30, 1)
	check("paska blize nez 15 m se nepocita", site:GetAttribute("ZonePercent") == 0)
	ring(46, 13)
	check("neuzavrena paska nestaci", site:GetAttribute("ZoneDone") ~= true and site:GetAttribute("ZonePercent") > 80, site:GetAttribute("ZonePercent"))
	goto(o + Vector3.new(50, 0, 0))
	remotes.PlaceEquipment:FireServer("Paska", CFrame.new(o + Vector3.new(46, 0, 0.5))) task.wait(0.6)
	check("uzavrena paska vytyci zonu", site:GetAttribute("ZoneDone") == true)
	empty()
	-- Řidič
	local driver = site.Victim
	mask(true)
	goto(ground(driver.Position) + Vector3.new(-3, 0, 0)) press(driver)
	check("ridic nalozen", driver:FindFirstChild("CarryWeld") ~= nil)
	goto(ground(driver.Position) + Vector3.new(-3, 0, 0))
	check("uvnitr zony neni v bezpeci", driver:GetAttribute("Rescued") ~= true)
	goto(o + Vector3.new(-52, 0, 0))
	check("ridic vynesen ze zony", waitFor(3, function() return site:GetAttribute("RescueDone") == true end), tostring(driver.Position))
	check("ridic jeste neni predany", site:GetAttribute("DriverDone") ~= true and driver:FindFirstChild("CarryWeld") ~= nil)
	goto(Vector3.new(-28, 0, -16)) handOver(driver)
	check("ridic predan", waitFor(2, function() return site:GetAttribute("DriverDone") == true end), tostring(driver.Position))
	-- Okolí
	goto(ground(site.HomeDoor.Position) + Vector3.new(-4, 0, 0)) press(site.HomeDoor)
	goto(ground(site.Battery.Position) + Vector3.new(-3, 0, 0)) press(site.Battery)
	goto(ground(site.Drain.Position) + Vector3.new(3, 0, 0)) press(site.Drain)
	check("vpust bez ucpavky nejde", site:GetAttribute("AroundCount") == 2, site:GetAttribute("AroundCount"))
	equip("Ucpavka") press(site.Drain)
	check("okoli ochranene", site:GetAttribute("AroundDone") == true)
	check("vstup do zony s maskou", site:GetAttribute("MaskDone") == true)
	mask(false)
	-- Dekontaminační stanoviště
	equip("Dekontaminace")
	local w = active:GetAttribute("WindDirection")
	goto(o - w * 34) remotes.PlaceEquipment:FireServer("Dekontaminace", CFrame.new(o - w * 30)) task.wait(0.4)
	check("stanoviste v zone nejde", site:GetAttribute("DeconBuilt") ~= true)
	goto(o + w * 58) remotes.PlaceEquipment:FireServer("Dekontaminace", CFrame.new(o + w * 54)) task.wait(0.4)
	check("stanoviste po vetru nejde", site:GetAttribute("DeconBuilt") ~= true)
	goto(o - w * 62) remotes.PlaceEquipment:FireServer("Dekontaminace", CFrame.new(o - w * 54)) task.wait(0.6)
	check("stanoviste na hranici zony", site:GetAttribute("DeconBuilt") == true)
	check("bez oplachu neni hotovo", site:GetAttribute("DeconDone") ~= true and site:GetAttribute("DeconLeft") == 1)
	empty()
	local dp = site.DeconStation.Vana
	cam.CameraType = Enum.CameraType.Scriptable cam.CFrame = CFrame.lookAt(dp.Position + dp.CFrame:VectorToWorldSpace(Vector3.new(12, 8, 11)), dp.Position + Vector3.new(0, 2.5, 0))
	log("FOTO dekontaminace") task.wait(8) cam.CameraType = Enum.CameraType.Custom
	goto(ground(dp.Position) + dp.CFrame:VectorToWorldSpace(Vector3.new(0, 0, 1.5))) press(dp)
	check("oplach", waitFor(2, function() return site:GetAttribute("DeconDone") == true end), site:GetAttribute("DeconLeft"))
	-- Vítr a předání (čeká se na skutečný čas scénáře)
	local before = active:GetAttribute("WindDirection")
	check("vitr se stocil", waitFor(300, function() return site:GetAttribute("WindShifted") == true end) and before:Dot(active:GetAttribute("WindDirection")) < 0.5)
	check("CAS zustala na navetrne strane", site:GetAttribute("UpwindDone") == true)
	goto(ground(site.WindPole.Position) + Vector3.new(-3, 0, 0)) press(site.WindPole)
	check("vitr zkontrolovany", site:GetAttribute("WindDone") == true)
	remotes.RadioAction:FireServer("Call", "Hazmat")
	check("predurcena jednotka prijela", waitFor(400, function() return site:GetAttribute("UnitHere") == true end))
	local unit = site.SpecialUnit.PrimaryPart
	local gap = unit.Position - cas.PrimaryPart.Position
	check("jednotka stoji za prvni CAS", gap.Z > 24 and gap.Z < 36 and math.abs(gap.X) < 2, tostring(gap))
	cam.CameraType = Enum.CameraType.Scriptable cam.CFrame = CFrame.lookAt(unit.Position + Vector3.new(-26, 12, -34), unit.Position + Vector3.new(0, 2, -12))
	log("FOTO jednotka") task.wait(8) cam.CameraType = Enum.CameraType.Custom
	goto(ground(unit.Position) + Vector3.new(-6, 0, 0)) press(unit)
	check("bez uzavrene silnice misto neprevezmou", site:GetAttribute("AllDone") ~= true)
	set(RS.Traffic, "Enabled", true)
	equip("Kuzel")
	-- Mezi CAS a zónou, jak je to pro hráče nejbližší
	for _, spot in { { -17, -10, -190 }, { -17, -4, -190 }, { 17, 10, -40 }, { 17, 4, -40 } } do
		goto(Vector3.new(spot[1], 0, spot[3]))
		remotes.PlaceEquipment:FireServer("Kuzel", CFrame.new(spot[2], 0, spot[3])) task.wait(0.4)
	end
	empty()
	check("silnice uzavrena v obou smerech", waitFor(3, function() return site:GetAttribute("RoadDone") == true end), site:GetAttribute("RoadClosed"))
	goto(ground(unit.Position) + Vector3.new(-6, 0, 0)) press(unit)
	check("bez trojite ochrany misto neprevezmou", site:GetAttribute("AllDone") ~= true)
	for _, n in { "CoverVoda", "CoverPrasek", "CoverCO2" } do set(site, n, true) end
	check("trojita ochrana", waitFor(2, function() return site:GetAttribute("CoverDone") == true end)) press(unit)
	check("misto predane", site:GetAttribute("AllDone") == true)
	-- Auta před kužely opravdu zastaví a nikdo neprojede
	local through = false
	local stopped = {}
	waitFor(100, function()
		for _, q in RS.Traffic:GetChildren() do
			local z, dir = q:GetAttribute("Z"), q:GetAttribute("Dir")
			if dir == -1 and z < -42 or dir == 1 and z > -188 then through = true end
			if q:GetAttribute("V") < 0.2 then stopped[dir] = true end
		end
		return stopped[1] and stopped[-1]
	end)
	check("auta v obou smerech stoji pred kuzely", stopped[1] and stopped[-1] and not through)
	cam.CameraType = Enum.CameraType.Scriptable cam.CFrame = CFrame.lookAt(Vector3.new(-6, 8, -52), Vector3.new(9, 1, -28))
	log("FOTO kuzely") task.wait(8) cam.CameraType = Enum.CameraType.Custom
	-- Páska bez omezení počtu i délky
	goto(Vector3.new(-40, 0, 60)) equip("Paska")
	remotes.PlaceEquipment:FireServer("Paska", CFrame.new(-40, 0, 64)) task.wait(0.3)
	goto(Vector3.new(-40, 0, 180))
	remotes.PlaceEquipment:FireServer("Paska", CFrame.new(-40, 0, 184)) task.wait(0.4)
	for i = 1, 45 do remotes.PlaceEquipment:FireServer("Paska", CFrame.new(-40 - (i % 9) * 1.8, 0, 184 - math.floor(i / 9) * 2)) task.wait(0.05) end
	task.wait(0.6)
	check("paska a sloupky bez omezeni", #game:GetService("CollectionService"):GetTagged("SafetyPerimeter") > 60, #game:GetService("CollectionService"):GetTagged("SafetyPerimeter"))
	empty()
	set(RS.Traffic, "Enabled", false)
end

-- Přehled kroků vlevo u aut a garáže. Ohně a nádrže nastavuje test přímo, postup vodou ověřují testy scénářů
local function testSteps()
	local panel = player.PlayerGui.ObjectiveGui:FindFirstChildOfClass("Frame")
	local function lines()
		local list = {}
		for _, l in panel:GetChildren() do if l:IsA("TextLabel") and l.Visible then table.insert(list, l) end end
		table.sort(list, function(a, b) return a.Position.Y.Offset < b.Position.Y.Offset end)
		return list
	end
	local function title(name, text, count)
		local ok = waitFor(3, function() return panel.Visible and lines()[1].Text == text and #lines() == count + 1 end)
		check(name .. ": prehled kroku", ok, `{lines()[1].Text}, kroku {#lines() - 1}`)
		for i, l in lines() do if i > 1 then check(name .. ": text se vejde", l.TextBounds.X <= l.AbsoluteSize.X, `{l.Text} ({math.floor(l.TextBounds.X)} px)`) end end
		log("FOTO kroky " .. name) task.wait(3)
	end
	-- Pořadí řádků podle postupu a souvislé číslování
	local function order(name, words)
		local ok, bad = true, ""
		for i, l in lines() do
			if i > 1 and not (string.find(l.Text, `  {i - 1}. `, 1, true) and string.find(l.Text, words[i - 1], 1, true)) then ok = false bad ..= l.Text .. " / " end
		end
		check(name .. ": poradi kroku", ok, bad)
	end
	local function done(m, step, limit) return (waitFor(limit or 2, function() return m:GetAttribute(step) == true end)) end
	local function finished(name, m)
		check(name .. ": zasah splnen", done(m, "AllDone", 4) and waitFor(2, function() return lines()[1].Text == "ZÁSAH SPLNĚN" end), lines()[1].Text)
		local green = true
		for i, l in lines() do if i > 1 and string.find(l.Text, "✓", 1, true) ~= 1 then green = false log("INFO nesplneno", l.Text) end end
		check(name .. ": vsechny kroky odskrtnute", green)
	end
	local function burnOut(m) for _, n in m:GetChildren() do if n:HasTag("FireNode") then set(n, "Fuel", 0) set(n, "Heat", 25) set(n, "Active", false) end end end
	local function closeRoad(name)
		check(name .. ": silnice jeste neni uzavrena", car:GetAttribute("RoadDone") ~= true)
		set(RS.Traffic, "ClosedPlus", true)
		if name ~= "EV" then set(RS.Traffic, "ClosedMinus", true) end
		check(name .. ": silnice uzavrena", done(car, "RoadDone"))
	end
	-- Hasicí přístroje ověřuje plán PRISTROJE, tady se jen označí jako přinesené
	local function cover() set(car, "CoverPrasek", true) set(car, "CoverCO2", true) end
	local function survey(name)
		goto(Vector3.new(-9, 0, -24)) task.wait(0.5)
		check(name .. ": pruzkum z jednoho boku nestaci", car:GetAttribute("SurveyLeft") == true and car:GetAttribute("SurveyDone") ~= true)
		goto(Vector3.new(18, 0, -24))
		check(name .. ": pruzkum z obou boku", done(car, "SurveyDone"))
	end
	local function maskOn(name)
		mask(false) goto(Vector3.new(-9, 0, -20)) task.wait(0.6)
		check(name .. ": bez masky krok neplati", car:GetAttribute("MaskDone") ~= true)
		mask(true)
		check(name .. ": maska u auta", done(car, "MaskDone"))
	end

	-- Každý scénář začíná daleko od auta a bez masky, ať se kroky nesplní hned
	local function start(id, var) mask(false) goto(Vector3.new(-23, 0, 26)) load(id, var) end

	if RS.SimulationState:GetAttribute("Phase") == "Lobby" then check("za uvodnim menu prehled neni", not panel.Visible) end
	-- Benzin: skutečné vedení a zajištění CAS
	start("Car", "ICE") title("BENZIN", "POŽÁR AUTA: BENZIN", 8)
	order("BENZIN", { "CAS", "Silnice", "maskou IDP", "Průzkum", "Proud", "Trojitá", "kapotu", "Hašení" })
	check("BENZIN: nezajistena CAS krok neplni", car:GetAttribute("CasDone") ~= true, car:GetAttribute("CasDistance"))
	survey("BENZIN") closeRoad("BENZIN")
	check("BENZIN: bez vody krok neplati", car:GetAttribute("WaterDone") ~= true)
	water(Vector3.new(-10, 0, 0), { Vector3.new(-9, 0, -16) })
	check("BENZIN: CAS zajistena", done(car, "CasDone"))
	check("BENZIN: proud pod tlakem", done(car, "WaterDone"))
	check("BENZIN: bez pristroju trojita ochrana neplati", car:GetAttribute("CoverVoda") == true and car:GetAttribute("CoverDone") ~= true) cover()
	maskOn("BENZIN")
	set(car.Hood, "IsOpen", true) burnOut(car) finished("BENZIN", car)
	set(RS.Traffic, "ClosedPlus", false) task.wait(0.6)
	check("BENZIN: po splneni uz se nic neodskrtava", car:GetAttribute("RoadDone") == true)

	-- LPG: nádrž, hořící a nehořící plyn
	start("Car", "LPG") title("LPG", "POŽÁR AUTA: LPG", 10)
	order("LPG", { "CAS", "Silnice", "maskou IDP", "Průzkum", "Proud", "Trojitá", "Nádrž", "Plyn", "kapotu", "Hašení" })
	local tank, flame = car.LpgMultivalve, car.LpgTankFire
	check("LPG: nechlazena nadrz krok neplni", car:GetAttribute("TankDone") ~= true)
	set(flame, "Active", false) task.wait(0.8)
	check("LPG: srazeny plamen, prehled vyzve k zavreni ventilu", string.find(lines()[9].Text, "zavřít ventil") ~= nil, lines()[9].Text)
	set(flame, "Heat", 600) set(flame, "Active", true)
	survey("LPG") closeRoad("LPG") maskOn("LPG") cover()
	set(cas, "ChocksPlaced", true) set(cas, "HandbrakeSet", true) set(cas, "BeaconsOn", true)
	set(car, "WaterDone", true) set(car, "TankSprayed", true) set(car.Hood, "IsOpen", true)
	check("LPG: ochlazena nadrz", done(car, "TankDone"))
	set(tank, "SurfaceTemp", 90) task.wait(0.8)
	check("LPG: znovu ohrata nadrz krok zrusi", car:GetAttribute("TankDone") ~= true)
	set(tank, "SurfaceTemp", 60) set(tank, "GasLeft", 1)
	check("LPG: plyn vyhorel", done(car, "GasDone", 10))
	burnOut(car) finished("LPG", car)

	-- Elektromobil: jezdí se jen jedním směrem, končí se sledováním baterie
	start("Car", "EV") title("EV", "POŽÁR AUTA: ELEKTROMOBIL", 10)
	order("EV", { "CAS", "Silnice", "maskou IDP", "Průzkum", "Proud", "Trojitá", "nabíjecí", "HV", "Hašení", "Baterii" })
	survey("EV") closeRoad("EV") maskOn("EV") cover()
	set(cas, "ChocksPlaced", true) set(cas, "HandbrakeSet", true) set(cas, "BeaconsOn", true) set(car, "WaterDone", true)
	set(car, "EvChargerOn", false) task.wait(0.6)
	check("EV: vypnuta stanice nestaci, chybi kabel", car:GetAttribute("ChargerDone") ~= true)
	set(car, "EvPluggedIn", false) set(car, "EvHvDisabled", true)
	check("EV: stanice a HV cast", done(car, "ChargerDone") and done(car, "HvDone"))
	burnOut(car) task.wait(2)
	check("EV: baterie se jeste sleduje", car:GetAttribute("BatteryDone") ~= true and string.find(lines()[11].Text, "Sledovat") ~= nil, lines()[11].Text)
	check("EV: baterie stabilni", done(car, "BatteryDone", 40)) finished("EV", car)
	mask(false) remotes.EquipGear:FireServer("SCBA") task.wait(0.5) goto(Vector3.new(-23, 0, 26))
	-- Garáž: průzkum zvenku od vrat i zezadu. Celý průchod ověřuje plán GARAZ
	load("Garage", "Standard") title("GARAZ", "POŽÁR V GARÁŽI", 9)
	local g = active.ScenarioGarage
	order("GARAZ", { "CAS", "Průzkum", "Proud", "Odvod kouře", "Otevřít vrata", "maskou IDP", "Záchrana", "Hašení", "Odvětrání" })
	check("GARAZ: pruzkum na zacatku chybi", g:GetAttribute("SurveySeen") == 0, g:GetAttribute("SurveySeen"))
	goto(Vector3.new(26, 0, -12)) task.wait(0.5)
	check("GARAZ: pohled na vrata nestaci", g:GetAttribute("SurveyFront") == true and g:GetAttribute("SurveyDone") ~= true)
	goto(Vector3.new(24, 0, -43))
	check("GARAZ: pruzkum z obou stran", done(g, "SurveyDone"))

	-- Dům: tři nové kroky, bez nich zásah nekončí. Celý průchod ověřuje plán DUM
	goto(Vector3.new(-23, 0, 26)) load("House", "Standard") title("DUM", "POŽÁR RODINNÉHO DOMU", 9)
	local h = active.ScenarioHouse
	order("DUM", { "CAS", "Obhlídka", "Elektřina", "Žebříkem", "Proud", "maskou IDP", "Záchrana", "Hašení", "Odvětrání" })
	for _, a in { "SurveyDone", "EnergyDone", "LadderDone", "EntryDone", "RescueDone" } do set(h, a, true) end
	set(h, "GasOn", false) burnOut(h)
	check("DUM: ohniska uhasena", done(h, "FiresDone", 4))
	check("DUM: zakoureny dum neni hotovy", h:GetAttribute("AirDone") ~= true and h:GetAttribute("AllDone") ~= true, h:GetAttribute("Smoke"))
	set(h.ZoneGround, "SmokeDensity", 0) task.wait(0.6)
	check("DUM: kour v patre jeste vadi", h:GetAttribute("AirDone") ~= true, h:GetAttribute("Smoke"))
	set(h.ZoneUpper, "SmokeDensity", 0)
	check("DUM: odvetrano", done(h, "AirDone"))
	check("DUM: bez CAS a proudu zasah nekonci", h:GetAttribute("AllDone") ~= true)
	set(cas, "ChocksPlaced", true) set(cas, "HandbrakeSet", true) set(cas, "BeaconsOn", true)
	check("DUM: CAS zajistena", done(h, "CasDone"), h:GetAttribute("CasDistance"))
	set(h, "WaterDone", true) finished("DUM", h)

	-- Únik látky: příprava před vstupem do zóny. Celý průchod ověřuje plán UNIK
	mask(false) load("Incident", "Standard") title("UNIK", "ÚNIK NEBEZPEČNÉ LÁTKY", 14)
	local site = active.ScenarioIncident
	order("UNIK", { "100 m", "návětrné", "zádí", "Silnice", "Zóna", "Dekontaminace", "Trojitá", "maskou IDP", "vynesený", "předaný", "akumulátor", "větru", "Oplach", "Před" })
	local o = ground(site.PrimaryPart.Position)
	goto(o + Vector3.new(-12, 0, 0)) task.wait(0.6)
	check("UNIK: vstup bez masky krok neplni", site:GetAttribute("MaskDone") ~= true and site:GetAttribute("DeconLeft") == 1)
	mask(true)
	check("UNIK: v zone s maskou", done(site, "MaskDone"))
	mask(false) goto(Vector3.new(-23, 0, 26))
end

local ALL = {
	KROKY = testSteps,
	UNIK = testIncident, MENU = testMenu, DUM = testHouse,
	DVERE = testDoorWater, FOTO = photos, HADICE = testHoses, PROVOZ = testTraffic, GARAZ = testGarage, LPG = testLpg, EV = testEv,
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
