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
local function goto(pos)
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
	log("FOTO panel cerpadla") task.wait(PHOTO)
	send("MainPower", false)
	check("vypnuti proudu zastavi cerpadlo", get("PtoActive") == false and get("TankValveOpen") == false)
	goto(Vector3.new(-23, 0, -30)) task.wait(0.4)
	check("okno se samo zavre", player.PlayerGui:FindFirstChild("PumpPanelGui") == nil)
end

-- Každý výstup zvlášť, okno ukazuje stav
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
	act(o.M, "ToggleValve")
	shot("rozdelovac", o.M.Position + Vector3.new(-2, 4, 5.5), o.M.Position)
	act(o.L, "ToggleValve") act(o.R, "ToggleValve")
	check("vse zavrene", states() == "000" and o.R:GetAttribute("FlowLpm") == 0)
	cam.CameraType = Enum.CameraType.Custom
	log("INFO proudnice", noz:GetAttribute("AttachedSocketId"))
end

-- Snímky modelů z blízka
local function testModels()
	load("Garage", "Standard")
	local v = active.ScenarioGarage.Victim
	check("osoba ma postavu", v:FindFirstChild("Postava") ~= nil and v.Transparency == 1)
	hum:UnequipTools() goto(ground(v.Position) + Vector3.new(2.5, 0, 0)) task.wait(0.4) press(v)
	check("nesena osoba zmeni polohu", v:FindFirstChild("CarryWeld") ~= nil and v.Postava:GetAttribute("Pose") == "Carried")
	goto(Vector3.new(14, 0, 20)) task.wait(1)
	check("polozena osoba lezi", v:GetAttribute("Rescued") == true and v.Postava:GetAttribute("Pose") == "Lying")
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
	shot("osoba na zadech zepredu", hrp.Position + hrp.CFrame.LookVector * 5 + hrp.CFrame.RightVector * 3 + Vector3.new(0, 2.5, 0), hrp.Position)
	shot("osoba na zadech zezadu", hrp.Position - hrp.CFrame.LookVector * 5 + Vector3.new(0, 2.5, 0), hrp.Position + Vector3.new(0, 0.8, 0))
	cam.CameraType = Enum.CameraType.Custom
end

-- Osoba na zádech, bez vlivu kouře na zdraví hráče
local function testCarry()
	load("House", "Standard")
	srv:InvokeServer("heal")
	local v = active.ScenarioHouse.Victim
	goto(v.Position + Vector3.new(0, 0, 3)) press(v)
	check("osoba je na zadech", v:FindFirstChild("CarryWeld") ~= nil)
	local f, r = hrp.CFrame.LookVector, hrp.CFrame.RightVector
	shot("noseni zepredu", hrp.Position + f * 3.5 + r * 3 + Vector3.new(0, 1.5, 0), hrp.Position)
	shot("noseni zezadu", hrp.Position - f * 4 + r * 2 + Vector3.new(0, 2, 0), hrp.Position)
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

local ALL = { NOSENI = testCarry, RUCNE = manual, PANEL = testPump, ROZDELOVAC = testDistributor, MODELY = testModels }
for _, name in string.split(RS:WaitForChild("TestPlan").Value, " ") do
	log("== " .. name)
	local ok, err = xpcall(ALL[name], debug.traceback)
	if not ok then log("FAIL skript", err) end
	cam.CameraType = Enum.CameraType.Custom
end
log("HOTOVO")
