-- Test vysílačky velitele a předání zraněného přivolané sanitce v jednom hráči (radio.project.json)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local remotes = RS:WaitForChild("Remotes")
local radio = RS:WaitForChild("Radio")
local cam = workspace.CurrentCamera
local active, hrp
local function log(...) print("TEST|", ...) end
local function check(name, ok, info) log(if ok then "OK  " else "FAIL", name, info or "") end
local function waitFor(limit, fn)
	local t0 = os.clock()
	while os.clock() - t0 < limit do if fn() then return true end task.wait(0.1) end
	return false
end
local function goto(pos) srv:InvokeServer("tp", Vector3.new(pos.X, 3.2, pos.Z)) task.wait(0.6) end
local function hold(p)
	-- Výzva funguje, jen když je její místo na obrazovce
	local spot = p.Parent.Position
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(spot + ((hrp.Position - spot) * Vector3.new(1, 0, 1)).Unit * 7 + Vector3.new(0, 3, 0), spot)
	task.wait(0.6)
	p:InputHoldBegin() task.wait(p.HoldDuration + 0.4) p:InputHoldEnd() task.wait(0.6)
	cam.CameraType = Enum.CameraType.Custom
end
local function shot(name, from, at)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(from, at)
	log("FOTO " .. name) task.wait(6)
	cam.CameraType = Enum.CameraType.Custom
end
local function has(name) return radio:GetAttribute(name) == true end
local function reported(key) return has("Reported_" .. key) end
local function send(...) remotes.RadioAction:FireServer(...) task.wait(0.6) end
local function quiet() return waitFor(12, function() return not has("Busy") end) end
local function load(id, variant)
	remotes.SelectScenario:FireServer(id, variant) task.wait(2.5)
	active = workspace:WaitForChild("ActiveScenario")
	hrp = (player.Character or player.CharacterAdded:Wait()):WaitForChild("HumanoidRootPart")
	srv:InvokeServer("heal")
end
local function put(node) srv:InvokeServer("set", node, "Active", false) srv:InvokeServer("set", node, "Glowing", false) srv:InvokeServer("set", node, "Heat", 20) srv:InvokeServer("set", node, "Fuel", 0) end
-- Řada kuželů napříč silnicí
local function cones(z, x0, x1, step)
	srv:InvokeServer("hold", "Kuzel") task.wait(0.5)
	for x = x0, x1, step do
		if (x - x0) % 20 == 0 then srv:InvokeServer("tp", Vector3.new(x + 8, 3.2, z + 4)) task.wait(0.5) end
		remotes.PlaceEquipment:FireServer("Kuzel", CFrame.new(x, 0, z)) task.wait(0.2)
	end
	srv:InvokeServer("hold", nil) task.wait(0.3)
	local count = 0
	for _, m in active:GetChildren() do if m.Name == "DeployedCone" then count += 1 end end
	return count
end
-- Po celou jízdu hlídá, jestli vůz nepřejel kužel; vrácená funkce hlídání ukončí
local function watch(model)
	local hits, moved, last = {}, 0, model:GetPivot().Position
	local connection = game:GetService("RunService").Heartbeat:Connect(function()
		if not model:IsDescendantOf(workspace) then return end
		moved += (model:GetPivot().Position - last).Magnitude last = model:GetPivot().Position
		local cf, size = model:GetBoundingBox()
		for _, m in active:GetChildren() do
			if m.Name == "DeployedCone" then
				local p = cf:PointToObjectSpace(m:GetPivot().Position)
				if math.abs(p.X) < size.X / 2 + 0.4 and math.abs(p.Z) < size.Z / 2 + 0.4 then hits[tostring(m:GetPivot().Position)] = true end
			end
		end
	end)
	return function()
		connection:Disconnect()
		local text = ""
		for at in hits do text ..= " [" .. at .. "]" end
		return moved > 20 and text == "", string.format("ujel %.0f, prejete kuzely:%s", moved, if text == "" then " zadne" else text)
	end
