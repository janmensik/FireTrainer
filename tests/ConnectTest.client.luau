-- Test připojování v Požáru domu: hasič nese jednu věc, bere ji z rolety, odkládá a připojuje výzvami.
-- Plán je v ReplicatedStorage.TestPlan, jen v testovacím sestavení connect.project.json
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


local pps = game:GetService("ProximityPromptService")
local shown = {}
pps.PromptShown:Connect(function(q) shown[q] = true end)
pps.PromptHidden:Connect(function(q) shown[q] = nil end)

local function held()
	local t = char:FindFirstChildOfClass("Tool") or player.Backpack:FindFirstChildOfClass("Tool")
	return t and t.Name
end
local function lookFrom(target)
	cam.CameraType = Enum.CameraType.Scriptable
	local away = (hrp.Position - target) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.zAxis
	cam.CFrame = CFrame.lookAt(hrp.Position + away * 6 + Vector3.new(0, 4, 0), target)
	task.wait(0.8)
end
-- Stiskne právě zobrazenou výzvu s danou klávesou; vrací její text
local function key(code, target)
	lookFrom(target)
	local text = "zadna vyzva"
	for q in shown do
		if q.Parent and q.KeyboardKeyCode == code then
			text = q.ActionText .. " / " .. q.ObjectText
			q:InputHoldBegin() task.wait(q.HoldDuration + 0.3) q:InputHoldEnd() task.wait(0.6)
			break
		end
	end
	cam.CameraType = Enum.CameraType.Custom
	return text
end
-- Chůze po zemi; přenesení (goto) by proudnici v ruce odpojilo od hadice
local function walk(pos)
	for _ = 1, 3 do
		hum:MoveTo(Vector3.new(pos.X, hrp.Position.Y, pos.Z))
		if waitFor(7, function() return ((hrp.Position - pos) * Vector3.new(1, 0, 1)).Magnitude < 1.5 end) then return true end
	end
	return false
end
local E, F = Enum.KeyCode.E, Enum.KeyCode.F
local menu = player.PlayerGui:WaitForChild("ConnectGui"):WaitForChild("Nabidka")
local function rows()
	local list = {}
	for i = 1, 6 do
		local b = menu["Misto" .. i]
		if menu.Visible and b.Visible then table.insert(list, (string.gsub(b.Text, "► ", ""))) end
	end
	return table.concat(list, ", ")
end

-- Jeden kus z levé rolety CAS
local function take(id)
	for _, s in CS:GetTagged("CAS_Shutter") do
		if s:IsDescendantOf(cas) and s:GetAttribute("Side") == "Left" then
			goto(ground(s.Position) + (ground(s.Position) - ground(cas:GetPivot().Position)).Unit * 4)
			break
		end
	end
	remotes.CasLocker:FireServer("Take", id) task.wait(0.7)
	check("z rolety v ruce: " .. id, held() == id, held())
end
local function layEnd(pos) goto(pos) remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.6) end
local function dropTool() remotes.DropTool:FireServer() task.wait(0.6) end
local function placed() return active:FindFirstChild("PlacedDistributor") end
local function loose(item)
	for _, m in active:GetChildren() do if m.Name == "DroppedEquipment" and m:GetAttribute("Item") == item then return m end end
end
local function idOf(s) return s:GetAttribute("ConnectedHoseId") or "" end
local DP = Vector3.new(12, 0, -14)
local b1
local function start()
	load("House", "Standard")
	remotes.ConfirmCasStaging:FireServer(CFrame.new(4, 0, 12) * CFrame.Angles(0, math.pi, 0)) task.wait(1)
	cas = workspace.CAS
	b1 = cas.Outlet_B1
	if cas:GetAttribute("HandbrakeSet") ~= true then remotes.ToggleCasFeature:FireServer("Handbrake") end
end
local function side() local s = cas:GetPivot() return s.RightVector * math.sign(s:PointToObjectSpace(b1.Position).X) end
local function hoseFromCas()
	take("HadiceB")
	goto(ground(b1.Position) + side() * 3)
	local text = key(E, b1.Position)
	check("hadice B na vytlak CAS", idOf(b1) ~= "" and held() == nil, text)
end
-- Rozdělovač odložený klávesou G musí být funkční
local function distributorByG(pos)
	take("Rozdelovac")
	goto(pos + Vector3.new(0, 0, 3)) dropTool()
	local d = placed()
	check("rozdelovac odlozeny G ma spojky", d ~= nil and d:FindFirstChild("InletB") ~= nil and loose("Rozdelovac") == nil)
	return d
