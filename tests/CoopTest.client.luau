-- Test spolupráce dvou hráčů (Studio: Server & Clients, 2 hráči). Stejný skript běží u obou.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local me = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local remotes = RS:WaitForChild("Remotes")
local branches = RS:WaitForChild("WaterBranches")
local char = me.Character or me.CharacterAdded:Wait()
local hum, hrp = char:WaitForChild("Humanoid"), char:WaitForChild("HumanoidRootPart")
RS:WaitForChild("TestLog").OnClientEvent:Connect(function(t) print("COOP|", t) end)
local function log(t) srv:InvokeServer("log", t) end
local function check(name, ok, info) log((if ok then "OK   " else "FAIL ") .. name .. "  " .. tostring(info or "")) end
while #Players:GetPlayers() < 2 do task.wait(0.2) end
task.wait(5)
local other
for _, p in Players:GetPlayers() do if p ~= me then other = p end end
local A = me.UserId > other.UserId
local function set(inst, n, v) srv:InvokeServer("set", inst, n, v) end
local function sync(step) -- oba počkají na sebe
	set(me, "Krok", step)
	local t0 = os.clock()
	while (other:GetAttribute("Krok") or 0) < step do
		task.wait(0.1)
		if os.clock() - t0 > 60 then log("FAIL cekani na druheho hrace v kroku " .. step) break end
	end
end
local function waitFor(limit, fn)
	local t0 = os.clock()
	while os.clock() - t0 < limit do if fn() then return true end task.wait(0.1) end
	return false
end
local function goto(x, z) srv:InvokeServer("tp", Vector3.new(x, 3.4, z)) task.wait(0.5) end
local function walk(x, z)
	for _ = 1, 4 do hum:MoveTo(Vector3.new(x, 0, z)) if hum.MoveToFinished:Wait() then break end end
	task.wait(0.3)
end
local function equip(n)
	hum:UnequipTools() task.wait(0.2)
	local t = me.Backpack:FindFirstChild(n)
	if t then hum:EquipTool(t) task.wait(0.3) end
	return t
end
local function find(suffix, near)
	local best, bd
	for _, s in CS:GetTagged("WaterSocket") do
		if string.find(s:GetAttribute("SocketId"), suffix) then
			local d = (s.Position - (near or s.Position)).Magnitude
			if not best or d < bd then best, bd = s, d end
		end
	end
	return best
end
local function act(s, a) remotes.SocketAction:FireServer(s:GetAttribute("SocketId"), a) task.wait(0.5) end
local function tool(p, n) return p.Character and p.Character:FindFirstChild(n) end

