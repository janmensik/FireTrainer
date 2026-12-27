-- Test vybavení CAS po kusech: rolety, odložení na zem, smotání hadice, láhve IDP.
-- Plán je v ReplicatedStorage.TestPlan, jen v testovacím sestavení stock.project.json
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local remotes = RS:WaitForChild("Remotes")
local stock = RS:WaitForChild("CasStock")
local cam = workspace.CurrentCamera
local PHOTO = 7 -- s na snímek obrazovky
local char, hum, hrp, active, cas
local function log(...) print("TEST|", ...) end
local function check(name, ok, info) log(if ok then "OK  " else "FAIL", name, info or "") end
local function refresh()
	char = player.Character or player.CharacterAdded:Wait()
	hum, hrp = char:WaitForChild("Humanoid"), char:WaitForChild("HumanoidRootPart")
end
refresh()
task.wait(4)
local function ground(p) return Vector3.new(p.X, 0, p.Z) end
local function goto(pos)
	refresh()
	srv:InvokeServer("tp", pos + Vector3.new(0, 3.2, 0))
	task.wait(0.5)
end
local function load(id, var)
	remotes.SelectScenario:FireServer(id, var)
	task.wait(2)
	refresh()
	srv:InvokeServer("heal")
	active, cas = workspace:WaitForChild("ActiveScenario"), workspace:WaitForChild("CAS")
end
local function have(name)
	local n = 0
	for _, holder in { player.Backpack, char } do
		for _, t in holder:GetChildren() do if t:IsA("Tool") and t.Name == name then n += 1 end end
	end
	return n
end
-- Vymění nesenou věc za jinou bez chůze k CAS (nil = prázdné ruce)
local function equip(name)
	srv:InvokeServer("hold", name) task.wait(0.5)
	return name and char:FindFirstChild(name)
end
local function hold(p, part)
	cam.CameraType = Enum.CameraType.Scriptable
	local away = (hrp.Position - part.Position) * Vector3.new(1, 0, 1)
	cam.CFrame = CFrame.lookAt(hrp.Position + (if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis) * 6 + Vector3.new(0, 4, 0), part.Position)
	task.wait(0.6)
	p:InputHoldBegin() task.wait(p.HoldDuration + 0.25) p:InputHoldEnd() task.wait(0.5)
	cam.CameraType = Enum.CameraType.Custom
end
local function press(part, name)
	hold(if name then part:WaitForChild(name, 3) else (part:FindFirstChild("Pripojit") or part:FindFirstChildOfClass("ProximityPrompt")), part)
end
local function take(name) remotes.CasLocker:FireServer("Take", name) task.wait(0.3) end
local function giveBack(name) remotes.CasLocker:FireServer("Return", name) task.wait(0.3) end
local function find(pattern)
	for _, s in CS:GetTagged("WaterSocket") do
		if string.find(s:GetAttribute("SocketId"), pattern) then return s end
	end
end
local function act(s, action) remotes.SocketAction:FireServer(s:GetAttribute("SocketId"), action) task.wait(0.4) end
local function lying(name)
	local list = {}
	for _, m in active:GetChildren() do
		if m.Name == "DroppedEquipment" and (not name or m:GetAttribute("Item") == name) then table.insert(list, m) end
	end
	return list
end
local function portrait(name, angles)
	hrp.Anchored = true
	cam.CameraType = Enum.CameraType.Scriptable
	for _, a in angles do
		cam.CFrame = CFrame.lookAt((hrp.CFrame * CFrame.Angles(0, math.rad(a), 0) * CFrame.new(0, 1.5, -9)).Position, hrp.Position + Vector3.new(0, 0.3, 0))
		log("FOTO " .. name .. " " .. a) task.wait(PHOTO)
	end
	cam.CameraType = Enum.CameraType.Custom
	hrp.Anchored = false
end
local function atShutter(name, side) goto(ground(cas[name].Position) + cas:GetPivot().RightVector * side * 4) end
local function lockerGui() return player.PlayerGui:FindFirstChild("CasLockerGui") end

