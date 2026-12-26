-- Test příjezdu s CAS v jednom hráči (drive.project.json). Klávesy nahrazuje DriveController.KeyDown.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local remotes = RS:WaitForChild("Remotes")
local state = RS:WaitForChild("SimulationState")
local drive = require(player:WaitForChild("PlayerScripts"):WaitForChild("Client"):WaitForChild("Controllers"):WaitForChild("DriveController"))
local char, hum, hrp, cas
local K = Enum.KeyCode
local keys = {}
drive.KeyDown = function(key) return keys[key] == true end
local function press(...) table.clear(keys) for _, k in { ... } do keys[k] = true end end
local function log(...) print("TEST|", ...) end
local function check(name, ok, info) log(if ok then "OK  " else "FAIL", name, info or "") end
local function waitFor(limit, fn)
	local t0 = os.clock()
	while os.clock() - t0 < limit do if fn() then return true, os.clock() - t0 end task.wait(0.05) end
	return false, limit
end
local function pivot() return cas.PrimaryPart.CFrame end
local function kmh() return cas.PrimaryPart.AssemblyLinearVelocity.Magnitude * 3.6 / 2.8 end
local function seat() return hum.SeatPart and hum.SeatPart.Name end

local function start(id, variant)
	press()
	remotes.LobbyAction:FireServer("Pick", id, variant) task.wait(3.2) -- prodleva mezi zahájeními
	local old = player.Character
	remotes.LobbyAction:FireServer("Start")
	waitFor(12, function() return player.Character ~= nil and player.Character ~= old end)
	char = player.Character
	hum, hrp = char:WaitForChild("Humanoid"), char:WaitForChild("HumanoidRootPart")
	cas = workspace:WaitForChild("CAS")
	return waitFor(6, function() cas = workspace.CAS return seat() == "SedadloRidic" and not cas.PrimaryPart.Anchored end)
end

local function park()
	press()
	drive.TogglePark()
	return waitFor(8, function() return cas:GetAttribute("Gear") == "P" end)
end

-- Kdy po zařazení P dojede první auto z každého směru k místu zásahu nebo k CAS (s)
local function firstCars()
	local T, t0, came = RS.Traffic, os.clock(), {}
	local early = #T:GetChildren()
	local halfway = cas.PrimaryPart.Position.Z
	waitFor(80, function()
		for _, c in T:GetChildren() do
			local dir, z = c:GetAttribute("Dir"), c:GetAttribute("Z")
			local near = if dir == 1 then z > -45 else z < halfway + 35
			if near and not came[dir] then came[dir] = os.clock() - t0 end
		end
		return came[1] and came[-1]
	end)
	return early, came[1] or 0, came[-1] or 0
end

