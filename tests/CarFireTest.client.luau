-- Test požárů aut: louže benzinu, kroužek dopadu vody a popis zásahu (carfire.project.json). Plán je v ReplicatedStorage.TestPlan
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local jet = RS:WaitForChild("JetTestServer")
local remotes = RS:WaitForChild("Remotes")
local cam = workspace.CurrentCamera
local PHOTO = 6 -- s na snímek obrazovky
local char, hrp, car
local function log(...) print("TEST|", ...) end
local function check(name, ok, info) log(if ok then "OK  " else "FAIL", name, info or "") end
local function load(var)
	remotes.SelectScenario:FireServer("Car", var)
	task.wait(2.5)
	char = player.Character or player.CharacterAdded:Wait()
	hrp = char:WaitForChild("HumanoidRootPart")
	srv:InvokeServer("heal")
	car = workspace.ActiveScenario.ScenarioCar
end
local function set(inst, name, v) srv:InvokeServer("set", inst, name, v) end
local function waitFor(limit, fn)
	local t0 = os.clock()
	while os.clock() - t0 < limit do
		if fn() then return true end
		task.wait(0.05)
	end
	return false
end

-- Proudnice v ruce bez vedení: vodu v ní drží server testu, proud počítá server i klient jako ve hře
local noz
local function nozzle(pattern)
	srv:InvokeServer("hold", "Proudnice") task.wait(0.5)
	noz = char:WaitForChild("Proudnice", 3)
	set(noz, "Pattern", pattern)
end
local function water(on) RS:WaitForChild("CarFireTestServer"):InvokeServer(on) end
local keep
local function aim(from, point)
	srv:InvokeServer("tp", Vector3.new(from.X, 3.2, from.Z)) task.wait(0.5)
	if keep then keep:Disconnect() end
	keep = game:GetService("RunService").RenderStepped:Connect(function()
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(hrp.Position + Vector3.new(0, 2, 0), point)
	end)
	task.wait(0.5)
end
local function gui() return player.PlayerGui.WaterAimGui end
local function text() return if gui().Enabled and gui().Popis.Visible then gui().Popis.Text else "" end
local function expect(name, part, on)
	local seen = {}
	if on then water(true) end
	local ok = waitFor(4, function()
		seen[text()] = true
		return string.find(text(), part, 1, true) ~= nil
	end)
	local all = {}
	for t in seen do table.insert(all, "'" .. t .. "'") end
	check(name, ok, table.concat(all, " "))
end

local tests = {}
function tests.LOUZE()
	load("ICE")
	local spill = car.SpillFire
	local left = spill.CFrame:PointToWorldSpace(Vector3.new(-spill.Size.X / 2, 0, 0)).X
	local side = car.CarBody.Position.X - car.CarBody.Size.X / 2
	check("louze saha aspon 2 m vedle auta", side - left > 5.6, string.format("%.1f m", (side - left) / 2.8))
	check("skvrna benzinu je videt", car:FindFirstChild("LouzeBenzinu") ~= nil and #car.LouzeBenzinu:GetChildren() == 12)
	task.wait(1)
	check("hori cela hladina", spill:FindFirstChild("PlamenLouze") ~= nil and spill.PlamenLouze.Enabled, spill.PlamenLouze.Rate)
	aim(spill.Position + Vector3.new(-16, 0, 14), spill.Position)
	log("FOTO louze zepredu zleva") task.wait(PHOTO)
	-- Plný proud do kabiny a do motoru nad louží jen přeletí, do louže smí jen mlha
	local function pool(pattern, origin, target)
		local h0 = spill:GetAttribute("Heat")
		jet:InvokeServer(origin, (target - origin).Unit, pattern, 150, 6, 1)
		return spill:GetAttribute("Heat") - h0
	end
	local from = Vector3.new(-6, 3.5, -18.5)
	set(car.Hood, "IsOpen", true)
	set(spill, "Heat", 400) check("plny proud do motoru louzi nezasahne", pool("Compact", from, car.EngineFire.Position) < 50)
	set(spill, "Heat", 400) check("plny proud do kabiny louzi nezasahne", pool("Compact", from, car.CabinFire.Position) < 50)
	set(spill, "Heat", 400) check("plny proud do louze ji rozstrikne", pool("Compact", from, spill.Position) > 90)
	set(spill, "Heat", 400) check("mlha louzi ochladi", pool("Fog", from, spill.Position) < -5)
	local t0 = os.clock()
	jet:InvokeServer(from, (spill.Position - from).Unit, "Fog", 150, 6, 60, spill)
	check("mlha louzi uhasi", spill:GetAttribute("Active") ~= true, string.format("%.1f s", os.clock() - t0))
	task.wait(0.5)
	check("po uhaseni hladina nehori a skvrna zustane", not spill.PlamenLouze.Enabled and car:FindFirstChild("LouzeBenzinu") ~= nil)
	log("FOTO uhasena louze") task.wait(PHOTO)
end

function tests.ICE()
	load("ICE")
	local spill, cabin, engine = car.SpillFire, car.CabinFire, car.EngineFire
	check("bez proudnice krouzek neni", not gui().Enabled)
	nozzle("Compact")
	aim(Vector3.new(-9, 0, -19), spill.Position)
	expect("pred otevrenim: miri na louzi", "Míříte na: rozlitý benzin")
	log("FOTO miri na louzi") task.wait(PHOTO)
	expect("plny proud do louze varuje", "rozstřikuje hořící benzin", true)
	water(false) srv:InvokeServer("heal")
	set(noz, "Pattern", "Fog") aim(Vector3.new(-9, 0, -19), cabin.Position)
	expect("mlha zasahuje kabinu", "Voda zasahuje: ", true)
	log("FOTO voda zasahuje") task.wait(PHOTO)
	water(false)
	set(noz, "Pattern", "Compact") aim(Vector3.new(-7, 0, -28.3), engine.Position)
	expect("zavrena kapota", "pod zavřenou kapotou", true)
	water(false) aim(Vector3.new(-9, 0, -19), Vector3.new(-9, 6, 10))
	expect("mimo ohen", "Voda jde mimo oheň", true)
	water(false) set(noz, "Pattern", "Fog") aim(cabin.Position + Vector3.new(-9, 0, 30), cabin.Position)
	expect("z dalky mlha nedosahne", "mimo dosah", true)
	water(false)
	check("text se vejde na obrazovku", gui().Popis.AbsoluteSize.X < cam.ViewportSize.X)
	srv:InvokeServer("hold", nil) task.wait(0.4)
	check("po odlozeni proudnice krouzek zmizi", not gui().Enabled)
end
local function other(var, node, label)
	load(var) nozzle("Fog")
	set(car, "EvChargerOn", false) -- bez úrazu proudem
	aim(Vector3.new(-8, 0, car[node].Position.Z + 3), car[node].Position)
	expect(var .. ": miri na " .. label, label)
	expect(var .. ": voda zasahuje", "Voda zasahuje: ", true)
	log("FOTO " .. var) task.wait(PHOTO)
	water(false) srv:InvokeServer("hold", nil)
end
function tests.LPG() other("LPG", "LpgMultivalve", "nádrž LPG") end
function tests.EV() other("EV", "EvBatteryFire", "baterie pod podlahou") end

task.wait(4)
for _, name in string.split(RS:WaitForChild("TestPlan").Value, " ") do
	log("== " .. name)
	local ok, err = pcall(tests[name])
	if not ok then log("FAIL", name, "spadl:", err) end
	if keep then keep:Disconnect() keep = nil end
	cam.CameraType = Enum.CameraType.Custom
end
log("HOTOVO")
