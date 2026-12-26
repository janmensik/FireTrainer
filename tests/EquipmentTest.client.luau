-- Test vybavení: panel čerpadla, okno rozdělovače a modely (osoba, Halligan, proudnice).
-- Plán je v ReplicatedStorage.TestPlan, jen v testovacím sestavení equipment.project.json
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local remotes = RS:WaitForChild("Remotes")
local branches = RS:WaitForChild("WaterBranches")
local char = player.Character or player.CharacterAdded:Wait()
local hum = char:WaitForChild("Humanoid")
local hrp = char:WaitForChild("HumanoidRootPart")
local cam = workspace.CurrentCamera
local PHOTO = 7 -- s na snímek obrazovky
local function log(...) print("TEST|", ...) end
local function check(name, ok, info) log(if ok then "OK  " else "FAIL", name, info or "") end
task.wait(4)

local active, cas
local function ground(p) return Vector3.new(p.X, 0, p.Z) end
-- Po úmrtí má hráč novou postavu; léčení brání tomu, aby zkoušku ovlivnil kouř a žár
local function refresh()
	char = player.Character or player.CharacterAdded:Wait()
	hum, hrp = char:WaitForChild("Humanoid"), char:WaitForChild("HumanoidRootPart")
	srv:InvokeServer("heal")
end
local function goto(pos)
	refresh()
	srv:InvokeServer("tp", pos + Vector3.new(0, 3.2, 0))
	task.wait(0.5)
end
local function equip(name)
	hum:UnequipTools() task.wait(0.2)
	local t = player.Backpack:FindFirstChild(name)
	if t then hum:EquipTool(t) task.wait(0.3) end
	return t
end
local function find(pattern)
	for _, s in CS:GetTagged("WaterSocket") do
		if string.find(s:GetAttribute("SocketId"), pattern) then return s end
	end
end
local function press(part)
	local p = part:FindFirstChildOfClass("ProximityPrompt")
	cam.CameraType = Enum.CameraType.Scriptable
	local away = (hrp.Position - part.Position) * Vector3.new(1, 0, 1)
	cam.CFrame = CFrame.lookAt(hrp.Position + away.Unit * 6 + Vector3.new(0, 4, 0), part.Position)
	task.wait(0.6)
	p:InputHoldBegin() task.wait(p.HoldDuration + 0.25) p:InputHoldEnd() task.wait(0.4)
	cam.CameraType = Enum.CameraType.Custom
end
local function waitFor(limit, fn)
	local t0 = os.clock()
	while os.clock() - t0 < limit do
		if fn() then return true end
		task.wait(0.1)
	end
	return false
end
local function load(id, var)
	hum:UnequipTools()
	remotes.SelectScenario:FireServer(id, var)
	task.wait(2)
	active = workspace:WaitForChild("ActiveScenario")
	cas = workspace:WaitForChild("CAS")
end
local function shot(name, from, to)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(from, to)
	log("FOTO " .. name) task.wait(PHOTO)
end
local function get(n) return branches:GetAttribute(n) end
local function send(c, v) remotes.UpdatePumpControl:FireServer(c, v) task.wait(0.25) end
local function act(s, action) remotes.SocketAction:FireServer(s:GetAttribute("SocketId"), action) task.wait(0.4) end

-- Pořadí podle návodu, blokování a automatická regulace tlaku
local function testPump()
	load("Car", "ICE")
	send("PtoActive", true)
	check("bez hlavniho vypinace pohon nejde", get("PtoActive") == false)
	send("MainPower", true) send("PtoActive", true)
	check("nezajistene vozidlo: pohon nejde", get("PtoActive") == false)
	remotes.ToggleCasFeature:FireServer("Handbrake") task.wait(0.3)
	send("Rpm", 1800) send("PtoActive", true)
	check("pri vysokych otackach pohon nejde", get("PtoActive") == false)
	send("Rpm", 800) send("PtoActive", true)
	check("pohon zapnut", get("PtoActive") == true)
	task.wait(1.5)
	check("chod nasucho se meri", get("DrySeconds") > 1 and get("PumpPressureBar") == 0, get("DrySeconds"))
	send("TankValveOpen", true)
	check("nezavodnene cerpadlo nema tlak", get("PumpPressureBar") == 0 and get("Primed") < 1, get("Primed"))
	send("VacuumAuto", true)
	check("vyveva dela podtlak", get("SuctionBar") < -0.5, get("SuctionBar"))
	check("zavodneni", waitFor(4, function() return get("PumpPressureBar") > 1 end), get("PumpPressureBar"))
	for _, bar in { 6, 8, 4 } do
		send("TargetBar", bar)
		check("regulace drzi " .. bar .. " bar", waitFor(9, function() return math.abs(get("PumpPressureBar") - bar) < 0.15 end), string.format("%.2f bar, %.0f ot", get("PumpPressureBar"), get("Rpm")))
	end
	send("Rpm", 1500)
	check("rucni plyn vypne regulaci", get("TargetBar") == 0 and get("Rpm") == 1500)
	send("DischargeB1Open", true) task.wait(0.4)
	check("otevreny vytlak bez hadice tece", get("TotalOutflowLpm") > 300, get("TotalOutflowLpm"))
	send("DischargeB1Open", false)
	hum:UnequipTools()
	local p = cas.PumpPanelPart
	goto(ground(p.Position) + (ground(p.Position) - ground(cas:GetPivot().Position)).Unit * 3.5) press(p)
	check("okno cerpadla se otevre", player.PlayerGui:FindFirstChild("PumpPanelGui") ~= nil)
	local function lit()
		local seen = {}
		for _, lamp in CS:GetTagged("CAS_Alley") do
			if lamp:IsDescendantOf(cas) and lamp:GetAttribute("Lit") then seen[lamp:GetAttribute("Index")] = true end
		end
		return seen
	end
	for _, c in { { "Left", 6, 1 }, { "Right", 1, 6 }, { "Both", 3, 1 } } do
		remotes.ToggleCasFeature:FireServer("Alley", c[1])
		check("rampa " .. c[1], waitFor(4, function() local s = lit() return cas:GetAttribute("AlleyMode") == c[1] and s[c[2]] and not s[c[3]] end))
	end
	remotes.ToggleCasFeature:FireServer("Alley", "Nesmysl") task.wait(0.3)
	check("neznamy rezim rampy nic nezmeni", cas:GetAttribute("AlleyMode") == "Both")
	log("FOTO panel cerpadla") task.wait(PHOTO)
	remotes.ToggleCasFeature:FireServer("Alley", "Off") task.wait(0.4)
	check("rampa zhasla", next(lit()) == nil and cas:GetAttribute("AlleyMode") == "Off")
	send("MainPower", false)
	check("vypnuti proudu zastavi cerpadlo", get("PtoActive") == false and get("TankValveOpen") == false)
	goto(Vector3.new(-23, 0, -30)) task.wait(0.4)
	check("okno se samo zavre", player.PlayerGui:FindFirstChild("PumpPanelGui") == nil)
