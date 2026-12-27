-- Test zdravotnických nosítek v jednom hráči (stretcher.project.json)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local remotes = RS:WaitForChild("Remotes")
local cam = workspace.CurrentCamera
local char, hum, hrp
local function log(...) print("TEST|", ...) end
local function check(name, ok, info) log(if ok then "OK  " else "FAIL", name, info or "") end
local function waitFor(limit, fn)
	local t0 = os.clock()
	while os.clock() - t0 < limit do if fn() then return true end task.wait(0.1) end
	return false
end
local function goto(pos) srv:InvokeServer("tp", pos + Vector3.new(0, 3.2, 0)) task.wait(0.6) end
local visible = {}
local pps = game:GetService("ProximityPromptService")
pps.PromptShown:Connect(function(q) visible[q] = true end)
pps.PromptHidden:Connect(function(q) visible[q] = nil end)
-- Výzva jde stisknout, jen když ji hráč vidí. V místnosti kameru přirazí zeď k postavě a osoba u nohou zmizí z obrazu,
-- proto se kamera nejdřív namíří na výzvu.
local function hold(p)
	local part = p.Parent
	local away = (hrp.Position - part.Position) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.zAxis
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(hrp.Position + away * 5 + Vector3.new(0, 4, 0), part.Position)
	task.wait(0.4)
	local t0 = os.clock()
	while not visible[p] and os.clock() - t0 < 2.5 do task.wait(0.1) end
	if not visible[p] then
		log(string.format("INFO vyzva %s se nezobrazila: zapnuta %s, vzdalenost %.1f z %.1f, CarryMode %s", p.Name, tostring(p.Enabled), (hrp.Position - part.Position).Magnitude, p.MaxActivationDistance, tostring(char:GetAttribute("CarryMode"))))
	end
	p:InputHoldBegin() task.wait(p.HoldDuration + 0.3) p:InputHoldEnd() task.wait(0.6)
	cam.CameraType = Enum.CameraType.Custom
end
local function shot(name, from, at)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(from, at)
	log("FOTO " .. name) task.wait(7)
	cam.CameraType = Enum.CameraType.Custom
end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function stretcher() return CS:GetTagged("Stretcher")[1] end
local function roofParts()
	local shown, all = 0, 0
	for _, p in workspace.CAS:GetChildren() do
		if p.Name == "NositkaSlozena" then all += 1 if p.Transparency < 1 then shown += 1 end end
	end
	return shown, all
end
local function onRoof() srv:InvokeServer("tp", workspace.CAS.NositkaStrecha.Position + Vector3.new(0, 2.2, 0)) task.wait(0.8) end
local function mode() return char:GetAttribute("CarryMode") end