local function testStock()
	load("House", "Standard")
	check("na zacatku je vse v CAS", stock:GetAttribute("HadiceB") == 6 and stock:GetAttribute("HadiceC") == 6 and stock:GetAttribute("Proudnice") == 2 and stock:GetAttribute("Rozdelovac") == 1 and stock:GetAttribute("Halligan") == 1)
	goto(Vector3.new(-30, 0, 10)) take("HadiceB")
	check("z dalky nejde brat", have("HadiceB") == 0 and stock:GetAttribute("HadiceB") == 6)
	atShutter("Shutter_Hoses", -1) take("Halligan")
	check("z leve strany nejde brat vybaveni prave", have("Halligan") == 0)
	press(cas.Shutter_Hoses)
	check("roleta otevre prehled a nic neda sama", lockerGui() ~= nil and #player.Backpack:GetChildren() == 0)
	log("FOTO leva roleta plna") task.wait(PHOTO)
	take("HadiceB")
	check("po vyberu se prehled sam zavre", lockerGui() == nil and have("HadiceB") == 1)
	check("kus je v ruce", char:FindFirstChild("HadiceB") ~= nil and stock:GetAttribute("HadiceB") == 5)
	take("HadiceB") take("Proudnice") take("Prechod")
	check("druhou vec CAS nevyda", have("HadiceB") == 1 and have("Proudnice") == 0 and have("Prechod") == 0 and stock:GetAttribute("HadiceB") == 5 and stock:GetAttribute("Proudnice") == 2)
	press(cas.Shutter_Hoses)
	local tile = lockerGui().Panel.Skrin.Polozka_HadiceB
	check("prazdne misto po hadici", tile.Misto5:FindFirstChildOfClass("ViewportFrame").Visible and not tile.Misto6:FindFirstChildOfClass("ViewportFrame").Visible)
	check("tlacitka hlasi plne ruce", lockerGui().Panel.Skrin.Polozka_Proudnice.Vzit.Text == "Plné ruce" and tile.Vratit.Visible, lockerGui().Panel.Skrin.Polozka_Proudnice.Vzit.Text)
	log("FOTO leva roleta, v ruce hadice") task.wait(PHOTO)
	giveBack("HadiceB")
	check("po vraceni zustane prehled otevreny a ruce jsou prazdne", lockerGui() ~= nil and have("HadiceB") == 0 and stock:GetAttribute("HadiceB") == 6)
	take("Rozdelovac")
	check("po vraceni jde vzit neco jineho", have("Rozdelovac") == 1 and stock:GetAttribute("Rozdelovac") == 0)
	giveBack("Rozdelovac")
	if not lockerGui() then press(cas.Shutter_Hoses) end
	goto(Vector3.new(-30, 0, 10))
	check("po odchodu se prehled zavre", lockerGui() == nil)
	atShutter("Shutter_Tech", 1) take("Kuzel")
	check("kuzely a paska neomezene", stock:GetAttribute("Kuzel") == -1 and stock:GetAttribute("Paska") == -1 and have("Kuzel") == 1)
	press(cas.Shutter_Tech)
	check("zebrik neni v rolete", lockerGui().Panel.Skrin:FindFirstChild("Polozka_Zebrik") == nil)
	log("FOTO prava roleta") task.wait(PHOTO)
	goto(Vector3.new(-22, 0, 40)) equip("Kuzel")
	for i = 0, 3 do remotes.PlaceEquipment:FireServer("Kuzel", CFrame.new(-26 + i * 2, 0, 44)) task.wait(0.2) end
	check("kuzel v ruce nedojde", have("Kuzel") == 1 and #CS:GetTagged("SafetyPerimeter") >= 4)
	equip("Halligan") load("House", "Standard")
	check("novy zasah doplni CAS", stock:GetAttribute("Halligan") == 1 and have("Halligan") == 0)
end

local function testGround()
	load("House", "Standard")
	local spot = Vector3.new(-24, 0, 34)
	for i, n in { "Halligan", "HadiceC", "Proudnice", "Termokamera" } do
		goto(spot + Vector3.new(i * 3, 0, 0)) equip(n)
		remotes.DropTool:FireServer() task.wait(0.4)
		local m = lying(n)[1]
		check("odlozeno na zem: " .. n, m ~= nil and have(n) == 0 and m.PrimaryPart.Position.Y < 2.2, m and m.PrimaryPart.Position)
	end
	check("na zemi neni v CAS", stock:GetAttribute("Halligan") == 0)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(spot + Vector3.new(10, 7, 12), spot + Vector3.new(10, 0, 0))
	log("FOTO vybaveni na zemi") task.wait(PHOTO)
	local m = lying("Halligan")[1]
	goto(ground(m.PrimaryPart.Position) + Vector3.new(-1.5, 0, 1)) press(m.PrimaryPart)
	check("ze zeme sebrano do ruky", char:FindFirstChild("Halligan") ~= nil and #lying("Halligan") == 0)
	local other = lying("HadiceC")[1]
	goto(ground(other.PrimaryPart.Position) + Vector3.new(-1.5, 0, 1)) press(other.PrimaryPart)
	check("s plnou rukou druhy kus ze zeme sebrat nejde", have("HadiceC") == 0 and #lying("HadiceC") == 1)
	atShutter("Shutter_Tech", 1) giveBack("Halligan")
	check("sebrany kus jde vratit", stock:GetAttribute("Halligan") == 1)
	equip("HadiceB")
	goto(Vector3.new(-30, 0, 20))
	srv:InvokeServer("kill")
	task.delay(5, function() remotes.LobbyAction:FireServer("Continue") end) -- jediný hráč padl: Game Over
	player.CharacterAdded:Wait() task.wait(2) refresh()
	check("vybaveni padleho zustalo na zemi", #lying("HadiceB") == 1 and stock:GetAttribute("HadiceB") == 5)
end

-- Hasič nese jednu věc a nejde ji schovat: zblízka vyfotit každý druh v ruce
local function testCarry()
	load("House", "Standard")
	check("lista Robloxu s vybavenim je vypnuta", not game:GetService("StarterGui"):GetCoreGuiEnabled(Enum.CoreGuiType.Backpack))
	goto(Vector3.new(-24, 0, 34))
	for _, n in { "HadiceB", "HadiceC", "Proudnice", "Rozdelovac", "Prechod", "PPV", "Zebrik" } do
		check("v ruce: " .. n, equip(n) ~= nil and #player.Backpack:GetChildren() == 0)
		portrait(n, { 35 })
	end
	remotes.EquipGear:FireServer("HadiceC") task.wait(0.4)
	check("druhou vec server neda", have("HadiceC") == 0 and have("Zebrik") == 1)
	equip(nil)
	-- Nesený konec hadice je také jedna věc
	local b1 = cas.Outlet_B1
	goto(ground(b1.Position) - cas:GetPivot().RightVector * 3) equip("HadiceB") act(b1, "AttachHose")
	remotes.EquipGear:FireServer("Rozdelovac") task.wait(0.5)
	check("s koncem hadice v ruce nejde vzit dalsi vec", have("Rozdelovac") == 0 and stock:GetAttribute("Rozdelovac") == 1)
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	remotes.EquipGear:FireServer("Rozdelovac") task.wait(0.5)
	check("po polozeni konce uz ano", have("Rozdelovac") == 1)
	equip(nil)
end

-- Ventilátor: postavit kliknutím i klávesou G, zapnout, vypnout, odnést
local function testFan()
	load("House", "Standard")
	local h = active.ScenarioHouse
	local function fanHere(way)
		local fan = active:FindFirstChild("PlacedPPV")
		check(way .. ": ventilator stoji", fan ~= nil and #lying("PPV") == 0)
		if not fan then return nil end
		task.wait(0.8)
		local body = fan.PrimaryPart
		local switch, carry
		for _, p in body:GetChildren() do
			if p:IsA("ProximityPrompt") then if p.KeyboardKeyCode == Enum.KeyCode.E then switch = p else carry = p end end
		end
		check(way .. ": vyzva Zapnout", switch ~= nil and switch.ActionText == "Zapnout ventilátor", switch and switch.ActionText)
		goto(ground(body.Position) - body.CFrame:VectorToWorldSpace(Vector3.xAxis) * 3)
		hold(switch, body)
		check(way .. ": bezi", fan:GetAttribute("FanRunning") == true and switch.ActionText == "Vypnout ventilátor", switch.ActionText)
		local blade = fan:FindFirstChild("Vrtule")
		local up = blade.CFrame.UpVector task.wait(0.35)
		check(way .. ": vrtule se toci", blade.CFrame.UpVector:Dot(up) < 0.999)
		hold(carry, body)
		check(way .. ": bezici odnest nejde", fan.Parent ~= nil and have("PPV") == 0)
		return fan, body, switch, carry
	end
	goto(Vector3.new(-24, 0, 30)) equip("PPV")
	remotes.DropTool:FireServer() task.wait(0.5)
	local fan, body, switch, carry = fanHere("G")
	if fan then
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(body.Position + Vector3.new(4, 2, 5), body.Position)
		log("FOTO ventilator bezi") task.wait(PHOTO)
		hold(switch, body)
		check("vypnuto", fan:GetAttribute("FanRunning") == false and switch.ActionText == "Zapnout ventilátor")
		hold(carry, body)
		check("vypnuty jde odnest", fan.Parent == nil and char:FindFirstChild("PPV") ~= nil)
	end
	-- Větrání domu: přede dveřmi, s otevřenými dveřmi a oknem
	local o = h.FloorGround.CFrame
	local p = o:PointToWorldSpace(Vector3.new(-1, 0, 15))
	goto(Vector3.new(p.X, 0, p.Z) + Vector3.new(0, 0, 3)) equip("PPV")
	remotes.PlaceEquipment:FireServer("PPV", CFrame.new(p.X, 0, p.Z)) task.wait(0.5)
	fan = fanHere("Klik")
	if not fan then return end
	srv:InvokeServer("set", h.HouseDoor, "IsOpen", true)
	srv:InvokeServer("set", h.WindowBedFront, "IsOpen", true)
	local zone
	for _, z in CS:GetTagged("CompartmentZone") do if z:IsDescendantOf(h) and (z.Position - fan.PrimaryPart.Position).Magnitude < 26 then zone = z end end
	check("zona domu v dosahu ventilatoru", zone ~= nil)
	if zone then
		srv:InvokeServer("set", zone, "SmokeDensity", 0.8) task.wait(3)
		check("ventilator vytlacuje kour", zone:GetAttribute("SmokeDensity") < 0.7, zone:GetAttribute("SmokeDensity"))
	end
end

-- Klíny: do založení v držácích, potom u zadního kola
local function testChocks()
	load("House", "Standard")
	local function seen(name)
		for _, p in cas:GetChildren() do if p.Name == name and p.Transparency < 0.5 then return true end end
		return false
	end
	check("pred zalozenim jsou v drzacich", seen("KlinVDrzaku") and not seen("ZakladaciKlin"))
	local axle = cas:GetPivot() * CFrame.new(-3, 0, 4.6)
	local function photo(name)
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt((axle * CFrame.new(-6.5, 2.4, 3.5)).Position, (axle * CFrame.new(0, 0.9, 1)).Position)
		log("FOTO " .. name) task.wait(PHOTO)
	end
	photo("klin v drzaku")
	goto(ground(cas.WheelChockSpot.Position) - cas:GetPivot().RightVector * 3) press(cas.WheelChockSpot)
	check("po zalozeni jsou u kola", seen("ZakladaciKlin") and not seen("KlinVDrzaku") and cas:GetAttribute("ChocksPlaced") == true)
	goto(Vector3.new(-26, 0, 0))
	photo("klin u kola")
	cam.CFrame = CFrame.lookAt((axle * CFrame.new(-3.6, 1.2, 3.2)).Position, (axle * CFrame.new(0, 0.5, 1.3)).Position)
	log("FOTO klin zblizka") task.wait(PHOTO)
end

local function testHoses()
	load("House", "Standard")
	local b1 = cas.Outlet_B1
	goto(ground(b1.Position) - cas:GetPivot().RightVector * 3) equip("HadiceB") act(b1, "AttachHose")
	check("pripojenim se hadice spotrebuje", have("HadiceB") == 0)
	goto(Vector3.new(-16, 0, 30)) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.4)
	equip("HadiceB") act(find("HOSE_END"), "AttachHose")
	check("prodlouzeni spotrebuje dalsi", have("HadiceB") == 0)
	goto(Vector3.new(-20, 0, 36)) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
	press(find("HOSE_END"), "SmotatHadici")
	check("smotani: jedna hadice do ruky, druha na zem", have("HadiceB") == 1 and #lying("HadiceB") == 1 and find("HOSE_END") == nil and b1:GetAttribute("ConnectedHoseId") == "", have("HadiceB") .. " / " .. #lying("HadiceB"))
	equip(nil)
end

local function testScba()
	load("House", "Standard")
	remotes.EquipGear:FireServer("SCBA") task.wait(0.4) remotes.ToggleScbaMask:FireServer() task.wait(0.5)
	goto(Vector3.new(-30, 0, 60))
	local head = char.Head
	local function whistle() local s = head:FindFirstChild("ZvukPistalky") return s ~= nil and s.Playing end
	check("s plnou lahvi nepiska", not whistle())
	local limit = require(RS.Shared.Config).SCBA.WARN_PRESSURE_BAR
	srv:InvokeServer("set", player, "ScbaAirBar", limit + 3) task.wait(1)
	check("nad mezi nepiska", not whistle(), limit)
	srv:InvokeServer("set", player, "ScbaAirBar", limit - 1) task.wait(1.2)
	check("pod mezi piska", whistle(), head:FindFirstChild("ZvukPistalky") and head.ZvukPistalky.IsLoaded)
	srv:InvokeServer("damage") task.wait(2)
	check("s nizkym tlakem se jeste dycha", srv:InvokeServer("damage") < 0.5)
	srv:InvokeServer("set", player, "ScbaAirBar", 0) task.wait(0.6) srv:InvokeServer("damage") task.wait(3)
	local d = srv:InvokeServer("damage")
	check("prazdna lahev a maska: hasic se dusi", d > 15 and d < 35, d)
	log("FOTO prazdna lahev") task.wait(PHOTO)
	remotes.ToggleScbaMask:FireServer() task.wait(0.6) srv:InvokeServer("damage") task.wait(2)
	check("bez masky na vzduchu se nedusi", srv:InvokeServer("damage") < 0.5)
	goto(ground(cas.Locker_PPE.Position) - cas:GetPivot().RightVector * 4) press(cas.Locker_PPE, "VymenaLahve")
	check("vymena lahve", player:GetAttribute("ScbaAirBar") == 300 and player:GetAttribute("HasSCBA") == true, player:GetAttribute("ScbaAirBar"))
end

local function testAmbulance()
	load("House", "Standard")
	srv:InvokeServer("service", "Ambulance")
	local bed, house = active:WaitForChild("Ambulance"):WaitForChild("Nositka"), active.ScenarioHouse
	local best = math.huge
	for _, p in house:GetDescendants() do
		if p:IsA("BasePart") and p.Name == "FloorGround" then
			local q = p.CFrame:PointToObjectSpace(bed.Position)
			local out = Vector3.new(math.max(0, math.abs(q.X) - p.Size.X / 2), 0, math.max(0, math.abs(q.Z) - p.Size.Z / 2))
			best = math.min(best, out.Magnitude / 2.8)
		end
	end
	check("nositka aspon 15 m od domu", best > 15 and best < 30, string.format("%.1f m", best))
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(Vector3.new(-30, 40, -10), Vector3.new(24, 0, -70))
	log("FOTO sanitka u domu") task.wait(PHOTO)
end

-- Žebřík je na střeše CAS: výstup po vlastních po zádi, vzetí a vrácení nahoře
local function testLadder()
	load("House", "Standard")
	local back = cas:GetPivot()
	local function at(x, z) return ground((back * CFrame.new(x, 0, z)).Position) end
	remotes.CasLocker:FireServer("Take", "Zebrik") task.wait(0.4)
	check("zebrik nejde vzit od rolety", have("Zebrik") == 0)
	equip(nil) goto(at(2.8, 14))
	hum:MoveTo(at(2.8, 5))
	local top, t0 = 0, os.clock()
	while os.clock() - t0 < 9 and top < 11 do top = math.max(top, hrp.Position.Y) task.wait(0.1) end
	log("FOTO na strese") task.wait(1)
	check("vystup na strechu CAS", hrp.Position.Y > 10.5, string.format("%.1f", hrp.Position.Y))
	local spot = cas.ZebrikStrecha
	press(spot)
	check("na strese jde zebrik vzit", have("Zebrik") == 1 and stock:GetAttribute("Zebrik") == 0)
	check("ze strechy zmizel", cas.RoofLadder.Transparency == 1)
	press(spot)
	check("a zase vratit", have("Zebrik") == 0 and stock:GetAttribute("Zebrik") == 1 and cas.RoofLadder.Transparency == 0)
	log("FOTO strecha CAS") task.wait(PHOTO)
	press(spot)
	-- Se žebříkem dolů
	hum:MoveTo(at(2.8, 16)) task.wait(4)
	check("dolu se zebrikem", have("Zebrik") == 1 and hrp.Position.Y < 5, string.format("%.1f", hrp.Position.Y))
end

-- Levý bok CAS: IDP (P), roleta (E) a klíny (U) se nesmí plést; dveře kabiny jen s prázdnýma rukama
local function testControls()
	load("House", "Standard")
	local K = Enum.KeyCode
	local function side(name, dz)
		local at = cas[name].CFrame.Position + cas:GetPivot().LookVector * -(dz or 0)
		goto(ground(at) - cas:GetPivot().RightVector * 3)
		task.wait(0.3)
	end
	-- Klávesy výzev, které hasič právě vidí na levém boku
	local shown = {}
	local PPS = game:GetService("ProximityPromptService")
	local c1 = PPS.PromptShown:Connect(function(p) shown[p] = true end)
	local c2 = PPS.PromptHidden:Connect(function(p) shown[p] = nil end)
	local function seen()
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(hrp.Position - cas:GetPivot().RightVector * 7 + Vector3.new(0, 4, 0), hrp.Position + cas:GetPivot().RightVector * 3)
		task.wait(0.8)
		local list = {}
		for p in shown do if p:IsDescendantOf(cas) and not CS:HasTag(p.Parent, "WaterSocket") then table.insert(list, p.Parent.Name .. ":" .. p.KeyboardKeyCode.Name) end end
		table.sort(list)
		return table.concat(list, " ")
	end
	local function expect(label, want)
		local got = seen()
		check(label, got == want, got)
	end
	srv:InvokeServer("tp", Vector3.new(-40, 3.2, 40)) task.wait(1)
	side("Locker_PPE") expect("u skrine jen IDP", "Locker_PPE:P")
	log("FOTO u skrine IDP") task.wait(PHOTO)
	side("Shutter_Hoses") expect("u rolety jen roleta", "Shutter_Hoses:E")
	log("FOTO u rolety") task.wait(PHOTO)
	side("WheelChockSpot") expect("u kola jen kliny", "WheelChockSpot:U")
	local b1Prompt = cas.Outlet_B1:FindFirstChildOfClass("ProximityPrompt")
	check("u kola se nepripomina vytlak B1", not shown[b1Prompt])
	log("FOTO u kola") task.wait(PHOTO)
	side("Outlet_B1") seen()
	check("u vytlaku B1 je vyzva zpatky", shown[b1Prompt] == true)
	side("DvereRidic") expect("u dveri jen kabina", "DvereRidic:E")
	equip("HadiceB") task.wait(0.4)
	expect("s hadici v ruce se kabina nenabizi", "")
	side("Shutter_Hoses") expect("s hadici u rolety jen roleta", "Shutter_Hoses:E")
	press(cas.Shutter_Hoses)
	check("s hadici v ruce otevre E roletu a nepripoji ji", lockerGui() ~= nil and have("HadiceB") == 1 and cas.Outlet_B1:GetAttribute("ConnectedHoseId") == "")
	log("FOTO roleta s kotouci") task.wait(PHOTO)
	press(cas.Shutter_Hoses)
	for _, kind in { "HadiceB", "HadiceC" } do
		equip(kind) goto(Vector3.new(-30, 0, 40))
		portrait("kotouc v ruce " .. kind, { 0, 90, 200 })
		remotes.DropTool:FireServer() task.wait(0.8)
		check("kotouc lezi na zemi", #lying(kind) >= 1)
		local m = lying(kind)[1]
		if m then
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt(m:GetPivot().Position + Vector3.new(-2.5, 2.5, 2.5), m:GetPivot().Position)
			log("FOTO kotouc na zemi " .. kind) task.wait(PHOTO)
		end
	end
	equip(nil)
	local gear = cas.Locker_PPE.VystrojIDP
	side("Locker_PPE") press(cas.Locker_PPE, "VystrojIDP")
	check("P oblece IDP", player:GetAttribute("HasSCBA") == true)
	check("odlozeni IDP chce delsi podrzeni", gear.ActionText == "Odložit IDP" and gear.HoldDuration > 1, gear.ActionText)
	gear:InputHoldBegin() task.wait(0.5) gear:InputHoldEnd() task.wait(0.4)
	check("kratky stisk IDP nesunda", player:GetAttribute("HasSCBA") == true)
	press(cas.Locker_PPE, "VystrojIDP")
	check("dlouhy stisk IDP odlozi", player:GetAttribute("HasSCBA") ~= true)
	side("WheelChockSpot") press(cas.WheelChockSpot)
	local chock = cas.WheelChockSpot:FindFirstChildOfClass("ProximityPrompt")
	check("U zalozi kliny", cas:GetAttribute("ChocksPlaced") == true and chock.KeyboardKeyCode == K.U and chock.ActionText == "Odebrat klíny a vypnout majáky", chock.ActionText)
	chock:InputHoldBegin() task.wait(0.5) chock:InputHoldEnd() task.wait(0.4)
	check("kratky stisk kliny neodebere", cas:GetAttribute("ChocksPlaced") == true)
	press(cas.WheelChockSpot)
	check("dlouhy stisk je odebere", cas:GetAttribute("ChocksPlaced") == false)
	c1:Disconnect() c2:Disconnect()
end

-- Práškový a CO2 přístroj: roleta, náplň, hašení podle druhu požáru, trojitá ochrana
local function testExtinguishers()
	local POWDER, CO2 = "HasiciPrasek", "HasiciCO2"
	local function set(inst, name, v) srv:InvokeServer("set", inst, name, v) end
	local function waitFor(limit, fn)
		local t0 = os.clock()
		while os.clock() - t0 < limit do
			if fn() then return true end
			task.wait(0.1)
		end
		return false
	end
	local function hud() return player.PlayerGui:FindFirstChild("ExtinguisherHud") end
	-- Míří kamerou na ohnisko a drží páku, dokud neplatí fn nebo neuplyne čas
	local function spray(tool, node, limit, fn, photo)
		cam.CameraType = Enum.CameraType.Scriptable
		local back = (hrp.Position - node.Position) * Vector3.new(1, 0, 1)
		cam.CFrame = CFrame.lookAt(hrp.Position + back.Unit * 7 + Vector3.new(0, 4, 0), node.Position)
		task.wait(0.2)
		tool:Activate()
		if photo then task.wait(1) log("FOTO " .. photo) end
		local ok = waitFor(limit, fn)
		tool:Deactivate() task.wait(0.4)
		cam.CameraType = Enum.CameraType.Custom
		return ok
	end
	local function beside(node, dist) goto(ground(node.Position) + Vector3.new(-dist, 0, 0)) end
	local function row(text)
		for _, l in player.PlayerGui.ObjectiveGui:GetDescendants() do
			if l:IsA("TextLabel") and l.Visible and string.find(l.Text, text, 1, true) then return l end
		end
	end
	local function drop(name, at)
		goto(at) equip(name) remotes.DropTool:FireServer() task.wait(0.4)
	end

	load("Car", "ICE")
	check("v CAS je po jednom", stock:GetAttribute(POWDER) == 1 and stock:GetAttribute(CO2) == 1)
	atShutter("Shutter_Hoses", -1) press(cas.Shutter_Hoses)
	local shelf = lockerGui().Panel.Skrin
	check("oba jsou v leve rolete", shelf:FindFirstChild("Polozka_" .. POWDER) ~= nil and shelf:FindFirstChild("Polozka_" .. CO2) ~= nil)
	for _, t in shelf:GetChildren() do
		for _, l in t:GetChildren() do
			if l:IsA("TextLabel") then check("text se vejde: " .. l.Text, l.TextFits) end
		end
	end
	log("FOTO leva roleta s pristroji") task.wait(PHOTO)
	take(POWDER) take(CO2)
	check("v ruce je jen jeden", have(POWDER) == 1 and have(CO2) == 0 and hud() ~= nil)
	goto(Vector3.new(-24, 0, 34)) portrait(POWDER, { 35, -60 })
	equip(CO2) portrait(CO2, { 35, -60 })

	-- Zbývající náplň přežije odložení, v CAS se přístroj vymění za plný
	set(char[CO2], "Charge", 40) remotes.DropTool:FireServer() task.wait(0.4)
	local laid = lying(CO2)[1]
	check("na zemi zustane napln", laid ~= nil and laid:GetAttribute("Charge") == 40)
	goto(ground(laid.PrimaryPart.Position) + Vector3.new(-1.5, 0, 1)) press(laid.PrimaryPart)
	check("po sebrani take", char:FindFirstChild(CO2) ~= nil and char[CO2]:GetAttribute("Charge") == 40)
	equip(nil)
	check("vraceny je zase plny", equip(CO2):GetAttribute("Charge") == 100)

	-- Hašení
	local car = active.ScenarioCar
	local spill, engine, cabin = car.SpillFire, car.EngineFire, car.CabinFire
	local function on(node) return node:GetAttribute("Active") == true end
	local tool = equip(POWDER)
	beside(spill, 30) spray(tool, spill, 2, function() return false end)
	check("z dalky prasek nedosahne", on(spill) and tool:GetAttribute("Charge") < 95, tool:GetAttribute("Charge"))
	beside(spill, 9)
	check("prasek uhasi rozlite palivo", spray(tool, spill, 9, function() return not on(spill) end, "prasek na palivo") and spill:GetAttribute("Fuel") == 0, tool:GetAttribute("Charge"))
	check("po pusteni paky nestrika", tool:GetAttribute("Spraying") == false)
	set(tool, "Charge", 100) beside(cabin, 9)
	check("prasek srazi plamen v kabine", spray(tool, cabin, 12, function() return not on(cabin) end), cabin:GetAttribute("Heat"))
	check("kabina dal zhne a pocita se jako ohnisko", cabin:GetAttribute("Glowing") == true and waitFor(1, function() return car:GetAttribute("FiresLeft") == 2 end), car:GetAttribute("FiresLeft"))
	srv:InvokeServer("water", cabin, 6)
	check("voda ohnisko dohasi", cabin:GetAttribute("Glowing") == nil and not on(cabin), cabin:GetAttribute("Heat"))

	tool = equip(CO2) beside(engine, 6)
	local heat = engine:GetAttribute("Heat")
	spray(tool, engine, 2, function() return false end)
	check("pres zavrenou kapotu CO2 neucinkuje", on(engine) and engine:GetAttribute("Heat") >= heat - 15, engine:GetAttribute("Heat"))
	set(car.Hood, "IsOpen", true) set(tool, "Charge", 100) task.wait(0.5)
	check("CO2 srazi plamen motoru", spray(tool, engine, 12, function() return not on(engine) end, "CO2 na motor"), engine:GetAttribute("Heat"))
	check("motor se bez vody znovu rozhori", waitFor(20, function() return on(engine) end))
	set(tool, "Charge", 4) spray(tool, engine, 2, function() return false end)
	check("napln dojde", tool:GetAttribute("Charge") == 0 and tool:GetAttribute("Spraying") == false and string.find(hud().Panel:FindFirstChild("Napln", true).Text, "Prázdný") ~= nil)

	-- Trojitá ochrana u auta
	load("Car", "ICE") car = active.ScenarioCar
	local mid = ground(car.PrimaryPart.Position)
	check("ochrana na zacatku chybi cela", waitFor(2, function() return row("chybí: voda, prášek, CO2") ~= nil end))
	drop(POWDER, mid + Vector3.new(-40, 0, 0)) task.wait(0.5)
	check("daleko od auta se nepocita", car:GetAttribute("CoverPrasek") ~= true)
	drop(CO2, mid + Vector3.new(-20, 0, 3)) task.wait(0.5)
	check("lezici CO2 u auta plati", car:GetAttribute("CoverCO2") == true)
	local far = lying(POWDER)[1]
	goto(ground(far.PrimaryPart.Position) + Vector3.new(-1.5, 0, 1)) press(far.PrimaryPart)
	goto(mid + Vector3.new(-20, 0, 0)) task.wait(0.5)
	check("prasek v ruce u auta plati", car:GetAttribute("CoverPrasek") == true and car:GetAttribute("CoverDone") ~= true)
	set(car, "WaterDone", true)
	check("s vodou je ochrana trojita", waitFor(2, function() return car:GetAttribute("CoverDone") == true end) and waitFor(1, function() return row("Trojitá ochrana: voda, prášek, CO2") ~= nil end))
	log("FOTO prehled auta") task.wait(3)

	-- Baterie elektromobilu
	load("Car", "EV") car = active.ScenarioCar
	tool = equip(POWDER) local battery = car.EvBatteryFire
	beside(battery, 8) spray(tool, battery, 8, function() return not on(battery) end)
	check("prasek baterii neuhasi", on(battery) and battery:GetAttribute("Heat") >= 240, battery:GetAttribute("Heat"))

	-- Únik nebezpečné látky
	load("Incident", "Standard")
	local site = active.ScenarioIncident
	local o, wind = ground(site.PrimaryPart.Position), active:GetAttribute("WindDirection")
	check("krok je i u uniku latky", waitFor(3, function() return row("7. Trojitá ochrana, chybí: voda, prášek, CO2") ~= nil end))
	for _, l in player.PlayerGui.ObjectiveGui:GetDescendants() do
		if l:IsA("TextLabel") and l.Visible then check("text se vejde: " .. l.Text, l.TextBounds.X <= l.AbsoluteSize.X) end
	end
	drop(POWDER, o - wind * 52) drop(CO2, o - wind * 52 + Vector3.new(4, 0, 0)) task.wait(0.5)
	check("pristroje u hranice zony plati, voda chybi", site:GetAttribute("CoverPrasek") == true and site:GetAttribute("CoverCO2") == true and site:GetAttribute("CoverDone") ~= true)
	set(site, "CoverVoda", true)
	check("trojita ochrana splnena", waitFor(2, function() return site:GetAttribute("CoverDone") == true end))
	log("FOTO prehled uniku latky") task.wait(3)
end

-- Zvětšené hasicí přístroje: roleta, ruka, zem a začátek proudu u hubice
local function testBottleSize()
	load("Car", "ICE")
	atShutter("Shutter_Hoses", -1) press(cas.Shutter_Hoses)
	log("FOTO pristroje v rolete") task.wait(PHOTO)
	for name, height in { HasiciPrasek = 1.95, HasiciCO2 = 2.28 } do
		goto(Vector3.new(-24, 0, 34))
		local tool = equip(name) task.wait(0.5)
		local handle = tool.Handle
		check(name .. ": velikost", math.abs(handle.Size.Y - height) < 0.01, handle.Size)
		local hand = (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")).Position
		local gap = (handle.CFrame * tool.Grip.Position - hand).Magnitude
		check(name .. ": ruka drzi madlo", gap < 0.6, gap)
		local bottom = handle.Position.Y - height / 2
		check(name .. ": nedre o zem", bottom > 0.3, bottom)
		portrait(name, { 35, -60 })
		-- Oblak vychází z konce hubice, ne z těla přístroje
		local front = math.huge
		for _, p in handle:GetChildren() do
			if p:IsA("BasePart") and string.sub(p.Name, 1, 6) == "Hubice" then
				front = math.min(front, handle.CFrame:PointToObjectSpace(p.Position).Z - p.Size.X / 2)
			end
		end
		check(name .. ": zacatek proudu na konci hubice", math.abs(handle.Usti.Position.Z - front) < 0.06, `{handle.Usti.Position.Z} / {front}`)
		tool:Activate() task.wait(1)
		local cloud = handle.Usti:FindFirstChild("Hasivo")
		check(name .. ": strika z hubice", cloud ~= nil and cloud.Enabled)
		log("FOTO " .. name .. " strika") task.wait(3)
		tool:Deactivate() task.wait(0.5)
		remotes.DropTool:FireServer() task.wait(0.5)
		local laid = lying(name)[1]
		check(name .. ": stoji na zemi", laid ~= nil and math.abs(laid.PrimaryPart.Position.Y - height / 2) < 0.4, laid and laid.PrimaryPart.Position)
	end
end

local ALL = { VELIKOST = testBottleSize, PRISTROJE = testExtinguishers, OVLADANI = testControls, SKLAD = testStock, ZEM = testGround, HADICE = testHoses, IDP = testScba, SANITKA = testAmbulance, ZEBRIK = testLadder, VENTILATOR = testFan, NESENI = testCarry, KLIN = testChocks }
for _, name in string.split(RS:WaitForChild("TestPlan").Value, " ") do
	log("== " .. name)
	local ok, err = xpcall(ALL[name], debug.traceback)
	if not ok then log("FAIL skript", err) end
	cam.CameraType = Enum.CameraType.Custom
end
log("HOTOVO")