end

-- Každý výstup zvlášť, okno ukazuje stav
local function noLeak(name)
	task.wait(1)
	local before, wet = get("TankLevelLiters"), ""
	task.wait(3)
	for _, s in CS:GetTagged("WaterSocket") do
		if (s:GetAttribute("SpillLpm") or 0) > 0 then wet ..= s:GetAttribute("SocketId") .. " " end
	end
	check("neunika voda: " .. name, before - get("TankLevelLiters") < 0.1 and wet == "" and get("PumpPressureBar") > 3, `{before} -> {get("TankLevelLiters")} {wet}`)
end
local function testDistributor()
	load("Car", "ICE")
	for _, t in { "HadiceB", "HadiceC", "Rozdelovac", "Proudnice" } do remotes.EquipGear:FireServer(t) end
	remotes.ToggleCasFeature:FireServer("Handbrake") task.wait(0.5)
	local b1 = cas.Outlet_B1
	goto(ground(b1.Position) + (ground(b1.Position) - ground(cas:GetPivot().Position)).Unit * 3)
	equip("HadiceB") act(b1, "AttachHose")
	local dp = Vector3.new(-10, 0, 0)
	goto(dp + Vector3.new(0, 0, 3.5)) equip("Rozdelovac")
	remotes.PlaceEquipment:FireServer("Rozdelovac", CFrame.new(dp)) task.wait(0.5)
	local o = {}
	for _, k in { "L", "M", "R" } do o[k] = find("Distributor_%d+_" .. k .. "$") end
	check("rozdelovac ma tri vystupy", o.L and o.M and o.R)
	act(find("_IN$"), "AttachHose")
	goto(ground(o.L.Position) + Vector3.new(-2, 0, -2)) equip("HadiceC") act(o.L, "AttachHose")
	goto(Vector3.new(-9, 0, -16)) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	local noz = equip("Proudnice") act(find("HOSE_END"), "AttachNozzle")
	for _, c in { { "MainPower", true }, { "PtoActive", true }, { "VacuumAuto", true }, { "TankValveOpen", true }, { "DischargeB1Open", true }, { "Rpm", 1700 } } do send(c[1], c[2]) end
	waitFor(5, function() return get("PumpPressureBar") > 1 end)
	hum:UnequipTools()
	local gui = player.PlayerGui.DistributorGui
	goto(Vector3.new(-23, 0, 26)) task.wait(0.3)
	check("okno rozdelovace daleko skryte", not gui.Enabled)
	goto(Vector3.new(-13, 0, 1)) task.wait(0.4)
	check("okno u rozdelovace", gui.Enabled)
	local function states()
		local s = ""
		for _, k in { "L", "M", "R" } do s ..= if o[k]:GetAttribute("ValveOpen") then "1" else "0" end
		return s
	end
	check("na zacatku vse zavrene", states() == "000", states())
	act(o.L, "ToggleValve")
	check("jen levy vystup", states() == "100", states())
	check("levy ukazuje tlak", o.L:GetAttribute("PressureBar") > 3, o.L:GetAttribute("PressureBar"))
	act(o.R, "ToggleValve")
	check("pravy samostatne, bez hadice tece ven", states() == "101" and o.R:GetAttribute("FlowLpm") > 100, o.R:GetAttribute("FlowLpm"))
	act(o.M, "ToggleValve")
	check("stredni samostatne", states() == "111", states())
	check("z rozdelovace tece voda na zem", (o.M:GetAttribute("SpillLpm") or 0) > 100 and (o.L:GetAttribute("SpillLpm") or 0) == 0, o.M:GetAttribute("SpillLpm"))
	shot("rozdelovac vytek", o.M.Position + Vector3.new(-5, 4, 6), o.M.Position)
	act(o.M, "ToggleValve")
	shot("rozdelovac", o.M.Position + Vector3.new(-2, 4, 5.5), o.M.Position)
	act(o.L, "ToggleValve") act(o.R, "ToggleValve")
	check("vse zavrene", states() == "000" and o.R:GetAttribute("FlowLpm") == 0)
	noLeak("vsechny kohouty zavrene")
	cam.CameraType = Enum.CameraType.Custom
	log("INFO proudnice", noz:GetAttribute("AttachedSocketId"))
end

