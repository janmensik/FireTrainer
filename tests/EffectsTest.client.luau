-- Test zásahu plamenů vodou a termokamery (effects.project.json). Plán je v ReplicatedStorage.TestPlan
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local hose = RS:WaitForChild("EffectsTestServer")
local remotes = RS:WaitForChild("Remotes")
local cam = workspace.CurrentCamera
local PHOTO = 6 -- s na snímek obrazovky
local char, hum, hrp
local function log(...) print("TEST|", ...) end
local function check(name, ok, info) log(if ok then "OK  " else "FAIL", name, info or "") end
local function load(id, var)
	remotes.SelectScenario:FireServer(id, var)
	task.wait(2.5)
	char = player.Character or player.CharacterAdded:Wait()
	hum, hrp = char:WaitForChild("Humanoid"), char:WaitForChild("HumanoidRootPart")
	srv:InvokeServer("heal")
	return workspace.ActiveScenario
end
local function look(from, at)
	srv:InvokeServer("tp", Vector3.new(from.X, 3.2, from.Z))
	task.wait(0.5)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(Vector3.new(from.X, from.Y, from.Z), at)
end
local function fps(seconds)
	local n, t0 = 0, os.clock()
	while os.clock() - t0 < seconds do RunService.RenderStepped:Wait() n += 1 end
	return n / (os.clock() - t0)
end
local function on(node, name) local e = node:FindFirstChild(name) return e ~= nil and e.Enabled end
local function hoseAsync(...)
	local args = { ... }
	task.spawn(function() hose:InvokeServer(table.unpack(args)) end)
end

local tests = {}
function tests.PLAMENY()
	local car = load("Car", "ICE").ScenarioCar
	local node = car.CabinFire
	look(node.Position + Vector3.new(-17, 4, 8), node.Position)
	task.wait(1)
	local before = node.FireEffect.Size
	check("bez vody zadna para", not on(node, "VodniPara") and not on(node, "KourHaseni"))
	log("FOTO plamen pred zasahem") task.wait(PHOTO)
	hoseAsync(node, "Fog", 150, 4)
	task.wait(2.5)
	check("mlha: plamen se zmensil", node.FireEffect.Size < before * 0.8, string.format("%.1f -> %.1f", before, node.FireEffect.Size))
	check("mlha: para, kour a kapky", on(node, "VodniPara") and on(node, "KourHaseni") and on(node, "OdrazVody"), node:GetAttribute("WaterLpm"))
	log("FOTO plamen pod vodou") task.wait(4.5)
	check("po zavreni para odezni", not on(node, "VodniPara") and node:GetAttribute("WaterLpm") == 0)
	local spill = car.SpillFire
	before = spill.FireEffect.Size
	srv:InvokeServer("set", spill, "WaterPattern", "Compact") srv:InvokeServer("set", spill, "WaterLpm", 150)
	task.wait(1.5)
	check("kompaktni proud do benzinu plamen zvetsi", spill.FireEffect.Size > before, string.format("%.1f -> %.1f", before, spill.FireEffect.Size))
	srv:InvokeServer("set", spill, "WaterLpm", 0)
	hoseAsync(node, "Fog", 150, 40)
	local t0 = os.clock()
	while node:GetAttribute("Active") and os.clock() - t0 < 40 do task.wait(0.1) end
	check("ohnisko uhaslo", not node:GetAttribute("Active") and not node.FireEffect.Enabled, string.format("%.1f s", os.clock() - t0))
	log("FOTO para po uhaseni") task.wait(PHOTO)
end

local function display() return player.PlayerGui:FindFirstChild("ThermalCameraGui") end
local function openTic()
	remotes.EquipGear:FireServer("Termokamera") task.wait(0.6)
	local tool = player.Backpack:FindFirstChild("Termokamera") or char:FindFirstChild("Termokamera")
	if tool and tool.Parent ~= char then hum:EquipTool(tool) end
	task.wait(3)
	local gui = display()
	local vp = gui and gui:FindFirstChild("Displej", true)
	return vp, vp and vp:FindFirstChildOfClass("WorldModel")
