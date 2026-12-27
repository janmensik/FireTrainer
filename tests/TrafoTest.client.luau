-- Test scénáře Požár trafostanice (trafo.project.json), jeden hráč
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local stream = RS:WaitForChild("TrafoTestServer")
local remotes = RS:WaitForChild("Remotes")
local radio = RS:WaitForChild("Radio")
local Shared = RS:WaitForChild("Shared")
local TrafoLine = require(Shared.TrafoLine)
local ScenarioCatalog = require(Shared.ScenarioCatalog)
local Trafo = require(player.PlayerScripts:WaitForChild("Client").Controllers.TrafoController)
local cam = workspace.CurrentCamera
local PHOTO = 6 -- s na snímek obrazovky
local char, hrp, hum, site
local function log(...) print("TEST|", ...) end
local function check(name, ok, info) log(if ok then "OK  " else "FAIL", name, info or "") end
local function waitFor(limit, fn)
	local t0 = os.clock()
	while os.clock() - t0 < limit do
		if fn() then return true end
		task.wait(0.1)
	end
	return false
end
local function set(inst, name, v) srv:InvokeServer("set", inst, name, v) end
local function tp(x, z) srv:InvokeServer("tp", Vector3.new(x, 3.4, z)) task.wait(0.35) end
local function done(step) return site:GetAttribute(step) == true end
local function rule(id)
	for _, e in RS.IncidentLog:GetChildren() do
		if string.find(e.Name, id, 1, true) then return true end
	end
	return false
end
-- Vysílačka velitele; hovor s KOPIS chvíli trvá
local function report(...)
	remotes.RadioAction:FireServer(...)
	task.wait(0.6)
	waitFor(12, function() return radio:GetAttribute("Busy") ~= true end)
end
local function heard(name) return radio:GetAttribute(name) == true end
local function photo(name, from, at)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(from, at)
	log("FOTO " .. name) task.wait(PHOTO)
	cam.CameraType = Enum.CameraType.Custom
end
local function walk(target, seconds)
	srv:InvokeServer("damage")
	local t0 = os.clock()
	while os.clock() - t0 < seconds do hum:MoveTo(target) task.wait(0.1) end
	hum:MoveTo(hrp.Position)
	return srv:InvokeServer("damage")
end
local function press(prompt)
	-- Výzva funguje, jen když je její místo na obrazovce
	local spot = prompt.Parent.Position
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(hrp.Position + ((hrp.Position - spot) * Vector3.new(1, 0, 1)).Unit * 6 + Vector3.new(0, 4, 0), spot)
	task.wait(0.6)
	prompt:InputHoldBegin() task.wait(prompt.HoldDuration + 0.4) prompt:InputHoldEnd() task.wait(0.6)
	cam.CameraType = Enum.CameraType.Custom
end