-- Voda z neseného konce hadice, proudnice položená i s hadicí (G) a její zvednutí
local function testLay()
	load("Car", "ICE")
	for _, t in { "HadiceB", "HadiceC", "Rozdelovac", "Proudnice" } do remotes.EquipGear:FireServer(t) end
	remotes.ToggleCasFeature:FireServer("Handbrake") task.wait(0.5)
	local b1 = cas.Outlet_B1
	local out = (ground(b1.Position) - ground(cas:GetPivot().Position)).Unit
	goto(ground(b1.Position) + out * 3)
	equip("HadiceB") act(b1, "AttachHose")
	for _, c in { { "MainPower", true }, { "PtoActive", true }, { "VacuumAuto", true }, { "TankValveOpen", true }, { "DischargeB1Open", true }, { "Rpm", 1700 } } do send(c[1], c[2]) end
	goto(ground(b1.Position) + out * 8)
	check("z neseneho konce tece voda", waitFor(6, function() return (hrp:GetAttribute("SpillLpm") or 0) > 100 end), hrp:GetAttribute("SpillLpm"))
	shot("voda z neseneho konce", hrp.Position + Vector3.new(-6, 3, 6), hrp.Position)
	send("DischargeB1Open", false)
	check("po zavreni nic netece", waitFor(3, function() return (hrp:GetAttribute("SpillLpm") or 0) == 0 end))
	local dp = Vector3.new(-10, 0, 0)
	goto(dp + Vector3.new(0, 0, 3)) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.4)
	equip("Rozdelovac") remotes.PlaceEquipment:FireServer("Rozdelovac", CFrame.new(dp)) task.wait(0.5)
	check("polozeny konec B se spoji s rozdelovacem", find("_IN$"):GetAttribute("ConnectedHoseId") ~= "" and find("HOSE_END") == nil)
	send("DischargeB1Open", true) noLeak("zavreny rozdelovac") send("DischargeB1Open", false)
	remotes.ConfirmCasStaging:FireServer(CFrame.new(10, 0, 30)) task.wait(0.5)
	check("CAS s pripojenou hadici nejde prestavit", b1.Parent ~= nil)
	local l = find("Distributor_%d+_L$")
	goto(ground(l.Position) + Vector3.new(-2, 0, -2)) equip("HadiceC") act(l, "AttachHose") act(l, "ToggleValve")
	goto(Vector3.new(-12, 0, -16)) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	local finish = find("HOSE_END")
	send("DischargeB1Open", true)
	check("z volneho konce hadice C tece voda", waitFor(4, function() return (finish:GetAttribute("SpillLpm") or 0) > 100 end), finish:GetAttribute("SpillLpm"))
	equip("Proudnice") act(finish, "AttachNozzle")
	check("nasazena proudnice vodu zastavi", waitFor(3, function() return (finish:GetAttribute("SpillLpm") or 0) == 0 end))

	local function laid() return CS:GetTagged("LaidNozzle")[1] end
	local function has() return char:FindFirstChild("Proudnice") or player.Backpack:FindFirstChild("Proudnice") end
	remotes.UpdateNozzleControl:FireServer("Open", true) task.wait(0.4)
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.6)
	local m = laid()
	check("otevrena proudnice lezi na hadici", m ~= nil and not has() and m:GetAttribute("AttachedSocketId") == finish:GetAttribute("SocketId"))
	check("zustala otevrena a strika", m ~= nil and m:GetAttribute("NozzleOpen") == true and m:GetAttribute("EffectiveFlow") > 50, m and m:GetAttribute("EffectiveFlow"))
	shot("lezici otevrena proudnice", m:GetPivot().Position + Vector3.new(-5, 4, 4), m:GetPivot().Position + Vector3.new(0, 0, -2))
	goto(Vector3.new(-12, 0, -4)) task.wait(1)
	check("bez hasice strika dal", laid() == m and m:GetAttribute("EffectiveFlow") > 50)
	goto(ground(finish.Position) + Vector3.new(0, 0, 1.5)) press(finish) task.wait(0.4)
	local n = char:FindFirstChild("Proudnice")
	check("zvednuta je pripojena a otevrena", n ~= nil and not laid() and n:GetAttribute("NozzleOpen") == true and n:GetAttribute("AttachedSocketId") == finish:GetAttribute("SocketId"))
	remotes.UpdateNozzleControl:FireServer("Open", false) task.wait(0.3)
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.6)
	m = laid()
	noLeak("zavrena proudnice na hadici")
	check("zavrena zustala zavrena", m ~= nil and m:GetAttribute("NozzleOpen") == false and m:GetAttribute("EffectiveFlow") == 0 and (finish:GetAttribute("SpillLpm") or 0) == 0)
	shot("lezici zavrena proudnice", m:GetPivot().Position + Vector3.new(-2, 2, 1.5), m:GetPivot().Position)
	cam.CameraType = Enum.CameraType.Custom
	remotes.EquipGear:FireServer("HadiceC") task.wait(0.3) equip("HadiceC") act(finish, "AttachHose")
	check("prodlouzeni proudnici odlozi vedle", not laid() and workspace.ActiveScenario:FindFirstChild("DroppedEquipment") ~= nil)
	-- Proudnice nasazená přímo na výstup rozdělovače nevytéká bokem
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.4)
	local r = find("Distributor_%d+_R$")
	remotes.EquipGear:FireServer("Proudnice") goto(ground(r.Position) + Vector3.new(2, 0, -2)) equip("Proudnice")
	act(r, "AttachNozzle") act(r, "ToggleValve")
	act(l, "ToggleValve") noLeak("zavrena proudnice primo na vystupu")
	check("proudnice primo na vystupu drzi vodu", (r:GetAttribute("SpillLpm") or 0) == 0 and r:GetAttribute("HasNozzle") == true, r:GetAttribute("SpillLpm"))
end