end
-- Vůz stojí na zemi mimo vozovku a nezasahuje do CAS ani do jiného vozu
local function parked(model)
	local cf, size = model:GetBoundingBox()
	local free = true
	for _, other in { workspace.CAS, active:FindFirstChild("Ambulance"), active:FindFirstChild("Police"), active:FindFirstChild("Electric") } do
		if other ~= model then
			local o, s = other:GetBoundingBox()
			local d = cf.Position - o.Position
			if math.abs(d.X) < (size.X + s.X) / 2 - 1 and math.abs(d.Z) < (size.Z + s.Z) / 2 - 1 then free = false end
		end
	end
	return free and math.abs(cf.Position.X) > 16, string.format("%s, rozmer %s", tostring(cf.Position), tostring(size))
end

local function run()
	player.PlayerGui:WaitForChild("StartMenuGui")
	RS:WaitForChild("Traffic") srv:InvokeServer("set", RS.Traffic, "Enabled", false)
	load("Garage", "Standard")
	local garage = active.ScenarioGarage
	local v = garage.Victim
	local gui = player.PlayerGui:WaitForChild("RadioGui")
	check("sanitka na miste neni", active:FindFirstChild("Ambulance") == nil and #game:GetService("CollectionService"):GetTagged("AmbulanceBed") == 0)
	check("tlacitko vysilacky pripomina prijezd", waitFor(2, function() return gui.Otevrit.Visible and string.find(gui.Otevrit.Text, "Příjezd") ~= nil end), gui.Otevrit.Text)

	-- Pořadí hlášení
	send("Status", "04") check("likvidace pred prijezdem nejde", not reported("04"))
	send("Survey", "Garage", true) check("pruzkum pred prijezdem nejde", not has("Busy") and not reported("Survey"))
	send("Status", "02") check("prijezd 02", reported("02"))
	send("Status", "03") check("lokalizace pred pruzkumem nejde", not reported("03"))
	send("Survey", "Garage", true) check("pruzkum pred obhlidkou garaze nejde", not has("Busy"))
	-- Obhlídku od vrat a zezadu hlídá test checklistů
	srv:InvokeServer("set", garage, "SurveyFront", true) srv:InvokeServer("set", garage, "SurveyBack", true) task.wait(0.6)
	send("Survey", "House", true) check("spatny pruzkum neprojde", not has("Busy") and not reported("Survey"))
	send("Survey", "Garage", false) check("pruzkum bez osoby neprojde", not has("Busy") and not reported("Survey"))
	send("Survey", "Garage", true)
	check("pruzkum: probiha hovor s KOPIS", has("Busy"))
	gui.Vysilacka.Visible = true
	log("FOTO vysilacka, hovor") task.wait(3)
	check("pruzkum ohlaseny", waitFor(10, function() return reported("Survey") end))
	log("FOTO vysilacka, hlavni strana") task.wait(6)
	gui.Vysilacka.Hlavni.Visible = false gui.Vysilacka.Pruzkum.Visible = true
	log("FOTO vysilacka, vysledek pruzkumu") task.wait(6)
	gui.Vysilacka.Hlavni.Visible = true gui.Vysilacka.Pruzkum.Visible = false gui.Vysilacka.Visible = false

	-- Zraněný venku dřív, než někdo zavolal sanitku
	remotes.EquipGear:FireServer("SCBA") task.wait(0.8)
	goto(v.Position + Vector3.new(2.5, 0, 0)) hold(v.Nest)
	check("osoba je v naruci", v:FindFirstChild("CarryWeld") ~= nil)
	goto(Vector3.new(24, 0, 0))
	check("osoba je venku", waitFor(2, function() return v:GetAttribute("OutOfDanger") == true end))
	log("FOTO prehled bez sanitky") task.wait(5)
	remotes.LayVictim:FireServer() task.wait(0.8)

	-- Přivolání sanitky
	local row = workspace.CAS:GetPivot().Position.Z + 50
	check("kuzely stoji napric silnici", cones(row, -10, 10, 5) == 5)
	send("Call", "Ambulance")
	check("sanitka po zavolani neni hned na miste", has("Called_Ambulance") and not has("Here_Ambulance") and active:FindFirstChild("Ambulance") == nil)
	check("sanitka vyjela", waitFor(60, function() return active:FindFirstChild("Ambulance") ~= nil end))
	local van = active.Ambulance
	local stopWatch = watch(van)
	local z0 = van:GetPivot().Position.Z task.wait(1)
	check("sanitka jede, nositka jeste nema", math.abs(van:GetPivot().Position.Z - z0) > 10 and van:FindFirstChild("Nositka") == nil, van:GetPivot().Position.Z - z0)
	shot("sanitka prijizdi", Vector3.new(-30, 14, 60), van:GetPivot().Position)
	check("sanitka je na miste", waitFor(40, function() return has("Here_Ambulance") end))
	check("sanitka neprejela kuzely", stopWatch())
	task.wait(0.5)
	local ambulance = active:WaitForChild("Ambulance")
	local bed = ambulance:WaitForChild("Nositka")
	check("sanitka parkuje volne", parked(ambulance))
	-- Kvůli řadě kuželů se u určeného místa neotočí, smí stát až o dvě místa dál
	check("nositka jsou u garaze", (bed.Position - Vector3.new(21, 2, 14.8)).Magnitude < 20, tostring(bed.Position))
	shot("sanitka na miste", bed.Position + Vector3.new(-14, 9, -16), bed.Position + Vector3.new(0, 1, 4))
	send("Arrived", "Ambulance") check("prijezd zachranky 22", reported("22"))

	-- Předání zraněného
	goto(v.Position + Vector3.new(2.5, 0, 0)) hold(v.Nest)
	check("osoba je zase v naruci", v:FindFirstChild("CarryWeld") ~= nil)
	goto(bed.Position + Vector3.new(-4, 0, 0)) hold(bed:FindFirstChildOfClass("ProximityPrompt"))
	check("osoba predana zachrance", v:GetAttribute("Rescued") == true and (v.Position - bed.Position).Magnitude < 1.5)
	check("prehled: zachrana splnena", waitFor(2, function() return garage:GetAttribute("RescueDone") == true end))

	-- Lokalizace a likvidace
	send("Status", "03") check("lokalizace pri plnem pozaru nejde", not reported("03"), garage:GetAttribute("FiresLeft"))
	put(garage.TireRackFire) task.wait(0.6)
	check("zbyva jedno ohnisko", garage:GetAttribute("FiresLeft") == 1, garage:GetAttribute("FiresLeft"))
	send("Status", "04") check("likvidace pred lokalizaci nejde", not reported("04"))
	send("Status", "03") check("lokalizace 03", reported("03"))
	send("Status", "04") check("likvidace pri horeni nejde", not reported("04"))
	put(garage.GarageCarFire) task.wait(0.6)
	send("Status", "04") check("likvidace 04", reported("04"), garage:GetAttribute("FiresLeft"))

	-- Další složky, předání místa a odjezd
	send("Status", "05") check("odjezd pred predanim nejde", not reported("05"))
	send("Status", "59") check("predani policii, ktera tu neni, nejde", not reported("Handover"))
	send("Call", "Police") quiet()
	send("Call", "Electric")
	local watches = {}
	for _, name in { "Police", "Electric" } do task.spawn(function() watches[name] = watch(active:WaitForChild(name, 90)) end) end
	check("policie a energetici jsou na miste", waitFor(100, function() return has("Here_Police") and has("Here_Electric") end))
	for _, name in { "Police", "Electric" } do check(name .. " neprejel kuzely", watches[name]()) end
	check("policie parkuje volne", parked(active.Police))
	check("energetici parkuji volne", parked(active.Electric))
	for _, name in { "Police", "Electric" } do
		local at = active[name]:GetPivot().Position
		shot("vuz " .. name, at + Vector3.new(-math.sign(at.X) * 17, 7, 13), at)
	end
	send("Status", "59") check("predani policii 59", reported("59") and reported("Handover"))
	send("Status", "05") check("odjezd 05", reported("05"))
	check("vse ohlaseno", waitFor(2, function() return string.find(gui.Otevrit.Text, "Vše ohlášeno") ~= nil end), gui.Otevrit.Text)

	-- Nový zásah začíná s čistou vysílačkou
	load("House", "Standard")
	check("novy zasah: nic neni ohlaseno ani privolano", not reported("02") and not has("Called_Ambulance") and active:FindFirstChild("Ambulance") == nil and #radio:GetChildren() == 0)
	send("Status", "02") send("Survey", "House", true)
	check("dum: pruzkum az po obhlidce", not has("Busy") and not reported("Survey"))
	srv:InvokeServer("service", "Ambulance")
	local houseBed = active:WaitForChild("Ambulance"):WaitForChild("Nositka")
	check("dum: sanitka na svem miste", (houseBed.Position - Vector3.new(21, 2, -98.8)).Magnitude < 12, tostring(houseBed.Position))

	-- Požár auta nemá určené místo, vůz si najde volné u CAS
	load("Car", "ICE")
	srv:InvokeServer("service", "Ambulance")
	check("auto: sanitka parkuje volne", parked(active:WaitForChild("Ambulance")))

	-- Únik látky: předurčená jednotka vyjede až po zavolání
	load("Incident", "Standard")
	local site = active.ScenarioIncident
	check("jednotka sama nejede", site:GetAttribute("UnitComing") ~= true)
	send("Status", "02") send("Survey", "Spill", true) quiet()
	check("unik: pruzkum ohlaseny", reported("Survey"))
	send("Status", "03") check("unik: lokalizace pozaru se nehlasi", not reported("03"))
	check("unik: kuzely pres silnici", cones(workspace.CAS:GetPivot().Position.Z + 70, -10, 10, 5) == 5)
	srv:InvokeServer("unitsec", 5)
	send("Call", "Hazmat")
	check("jednotka je na ceste", waitFor(12, function() return site:GetAttribute("UnitComing") == true end))
	stopWatch = watch(site:WaitForChild("SpecialUnit", 40))
	check("jednotka je na miste", waitFor(60, function() return site:GetAttribute("UnitHere") == true end))
	check("jednotka neprejela kuzely", stopWatch())

	-- Silnice uzavřená i s krajnicemi: sanitka zastaví před kužely a zraněného jde předat tam
	load("Garage", "Standard")
	v = active.ScenarioGarage.Victim
	row = workspace.CAS:GetPivot().Position.Z + 50
	check("kuzely pres celou silnici i krajnice", cones(row, -40, 40, 4) == 21)
	send("Call", "Ambulance")
	check("sanitka vyjela k uzavere", waitFor(60, function() return active:FindFirstChild("Ambulance") ~= nil end))
	stopWatch = watch(active.Ambulance)
	check("sanitka zastavila", waitFor(40, function() return has("Here_Ambulance") end))
	check("sanitka uzaveru neprojela", stopWatch())
	bed = active:WaitForChild("Ambulance"):WaitForChild("Nositka")
	check("sanitka stoji pred uzaverou", bed.Position.Z > row, bed.Position.Z - row)
	shot("sanitka pred uzaverou", Vector3.new(-26, 16, row - 14), Vector3.new(0, 1, row + 8))
	if player:GetAttribute("HasSCBA") ~= true then remotes.EquipGear:FireServer("SCBA") task.wait(0.8) end
	goto(v.Position + Vector3.new(2.5, 0, 0)) hold(v.Nest)
	goto(bed.Position + Vector3.new(-4, 0, 0)) hold(bed:FindFirstChildOfClass("ProximityPrompt"))
	check("osoba predana i pred uzaverou", v:GetAttribute("Rescued") == true and (v.Position - bed.Position).Magnitude < 1.5)
end

task.wait(4)
local ok, err = xpcall(run, debug.traceback)
if not ok then log("FAIL skript", err) end
log("HOTOVO")
