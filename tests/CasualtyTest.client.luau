-- Test nošení zraněných a Game Over v jednom hráči (casualty.project.json)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local remotes = RS:WaitForChild("Remotes")
local state = RS:WaitForChild("SimulationState")
local cam = workspace.CurrentCamera
local char, hum, hrp
local function log(...) print("TEST|", ...) end
local function check(name, ok, info) log(if ok then "OK  " else "FAIL", name, info or "") end
local function waitFor(limit, fn)
	local t0 = os.clock()
	while os.clock() - t0 < limit do if fn() then return true end task.wait(0.1) end
	return false
end
local function refresh()
	char = player.Character or player.CharacterAdded:Wait()
	hum, hrp = char:WaitForChild("Humanoid"), char:WaitForChild("HumanoidRootPart")
	srv:InvokeServer("heal")
end
local function goto(pos) srv:InvokeServer("tp", pos + Vector3.new(0, 3.2, 0)) task.wait(0.6) end
local function hold(p) p:InputHoldBegin() task.wait(p.HoldDuration + 0.3) p:InputHoldEnd() task.wait(0.5) end
local function shot(name, from, at)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(from, at)
	log("FOTO " .. name) task.wait(7)
	cam.CameraType = Enum.CameraType.Custom
end
local function around(name, focus)
	local f, r = hrp.CFrame.LookVector, hrp.CFrame.RightVector
	shot(name .. " zepredu", hrp.Position + f * 6 + r * 3 + Vector3.new(0, 2, 0), focus)
	shot(name .. " zboku", hrp.Position + r * 7 + Vector3.new(0, 1.5, 0), focus)
end
local function equip(n)
	remotes.EquipGear:FireServer(n) task.wait(0.5)
	local t = player.Backpack:FindFirstChild(n)
	if t then hum:EquipTool(t) task.wait(0.4) end
end