-- Vedení bez rozdělovače: B + B + přechod B-C + proudnice nebo hadice C
local function testAdapter()
	load("Car", "ICE")
	for _, t in { "HadiceB", "HadiceB", "HadiceC", "Proudnice", "Prechod" } do remotes.EquipGear:FireServer(t) end
	remotes.ToggleCasFeature:FireServer("Handbrake") task.wait(0.5)
	local function has(n) return char:FindFirstChild(n) or player.Backpack:FindFirstChild(n) end
	local b1 = cas.Outlet_B1
	local out = (ground(b1.Position) - ground(cas:GetPivot().Position)).Unit
	goto(ground(b1.Position) + out * 3) equip("HadiceB") act(b1, "AttachHose")
	goto(ground(b1.Position) + out * 10) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.4)
	equip("HadiceB") act(find("HOSE_END"), "AttachHose")
	goto(ground(b1.Position) + out * 10 + Vector3.new(0, 0, -14)) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	local e = find("HOSE_END")
	equip("Proudnice") act(e, "AttachNozzle")
	check("proudnice na spojku B nejde", e:GetAttribute("HasNozzle") ~= true)
	equip("Prechod") act(e, "AttachAdapter")
	check("prechod nasazen", e:GetAttribute("Adapter") == true and e:GetAttribute("SocketKind") == "C_Out" and not has("Prechod"))
	hum:UnequipTools() shot("prechod na konci hadice B", e.Position + Vector3.new(-3, 2.5, 2), e.Position)
	cam.CameraType = Enum.CameraType.Custom
	equip("Proudnice") act(e, "AttachNozzle")
	for _, c in { { "MainPower", true }, { "PtoActive", true }, { "VacuumAuto", true }, { "TankValveOpen", true }, { "DischargeB1Open", true }, { "TargetBar", 6 } } do send(c[1], c[2]) end
	remotes.UpdateNozzleControl:FireServer("Open", true)
	local n = char.Proudnice
	check("proudnice na prechodu strika", waitFor(12, function() return n:GetAttribute("EffectiveFlow") > 100 end), n:GetAttribute("EffectiveFlow"))
	local from = e.Position
	hum:MoveTo(hrp.Position + Vector3.new(0, 0, -10)) task.wait(1.5)
	check("proudnice tahne hadici B", (e.Position - from).Magnitude > 5 and n:GetAttribute("AttachedSocketId") == e:GetAttribute("SocketId"), (e.Position - from).Magnitude)
	shot("proudnice na prechodu v ruce", hrp.Position + Vector3.new(-5, 3, 3), hrp.Position)
	cam.CameraType = Enum.CameraType.Custom
	remotes.UpdateNozzleControl:FireServer("Open", false) task.wait(0.4)
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.6)
	noLeak("zavrena proudnice na prechodu")
	equip("HadiceC") act(e, "AttachHose")
	check("hadice C z prechodu", (e:GetAttribute("NextHoseId") or "") ~= "" and e:GetAttribute("HasNozzle") == false)
	check("z neseneho konce C tece", waitFor(4, function() return (hrp:GetAttribute("SpillLpm") or 0) > 50 end), hrp:GetAttribute("SpillLpm"))
	goto(ground(e.Position) + Vector3.new(-12, 0, 0)) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.6)
	local c
	for _, s in CS:GetTagged("WaterSocket") do if s ~= e and string.find(s:GetAttribute("SocketId") or "", "HOSE_END") then c = s end end
	check("z konce C tece, z prechodu ne", waitFor(3, function() return c and (c:GetAttribute("SpillLpm") or 0) > 50 and (e:GetAttribute("SpillLpm") or 0) == 0 end), c and c:GetAttribute("SpillLpm"))
	shot("B, prechod, C", e.Position + Vector3.new(-6, 7, 8), e.Position + Vector3.new(-4, 0, 0))
	cam.CameraType = Enum.CameraType.Custom
	remotes.EquipGear:FireServer("Proudnice") task.wait(0.3) equip("Proudnice") act(c, "AttachNozzle")
	remotes.UpdateNozzleControl:FireServer("Open", true)
	n = char.Proudnice
	check("proudnice za hadici C strika", waitFor(5, function() return n:GetAttribute("EffectiveFlow") > 80 end), n:GetAttribute("EffectiveFlow"))
	remotes.UpdateNozzleControl:FireServer("Open", false) task.wait(0.4)
	noLeak("B, prechod, C, zavrena proudnice")
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	send("DischargeB1Open", false) task.wait(0.8)
	goto(ground(e.Position) + Vector3.new(-2, 0, 0))
	act(e, "DetachAdapter")
	check("prechod pod hadici C sundat nejde", e:GetAttribute("Adapter") == true)
	act(e, "RollUp")
	check("smota se nejdriv C", (e:GetAttribute("NextHoseId") or "") == "" and e:GetAttribute("ConnectedHoseId") ~= "" and has("HadiceC") ~= nil)
	press(e) -- výzva E zvedne konec B i s přechodem
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	e = find("HOSE_END")
	check("po zvednuti konce prechod zustal", e ~= nil and e:GetAttribute("Adapter") == true)
	act(e, "RollUp")
	check("smotani B vrati prechod", has("Prechod") ~= nil and find("HOSE_END") == nil and b1:GetAttribute("ConnectedHoseId") == "")
	-- Přechod přímo na výtlaku CAS
	goto(ground(b1.Position) + out * 3) equip("Prechod") act(b1, "AttachAdapter")
	hum:UnequipTools() shot("prechod na vytlaku CAS", b1.Position + out * 4 + Vector3.new(0, 1.5, 3), b1.Position)
	cam.CameraType = Enum.CameraType.Custom
	equip("HadiceC") act(b1, "AttachHose")
	check("hadice C z vytlaku pres prechod", b1:GetAttribute("ConnectedHoseId") ~= "")
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5) act(b1, "RollUp") act(b1, "DetachAdapter")
	check("prechod z vytlaku sundan", b1:GetAttribute("SocketKind") == "B_Out" and b1:FindFirstChild("NasazenyPrechod") == nil)
end

