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

task.wait(4)
for _, name in string.split(RS:WaitForChild("TestPlan").Value, " ") do
	local ok, err = pcall(tests[name])
	if not ok then log("FAIL", name, "spadl:", err) end
	cam.CameraType = Enum.CameraType.Custom
end
log("KONEC")