local function run()
	-- Úvodní menu: karty scénářů nezasahují do tlačítek dole
	local menu = player.PlayerGui.StartMenuGui
	local start = menu:FindFirstChild("Start", true)
	local last = ScenarioCatalog.List[#ScenarioCatalog.List]
	local card = menu:FindFirstChild("Scenario_Trafo_Standard", true)
	local bottom = menu:FindFirstChild("Scenario_" .. last.Id .. "_" .. last.Variant, true)
	check("menu: karta scenare je nad tlacitky", card ~= nil and bottom.AbsolutePosition.Y + bottom.AbsoluteSize.Y <= start.AbsolutePosition.Y)
	log("FOTO menu") task.wait(PHOTO)

	remotes.SelectScenario:FireServer("Trafo", "Standard")
	check("scenar se nacte", waitFor(5, function() return TrafoLine.Scenario() ~= nil end))
	task.wait(2)
	site = TrafoLine.Scenario()
	char = player.Character or player.CharacterAdded:Wait()
	hrp, hum = char:WaitForChild("HumanoidRootPart"), char:WaitForChild("Humanoid")
	srv:InvokeServer("heal")
	tp(-85, 20)
	check("vodic je na zemi pod napetim", #TrafoLine.Spans(site) == 7 and done("PowerOn"))

	-- CAS
	srv:InvokeServer("stage", CFrame.new(4, 0, 20)) task.wait(0.6)
	check("CAS blizko: upozorneni", rule("TRAFO_CAS_CLOSE") and not done("CasDone"), site:GetAttribute("CasDistance"))
	srv:InvokeServer("stage", CFrame.new(4, 0, 66)) task.wait(0.4)
	local cas = workspace.CAS
	for _, name in { "ChocksPlaced", "HandbrakeSet", "BeaconsOn" } do set(cas, name, true) end
	check("CAS mimo zonu a zajistena", waitFor(2, function() return done("CasDone") end), site:GetAttribute("CasDistance"))
	srv:InvokeServer("hold", "Kuzel") task.wait(0.4)
	for _, spot in { { -6, -186 }, { -10, -186 }, { 6, 50 }, { 10, 50 } } do
		tp(spot[1], spot[2]) remotes.PlaceEquipment:FireServer("Kuzel", CFrame.new(spot[1], 0, spot[2])) task.wait(0.35)
	end
	check("silnice uzavrena", waitFor(3, function() return done("RoadDone") end), site:GetAttribute("RoadClosed"))
	srv:InvokeServer("hold", nil) tp(-85, 20)
	photo("cela scena od CAS", Vector3.new(-18, 16, 52), Vector3.new(16, 8, -45))
	photo("trafostanice", Vector3.new(4, 13, 2), Vector3.new(22, 14, -20))
	photo("spadly vodic", Vector3.new(-8, 9, -40), Vector3.new(14, 4, -72))

	-- Krokové napětí
	srv:InvokeServer("heal")
	tp(-30, -50)
	local fast = walk(Vector3.new(-90, 3, -50), 1.2)
	check("bezna chuze u vodice zranuje", fast > 0.5 and rule("TRAFO_STEP_VOLTAGE"), string.format("%.1f", fast))
	check("ukazatel vzdalenosti je videt", player.PlayerGui.TrafoGui.Enabled, player.PlayerGui.TrafoGui.Vodic.Text)
	tp(-20, -50) task.wait(1)
	Trafo.SetShortSteps(true) task.wait(0.5)
	local slow = walk(Vector3.new(-90, 3, -50), 2)
	check("kratke kroky nezranuji", slow < 0.01, string.format("%.2f", slow))
	log("FOTO ukazatel krokoveho napeti") task.wait(PHOTO)
	Trafo.SetShortSteps(false)

	-- Hašení pod napětím
	local fire, oil, grass = site.TrafoFire, site.OlejFire, site.TravaFire
	tp(-85, 20) srv:InvokeServer("damage")
	local from = Vector3.new(12, 4, -14)
	stream:InvokeServer(from, (fire.Position - from).Unit, "Fog", 1)
	check("voda pod napetim zasahne hasice", srv:InvokeServer("damage") > 20 and rule("TRAFO_WATER_LIVE"))
	-- Zbytek oleje, aby plamen zhasl hned
	set(fire, "Fuel", 3)
	stream:InvokeServer(from, (fire.Position - from).Unit, "Fog", 3)
	check("voda plamen na chvili srazi", fire:GetAttribute("Active") ~= true, string.format("palivo %.1f", fire:GetAttribute("Fuel")))
	check("pod napetim se olej znovu zapali", waitFor(14, function() return rule("TRAFO_REIGNITE") and fire:GetAttribute("Active") end))
	check("uhaseni pod napetim se nepocita", not done("FiresDone"))
	srv:InvokeServer("heal")

	-- Průzkum, silnice, zóna
	tp(-5, 52) task.wait(0.5)
	tp(-70, -175) task.wait(0.5)
	report("Status", "02")
	check("pruzkum ze dvou stran", waitFor(2, function() return done("SurveyDone") end), site:GetAttribute("SurveySeen"))
	report("Survey", "Trafo", false)
	check("vysilacka: vysledek pruzkumu", heard("Reported_02") and heard("Reported_Survey"))
	srv:InvokeServer("hold", "Paska") task.wait(0.4)
	tp(-20, -60) remotes.PlaceEquipment:FireServer("Paska", CFrame.new(-22, 0, -60)) task.wait(0.4)
	tp(-20, -50) remotes.PlaceEquipment:FireServer("Paska", CFrame.new(-22, 0, -50)) task.wait(0.8)
	check("paska blizko se nepocita", rule("TRAFO_TAPE_CLOSE") and site:GetAttribute("ZonePercent") == 0, site:GetAttribute("ZonePercent"))
	srv:InvokeServer("hold", nil) task.wait(0.4) srv:InvokeServer("hold", "Paska") task.wait(0.4)
	local center = site.PrimaryPart.Position
	for i = 0, 16 do
		local a = i / 16 * 2 * math.pi
		local p = center + Vector3.new(math.cos(a), 0, math.sin(a)) * 110
		tp(p.X, p.Z) remotes.PlaceEquipment:FireServer("Paska", CFrame.new(p.X, 0, p.Z)) task.wait(0.35)
	end
	check("zona 30 m je vytycena", waitFor(2, function() return done("ZoneDone") end), site:GetAttribute("ZonePercent"))
	-- Trojitá ochrana: voda je tu jen nastavená, přístroje v ruce
	set(site, "CoverVoda", true) tp(0, 52)
	for _, id in { "HasiciPrasek", "HasiciCO2" } do srv:InvokeServer("hold", id) task.wait(0.8) end
	check("trojita ochrana", waitFor(2, function() return done("CoverDone") end))

	-- Provozovatel sítě
	check("bez privolani provozovatel nejede", site:GetAttribute("UtilityCalled") ~= true)
	report("Call", "Electric")
	check("provozovatel prijede", waitFor(25, function() return done("UtilityHere") end))
	check("vysilacka: technik je na miste", waitFor(2, function() return heard("Here_Electric") end))
	local van = site:WaitForChild("UtilityVan", 2)
	local prompt = van.PrimaryPart:WaitForChild("Provozovatel", 2)
	local at = van.PrimaryPart.Position
	check("vuz stoji mimo zonu", TrafoLine.Distance(site, at) / 2.8 > 30, string.format("%.0f m", TrafoLine.Distance(site, at) / 2.8))
	-- Civilní auta za uzavírkou nestojí v CAS ani ve voze provozovatele (půdorys, auto 5,5 x 12,6 studu)
	local overlap = ""
	for _, car in RS.Traffic:GetChildren() do
		local x, z = car:GetAttribute("X"), car:GetAttribute("Z")
		for _, model in { cas, van } do
			local cf, size = model:GetBoundingBox()
			if x and math.abs(cf.X - x) < size.X / 2 + 2.75 and math.abs(cf.Z - z) < size.Z / 2 + 6.3 then
				overlap ..= string.format("%s: auto %.0f, %.0f; ", model.Name, x, z)
			end
		end
	end
	check("auta nestoji ve vozech", overlap == "", if overlap == "" then #RS.Traffic:GetChildren() .. " aut" else overlap)
	photo("vuz provozovatele", at + Vector3.new(30, 9, -16), at + Vector3.new(14, 0, 0))
	set(site, "SwitchSec", 8)
	tp(at.X + 6, at.Z) press(prompt)
	check("pred zajistenim se pracoviste nepreda", done("PowerOn"))
	waitFor(12, function() return site:GetAttribute("SwitchSec") == 0 end)
	press(prompt)
	check("vedeni je vypnute a predane", waitFor(2, function() return done("OffDone") and not done("PowerOn") end))
	press(prompt)
	check("s horicim ohnem se misto nepreda", not done("AllDone"))

	-- Po vypnutí
	srv:InvokeServer("heal") tp(-10, -50)
	check("po vypnuti vodic nezranuje", walk(Vector3.new(6, 3, -50), 2) < 0.01)
	for name, v in { HasSCBA = true, ScbaMaskOn = true, ScbaAirBar = 300 } do set(player, name, v) end
	srv:InvokeServer("hold", "HasiciCO2") task.wait(0.6)
	set(char:WaitForChild("HasiciCO2", 3), "Charge", 100)
	tp(12.4, -20) task.wait(0.3)
	check("maska u stanice", waitFor(2, function() return done("MaskDone") end))
	local t0 = os.clock()
	while os.clock() - t0 < 13 and oil:GetAttribute("Active") do
		remotes.UseExtinguisher:FireServer((oil.Position - hrp.Position).Unit) task.wait(0.1)
	end
	remotes.UseExtinguisher:FireServer(nil)
	check("CO2 uhasi olej pod stanici", oil:GetAttribute("Active") ~= true, string.format("%.1f s", os.clock() - t0))
	from = Vector3.new(11, 4, -20)
	t0 = os.clock()
	while os.clock() - t0 < 60 and fire:GetAttribute("Active") do stream:InvokeServer(from, (fire.Position - from).Unit, "Fog", 1) end
	check("mlha uhasi transformator", fire:GetAttribute("Active") ~= true, string.format("%.1f s", os.clock() - t0))
	from = grass.Position + Vector3.new(0, 4, 14)
	t0 = os.clock()
	while os.clock() - t0 < 60 and grass:GetAttribute("Active") do stream:InvokeServer(from, (grass.Position - from).Unit, "Fog", 1) end
	check("ohniska jsou uhasena", waitFor(3, function() return done("FiresDone") end), site:GetAttribute("FiresLeft"))
	photo("po uhaseni", Vector3.new(4, 13, 2), Vector3.new(22, 14, -20))
	srv:InvokeServer("hold", nil)
	tp(at.X + 6, at.Z) press(prompt)
	check("misto je predane provozovateli", waitFor(2, function() return done("AllDone") end))
	report("Status", "03") report("Status", "04") report("Status", "58") report("Status", "05")
	check("vysilacka: hlaseni az po odjezd", heard("Reported_03") and heard("Reported_04") and heard("Reported_Handover") and heard("Reported_05"))
	log("FOTO prehled kroku") task.wait(PHOTO)
end

task.wait(4)
local ok, err = xpcall(run, debug.traceback)
if not ok then log("FAIL skript", err) end
cam.CameraType = Enum.CameraType.Custom
log("HOTOVO")