end
function tests.TERMO_AUTO()
	local car = load("Car", "ICE").ScenarioCar
	look(car.CabinFire.Position + Vector3.new(-17, 4, 8), car.CabinFire.Position)
	local nodes, base = #CS:GetTagged("FireNode"), fps(2)
	local vp, world = openTic()
	check("displej svit", vp ~= nil)
	if not vp then return end
	check("obraz ma dily okoli", #world:GetChildren() > 100, #world:GetChildren())
	check("kopie nepribyly mezi ohniska", #CS:GetTagged("FireNode") == nodes)
	check("teplomer meri", string.match(vp.Teplota.Text, "%d") ~= nil, vp.Teplota.Text)
	log("INFO snimku/s bez termokamery a s ni", string.format("%.0f / %.0f", base, fps(3)))
	log("FOTO termokamera auto") task.wait(PHOTO)
	hoseAsync(car.CabinFire, "Fog", 150, PHOTO) task.wait(2)
	log("FOTO termokamera pod vodou") task.wait(PHOTO)
	hum:UnequipTools() task.wait(0.4)
	check("po schovani displej zmizi", display() == nil)
end
function tests.TERMO_GARAZ()
	local g = load("Garage", "Standard").ScenarioGarage
	local v = g.Victim.Position
	look(v + Vector3.new(7, 4, 9), v)
	local vp = openTic()
	log("INFO teplota v zamerovaci na osobe", vp and vp.Teplota.Text)
	log("FOTO termokamera osoba v kouri") task.wait(PHOTO)
	cam.CFrame = CFrame.lookAt(cam.CFrame.Position, g.GarageCarFire.Position + Vector3.new(0, 4, 0))
	log("FOTO termokamera ohen a strop v garazi") task.wait(PHOTO)
	hum:UnequipTools()
end
function tests.TERMO_EV()
	local car = load("Car", "EV").ScenarioCar
	look(car.EvBatteryFire.Position + Vector3.new(-14, 4, 0), car.EvBatteryFire.Position)
	local vp = openTic()
	check("teplomer pozna baterii", vp and vp.Popis.Text == "baterie", vp and vp.Popis.Text .. " " .. vp.Teplota.Text)
	log("FOTO termokamera EV") task.wait(PHOTO)
	hum:UnequipTools()
end

function tests.MASKA()
	load("Car", "ICE")
	if player:GetAttribute("HasSCBA") ~= true then remotes.EquipGear:FireServer("SCBA") task.wait(0.6) end
	local visor = player.PlayerGui.MaskGui.Zornik
	check("bez masky plny vyhled", not visor.Visible)
	remotes.ToggleScbaMask:FireServer() task.wait(0.8)
	cam.CameraType = Enum.CameraType.Custom
	player.CameraMinZoomDistance = 12 player.CameraMaxZoomDistance = 12 task.wait(0.8)
	check("maska zuzi vyhled i z 3. osoby", visor.Visible)
	local function hose() return player.Character.Vystroj:FindFirstChild("IDP_HadiceKMasce", true) end
	check("hadice k masce je z 3. osoby videt", hose() ~= nil and hose().Visible)
	local above = true
	for _, g in player.PlayerGui:GetChildren() do
		if g:IsA("ScreenGui") and g.Name ~= "SmokeGui" and g ~= player.PlayerGui.MaskGui and g.DisplayOrder <= player.PlayerGui.MaskGui.DisplayOrder then above = false log("INFO pod maskou:", g.Name) end
	end
	check("vsechny panely jsou nad maskou", above)
	log("FOTO maska 3. osoba") task.wait(PHOTO)
	player.CameraMinZoomDistance = 0.5 player.CameraMaxZoomDistance = 0.5 task.wait(0.8)
	check("maska z 1. osoby", visor.Visible)
	local eye = (cam.CFrame.Position - player.Character.Head.Position).Magnitude
	check("hadice k masce neni z 1. osoby videt", hose() ~= nil and not hose().Visible, string.format("kamera %.2f studu od hlavy", eye))
	log("FOTO maska 1. osoba") task.wait(PHOTO)
	player.CameraMaxZoomDistance = 128 player.CameraMinZoomDistance = 12 task.wait(0.8)
	check("po navratu do 3. osoby je hadice zase videt", hose() ~= nil and hose().Visible)
	player.CameraMinZoomDistance = 0.5
	remotes.ToggleScbaMask:FireServer() task.wait(0.8)
	check("po sejmuti plny vyhled", not visor.Visible)
end

local jet = RS:WaitForChild("JetTestServer")
-- Hašení stejného ohniska stejnou vzdáleností a průtokem
local function timeToOut(pattern, dist, limit)
	local node = load("Car", "ICE").ScenarioCar.CabinFire
	local origin = node.Position + Vector3.new(-dist, 1, 0)
	local dir = (node.Position - origin).Unit
	if pattern == "Compact" then dir = (dir + Vector3.new(0, dist / 900, 0)).Unit end -- malé nadmíření
	task.spawn(function() jet:InvokeServer(origin, dir, pattern, 150, 6, limit, node) end)
	local t0 = os.clock()
	while node:GetAttribute("Active") and os.clock() - t0 < limit do task.wait(0.05) end
	return if node:GetAttribute("Active") then nil else os.clock() - t0
end
function tests.DRAHA()
	load("Car", "ICE")
	local WaterJet = require(RS.Shared.WaterJet)
	local from = Vector3.new(60, 3.6, 90)
	local function land(deg, bar) -- dostřik v metrech na rovině y = 0
		local l = WaterJet.Launch(from, Vector3.new(0, math.sin(math.rad(deg)), -math.cos(math.rad(deg))), bar, 150)
		local t = 0
		while WaterJet.Position(l, t).Y > 0 do t += 0.01 end
		return (from.Z - WaterJet.Position(l, t).Z) / 2.8
	end
	local flat, up, weak = land(0, 6), land(20, 6), land(20, 3)
	check("vodorovny proud dopadne za 12 az 17 m", flat > 12 and flat < 17, string.format("%.1f m", flat))
	check("nejvetsi dostrik je 21 az 27 m", up > 21 and up < 27, string.format("%.1f m", up))
	check("slabsi tlak dostrikne min", weak < up - 4, string.format("%.1f m", weak))
	local d = jet:InvokeServer(from, Vector3.new(0, 0, -1), "Compact", 150, 6, 0.1)
	check("server necha proud dopadnout na zem", d < 60, string.format("draha %.1f studs", d))
end
-- Zeslábnutí tepla na ohnisku za 3 s: mlha na 8 m musí dosáhnout, za 10 m už ne
local function heatDrop(dist)
	local node = load("Car", "ICE").ScenarioCar.CabinFire
	local h0 = node:GetAttribute("Heat")
	local origin = node.Position + Vector3.new(-dist, 1, 0)
	jet:InvokeServer(origin, (node.Position - origin).Unit, "Fog", 150, 6, 3)
	return h0 - node:GetAttribute("Heat")
end
function tests.UCINEK()
	local reach, beyond = heatDrop(22), heatDrop(30)
	check("mlha dosahne na 8 m, na 11 m ne", reach > 15 and beyond < 5, string.format("%.0f / %.0f C", reach, beyond))
	local fog = timeToOut("Fog", 8, 60)
	local near = timeToOut("Compact", 8, 60)
	local far = timeToOut("Compact", 28, 60)
	local fogFar = timeToOut("Fog", 22, 60)
	local compactFar = timeToOut("Compact", 22, 60)
	log("INFO haseni kabiny: mlha 3 m / plny 3 m / plny 10 m / mlha 8 m / plny 8 m", fog, near, far, fogFar or "nad 60 s", compactFar)
	check("na 8 m hasi lepe plny proud nez mlha", compactFar ~= nil and (fogFar == nil or fogFar > compactFar * 1.3))
	check("plny proud hasi podobne rychle jako mlha", fog and near and near < fog * 1.35)
	check("plny proud hasi i z 10 m", far ~= nil and far < 30)
end

task.wait(4)
for _, name in string.split(RS:WaitForChild("TestPlan").Value, " ") do
	local ok, err = pcall(tests[name])
	if not ok then log("FAIL", name, "spadl:", err) end
	cam.CameraType = Enum.CameraType.Custom
end
log("KONEC")