xpcall(function()
	if A then set(RS.Traffic, "Enabled", false) end
	srv:InvokeServer("heal")
	sync(1)
	-- Role se od úvodního menu nepřidělují samy; scénář přepíná velitel (hráč A)
	remotes.SelectRole:FireServer(if A then "VZ" else "S")
	waitFor(5, function() return me:GetAttribute("Role") and other:GetAttribute("Role") end)
	check("ruzne role", me:GetAttribute("Role") ~= other:GetAttribute("Role"), `{me:GetAttribute("Role")} / {other:GetAttribute("Role")}`)
	if A then remotes.SelectScenario:FireServer("Car", "ICE") end
	task.wait(2.5)
	for _, t in { "HadiceB", "HadiceC", "Proudnice" } do remotes.EquipGear:FireServer(t) end
	if not A then remotes.EquipGear:FireServer("Rozdelovac") end
	task.wait(1) sync(2)
	if A then
		remotes.EquipGear:FireServer("Rozdelovac") task.wait(0.4)
		check("rozdelovac ma kolega, z CAS ho vzit nejde", me.Backpack:FindFirstChild("Rozdelovac") == nil)
	end
	check("z CAS chybi dve hadice B a obe proudnice", RS.CasStock:GetAttribute("HadiceB") == 4 and RS.CasStock:GetAttribute("Proudnice") == 0)
	sync(2.5)
	local cas = workspace.CAS
	-- Jeden táhne B, druhý mezitím položí rozdělovač
	if A then
		goto(cas.Outlet_B1.Position.X, cas.Outlet_B1.Position.Z + 3) equip("HadiceB") act(cas.Outlet_B1, "AttachHose")
		walk(-10, 22) walk(-10, 6)
	else
		goto(-12, 4) equip("Rozdelovac") remotes.PlaceEquipment:FireServer("Rozdelovac", CFrame.new(-10, 0, 0)) task.wait(0.6)
	end
	sync(3)
	local inl = find("_IN$")
	check("oba vidi rozdelovac", inl ~= nil)
	if A then act(inl, "AttachHose") end
	sync(4)
	check("oba vidi pripojenou hadici B", inl:GetAttribute("ConnectedHoseId") ~= "" and workspace.ClientHoseVisuals:FindFirstChildOfClass("Model") ~= nil)
	-- Každý svůj proud C ze stejného rozdělovače
	local out = find(if A then "Distributor_%d+_L$" else "Distributor_%d+_R$")
	local mx, mz = if A then -7 else -8.5, if A then -16 else -22
	goto(if A then -13 else -7, -3) equip("HadiceC") act(out, "AttachHose")
	walk(mx, mz) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.6)
	local myEnd = find("HOSE_END", hrp.Position)
	local noz = equip("Proudnice") act(myEnd, "AttachNozzle")
	check("proudnice pripojena", noz:GetAttribute("AttachedSocketId") == myEnd:GetAttribute("SocketId"))
	sync(5)
	if not A then
		goto(-10, -2) act(find("Distributor_%d+_L$"), "ToggleValve") act(find("Distributor_%d+_R$"), "ToggleValve")
		goto(mx, mz) equip("Proudnice") if noz:GetAttribute("AttachedSocketId") == "" then act(find("HOSE_END", hrp.Position), "AttachNozzle") end
		remotes.ToggleCasFeature:FireServer("Handbrake") task.wait(0.3)
		for _, c in { { "MainPower", true }, { "Rpm", 800 }, { "PtoActive", true }, { "VacuumAuto", true }, { "TankValveOpen", true }, { "DischargeB1Open", true }, { "Rpm", 1700 } } do remotes.UpdatePumpControl:FireServer(c[1], c[2]) end
		for _ = 1, 80 do if (branches:GetAttribute("PumpPressureBar") or 0) > 6 then break end task.wait(0.1) end -- zavodnění chvíli trvá
	end
	sync(6)
	remotes.UpdateNozzleControl:FireServer("Pattern", "Fog") remotes.UpdateNozzleControl:FireServer("Open", true)
	task.wait(1.5)
	check("oba proudy najednou maji vodu", noz:GetAttribute("EffectiveFlow") > 80, string.format("%.0f l/min, %.1f bar", noz:GetAttribute("EffectiveFlow"), noz:GetAttribute("EffectivePressure")))
	local on = tool(other, "Proudnice")
	local pe = on and on.Handle:FindFirstChild("WaterEmitter", true)
	check("vidim vodu kolegy", pe ~= nil and pe.Enabled)
	local snd = on and on.Handle:FindFirstChild("ZvukVody")
	check("slysim vodu kolegy", snd ~= nil and snd.Playing, snd and snd.IsLoaded)
	sync(7)
	remotes.UpdateNozzleControl:FireServer("Open", false) task.wait(0.4) sync(8)
	-- Jištění proudaře: bez kolegy ho vysoký tlak povalí, s kolegou ne
	if A then
		remotes.UpdateNozzleControl:FireServer("Flow", 200) remotes.UpdatePumpControl:FireServer("Rpm", 2550) task.wait(0.4)
		remotes.UpdateNozzleControl:FireServer("Open", true)
		check("bez jisteni proudare povali", waitFor(8, function() return hum.PlatformStand end), string.format("%.1f bar", noz:GetAttribute("EffectivePressure")))
		waitFor(5, function() return not hum.PlatformStand end) task.wait(0.5)
	end
	sync(9)
	if not A then local p = other.Character.PrimaryPart.Position goto(p.X - 2.5, p.Z + 2) remotes.SetBraceTarget:FireServer(other.UserId) task.wait(0.5) end
	sync(10)
	if A then
		check("kolega jisti", noz:GetAttribute("BracedByUserId") == other.UserId)
		remotes.UpdateNozzleControl:FireServer("Open", true)
		check("s jistenim stoji", not waitFor(5, function() return hum.PlatformStand end) and noz:GetAttribute("NozzleOpen"))
	end
	sync(11)
	if not A then goto(-20, 10) end
	sync(12) task.wait(0.5)
	if A then
		check("jisteni konci, kdyz kolega odejde", noz:GetAttribute("BracedByUserId") == 0)
		remotes.UpdateNozzleControl:FireServer("Open", false) remotes.UpdatePumpControl:FireServer("Rpm", 1700)
	end
	sync(13)
	-- Předání proudu: kolega nasadí svou proudnici na můj konec
	if A then hum:UnequipTools() task.wait(0.5) end
	sync(14)
	if not A then
		local e = find("HOSE_END", other.Character.PrimaryPart.Position)
		goto(e.Position.X - 2, e.Position.Z) equip("Proudnice") act(e, "AttachNozzle")
		check("prevzal jsem proud kolegy", noz:GetAttribute("AttachedSocketId") == e:GetAttribute("SocketId"))
	end
	sync(15)
	if A then check("moje proudnice je odpojena", noz:GetAttribute("AttachedSocketId") == "") end
	-- Kolega padne s hadicí v ruce: konec musí zůstat na zemi použitelný
	local before = 0
	if not A then
		goto(find("Distributor_%d+_M$").Position.X - 3, -3) equip("HadiceB") act(find("Distributor_%d+_M$"), "AttachHose") walk(-20, -8)
		srv:InvokeServer("kill")
	end
	sync(16) task.wait(1.5)
	if A then
		local e = find("HOSE_END", Vector3.new(-20, 0, -8))
		check("hadice po padlem lezi na zemi", e ~= nil and e:GetAttribute("SocketKind") == "B_Out", e and tostring(e.Position))
		local free = true
		for _, s in CS:GetTagged("WaterSocket") do if s:GetAttribute("HasNozzle") then free = false end end
		check("jeho proudnice uvolnila hadici", free)
		local body = other.Character
		check("padly kolega zustal lezet", other:GetAttribute("Down") == true and body ~= nil and body.PrimaryPart.Anchored and math.abs(body.PrimaryPart.CFrame.UpVector.Y) < 0.1, body and tostring(body.PrimaryPart.Position))
		check("Game Over jeste neni", RS.SimulationState:GetAttribute("GameOver") ~= true)
		log("FOTO padly kolega") task.wait(5)
	end
	if not A then
		check("padly vidi, ze ceka", me.PlayerGui.CasualtyGui.Padly.Visible and not me.PlayerGui.CasualtyGui.GameOver.Visible)
		log("FOTO obrazovka padleho") task.wait(5)
	end
	sync(17)
	-- LPG: kolega kryje vodní clonou toho, kdo zavírá ventil
	if not A then
		remotes.SelectScenario:FireServer("Garage", "Standard") task.wait(1)
		check("scenar meni jen velitel", workspace.ActiveScenario:FindFirstChild("ScenarioGarage") == nil)
	end
	sync(17.5)
	local fallen = me.Character
	if A then remotes.SelectScenario:FireServer("Car", "LPG") end
	task.wait(4)
	if not A then
		check("novy zasah obnovi padleho", me.Character ~= fallen and me:GetAttribute("Down") == false)
		char = me.Character hum, hrp = char:WaitForChild("Humanoid"), char:WaitForChild("HumanoidRootPart")
		srv:InvokeServer("heal")
	end
	check("zmenu scenare vidi oba", workspace.ActiveScenario.ScenarioCar:FindFirstChild("LpgMultivalve") ~= nil and find("HOSE_END") == nil)
	local car = workspace.ActiveScenario.ScenarioCar
	if not A then
		remotes.EquipGear:FireServer("Proudnice") task.wait(0.4) goto(-1.5, -17) local n = equip("Proudnice")
		set(n, "NozzleOpen", true) set(n, "Pattern", "Shield") set(n, "EffectiveFlow", 150)
	end
	sync(18)
	if A then
		goto(-0.3, -19.2) set(car.LpgMultivalve, "SurfaceTemp", 60)
		-- Ventil se zavírá jen u nehořícího úniku
		set(car.LpgTankFire, "Heat", 20) set(car.LpgTankFire, "Active", false) task.wait(0.3) srv:InvokeServer("damage")
		local p = car.LpgMultivalve:FindFirstChildOfClass("ProximityPrompt")
		p:InputHoldBegin() task.wait(p.HoldDuration + 0.3) p:InputHoldEnd() task.wait(0.3)
		local d = srv:InvokeServer("damage")
		check("ventil LPG pod clonou kolegy", car:GetAttribute("GasValveClosed") == true)
	end
	sync(19)
	if not A then check("kolega vidi zavreny ventil", car:GetAttribute("GasValveClosed") == true) end
	-- Garáž: jeden nese osobu, druhý to vidí
	if A then remotes.SelectScenario:FireServer("Garage", "Standard") end
	task.wait(3) sync(20)
	local g = workspace.ActiveScenario.ScenarioGarage
	if A then
		goto(18, -30) local p = g.Victim:FindFirstChildOfClass("ProximityPrompt")
		p:InputHoldBegin() task.wait(p.HoldDuration + 0.3) p:InputHoldEnd() task.wait(0.5)
	end
	sync(21)
	check("osobu nese jeden, vidi ji oba", g.Victim:FindFirstChild("CarryWeld") ~= nil)
	sync(22)
	if A then srv:InvokeServer("kill") end
	task.wait(3)
	check("padne-li nosic, osoba zustane ve hre", g.Victim.Parent ~= nil and g.Victim:FindFirstChild("CarryWeld") == nil and g.Victim.Position.Y > -5, tostring(g.Victim.Position))
	sync(23)
	-- Padne i druhý: Game Over vidí oba, rozhoduje velitel
	local over = me.PlayerGui.CasualtyGui.GameOver
	check("jeden padly neni Game Over", RS.SimulationState:GetAttribute("GameOver") ~= true)
	sync(24)
	if not A then srv:InvokeServer("kill") end
	check("po padu vsech je Game Over", waitFor(6, function() return over.Visible end))
	check("tlacitka ma jen velitel", over.Frame.Pokracovat.Visible == A)
	log("FOTO game over") task.wait(5) sync(25)
	local site, dead = workspace.ActiveScenario, me.Character
	if not A then remotes.LobbyAction:FireServer("ToLobby") end
	task.wait(1.5)
	check("kolega bez veleni nic nezmeni", RS.SimulationState:GetAttribute("GameOver") == true)
	sync(26)
	if A then remotes.LobbyAction:FireServer("Continue") end
	check("oba znovu stoji", waitFor(8, function() return me.Character ~= dead and me:GetAttribute("Down") == false and other:GetAttribute("Down") == false end))
	task.wait(1)
	local p = me.Character and me.Character.PrimaryPart
	check("nastup u vystrojni skrine", p and (p.Position - workspace.CAS.Locker_PPE.Position).Magnitude < 12, p and tostring(p.Position))
	check("scenar pokracuje", workspace.ActiveScenario == site and not over.Visible)
	log("HOTOVO")
end, function(e) log("FAIL skript " .. e .. debug.traceback()) end)