end

local function testInlet()
	for i, s in { Vector3.new(0, 0, 3.5), Vector3.new(0, 0, -4), Vector3.new(-3.5, 0, 0), Vector3.new(3.5, 0, 0) } do
		start()
		local d = distributorByG(DP)
		hoseFromCas()
		local c = ground(d.PrimaryPart.Position)
		goto(c + s)
		local text = key(E, d.PrimaryPart.Position)
		check("neseny konec B na vstup, strana " .. i, idOf(d.InletB) ~= "" and idOf(d.InletB) == idOf(b1), text)
	end
	-- Konec odložený dál, rozdělovač přinesený k němu
	start()
	hoseFromCas()
	layEnd(DP)
	local e = find("HOSE_END")
	take("Rozdelovac")
	goto(ground(e.Position) + Vector3.new(2.5, 0, 0))
	local text = key(E, e.Position)
	local d = placed()
	check("rozdelovac z ruky na lezici konec B", d ~= nil and idOf(d.InletB) == idOf(b1) and held() == nil and find("HOSE_END") == nil, text)
	shot("rozdelovac na konci hadice", DP + Vector3.new(6, 6, 6), DP)
	cam.CameraType = Enum.CameraType.Custom
	-- Konec leží 9 studů od vstupu: s prázdnou rukou ho jde zvednout i připojit
	start()
	d = distributorByG(DP)
	hoseFromCas()
	layEnd(ground(d.InletB.Position) + Vector3.new(0, 0, 9))
	check("vzdaleny konec se sam nepripoji", idOf(d.InletB) == "")
	goto(ground(d.InletB.Position) + Vector3.new(0, 0, 2.5))
	text = key(E, d.InletB.Position)
	check("lezici konec B od vstupu", idOf(d.InletB) == idOf(b1), text)
end

-- Výběr místa u rozdělovače
local function testChoice()
	start()
	local d = distributorByG(DP)
	take("HadiceB")
	goto(ground(d.PrimaryPart.Position) + Vector3.new(0, 0, 3.5)) task.wait(0.4)
	check("hadice B: vstup i stred na vyber", string.find(rows(), "vstup") ~= nil and string.find(rows(), "střední") ~= nil, rows())
	local text = key(E, d.PrimaryPart.Position)
	check("hadice B zacina na vstupu", idOf(d.InletB) ~= "" and held() == nil, text)
	goto(ground(b1.Position) + side() * 3)
	text = key(E, b1.Position)
	check("jeji druhy konec na vytlak CAS", idOf(b1) ~= "" and idOf(b1) == idOf(d.InletB), text)
	take("HadiceC")
	goto(ground(d.PrimaryPart.Position) + Vector3.new(0, 0, -4.5)) task.wait(0.4)
	check("hadice C: levy a pravy na vyber", string.find(rows(), "levý") ~= nil and string.find(rows(), "pravý") ~= nil, rows())
	lookFrom(d.PrimaryPart.Position) log("FOTO vyber mista") task.wait(PHOTO)
	cam.CameraType = Enum.CameraType.Custom
	log("KLAVESA V") -- skutečný stisk dělá člověk nebo MCP; bez něj platí nejbližší místo
	text = key(E, d.PrimaryPart.Position)
	check("hadice C na vystupu", idOf(d.OutletL) ~= "" or idOf(d.OutletR) ~= "", text)
	-- Nesený konec C a ležící proudnice
	layEnd(DP + Vector3.new(0, 0, -14))
	local e = find("HOSE_END")
	take("Proudnice")
	goto(ground(e.Position) + Vector3.new(-2, 0, 0))
	text = key(E, e.Position)
	check("proudnice z ruky na lezici konec C", e:GetAttribute("HasNozzle") == true and held() == "Proudnice", text)
	remotes.SocketAction:FireServer(e:GetAttribute("SocketId"), "DetachNozzle") task.wait(0.5)
	dropTool()
	check("odpojena proudnice lezi", loose("Proudnice") ~= nil and held() == nil)
	goto(ground(e.Position) + Vector3.new(0, 0, 1.5))
	text = key(E, e.Position)
	check("konec C zvednut", find("HOSE_END") == nil, text)
	text = key(E, loose("Proudnice"):GetPivot().Position)
	e = find("HOSE_END")
	check("lezici proudnice na neseny konec C", e ~= nil and e:GetAttribute("HasNozzle") == true and held() == "Proudnice" and loose("Proudnice") == nil, text)
	for _, c in { { "MainPower", true }, { "PtoActive", true }, { "VacuumAuto", true }, { "TankValveOpen", true }, { "DischargeB1Open", true }, { "TargetBar", 6 } } do send(c[1], c[2]) end
	check("dosel s proudnici k rozdelovaci", walk(ground(d.PrimaryPart.Position) + Vector3.new(-4, 0, -3)) and char:FindFirstChild("Proudnice") ~= nil and char.Proudnice:GetAttribute("AttachedSocketId") ~= "")
	local out = if idOf(d.OutletL) ~= "" then d.OutletL else d.OutletR
	act(out, "ToggleValve")
	remotes.UpdateNozzleControl:FireServer("Open", true)
	local n = char:FindFirstChild("Proudnice")
	check("cele vedeni strika", waitFor(12, function() return n ~= nil and (n:GetAttribute("EffectiveFlow") or 0) > 80 end), n and n:GetAttribute("EffectiveFlow"))
	remotes.UpdateNozzleControl:FireServer("Open", false)