xpcall(function()
	task.wait(4)
	RS:WaitForChild("Traffic") srv:InvokeServer("set", RS.Traffic, "Enabled", false)
	player.PlayerGui:WaitForChild("StartMenuGui")
	remotes.SelectScenario:FireServer("Garage", "Standard") task.wait(3) refresh()
	srv:InvokeServer("set", state, "CasStaged", true)
	remotes.EquipGear:FireServer("SCBA") task.wait(0.8)

	-- Nošení v náruči
	local v = workspace.ActiveScenario.ScenarioGarage.Victim
	local floor = v.Position - Vector3.new(0, v.Position.Y, 0)
	equip("Halligan")
	goto(floor + Vector3.new(2.5, 0, 0)) hold(v.Nest)
	check("s naradim v ruce osobu nejde vzit", v:FindFirstChild("CarryWeld") == nil)
	remotes.DropTool:FireServer() task.wait(0.5) hold(v.Nest)
	check("osoba je v naruci", v:FindFirstChild("CarryWeld") ~= nil and v.Postava:GetAttribute("Pose") == "Carried")
	local rel = hrp.CFrame:PointToObjectSpace(v.Position)
	check("osoba je pred hasicem", rel.Z < -0.8, tostring(rel))
	local head = v.Postava:FindFirstChild("Hlava")
	check("hlava je vys nez panev", head ~= nil and head.Position.Y > v.Position.Y + 0.6, head and head.Position.Y - v.Position.Y)
	equip("HadiceC")
	check("s osobou nejde vzit naradi", char:FindFirstChildOfClass("Tool") == nil and #player.Backpack:GetChildren() == 0)
	check("vyzvy u osoby jsou skryte", not v.Nest.Enabled and not v.Tahnout.Enabled)
	goto(Vector3.new(26, 0, 20)) around("v naruci", hrp.Position)
	hum:MoveTo(hrp.Position + hrp.CFrame.LookVector * 14) task.wait(0.6) shot("v naruci za chuze", hrp.Position + hrp.CFrame.RightVector * 7 + Vector3.new(0, 1.5, 0), hrp.Position)

	-- Položení a tažení
	remotes.LayVictim:FireServer() task.wait(0.8)
	check("osoba lezi na zemi", v:FindFirstChild("CarryWeld") == nil and v.Anchored and v.Position.Y < 1.5 and v.Postava:GetAttribute("Pose") == "Lying", tostring(v.Position))
	check("rychlost chuze se vratila", hum.WalkSpeed >= 16 and v.Nest.Enabled and v.Tahnout.Enabled)
	hold(v.Tahnout)
	rel = hrp.CFrame:PointToObjectSpace(v.Position)
	check("osoba se tahne za hasicem", v.Postava:GetAttribute("Pose") == "Dragged" and rel.Z > 1, tostring(rel))
	around("tazeni", hrp.Position + Vector3.new(0, -1, 0))
	srv:InvokeServer("service", "Ambulance")
	local bed = workspace.ActiveScenario:WaitForChild("Ambulance"):WaitForChild("Nositka")
	goto(Vector3.new(bed.Position.X + 3, 0, bed.Position.Z)) hold(bed:FindFirstChildOfClass("ProximityPrompt"))
	check("tazena osoba predana", v:GetAttribute("Rescued") == true and char:GetAttribute("CarryMode") == nil)

	-- Smrt jediného hráče
	equip("HadiceC") goto(Vector3.new(20, 0, 14))
	local body, at, site = char, hrp.Position, workspace.ActiveScenario
	local over = player.PlayerGui.CasualtyGui.GameOver
	srv:InvokeServer("kill") task.wait(1.2)
	check("telo lezi na miste", player.Character == body and body.PrimaryPart.Anchored and math.abs(body.PrimaryPart.CFrame.UpVector.Y) < 0.1 and ((body.PrimaryPart.Position - at) * Vector3.new(1, 0, 1)).Magnitude < 2, tostring(body.PrimaryPart.Position))
	local dropped = 0
	for _, m in site:GetChildren() do if m.Name == "DroppedEquipment" then dropped += 1 end end
	check("vybaveni lezi vedle", dropped >= 1, dropped)
	local c = body.PrimaryPart.Position
	shot("padly shora", c + Vector3.new(4, 6, 3), c) shot("padly zboku", c + Vector3.new(6, 1.5, 0), c)
	check("Game Over je videt", waitFor(4, function() return over.Visible end))
	log("FOTO game over") task.wait(7)
	check("telo se samo neobnovi", player.Character == body)

	-- Pokračování
	remotes.LobbyAction:FireServer("Continue")
	check("hrac znovu stoji", waitFor(8, function() return player.Character ~= body and player:GetAttribute("Down") == false end))
	task.wait(1) refresh()
	check("scenar pokracuje", workspace.ActiveScenario == site and v:GetAttribute("Rescued") == true and not over.Visible)
	check("nastup u CAS", (hrp.Position - workspace.CAS.Locker_PPE.Position).Magnitude < 9, tostring(hrp.Position))
	check("bez IDP", player:GetAttribute("HasSCBA") == false)
	log("FOTO nastup u CAS") task.wait(5)

	-- Druhá smrt a návrat do menu
	body = char srv:InvokeServer("kill")
	check("Game Over podruhe", waitFor(6, function() return over.Visible end))
	remotes.LobbyAction:FireServer("ToLobby")
	check("menu je otevrene", waitFor(8, function() return player.PlayerGui.StartMenuGui.Enabled and state:GetAttribute("Phase") == "Lobby" end))
	check("Game Over zmizel", waitFor(3, function() return not over.Visible end) and waitFor(6, function() return player.Character ~= body end))
	log("FOTO menu po game over") task.wait(5)
	remotes.LobbyAction:FireServer("Pick", "House", "Standard") task.wait(0.4) body = player.Character
	remotes.LobbyAction:FireServer("Start")
	check("jde zahajit novy zasah", waitFor(10, function() return player.Character ~= body and state:GetAttribute("Phase") == "Running" and not player.PlayerGui.StartMenuGui.Enabled end))
	log("HOTOVO")
end, function(e) log("FAIL skript", e, debug.traceback()) end)