-- Snímky modelů z blízka
local function testModels()
	load("Garage", "Standard")
	local v = active.ScenarioGarage.Victim
	check("osoba ma postavu", v:FindFirstChild("Postava") ~= nil and v.Transparency == 1)
	hum:UnequipTools() goto(ground(v.Position) + Vector3.new(2.5, 0, 0)) task.wait(0.4) press(v)
	check("nesena osoba zmeni polohu", v:FindFirstChild("CarryWeld") ~= nil and v.Postava:GetAttribute("Pose") == "Carried")
	press(workspace.ActiveScenario.Ambulance.Nositka) task.wait(0.4)
	check("predana osoba lezi", v:GetAttribute("Rescued") == true and v.Postava:GetAttribute("Pose") == "Lying")
	local c = v.Position
	shot("osoba shora", c + Vector3.new(4.5, 5, 1), c)
	shot("osoba oblicej", c + v.CFrame:VectorToWorldSpace(Vector3.new(1.6, 2, -3.4)), c + v.CFrame:VectorToWorldSpace(Vector3.new(0, 0, -1.6)))
	for _, t in { "Halligan", "Proudnice" } do
		remotes.EquipGear:FireServer(t) task.wait(0.4)
		equip(t) task.wait(0.6)
		local h = char[t].Handle.CFrame
		local side = hrp.CFrame.RightVector
		shot(t .. " v ruce", hrp.Position + side * 5 + hrp.CFrame.LookVector * 3.5 + Vector3.new(0, 1, 0), hrp.Position + hrp.CFrame.LookVector * 0.8)
		shot(t .. " detail", h.Position + side * 2.2 + h.LookVector * 1.1 + Vector3.new(0, 1.1, 0), h.Position)
	end
	remotes.UpdateNozzleControl:FireServer("Open", true) task.wait(0.3)
	local handle = char.Proudnice.Handle
	check("trmen je na proudnici", handle:FindFirstChild("Trmen") ~= nil)
	shot("proudnice otevrena", handle.Position + hrp.CFrame.RightVector * 2.2 + Vector3.new(0, 1, 0), handle.Position)
	remotes.UpdateNozzleControl:FireServer("Open", false)
	load("House", "Standard")
	v = active.ScenarioHouse.Victim
	c = v.Position
	goto(c + Vector3.new(0, 0, 3)) task.wait(0.5)
	shot("osoba v dome", c + Vector3.new(2.5, 4, 2.5), c)
	goto(c + Vector3.new(0, 0, 3)) press(v)
	check("osoba v dome nalozena", v:FindFirstChild("CarryWeld") ~= nil)
	remotes.EquipGear:FireServer("SCBA") task.wait(0.5)
	shot("osoba v naruci zepredu", hrp.Position + hrp.CFrame.LookVector * 5 + hrp.CFrame.RightVector * 3 + Vector3.new(0, 2.5, 0), hrp.Position)
	shot("osoba v naruci zboku", hrp.Position - hrp.CFrame.LookVector * 5 + Vector3.new(0, 2.5, 0), hrp.Position + Vector3.new(0, 0.8, 0))
	cam.CameraType = Enum.CameraType.Custom
end

-- Osoba v náruči, bez vlivu kouře na zdraví hráče
local function testCarry()
	load("House", "Standard")
	srv:InvokeServer("heal")
	local v = active.ScenarioHouse.Victim
	goto(v.Position + Vector3.new(0, 0, 3)) press(v)
	check("osoba je v naruci", v:FindFirstChild("CarryWeld") ~= nil)
	local f, r = hrp.CFrame.LookVector, hrp.CFrame.RightVector
	shot("noseni zepredu", hrp.Position + f * 3.5 + r * 3 + Vector3.new(0, 1.5, 0), hrp.Position)
	shot("noseni zezadu", hrp.Position - f * 4 + r * 2 + Vector3.new(0, 2, 0), hrp.Position)
end

-- Zvuk motoru jde za plynem (i bez pomocného pohonu) a výtlaky jsou na bocích zádi
local function testCas()
	load("Car", "ICE")
	local function sound() return cas.PrimaryPart.ZvukCerpadla end
	send("Rpm", 800) task.wait(1.5)
	local low, lowVol = sound().PlaybackSpeed, sound().Volume
	send("Rpm", 2700) task.wait(2.5)
	local high, highVol = sound().PlaybackSpeed, sound().Volume
	check("zvuk motoru jde za plynem", high > low * 1.8 and highVol > lowVol * 1.4, string.format("rychlost %.2f -> %.2f, hlasitost %.2f -> %.2f, nahrano %s, hraje %s", low, high, lowVol, highVol, tostring(sound().IsLoaded), tostring(sound().Playing)))
	send("Rpm", 800) task.wait(2.5)
	check("po stazeni plynu zvuk klesne", sound().PlaybackSpeed < low * 1.05, sound().PlaybackSpeed)
	local back = cas:GetPivot()
	local l, r = back:PointToObjectSpace(cas.Outlet_B1.Position), back:PointToObjectSpace(cas.Outlet_B2.Position)
	check("vytlaky na bocich zadi", l.X < -3.5 and r.X > 3.5 and l.Z > 6 and r.Z > 6, `{l} / {r}`)
	hum:UnequipTools()
	for _, o in { cas.Outlet_B1, cas.Outlet_B2 } do
		goto(ground(o.Position) + (back.RightVector * math.sign(back:PointToObjectSpace(o.Position).X)) * 2.5)
		check("vyzva u " .. o.Name, (hrp.Position - o.Position).Magnitude < 8)
		remotes.EquipGear:FireServer("HadiceB") task.wait(0.4) equip("HadiceB") press(o)
		check("hadice drzi na " .. o.Name, o:GetAttribute("ConnectedHoseId") ~= "")
		remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.3)
		hum:UnequipTools()
		local side = back.RightVector * math.sign(back:PointToObjectSpace(o.Position).X)
		goto(ground(o.Position) + side * 12)
		shot(o.Name, o.Position + side * 7 - back.LookVector * 5 + Vector3.new(0, 2.5, 0), o.Position + Vector3.new(0, 0.8, 0))
	end
end