end

-- Vedení bez rozdělovače a ostatní dvojice
local function testPairs()
	start()
	take("HadiceB") goto(DP) dropTool()
	check("smotana hadice B lezi", loose("HadiceB") ~= nil and held() == nil)
	take("Prechod") goto(DP + Vector3.new(-6, 0, 0)) dropTool()
	hoseFromCas()
	goto(DP + Vector3.new(0, 0, 3))
	local text = key(E, DP)
	check("lezici hadice B prodlouzi neseny konec", loose("HadiceB") == nil, text)
	goto(DP + Vector3.new(-6, 0, 3))
	text = key(E, DP + Vector3.new(-6, 0, 0))
	check("lezici prechod na neseny konec B", loose("Prechod") == nil, text)
	layEnd(DP + Vector3.new(-6, 0, 0))
	local e = find("HOSE_END")
	check("konec ma prechod", e:GetAttribute("Adapter") == true)
	take("Proudnice")
	goto(ground(e.Position) + Vector3.new(2, 0, 1))
	text = key(E, e.Position)
	check("proudnice na prechod", e:GetAttribute("HasNozzle") == true, text)
	remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.6)
	local function offered()
		goto(ground(e.Position) + Vector3.new(2, 0, 1)) task.wait(0.4)
		lookFrom(e.Position)
		local text
		for q in shown do if q.Name == "Pripojit" then text = q.ActionText end end
		cam.CameraType = Enum.CameraType.Custom
		return text
	end
	take("HadiceC")
	text = offered()
	check("hadice C se na prechod s proudnici nenabizi", text == nil, text)
	act(e, "AttachHose")
	check("proudnice na prechodu zustala", e:GetAttribute("HasNozzle") == true and #CS:GetTagged("LaidNozzle") == 1 and held() == "HadiceC" and loose("Proudnice") == nil)
	local x = e:FindFirstChild("OdpojitProudnici")
	if x then x:InputHoldBegin() task.wait(x.HoldDuration + 0.3) x:InputHoldEnd() task.wait(0.6) end
	check("lezici proudnice odpojena klavesou X", e:GetAttribute("HasNozzle") == false and loose("Proudnice") ~= nil)
	text = offered()
	check("na volny prechod se hadice C nabidne", text ~= nil, text)
	text = key(E, e.Position)
	check("hadice C vede z prechodu", (e:GetAttribute("NextHoseId") or "") ~= "" and held() == nil, text)
	layEnd(ground(e.Position) + Vector3.new(0, 0, -14))
	goto(ground(e.Position) + Vector3.new(2, 0, 1))
	act(e, "RollUp")
	check("smotana hadice C je v ruce", held() == "HadiceC" and (e:GetAttribute("NextHoseId") or "") == "", held())
	dropTool()
	take("HadiceB")
	text = offered()
	check("hadice B se na prechod nenabizi", text == nil, text)
	remotes.SocketAction:FireServer(e:GetAttribute("SocketId"), "PickUpEnd") task.wait(0.5)
	check("s plnyma rukama konec zvednout nejde", e.Parent ~= nil and held() == "HadiceB")
end

local ALL = { VSTUP = testInlet, VYBER = testChoice, DVOJICE = testPairs }
for _, name in string.split(RS:WaitForChild("TestPlan").Value, " ") do
	log("== " .. name)
	local ok, err = xpcall(ALL[name], debug.traceback)
	if not ok then log("FAIL skript", err) end
	cam.CameraType = Enum.CameraType.Custom
end
log("HOTOVO")
