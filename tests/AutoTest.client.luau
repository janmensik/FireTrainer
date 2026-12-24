-- Automatický průchod scénářem požáru benzinového auta (jen v testovacím sestavení)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local remotes = RS:WaitForChild("Remotes")
local branches = RS:WaitForChild("WaterBranches")
local char = player.Character or player.CharacterAdded:Wait()
local hum = char:WaitForChild("Humanoid")
local hrp = char:WaitForChild("HumanoidRootPart")
local function log(...) print("TEST|", ...) end
local function check(name, ok, info) log(if ok then "OK  " else "FAIL", name, info or "") end
task.wait(4)
local active = workspace:WaitForChild("ActiveScenario")
local cas = workspace:WaitForChild("CAS")
local car = active:WaitForChild("ScenarioCar")
local bp, road = workspace.Baseplate, active:WaitForChild("RoadSurface")
check("vozovka nad terenem", road.Position.Y + road.Size.Y / 2 > bp.Position.Y + bp.Size.Y / 2, `teren {bp.Position.Y + bp.Size.Y / 2}`)
check("spawn mimo CAS", (hrp.Position - Vector3.new(-10, 3, 22)).Magnitude < 8, tostring(hrp.Position))
srv:InvokeServer("heal")

local function goto(pos)
	srv:InvokeServer("tp", pos + Vector3.new(0, 3.2, 0))
	task.wait(0.5)
end
local function walk(pos)
	for _ = 1, 4 do
		hum:MoveTo(pos)
		if hum.MoveToFinished:Wait() then break end
	end
	task.wait(0.3)
end
local visible = {}
local pps = game:GetService("ProximityPromptService")
pps.PromptShown:Connect(function(q) visible[q] = true end)
pps.PromptHidden:Connect(function(q) visible[q] = nil end)
local function press(part)
	local p = part:FindFirstChildOfClass("ProximityPrompt")
	local c = workspace.CurrentCamera
	c.CameraType = Enum.CameraType.Scriptable
	local away = (hrp.Position - part.Position) * Vector3.new(1, 0, 1)
	c.CFrame = CFrame.lookAt(hrp.Position + away.Unit * 6 + Vector3.new(0, 4, 0), part.Position)
	task.wait(0.6)
	local shown = visible[p]
	p:InputHoldBegin() task.wait(p.HoldDuration + 0.25) p:InputHoldEnd() task.wait(0.4)
	if not shown then log("INFO vyzva se nezobrazila:", part.Name) end
	c.CameraType = Enum.CameraType.Custom
end
local function equip(name)
	hum:UnequipTools() task.wait(0.2)
	local t = player.Backpack:FindFirstChild(name)
	if t then hum:EquipTool(t) task.wait(0.3) end
	return t
end
local function socket(id)
	for _, s in game:GetService("CollectionService"):GetTagged("WaterSocket") do
		if s:GetAttribute("SocketId") == id then return s end
	end
end
local function find(suffix)
	for _, s in game:GetService("CollectionService"):GetTagged("WaterSocket") do
		if string.find(s:GetAttribute("SocketId"), suffix) then return s end
	end
end

local function ground(p) return Vector3.new(p.X, 0, p.Z) end
goto(ground(cas.WheelChockSpot.Position) + Vector3.new(-3, 0, 0)) press(cas.WheelChockSpot)
check("kliny", cas:GetAttribute("ChocksPlaced") == true)

-- Vystroj a tri stavy IDP
local function stav()
	task.wait(0.6)
	local v = char:FindFirstChild("Vystroj")
	return v and v:GetAttribute("StavIDP"), v
end
local s0, v0 = stav()
check("oblecen hasic bez IDP", s0 == "Bez" and v0:FindFirstChild("Skorepina") and not v0:FindFirstChild("IDP_Lahev"), hum.RigType.Name)
goto(ground(cas.Locker_PPE.Position) + Vector3.new(-4, 0, 0)) press(cas.Locker_PPE)
local s1, v1 = stav()
check("IDP na zadech, maska na prsou", s1 == "NaZadech" and v1:FindFirstChild("IDP_Lahev") and not v1:FindFirstChild("Kukla"))
local air = player:GetAttribute("ScbaAirBar")
task.wait(1.5)
check("bez masky se vzduch nespotrebovava", player:GetAttribute("ScbaAirBar") == air)
remotes.ToggleScbaMask:FireServer()
local s2, v2 = stav()
check("maska nasazena, dycha z IDP", s2 == "Pouziva" and v2:FindFirstChild("Kukla") and v2:FindFirstChild("IDP_Lahev"))
task.wait(1.5)
check("s maskou vzduch ubyva", player:GetAttribute("ScbaAirBar") < air, player:GetAttribute("ScbaAirBar"))
remotes.ToggleScbaMask:FireServer()
check("maska sejmuta", (stav()) == "NaZadech")
press(cas.Locker_PPE)
check("IDP odlozen", (stav()) == "Bez")
goto(ground(cas.Shutter_Hoses.Position) + Vector3.new(-4, 0, 0)) press(cas.Shutter_Hoses)
check("hadice ze skrine", player.Backpack:FindFirstChild("HadiceB") and player.Backpack:FindFirstChild("Proudnice"))