xpcall(function()
	task.wait(4)
	RS:WaitForChild("Traffic") srv:InvokeServer("set", RS.Traffic, "Enabled", false)
	player.PlayerGui:WaitForChild("StartMenuGui")
	remotes.SelectScenario:FireServer("Garage", "Standard") task.wait(3)
	char = player.Character or player.CharacterAdded:Wait()
	hum, hrp = char:WaitForChild("Humanoid"), char:WaitForChild("HumanoidRootPart")
	srv:InvokeServer("heal")
	srv:InvokeServer("set", RS:WaitForChild("SimulationState"), "CasStaged", true)

	-- Střecha
	local roof = workspace.CAS.NositkaStrecha
	local shown, all = roofParts()
	check("nositka jsou na strese vedle zebriku", all > 0 and shown == all, shown .. "/" .. all)
	shot("strecha CAS", roof.Position + Vector3.new(7, 7, 7), roof.Position)
	local take = roof:FindFirstChildOfClass("ProximityPrompt")
	onRoof() hold(take)
	local s = stretcher()
	check("nositka nese jeden hasic", s ~= nil and mode() == "StretcherSide", mode())
	check("ze strechy zmizela", roofParts() == 0)
	onRoof() hold(take)
	check("jdou vratit na strechu", stretcher() == nil and mode() == nil and roofParts() == all)
	onRoof() hold(take) s = stretcher()
	remotes.EquipGear:FireServer("Halligan") task.wait(0.6)
	check("s nositky nejde vzit naradi", char:FindFirstChildOfClass("Tool") == nil and #player.Backpack:GetChildren() == 0)

	-- Chůze a položení na volném místě
	srv:InvokeServer("service", "Ambulance")
	local bed = workspace.ActiveScenario:WaitForChild("Ambulance"):WaitForChild("Nositka")
	local out = flat(bed.CFrame.LookVector).Unit * -1
	local yard = flat(bed.Position) + out * 11
	goto(yard)
	shot("prazdna nositka v ruce", hrp.Position + hrp.CFrame.LookVector * 6 + hrp.CFrame.RightVector * 5 + Vector3.new(0, 1.5, 0), hrp.Position)
	hum:MoveTo(hrp.Position + out * 6) task.wait(1.2)
	check("s prazdnymi se da jit", flat(hrp.Position - yard).Magnitude > 4)
	goto(flat(bed.Position) + out * 8) -- blízko sanitky, předání pak nepotřebuje kolegu
	remotes.LayVictim:FireServer() task.wait(1.2)
	check("lezi na zemi", mode() == nil and s.Anchored and s.Position.Y < 1.6 and math.abs(s.CFrame.UpVector.Y) > 0.98, tostring(s.Position))
	check("rychlost chuze se vratila", hum.WalkSpeed >= 16)
	check("prazdna nejde uchopit ve dvou", not s.KonecHlava.Uchopit.Enabled and s.Zvednout.Enabled)

	-- Osoba z náruče na nosítka
	local v = workspace.ActiveScenario.ScenarioGarage.Victim
	goto(flat(v.Position) + Vector3.new(2.5, 0, 0)) hold(v.Nest)
	goto(flat(s.Position) + s.CFrame.RightVector * 3) hold(s.Nalozit)
	check("osoba z naruce je na nositkach", v:FindFirstChild("CarryWeld") ~= nil and v.Postava:GetAttribute("Pose") == "Stretcher" and mode() == nil)
	check("osoba lezi na plachte", (v.Position - s.Position).Magnitude < 1.2, tostring(s.CFrame:PointToObjectSpace(v.Position)))
	local head = v.Postava:FindFirstChild("Hlava")
	check("hlava je u hlavoveho konce", head and s.CFrame:PointToObjectSpace(head.Position).Z < -1.5)
	shot("osoba na nositkach", s.Position + s.CFrame.RightVector * 6 + Vector3.new(0, 4, 2), s.Position)

	-- Sundání a naložení ležící osoby
	hold(s.Nalozit)
	check("osobu jde sundat", v:FindFirstChild("CarryWeld") == nil and v.Anchored and v.Nest.Enabled and v.Position.Y < 1.6)
	hold(s.Nalozit)
	check("osobu jde nalozit ze zeme", v:FindFirstChild("CarryWeld") ~= nil and not v.Nest.Enabled)
	check("s osobou je nejde vzit sam", not s.Zvednout.Enabled and s.KonecHlava.Uchopit.Enabled and s.KonecNohy.Uchopit.Enabled)

	-- Jeden nosič nikam nedojde
	goto(flat(s.KonecNohy.Position) + s.CFrame.RightVector * 2.5) hold(s.KonecNohy.Uchopit)
	check("drzim konec u nohou", mode() == "StretcherFoot" and hrp.Anchored)
	check("nohy jsou vys nez hlava", s.KonecNohy.Position.Y > s.KonecHlava.Position.Y + 1, s.KonecNohy.Position.Y - s.KonecHlava.Position.Y)
	local at, me = s.Position, hrp.Position
	remotes.StretcherMove:FireServer(out) task.wait(1.5)
	check("sam se s osobou nehne", (s.Position - at).Magnitude < 0.3 and (hrp.Position - me).Magnitude < 0.3)
	shot("jeden drzi konec", s.Position + s.CFrame.RightVector * 8 + Vector3.new(0, 3, 0), s.Position)
	remotes.LayVictim:FireServer() task.wait(1)
	check("po pusteni je volny", mode() == nil and not hrp.Anchored and hum.WalkSpeed >= 16)
	me = hrp.Position hum:MoveTo(me + s.CFrame.RightVector * 6) task.wait(1.2)
	check("po pusteni muze chodit", (hrp.Position - me).Magnitude > 2)

	-- Předání: nosítka leží na dosah záchranky
	goto(flat(s.KonecNohy.Position) + s.CFrame.RightVector * 2.5) hold(s.KonecNohy.Uchopit)
	local garage = workspace.ActiveScenario.ScenarioGarage
	check("prehled: zachrana pred predanim neni splnena", garage:GetAttribute("RescueDone") ~= true)
	hold(bed:FindFirstChildOfClass("ProximityPrompt"))
	check("predani zachrance", v:GetAttribute("Rescued") == true and mode() == nil and not hrp.Anchored, (bed.Position - hrp.Position).Magnitude)
	check("prehled garaze: krok zachrana splneny z nositek", waitFor(3, function() return garage:GetAttribute("RescueDone") == true and garage:GetAttribute("VictimOut") == true end))
	check("nositka zustala prazdna", v:FindFirstChild("CarryWeld") == nil and s.Parent ~= nil and waitFor(2, function() return s.Zvednout.Enabled end))

	-- Nový zásah
	remotes.SelectScenario:FireServer("House", "Standard") task.wait(4)
	check("novy zasah: nositka zase na strese", stretcher() == nil and roofParts() == all)

	-- Dům: krok přehledu se musí splnit i předáním z nosítek
	local house = workspace.ActiveScenario:WaitForChild("ScenarioHouse")
	srv:InvokeServer("service", "Ambulance")
	bed, v = workspace.ActiveScenario:WaitForChild("Ambulance"):WaitForChild("Nositka"), house.Victim
	out = flat(bed.CFrame.LookVector).Unit * -1
	onRoof() hold(workspace.CAS.NositkaStrecha:FindFirstChildOfClass("ProximityPrompt")) s = stretcher()
	goto(flat(bed.Position) + out * 8) remotes.LayVictim:FireServer() task.wait(1.2)
	goto(v.Position - v.CFrame.LookVector * 2.5 - Vector3.new(0, 0.5, 0)) hold(v.Nest)
	check("osoba z patra je v naruci", mode() == "Arms", string.format("%s, hrac %s, osoba %s", tostring(mode()), tostring(hrp.Position), tostring(v.Position)))
	goto(flat(s.Position) + s.CFrame.RightVector * 3) hold(s.Nalozit)
	check("osoba z domu je na nositkach", v.Postava:GetAttribute("Pose") == "Stretcher")
	local near = if (s.KonecHlava.Position - bed.Position).Magnitude < (s.KonecNohy.Position - bed.Position).Magnitude then s.KonecHlava else s.KonecNohy
	goto(flat(near.Position) + s.CFrame.RightVector * 2.5) hold(near.Uchopit)
	check("prehled domu: osoba je venku, ale nepredana", waitFor(2, function() return house:GetAttribute("VictimOut") == true end) and house:GetAttribute("RescueDone") ~= true)
	hold(bed:FindFirstChildOfClass("ProximityPrompt"))
	check("prehled domu: krok zachrana splneny z nositek", waitFor(3, function() return house:GetAttribute("RescueDone") == true end) and v:GetAttribute("Rescued") == true)
	log("HOTOVO")
end, function(e) log("FAIL skript", e, debug.traceback()) end)