-- Náhled ustavení: podoba skutečného vozu, šipka u předku a shoda s ustaveným vozem. Klik dělá člověk u Studia
local function testStaging()
	local staging = require(player.PlayerScripts:FindFirstChild("StagingController", true))
	for _, sc in { { "Car", "ICE" }, { "Incident", "Standard" } } do
		load(sc[1], sc[2])
		local tagged = #CS:GetTagged("WaterSocket")
		staging.EnterStagingMode() task.wait(0.5)
		local ghost = workspace:WaitForChild("CasStagingGhost", 3)
		check("nahled ma podobu vozu", ghost ~= nil and #ghost.Vuz:GetChildren() > 100, ghost and #ghost.Vuz:GetChildren())
		check("nahled nepridal hrdla ani vyzvy", #CS:GetTagged("WaterSocket") == tagged and ghost:FindFirstChildWhichIsA("ProximityPrompt", true) == nil)
		local tip = ghost:GetPivot():PointToObjectSpace(ghost.Popisek.Position)
		check("sipka je pred kabinou", tip.Z < -15 and ghost:GetPivot():ToObjectSpace(ghost.Vuz:GetPivot()).Z < 0)
		log("KLIK ustavte CAS")
		local last
		while ghost.Parent do last = ghost.Vuz.PrimaryPart.CFrame task.wait() end
		waitFor(3, function() local c = workspace:FindFirstChild("CAS") return c ~= nil and c ~= cas end)
		cas = workspace:WaitForChild("CAS")
		local real = cas.PrimaryPart.CFrame
		check("vuz stoji presne podle nahledu", (real.Position - last.Position).Magnitude < 0.6 and real.LookVector:Dot(last.LookVector) > 0.999, `{(real.Position - last.Position).Magnitude}, {real.LookVector:Dot(last.LookVector)}`)
		task.wait(3)
	end
end

-- Ze kterých míst u zádi jde hadici připojit; výzvy se stejnou klávesou se vzájemně vylučují
local function testReach()
	load("Car", "ICE")
	local pps = game:GetService("ProximityPromptService")
	local visible = {}
	pps.PromptShown:Connect(function(q) visible[q] = true end)
	pps.PromptHidden:Connect(function(q) visible[q] = nil end)
	remotes.EquipGear:FireServer("HadiceB") task.wait(0.4)
	local back = cas:GetPivot()
	for _, o in { cas.Outlet_B1, cas.Outlet_B2 } do
		local s = math.sign(back:PointToObjectSpace(o.Position).X)
		for _, d in { Vector3.new(3, 0, 0), Vector3.new(2, 0, 2), Vector3.new(0.5, 0, 3), Vector3.new(0, 0, 3), Vector3.new(1, 0, 4), Vector3.new(2.5, 0, -2) } do
			goto(ground(o.Position + back:VectorToWorldSpace(Vector3.new(d.X * s, 0, d.Z)))) equip("HadiceB")
			cam.CameraType = Enum.CameraType.Scriptable
			local away = (hrp.Position - o.Position) * Vector3.new(1, 0, 1)
			cam.CFrame = CFrame.lookAt(hrp.Position + away.Unit * 6 + Vector3.new(0, 4, 0), o.Position)
			task.wait(0.7)
			local names = {}
			for q in visible do table.insert(names, q.Parent.Name .. "/" .. q.KeyboardKeyCode.Name) end
			check("vyzva z mista " .. tostring(d) .. " " .. o.Name, visible[o:FindFirstChildOfClass("ProximityPrompt")] == true, table.concat(names, ", "))
		end
	end
	cam.CameraType = Enum.CameraType.Custom
end

-- Otevřený výtlak bez hadice pouští vodu na zem, po zavření přestane
local function testSpill()
	load("Car", "ICE")
	remotes.ToggleCasFeature:FireServer("Handbrake") task.wait(0.5)
	for _, c in { { "MainPower", true }, { "Rpm", 800 }, { "PtoActive", true }, { "VacuumAuto", true }, { "TankValveOpen", true }, { "Rpm", 1700 } } do send(c[1], c[2]) end
	waitFor(6, function() return get("PumpPressureBar") > 6 end)
	local out = workspace.ClientWaterSpills
	check("zavreny vytlak netece", #out:GetChildren() == 0)
	local before = get("TankLevelLiters")
	for id, o in { DischargeB1Open = cas.Outlet_B1, DischargeB2Open = cas.Outlet_B2 } do
		send(id, true) task.wait(1.5)
		local jet = out:FindFirstChild("Vytok")
		check("z " .. o.Name .. " tece voda", (o:GetAttribute("SpillLpm") or 0) > 300 and jet and jet.Proud.Enabled, o:GetAttribute("SpillLpm"))
		check("dopada vedle vozu na zem", jet and jet.Dopad.WorldPosition.Y < 1 and (jet.Dopad.WorldPosition - o.Position).Magnitude > 1.5, jet and jet.Dopad.WorldPosition)
		local side = cas:GetPivot().RightVector * math.sign(cas:GetPivot():PointToObjectSpace(o.Position).X)
		goto(ground(o.Position) + side * 14)
		shot("vytok " .. o.Name, o.Position + side * 9 - cas:GetPivot().LookVector * 7 + Vector3.new(0, 3, 0), o.Position + side * 2 - Vector3.new(0, 1, 0))
		send(id, false) task.wait(1)
		check("po zavreni netece", o:GetAttribute("SpillLpm") == 0 and not (jet and jet.Parent and jet.Proud.Enabled))
		srv:InvokeServer("heal")
		waitFor(30, function() return #out:GetChildren() == 0 end)
	end
	check("vody v nadrzi ubylo", get("TankLevelLiters") < before - 20, before - get("TankLevelLiters"))
end

-- Připraví hráče k panelu; dál se ovládá myší
local function manual()
	load("Car", "ICE")
	hum:UnequipTools()
	local p = cas.PumpPanelPart
	local out = (ground(p.Position) - ground(cas:GetPivot().Position)).Unit
	goto(ground(p.Position) + out * 3.5)
	srv:InvokeServer("tp", CFrame.lookAt(hrp.Position, hrp.Position - out).Position)
	cam.CameraType = Enum.CameraType.Custom
end

-- Připojení hadice B na vstup rozdělovače skutečnou výzvou, ze všech stran rozdělovače
local pps = game:GetService("ProximityPromptService")
local shownPrompts = {}
pps.PromptShown:Connect(function(q) shownPrompts[q] = true end)
pps.PromptHidden:Connect(function(q) shownPrompts[q] = nil end)
local function pressE(lookAt)
	cam.CameraType = Enum.CameraType.Scriptable
	local away = (hrp.Position - lookAt) * Vector3.new(1, 0, 1)
	cam.CFrame = CFrame.lookAt(hrp.Position + away.Unit * 6 + Vector3.new(0, 4, 0), lookAt)
	task.wait(0.8)
	local text = "zadna vyzva"
	for q in shownPrompts do
		if q.Parent and q.KeyboardKeyCode == Enum.KeyCode.E then
			text = q.ActionText
			q:InputHoldBegin() task.wait(q.HoldDuration + 0.25) q:InputHoldEnd() task.wait(0.5)
			break
		end
	end
	cam.CameraType = Enum.CameraType.Custom
	return text
end
local function placeDistributor(dp)
	goto(dp + Vector3.new(0, 0, 3.5)) equip("Rozdelovac")
	remotes.PlaceEquipment:FireServer("Rozdelovac", CFrame.new(dp)) task.wait(0.5)
	return find("Distributor_%d+_IN$")
end
local function b1Side()
	return (ground(cas.Outlet_B1.Position) - ground(cas:GetPivot().Position)).Unit
end
local function hoseCount()
	local n = 0
	for _, m in CS:GetTagged("WaterSocket") do if (m:GetAttribute("ConnectedHoseId") or "") ~= "" then n += 1 end end
	return n
end
local DP = Vector3.new(-10, 0, 0)
local function testConnect()
	local sides = { Vector3.new(0, 0, 3.5), Vector3.new(0, 0, -3.5), Vector3.new(-3, 0, 0), Vector3.new(3, 0, 0), Vector3.new(2, 0, 2.5) }
	for i, side in sides do
		load("Car", "ICE")
		remotes.ToggleCasFeature:FireServer("Handbrake")
		for _, t in { "HadiceB", "Rozdelovac" } do remotes.EquipGear:FireServer(t) end
		task.wait(0.5)
		local b1 = cas.Outlet_B1
		goto(ground(b1.Position) + b1Side() * 3) equip("HadiceB") act(b1, "AttachHose")
		local inlet = placeDistributor(DP)
		hum:UnequipTools()
		goto(DP + side)
		local text = pressE(DP)
		check("neseny konec B na vstup, strana " .. i, inlet:GetAttribute("ConnectedHoseId") ~= "" and inlet:GetAttribute("ConnectedHoseId") == b1:GetAttribute("ConnectedHoseId"), text)
	end
	-- Konec ležící 8 studů od vstupu
	load("Car", "ICE")
	remotes.ToggleCasFeature:FireServer("Handbrake")
	for _, t in { "HadiceB", "HadiceB", "HadiceC", "Rozdelovac" } do remotes.EquipGear:FireServer(t) end
	task.wait(0.5)
	local b1 = cas.Outlet_B1
	goto(ground(b1.Position) + b1Side() * 3) equip("HadiceB") act(b1, "AttachHose")
	goto(DP + Vector3.new(0, 0, 9.3)) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	local inlet = placeDistributor(DP)
	check("vzdaleny konec se sam nespoji", inlet:GetAttribute("ConnectedHoseId") == "" and find("HOSE_END") ~= nil)
	hum:UnequipTools() goto(DP + Vector3.new(-1, 0, 3.5))
	local text = pressE(DP + Vector3.new(0, 0, 1.3))
	check("lezici konec B na vstup", inlet:GetAttribute("ConnectedHoseId") ~= "" and find("HOSE_END") == nil, text)
	-- Hadice C v ruce najde volný výstup C i od středu
	goto(DP + Vector3.new(0, 0, -3.5)) equip("HadiceC")
	text = pressE(DP)
	check("hadice C na volny vystup", find("Distributor_%d+_L$"):GetAttribute("ConnectedHoseId") ~= "" or find("Distributor_%d+_R$"):GetAttribute("ConnectedHoseId") ~= "", text)
	-- Rozvinutí od rozdělovače k CAS
	load("Car", "ICE")
	remotes.ToggleCasFeature:FireServer("Handbrake")
	for _, t in { "HadiceB", "HadiceB", "Rozdelovac" } do remotes.EquipGear:FireServer(t) end
	task.wait(0.5)
	b1 = cas.Outlet_B1
	inlet = placeDistributor(DP)
	goto(DP + Vector3.new(0, 0, 3.5)) equip("HadiceB")
	text = pressE(DP + Vector3.new(0, 0, 1.3))
	check("hadice zacina na vstupu", inlet:GetAttribute("ConnectedHoseId") ~= "", text)
	hum:UnequipTools() goto(ground(b1.Position) + b1Side() * 3)
	text = pressE(b1.Position)
	check("druhy konec na vytlaku", b1:GetAttribute("ConnectedHoseId") ~= "" and b1:GetAttribute("ConnectedHoseId") == inlet:GetAttribute("ConnectedHoseId"), text)
	for _, c in { { "MainPower", true }, { "PtoActive", true }, { "VacuumAuto", true }, { "TankValveOpen", true }, { "DischargeB1Open", true }, { "Rpm", 1700 } } do send(c[1], c[2]) end
	local l = find("Distributor_%d+_L$")
	goto(ground(l.Position) + Vector3.new(-3, 0, 0)) act(l, "ToggleValve")
	check("voda projde otocenou hadici", waitFor(8, function() return (l:GetAttribute("SpillLpm") or 0) > 100 end), l:GetAttribute("SpillLpm"))
	shot("hadice od rozdelovace k CAS", DP + Vector3.new(-9, 9, 12), DP)
	-- Spojení dvou hadic B uprostřed
	load("Car", "ICE")
	remotes.ToggleCasFeature:FireServer("Handbrake")
	for _, t in { "HadiceB", "HadiceB", "Rozdelovac" } do remotes.EquipGear:FireServer(t) end
	task.wait(0.5)
	b1 = cas.Outlet_B1
	goto(ground(b1.Position) + b1Side() * 3) equip("HadiceB") act(b1, "AttachHose")
	goto(ground(b1.Position) + b1Side() * 7) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	inlet = placeDistributor(Vector3.new(-22, 0, -6))
	equip("HadiceB") act(inlet, "AttachHose") hum:UnequipTools()
	local e = find("HOSE_END")
	goto(ground(e.Position) + Vector3.new(0, 0, 2))
	text = pressE(e.Position)
	check("dve hadice B se spoji v jedno vedeni", find("HOSE_END") == nil and hoseCount() == 2 and b1:GetAttribute("ConnectedHoseId") == inlet:GetAttribute("ConnectedHoseId"), text)
end

-- Voda jde v ose proudnice a proudnice jde od hadice odpojit
local function testStream()
	load("Car", "ICE")
	for _, t in { "HadiceB", "HadiceC", "Rozdelovac", "Proudnice" } do remotes.EquipGear:FireServer(t) end
	remotes.ToggleCasFeature:FireServer("Handbrake") task.wait(0.5)
	local b1 = cas.Outlet_B1
	goto(ground(b1.Position) + b1Side() * 3) equip("HadiceB") act(b1, "AttachHose")
	act(placeDistributor(DP), "AttachHose")
	local l = find("Distributor_%d+_L$")
	goto(ground(l.Position) + Vector3.new(-2, 0, -2)) equip("HadiceC") act(l, "AttachHose") act(l, "ToggleValve")
	goto(Vector3.new(-12, 0, -16)) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	local e = find("HOSE_END")
	equip("Proudnice") act(e, "AttachNozzle")
	for _, c in { { "MainPower", true }, { "PtoActive", true }, { "VacuumAuto", true }, { "TankValveOpen", true }, { "DischargeB1Open", true }, { "TargetBar", 6 } } do send(c[1], c[2]) end
	remotes.UpdateNozzleControl:FireServer("Open", true)
	local n = char.Proudnice
	check("proudnice strika", waitFor(12, function() return n:GetAttribute("EffectiveFlow") > 80 end), n:GetAttribute("EffectiveFlow"))
	local h = n.Handle
	for _, a in { { 0, 0 }, { 90, 0 }, { 180, 10 }, { -90, -15 }, { 45, 30 } } do
		local dir = (CFrame.Angles(0, math.rad(a[1]), 0) * CFrame.Angles(math.rad(a[2]), 0, 0)).LookVector
		cam.CameraType = Enum.CameraType.Scriptable
		local flat = (dir * Vector3.new(1, 0, 1)).Unit
		cam.CFrame = CFrame.lookAt(hrp.Position - flat * 8 + Vector3.new(0, 2, 0), hrp.Position - flat * 8 + Vector3.new(0, 2, 0) + dir)
		task.wait(1.2)
		local tip = h.WaterTip
		local along = tip.WorldCFrame.LookVector:Dot(h.CFrame.LookVector)
		check(`voda v ose proudnice {a[1]}/{a[2]}`, along > 0.999 and tip.WaterEmitter.Enabled and (tip.WorldPosition - (h.CFrame * CFrame.new(0, 0, -1)).Position).Magnitude < 0.05, along)
		check(`proudnice miri podle kamery {a[1]}/{a[2]}`, h.CFrame.LookVector:Dot(dir) > 0.93, h.CFrame.LookVector:Dot(dir))
		check(`hasic je celem ke smeru {a[1]}`, hrp.CFrame.LookVector:Dot(flat) > 0.93, hrp.CFrame.LookVector:Dot(flat))
		if a[1] == 90 or a[2] == 30 then
			cam.CFrame = cam.CFrame
			log("FOTO proud zezadu") task.wait(PHOTO)
		end
	end
	cam.CameraType = Enum.CameraType.Custom
	remotes.UpdateNozzleControl:FireServer("Pattern", "Fog") task.wait(0.5)
	check("rozstrikany proud nema plne jadro", h.WaterJet.Enabled == false)
	remotes.UpdateNozzleControl:FireServer("Pattern", "Compact")
	-- Odpojení v ruce
	act(e, "DetachNozzle")
	check("odpojena proudnice zustala v ruce", char:FindFirstChild("Proudnice") == n and n:GetAttribute("AttachedSocketId") == "" and n:GetAttribute("NozzleOpen") == false and e:GetAttribute("HasNozzle") == false)
	check("z volne hadice tece voda", waitFor(4, function() return (e:GetAttribute("SpillLpm") or 0) > 100 end), e:GetAttribute("SpillLpm"))
	check("postava se zase otaci sama", hum.AutoRotate == true)
	goto(ground(e.Position) + Vector3.new(0, 0, 14))
	check("s odpojenou proudnici jde odejit", char:FindFirstChild("Proudnice") ~= nil and e.Parent ~= nil)
	-- Znovu nasadit, položit a odpojit ležící
	goto(ground(e.Position) + Vector3.new(0, 0, 1.5)) equip("Proudnice") act(e, "AttachNozzle")
	check("proudnice jde znovu nasadit", e:GetAttribute("HasNozzle") == true)
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.8)
	local q = e:FindFirstChild("OdpojitProudnici")
	check("u lezici proudnice je vyzva X", q ~= nil and q.Enabled)
	if q then q:InputHoldBegin() task.wait(q.HoldDuration + 0.25) q:InputHoldEnd() task.wait(0.5) end
	check("lezici proudnice odpojena", #CS:GetTagged("LaidNozzle") == 0 and e:GetAttribute("HasNozzle") == false and active:FindFirstChild("DroppedEquipment") ~= nil)
	shot("odpojena proudnice u hadice", e.Position + Vector3.new(-3, 3, 3), e.Position)
end

local ALL = { PRIPOJENI = testConnect, PROUD = testStream, PRECHOD = testAdapter, POLOZIT = testLay, USTAVENI = testStaging, DOSAH = testReach, VYTOK = testSpill, CAS = testCas, NOSENI = testCarry, RUCNE = manual, PANEL = testPump, ROZDELOVAC = testDistributor, MODELY = testModels }
for _, name in string.split(RS:WaitForChild("TestPlan").Value, " ") do
	log("== " .. name)
	local ok, err = xpcall(ALL[name], debug.traceback)
	if not ok then log("FAIL skript", err) end
	cam.CameraType = Enum.CameraType.Custom
end
log("HOTOVO")