goto(ground(cas.Outlet_B1.Position) + Vector3.new(-1, 0, 4))
equip("HadiceB") press(cas.Outlet_B1)
check("hadice B na vytlaku", cas.Outlet_B1:GetAttribute("ConnectedHoseId") ~= "")
local dp = Vector3.new(-10, 0, 3)
walk(Vector3.new(-10, 0, 22)) walk(dp)
equip("Rozdelovac")
remotes.PlaceEquipment:FireServer("Rozdelovac", CFrame.new(dp + Vector3.new(0, 0, -3)))
task.wait(0.5)
local inl = find("_IN$")
check("rozdelovac polozen", inl ~= nil)
equip("HadiceB") press(inl)
check("B do rozdelovace", inl:GetAttribute("ConnectedHoseId") ~= "")
local outL = find("Distributor_%d+_L$")
walk(ground(outL.Position) + Vector3.new(-2, 0, -2))
equip("HadiceC") press(outL)
check("hadice C na rozdelovaci", outL:GetAttribute("ConnectedHoseId") ~= "")
walk(Vector3.new(-11, 0, -9))
remotes.DropHoseEnd:FireServer(hrp.Position) task.wait(0.5)
local he = find("HOSE_END")
check("konec C polozen", he ~= nil)
local noz = equip("Proudnice") press(he)
check("proudnice pripojena", noz:GetAttribute("AttachedSocketId") ~= "")
walk(ground(outL.Position) + Vector3.new(-2, 0, -2)) press(outL)
check("ventil rozdelovace otevren", outL:GetAttribute("ValveOpen") == true)
for k, v in { PtoActive = true, TankValveOpen = true, DischargeB1Open = true, Rpm = 1700 } do remotes.UpdatePumpControl:FireServer(k, v) end
task.wait(0.5)
check("cerpadlo tlak", branches:GetAttribute("PumpPressureBar") > 6, `{branches:GetAttribute("PumpPressureBar")} bar`)

local cam = workspace.CurrentCamera
local target, bind
bind = RunService.RenderStepped:Connect(function()
	local h = noz:FindFirstChild("Handle")
	if target and h then
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(h.Position + Vector3.new(0, 2, 0), target.Position)
	end
end)
local function spray(node, pat, limit)
	remotes.UpdateNozzleControl:FireServer("Pattern", pat)
	target = node
	local t0, f0 = os.clock(), node:GetAttribute("Fuel")
	remotes.UpdateNozzleControl:FireServer("Open", true)
	while node:GetAttribute("Active") and os.clock() - t0 < limit do
		task.wait(0.1)
		if limit > 10 and os.clock() - t0 > 8 and node:GetAttribute("Fuel") >= f0 and node:GetAttribute("Heat") > 500 then
			local rc = RaycastParams.new()
			rc.FilterDescendantsInstances = { char, car.EngineFire, car.CabinFire, car.SpillFire }
			local o = noz.Handle.Position
			local h = workspace:Raycast(o, node.Position - o, rc)
			log("INFO proud nezasahuje", node.Name, "z", o, "prekazka", h and h.Instance.Name, h and (h.Position - node.Position).Magnitude)
			break
		end
	end
	local s = string.format("%s: %.1fs palivo %.0f->%.0f teplo %.0f tlak %.1f", pat, os.clock() - t0, f0, node:GetAttribute("Fuel"), node:GetAttribute("Heat"), noz:GetAttribute("EffectivePressure"))
	remotes.UpdateNozzleControl:FireServer("Open", false) task.wait(0.3)
	target = nil
	workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
	return not node:GetAttribute("Active"), s
end
walk(Vector3.new(-6, 0, -18.5))
local d = (he.Position - hrp.Position).Magnitude
check("hadice jde s proudnici", d < 8, string.format("konec hadice %.1f studu od hasice", d))
local ok, s = spray(car.EngineFire, "Compact", 6)
check("zavrena kapota chrani motor", not ok and car.EngineFire:GetAttribute("Fuel") > 99, s)
hum:UnequipTools()
goto(ground(car.Hood.Position) + Vector3.new(-5, 0, 0)) press(car.Hood)
check("kapota bez Halliganu nejde otevrit", car.Hood:GetAttribute("IsOpen") ~= true)
if car.Hood:GetAttribute("IsOpen") ~= true then
	goto(ground(cas.Shutter_Tech.Position) + Vector3.new(4, 0, 0)) press(cas.Shutter_Tech)
	check("Halligan z rolety", equip("Halligan") ~= nil)
	goto(ground(car.Hood.Position) + Vector3.new(-5, 0, 0)) press(car.Hood)
end
check("kapota otevrena", car.Hood:GetAttribute("IsOpen") == true)
goto(Vector3.new(-9, 0, -14))
equip("Proudnice") task.wait(0.6)
check("vzdalena proudnice se odpoji nebo zustane u konce", noz:GetAttribute("AttachedSocketId") == "" or (he.Position - hrp.Position).Magnitude < 8)
if noz:GetAttribute("AttachedSocketId") == "" then
	log("INFO proudnice odpojena, pripojuji znovu")
	local e2 = find("HOSE_END") walk(ground(e2.Position) + Vector3.new(-1, 0, 0)) press(e2)
end
walk(Vector3.new(-6, 0, -18.5))
ok, s = spray(car.EngineFire, "Compact", 120) check("motor uhasen", ok, s)
walk(Vector3.new(-4.2, 0, -18.8))
ok, s = spray(car.CabinFire, "Fog", 120) check("kabina uhasena", ok, s)
ok, s = spray(car.SpillFire, "Fog", 120) check("palivo uhaseno mlhou", ok, s)
walk(Vector3.new(-9, 0, -45)) task.wait(0.5)
check("hadice nejde natahnout pres 20", (he.Position - outL.Position).Magnitude < 21, string.format("%.1f studu", (he.Position - outL.Position).Magnitude))
bind:Disconnect() cam.CameraType = Enum.CameraType.Custom
task.wait(12)
local re = false
for _, n in { car.EngineFire, car.CabinFire, car.SpillFire } do re = re or n:GetAttribute("Active") end
check("ohen se nevratil", not re)
log("INFO nadrz", math.floor(branches:GetAttribute("TankLevelLiters")))
log("HOTOVO")
