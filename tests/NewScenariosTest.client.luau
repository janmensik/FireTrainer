-- Test nových scénářů a úprav (menu s přepínadly, Incident, Garage varianty, House FVE)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local stream = RS:WaitForChild("TrafoTestServer")
local remotes = RS:WaitForChild("Remotes")
local cam = workspace.CurrentCamera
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
local function rule(id)
	for _, e in RS.IncidentLog:GetChildren() do
		if string.find(e.Name, id, 1, true) then return true end
	end
	return false
end
local function press(prompt)
	local spot = prompt.Parent.Position
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(spot + Vector3.new(0, 4, 6), spot)
	task.wait(0.4)
	prompt:InputHoldBegin() task.wait(prompt.HoldDuration + 0.4) prompt:InputHoldEnd() task.wait(0.5)
	cam.CameraType = Enum.CameraType.Custom
end

local function run()
	-- 1. Seskupené úvodní menu s přepínadly variant
	local menu = player.PlayerGui:WaitForChild("StartMenuGui")
	local start = menu:FindFirstChild("Start", true)
	local expectedButtons = {
		"Scenario_House_Standard", "Scenario_House_FVE",
		"Scenario_Car_ICE", "Scenario_Car_LPG", "Scenario_Car_EV",
		"Scenario_Garage_Standard", "Scenario_Garage_Acetylen", "Scenario_Garage_FireOnly",
		"Scenario_Incident_Standard", "Scenario_Trafo_Standard",
	}
	local allFound = true
	local maxBottom = 0
	for _, name in ipairs(expectedButtons) do
		local b = menu:FindFirstChild(name, true)
		if not b then
			allFound = false
			log("FAIL menu missing", name)
		else
			maxBottom = math.max(maxBottom, b.AbsolutePosition.Y + b.AbsoluteSize.Y)
		end
	end
	check("menu: vsechny karty a prepinadla jsou nad tlacitky", allFound and maxBottom <= start.AbsolutePosition.Y, string.format("%.0f <= %.0f", maxBottom, start.AbsolutePosition.Y))

	-- 2. Únik nebezpečné látky: dalekohled, utěsnění, dekontaminace s vodou, odchod mimo dekontaminaci
	remotes.SelectScenario:FireServer("Incident", "Standard")
	check("incident: nacten", waitFor(5, function() return workspace.ActiveScenario:FindFirstChild("ScenarioIncident") ~= nil end))
	task.wait(1.0)
	local site = workspace.ActiveScenario.ScenarioIncident
	local adr = site:FindFirstChild("AdrPlate", true)
	local diamond = site:FindFirstChild("AdrDiamond", true)
	check("incident: ADR tabulka a znacka tridy 8 existuji", adr ~= nil and diamond ~= nil)
	local lcd = player.PlayerGui:WaitForChild("RadioGui"):FindFirstChild("Displej", true)
	check("radio: displej je ScrollingFrame", lcd ~= nil and lcd:IsA("ScrollingFrame"))
	if adr then
		remotes.BinocularsSpot:FireServer(adr)
		check("incident: rozpoznani latky dalekohledem", waitFor(2, function() return site:GetAttribute("IdentifyDone") == true end))
	end
	local vytok = site:FindFirstChild("Vytok")
	check("incident: vytok ma prompt", vytok ~= nil and vytok:FindFirstChildOfClass("ProximityPrompt") ~= nil)
	if vytok then
		srv:InvokeServer("hold", "TesniciKlin")
		task.wait(0.3)
		tp(vytok.Position.X + 2, vytok.Position.Z + 2)
		press(vytok:FindFirstChildOfClass("ProximityPrompt"))
		check("incident: provizorni zastaveni uniku", waitFor(2, function() return site:GetAttribute("LeakStopped") == true end))
	end
	-- Dekontaminační stanoviště + přívod vody
	local center = site.PrimaryPart.Position
	local deconAt = center + Vector3.new(0, 0, 50)
	srv:InvokeServer("hold", "Dekontaminace") task.wait(0.3)
	tp(deconAt.X, deconAt.Z)
	remotes.PlaceEquipment:FireServer("Dekontaminace", CFrame.new(deconAt.X, 0, deconAt.Z))
	check("incident: dekontaminace postavena", waitFor(2, function() return site:GetAttribute("DeconBuilt") == true end))
	local decon = site:FindFirstChild("DeconStation")
	local inlet = decon and decon:FindFirstChild("DeconInlet")
	check("incident: dekontaminace ma privod vody DECON_IN", inlet ~= nil and inlet:GetAttribute("SocketKind") == "C_In")
	-- Vstup do zóny bez masky zraní a vystavení bez dekontaminace při odchodu mimo stanoviště hlásí chybu
	srv:InvokeServer("heal")
	local before = srv:InvokeServer("damage")
	tp(center.X + 8, center.Z + 8) task.wait(1.0)
	check("incident: v zone bez masky zranuje", srv:InvokeServer("damage") > before and rule("INCIDENT_NO_MASK"))
	tp(center.X + 65, center.Z) task.wait(0.6)
	check("incident: odchod mimo dekontaminaci hlasi chybu", rule("INCIDENT_LEFT_NO_DECON"))
	-- Oplach bez vody neprojde, s vodou projde
	local basinPrompt = decon and decon.PrimaryPart and decon.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
	if basinPrompt then
		tp(deconAt.X, deconAt.Z)
		press(basinPrompt)
		check("incident: oplach bez vody neprojde", (site:GetAttribute("DeconLeft") or 0) > 0)
		set(site, "DeconWaterForce", true)
		task.wait(0.4)
		press(basinPrompt)
		check("incident: oplach s vodou projde", waitFor(2, function() return site:GetAttribute("DeconDone") == true end))
	end

	-- 3. Garáž: varianta Jen požár (bez osoby)
	remotes.SelectScenario:FireServer("Garage", "FireOnly")
	check("garage FireOnly: nactena bez osoby", waitFor(5, function()
		local g = workspace.ActiveScenario:FindFirstChild("ScenarioGarage")
		return g ~= nil and g:GetAttribute("Variant") == "FireOnly" and g:FindFirstChild("Victim") == nil
	end))

	-- 4. Garáž: varianta Acetylen (láhev, ohřev, chlazení, sledování)
	remotes.SelectScenario:FireServer("Garage", "Acetylen")
	check("garage Acetylen: nactena s lahvi", waitFor(5, function()
		local g = workspace.ActiveScenario:FindFirstChild("ScenarioGarage")
		return g ~= nil and g:GetAttribute("Variant") == "Acetylen" and g:FindFirstChild("AcetyleneBottle") ~= nil
	end))
	local garage = workspace.ActiveScenario.ScenarioGarage
	local bottle = garage.AcetyleneBottle
	local leftWall = garage:FindFirstChild("WallLeft")
	check("garage Acetylen: nezasahuje do silnice", leftWall ~= nil and (leftWall.Position.X - leftWall.Size.X / 2) > 14.8, if leftWall then string.format("%.1f", leftWall.Position.X - leftWall.Size.X / 2) else "nil")
	local tStart = bottle:GetAttribute("SurfaceTemp")
	task.wait(1.5)
	check("garage Acetylen: lahev se ohriva a nevybuchla predcasne", (bottle:GetAttribute("SurfaceTemp") or 0) > tStart and bottle:GetAttribute("Exploded") ~= true and bottle.Transparency == 0)
	-- Uhasit ohniska a ochladit láhev
	for _, node in ipairs(garage:GetChildren()) do
		if node:HasTag("FireNode") then
			set(node, "Fuel", 0) set(node, "Heat", 20) set(node, "Active", false)
		end
	end
	set(bottle, "SurfaceTemp", 35)
	check("garage Acetylen: po uhaseni a ochlazeni se lahev sleduje", waitFor(3, function() return (garage:GetAttribute("AcetyleneWatchSec") or 0) > 0 end))

	-- 5. Dům s FVE: panely, střídač, nebezpečí kompaktního proudu a bezpečná mlha
	remotes.SelectScenario:FireServer("House", "FVE")
	check("house FVE: nacten s panely a stridacem", waitFor(5, function()
		local h = workspace.ActiveScenario:FindFirstChild("ScenarioHouse")
		return h ~= nil and h:GetAttribute("Variant") == "FVE" and h:FindFirstChild("FveBox") ~= nil and h:FindFirstChild("FveFire") ~= nil
	end))
	local house = workspace.ActiveScenario.ScenarioHouse
	local fveFire = house.FveFire
	srv:InvokeServer("heal")
	set(house, "PowerOn", false)
	local fromClose = fveFire.Position + Vector3.new(0, 0, 8)
	stream:InvokeServer(fromClose, (fveFire.Position - fromClose).Unit, "Compact", 1)
	check("house FVE: kompaktni proud na FVE zranuje", rule("HOUSE_FVE_SHOCK"))
	set(house, "FveOff", true) set(house, "GasOn", false)
	check("house FVE: EnergyDone po vypnuti vseho", waitFor(2, function() return house:GetAttribute("EnergyDone") == true end))
end

task.wait(3)
local ok, err = xpcall(run, debug.traceback)
if not ok then log("FAIL skript", err) end
log("HOTOVO")