local function testCars()
	start("Car", "ICE")
	check("cestou auta nejezdi", #RS.Traffic:GetChildren() == 0)
	press(K.W)
	waitFor(40, function() return pivot().Z < 45 end)
	check("za jizdy zadne auto nevyjelo", #RS.Traffic:GetChildren() == 0)
	check("zaparkovano", park())
	local early, a, b = firstCars()
	check("prvni auta az 30 az 50 s po zaparkovani", early == 0 and a >= 30 and a <= 50 and b >= 30 and b <= 50, string.format("od -Z za %.0f s, od +Z za %.0f s", a, b))
end

local function heatSum()
	local s = 0
	for _, n in game:GetService("CollectionService"):GetTagged("FireNode") do s += n:GetAttribute("Heat") or 0 end
	return s
end

local function testStart()
	check("hrac sedi za volantem", start("House", "Standard"), seat())
	check("CAS na zacatku silnice, majaky sviti", pivot().Z > 400 and cas:GetAttribute("BeaconsOn") == true and state:GetAttribute("CasStaged") == false, tostring(pivot().Position))
	local stageBtn = false
	for _, d in player.PlayerGui.MainMenuGui:GetDescendants() do if d:IsA("TextButton") and string.find(d.Text, "ustavit") then stageBtn = true end end
	check("tlacitko pro ustaveni z nahledu neni", not stageBtn)
	check("deska ridice je videt", player.PlayerGui.DriveHud.Enabled and not player.PlayerGui.StartMenuGui.Enabled)
	local h, y = heatSum(), pivot().Y
	task.wait(3)
	check("ohen ceka na prijezd", math.abs(heatSum() - h) < 0.01)
	check("vuz bez plynu stoji a neklesa", math.abs(pivot().Y - y) < 0.15 and kmh() < 1, `y {pivot().Y}`)
	hum.Jump = true task.wait(0.8)
	check("mezernik nevyhodi z kabiny", seat() == "SedadloRidic")
	remotes.DriveAction:FireServer("Exit") task.wait(0.6)
	check("na ceste nejde vystoupit", seat() == "SedadloRidic")
	remotes.ToggleCasFeature:FireServer("Alley", "Left") remotes.DriveAction:FireServer("Siren") task.wait(0.5)
	check("rampa a sirena z kabiny", cas:GetAttribute("AlleyMode") == "Left" and cas:GetAttribute("SirenOn") == true)
	log("FOTO kabina") task.wait(6)
end

local function testDrive()
	press(K.W)
	local ok, t = waitFor(12, function() return kmh() > 45 end)
	check("rozjezd", ok, string.format("%.0f km/h za %.1f s", kmh(), t))
	log("FOTO jizda")
	check("jede rovne po vozovce", waitFor(20, function() return pivot().Z < 150 end) and math.abs(pivot().X - 7) < 1 and math.abs(pivot().Y - 1.6) < 0.4, tostring(pivot().Position))
	local a = pivot()
	press(K.S) waitFor(6, function() return kmh() < 2 end)
	check("brzdi", kmh() < 3, string.format("draha %.0f studu", a.Z - pivot().Z))
	press(K.S, K.D) task.wait(3) press()
	local back = pivot()
	check("couva a zataci", back.Z > a.Z - 60 and math.abs(back.LookVector.X) > 0.15, tostring(back.LookVector))
	check("vuz zustal vodorovne", back.UpVector.Y > 0.995, back.UpVector.Y)
	press(K.W, K.D) task.wait(2.5) press(K.W) task.wait(1.5)
	check("P za jizdy nejdriv dobrzdi", kmh() > 8 and park(), string.format("%.1f km/h", kmh()))
	task.wait(0.6)
	check("zabrzdeno a ustaveno", cas:GetAttribute("HandbrakeSet") == true and state:GetAttribute("CasStaged") == true and cas.PrimaryPart.Anchored)
	local loose, welds = 0, 0
	for _, d in cas:GetDescendants() do
		if d:IsA("BasePart") and not d.Anchored then loose += 1 end
		if d.Name == "JizdniSvar" then welds += 1 end
	end
	check("dily zase ukotvene bez svaru", loose == 0 and welds == 0, `{loose} / {welds}`)
	check("vuz stoji na vozovce", math.abs(pivot().Y - 1.6) < 0.01 and pivot().UpVector.Y > 0.9999)
	remotes.DriveAction:FireServer("Exit") task.wait(1)
	local at = cas.PrimaryPart.CFrame:PointToObjectSpace(hrp.Position)
	check("vystoupil vedle kabiny", seat() == nil and math.abs(at.X) > 4.5 and math.abs(at.X) < 8, tostring(at))
	check("kamera a deska zpet", workspace.CurrentCamera.CameraType == Enum.CameraType.Custom and not player.PlayerGui.DriveHud.Enabled)
	log("FOTO vystoupil") task.wait(5)
	local prompt = cas.DvereRidic:FindFirstChildOfClass("ProximityPrompt")
	prompt:InputHoldBegin() task.wait(0.8) prompt:InputHoldEnd() task.wait(0.6)
	check("znovu nastoupil", seat() == "SedadloRidic")
	drive.TogglePark()
	check("znovu vyjel", waitFor(3, function() return cas:GetAttribute("Gear") == "D" and not cas.PrimaryPart.Anchored end))
	local z = pivot().Position press(K.W) task.wait(2)
	check("jede i podruhe", (pivot().Position - z).Magnitude > 8)
	park() remotes.DriveAction:FireServer("Exit") task.wait(0.8)
end

-- Náraz do domu: vůz zastaví, neprojede a nepřevrátí se
local function testCrash()
	start("House", "Standard")
	local front = workspace.ActiveScenario.ScenarioHouse.FireFront
	press(K.W)
	waitFor(40, function() return pivot().Z < front.Position.Z + 70 end)
	-- V plné rychlosti by vůz zatočil širokým obloukem a dům minul
	press(K.S) waitFor(6, function() return kmh() < 14 end)
	press(K.W) waitFor(10, function() if kmh() > 14 then press() else press(K.W) end return pivot().Z < front.Position.Z + 26 end)
	local t0 = os.clock()
	while os.clock() - t0 < 8 do
		if kmh() > 14 then press(K.D) else press(K.W, K.D) end
		task.wait(0.1)
	end
	press()
	check("vuz dojel k domu", (pivot().Position - front.Position).Magnitude < 30, tostring(pivot().Position))
	check("dum vuz zastavi", pivot().X < front.Position.X + 4 and pivot().UpVector.Y > 0.98 and pivot().Y < 3, `{pivot().Position} dum {front.Position}`)
	log("FOTO naraz") task.wait(5)
	press(K.S) task.wait(2.5) press()
	check("od prekazky jde vycouvat", kmh() > 3 or pivot().X < front.Position.X - 8, kmh())
end

local function testScenarios()
	for _, s in { { "Car", "ICE", 45 }, { "Car", "LPG", 45 }, { "Car", "EV", 45 }, { "Garage", "Standard", 40 }, { "Incident", "Standard", 210 } } do
		local ok = start(s[1], s[2])
		press(K.W)
		ok = ok and waitFor(40, function() return pivot().Z < s[3] end)
		ok = ok and park()
		task.wait(1)
		check("prijezd " .. s[1] .. " " .. s[2], ok and state:GetAttribute("CasStaged") == true, tostring(pivot().Position))
		if s[1] == "Incident" then
			local site = workspace.ActiveScenario.ScenarioIncident
			check("odstup se hodnoti az po zastaveni", site:GetAttribute("DistanceDone") == true and site:GetAttribute("RearDone") == false, site:GetAttribute("CasDistance"))
			drive.TogglePark()
			check("pri dalsim prejeti se odstup nehodnoti", waitFor(3, function() return cas:GetAttribute("Gear") == "D" and site:GetAttribute("DistanceDone") == false end))
			task.wait(0.5)
			check("po dalsim P se hodnoti znovu", park() and waitFor(2, function() return site:GetAttribute("DistanceDone") == true end), site:GetAttribute("CasDistance"))
		end
		log("FOTO prijezd " .. s[1]) task.wait(4)
	end
end

task.wait(4)
local ALL = { START = testStart, JIZDA = testDrive, NARAZ = testCrash, SCENARE = testScenarios, AUTA = testCars }
for _, name in string.split(RS:WaitForChild("TestPlan").Value, " ") do
	log("== " .. name)
	local ok, err = xpcall(ALL[name], debug.traceback)
	if not ok then log("FAIL skript", err) end
end
press()
log("HOTOVO")
