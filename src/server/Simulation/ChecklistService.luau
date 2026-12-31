--!strict
-- Kroky zásahu u hořícího auta (benzin, LPG, elektromobil) a garáže podle BŘ ML D.5, D.7, P.8, P.9, P.14, O.5, O.6, N.10.
-- Stav jen čte z ostatních služeb a ukládá do atributů modelu scénáře, zobrazuje ho ObjectiveController.
-- U rodinného domu hodnotí jen CAS, připravený proud a odvětrání, zbytek je v HouseService. Únik látky má IncidentService.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Arrival = require(Shared:WaitForChild("Arrival"))
local Zones = require(Shared:WaitForChild("Zones"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))

local ExtinguisherService = require(script.Parent:WaitForChild("ExtinguisherService"))
local FireService = require(script.Parent:WaitForChild("FireService"))
local NozzleServerService = require(script.Parent:WaitForChild("NozzleServerService"))

local ChecklistService = {}

local STEP = 0.25
local SURVEY_NEAR, SURVEY_FAR = 3.0, 20.0 -- studs od osy auta, odkud je bok auta vidět
local SURVEY_ALONG = 10.0 -- studs před a za středem auta
local CAR_DIST = 16.0 -- studs od středu auta, kde už hasič musí mít masku
local GARAGE_SIDE = 14.0 -- studs do strany od osy garáže, odkud je vidět na vrata nebo na zadní okno
local CLEAR_SMOKE = 0.1 -- zbytkové zakouření odvětraného objektu

local MESSAGES: { [string]: string } = {
	CasDone = "CAS stojí v bezpečném odstupu a je zajištěná.",
	RoadDone = "Silnice u místa zásahu je uzavřená.",
	SurveyDone = "Průzkum z obou stran je hotový.",
	WaterDone = "Útočný proud je připravený a pod tlakem.",
	CoverDone = "Trojitá ochrana je připravená: voda, práškový a CO2 hasicí přístroj.",
	MaskDone = "Hasič zasahuje u auta s nasazenou maskou IDP.",
	HoodDone = "Kapota je otevřená.",
	Battery12vDone = "Akumulátor 12 V je odpojený.",
	TankDone = "Nádrž LPG je chlazená vodou.",
	GasDone = "Z nádrže LPG už neuniká plyn.",
	ChargerDone = "Elektromobil je odpojený od nabíjecí stanice.",
	HvDone = "Vysokonapěťová část elektromobilu je odpojená.",
	FiresDone = "Ohniska jsou uhašená.",
	BatteryDone = "Baterie je ochlazená a její teplota se nezvyšuje. Ve skutečnosti se sleduje nejméně 45 minut.",
	VentDone = "Odváděcí otvor pro kouř je vytvořený.",
	DoorDone = "Garážová vrata jsou otevřená.",
	EntryDone = "Hasič vstoupil do garáže v dýchací technice.",
	RescueDone = "Osobu z garáže převzala záchranná služba.",
	AirDone = "Objekt je odvětraný.",
	BottleDone = "Acetylenová láhev je ochlazená a stabilní (ML P.33).",
	AllDone = "Zásah splněn. Místo zásahu předejte.",
}

local CAR_STEPS: { [string]: { string } } = {
	ICE = { "CasDone", "RoadDone", "MaskDone", "SurveyDone", "WaterDone", "CoverDone", "HoodDone", "Battery12vDone", "FiresDone" },
	LPG = { "CasDone", "RoadDone", "MaskDone", "SurveyDone", "WaterDone", "CoverDone", "TankDone", "GasDone", "HoodDone", "Battery12vDone", "FiresDone" },
	EV = { "CasDone", "RoadDone", "MaskDone", "SurveyDone", "WaterDone", "CoverDone", "ChargerDone", "HvDone", "Battery12vDone", "FiresDone", "BatteryDone" },
}
local GARAGE_STEPS = { "CasDone", "RoadDone", "SurveyDone", "WaterDone", "VentDone", "DoorDone", "EntryDone", "RescueDone", "FiresDone", "AirDone" }
local GARAGE_ACETYLEN_STEPS = { "CasDone", "RoadDone", "SurveyDone", "WaterDone", "VentDone", "BottleDone", "FiresDone", "AirDone" }
local GARAGE_FIRE_ONLY_STEPS = { "CasDone", "RoadDone", "SurveyDone", "WaterDone", "VentDone", "DoorDone", "EntryDone", "FiresDone", "AirDone" }

local SURVEY_TEXT: { [string]: { Left: string, Right: string } } = {
	ICE = {
		Left = "Průzkum zleva: vedle auta hoří rozlité palivo. V autě nikdo není.",
		Right = "Průzkum zprava: hoří motor a kabina. Auto nemá nálepku LPG ani CNG, jezdí na benzin.",
	},
	LPG = {
		Left = "Průzkum zleva: hoří motor a kabina, plameny jsou i u kufru. V autě nikdo není.",
		Right = "Průzkum zprava: v rohu zadního skla je nálepka LPG, tlaková nádrž je v kufru.",
	},
	EV = {
		Left = "Průzkum zleva: auto nemá výfuk a na značce má EL, je to elektromobil. V autě nikdo není.",
		Right = "Průzkum zprava: auto stojí u nabíjecí stanice. Před hašením ji vypněte a odpojte kabel.",
	},
}
local GARAGE_SURVEY = {
	Front = "Průzkum zepředu: vrata jsou horká, uvnitř hoří. V garáži má být osoba, v kouři ji hledejte termokamerou.",
	Back = "Průzkum zezadu: v zadní stěně je okno, po proražení jím odejde kouř.",
}
local DONE_TEXT = "Všechny úkoly jsou hotové. Místo zásahu předejte. Průběh najdete v deníku (Tab)."
-- Opatření při předání elektromobilu (BŘ ML D.7)
local EV_DONE_TEXT = "Všechny úkoly jsou hotové. Při předání nařiďte odstavit auto na 48 hodin aspoň 15 m od budov, s nepřetržitým dohledem stačí 5 m."

local logged: { [string]: boolean } = {}
local current: Model? = nil

type Crew = { Player: Player, Root: BasePart }

local function num(inst: Instance?, name: string): number
	local v = inst and inst:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

local function living(): { Crew }
	local list: { Crew } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char.PrimaryPart
		if hum and root and hum.Health > 0 then
			table.insert(list, { Player = p, Root = root })
		end
	end
	return list
end

-- Dýchá z přístroje: maska na obličeji a vzduch v láhvi
local function masked(player: Player): boolean
	return player:GetAttribute("HasSCBA") == true and player:GetAttribute("ScbaMaskOn") == true and num(player, "ScbaAirBar") > 0
end

local function setStep(model: Model, step: string, done: boolean)
	model:SetAttribute(step, done)
	if done and not logged[step] then
		logged[step] = true
		InstructorService.LogEvent(MESSAGES[step])
	end
end

-- Krok, který po splnění zůstává splněný
local function latch(model: Model, step: string, done: boolean)
	if done and model:GetAttribute(step) ~= true then
		setStep(model, step, true)
	end
end

-- Odstup a zajištění CAS (BŘ ML O.5) se hodnotí, až CAS stojí se zařazeným P (i po dalším přejetí)
local function stepCas(model: Model, center: Vector3)
	local cas = Workspace:FindFirstChild("CAS")
	local chassis = cas and cas:IsA("Model") and cas.PrimaryPart
	if not cas or not chassis then
		return
	end
	local dist = ((chassis.Position - center) * Vector3.new(1, 0, 1)).Magnitude / Config.STUDS_PER_METER
	model:SetAttribute("CasDistance", math.floor(dist))
	local secured = cas:GetAttribute("ChocksPlaced") == true and cas:GetAttribute("HandbrakeSet") == true and cas:GetAttribute("BeaconsOn") == true
	local placed = not Arrival.EnRoute() and cas:GetAttribute("Gear") == "P"
	setStep(model, "CasDone", placed and secured and dist >= Config.Tactics.CAS_MIN_SAFE_DISTANCE)
end

local function countFires(model: Model): number
	local left = 0
	for _, node in ipairs(model:GetChildren()) do
		-- Plamen plynu z nádrže LPG se nehasí, má vlastní krok
		if node:HasTag("FireNode") and node.Name ~= "LpgTankFire" and FireService.IsBurning(node) then
			left += 1
		end
	end
	return left
end

local function stepRoad(car: Model)
	local traffic = ReplicatedStorage:FindFirstChild("Traffic")
	local closed = 0
	for _, name in ipairs({ "ClosedPlus", "ClosedMinus" }) do
		if traffic and traffic:GetAttribute(name) == true then
			closed += 1
		end
	end
	-- Nabíjecí stání zabírá celý jeden pruh, u elektromobilu se jezdí jen jedním směrem
	local needed = if car:FindFirstChild("ChargingPost") then 1 else 2
	car:SetAttribute("RoadClosed", closed)
	car:SetAttribute("RoadNeeded", needed)
	setStep(car, "RoadDone", closed >= needed)
end

-- Vyjmenované strany, které už někdo obhlédl (atributy Survey…)
local function finishSurvey(model: Model, sides: { string })
	local seen = 0
	for _, side in ipairs(sides) do
		if model:GetAttribute("Survey" .. side) == true then
			seen += 1
		end
	end
	model:SetAttribute("SurveySeen", seen)
	setStep(model, "SurveyDone", seen == #sides)
end

local function reportSurvey(model: Model, side: string, player: Player, text: string)
	model:SetAttribute("Survey" .. side, true)
	InstructorService.LogEvent(text)
	InstructorService.Notify(player, "Průzkum", text)
end

-- Druh pohonu a stav auta se zjišťuje z boku, ne zepředu nebo zezadu (BŘ ML D.5, D.7)
local function stepSurvey(car: Model, body: BasePart, drive: string, people: { Crew })
	for _, side in ipairs({ "Left", "Right" }) do
		if car:GetAttribute("Survey" .. side) == true then
			continue
		end
		for _, who in ipairs(people) do
			local rel = body.CFrame:PointToObjectSpace(who.Root.Position)
			local out = if side == "Left" then -rel.X else rel.X
			if out > SURVEY_NEAR and out < SURVEY_FAR and math.abs(rel.Z) < SURVEY_ALONG then
				local texts = SURVEY_TEXT[drive]
				reportSurvey(car, side, who.Player, if side == "Left" then texts.Left else texts.Right)
				break
			end
		end
	end
	finishSurvey(car, { "Left", "Right" })
end

-- Garáž se obhlédne zvenku od vrat i od zadního okna, ještě než se cokoli otevře (BŘ ML P.14, O.6)
local function stepGarageSurvey(garage: Model, floor: BasePart, people: { Crew })
	for _, who in ipairs(people) do
		local rel = floor.CFrame:PointToObjectSpace(who.Root.Position)
		local out = math.abs(rel.Z) - floor.Size.Z / 2
		local side = if rel.Z > 0 then "Front" else "Back"
		if out > 0 and out < SURVEY_FAR and math.abs(rel.X) < GARAGE_SIDE and garage:GetAttribute("Survey" .. side) ~= true then
			local gvar = (garage:GetAttribute("Variant") or "Standard") :: string
			local frontText = if gvar == "Acetylen"
				then "Průzkum zepředu: vrata jsou horká, uvnitř hoří dílna s acetylenovou láhví. Pozor na tepelný rozklad a výbuch (ML P.33)!"
				elseif gvar == "FireOnly" then "Průzkum zepředu: vrata jsou horká, uvnitř hoří. Podle hlášení uvnitř nikdo není."
				else GARAGE_SURVEY.Front
			reportSurvey(garage, side, who.Player, if side == "Front" then frontText else GARAGE_SURVEY.Back)
		end
	end
	finishSurvey(garage, { "Front", "Back" })
end

local function stepLpg(car: Model)
	local tank, flame = car:FindFirstChild("LpgMultivalve"), car:FindFirstChild("LpgTankFire")
	if not tank or not flame then
		return
	end
	if num(tank, "WaterLpm") > 0 then
		car:SetAttribute("TankSprayed", true)
	end
	local ruptured = car:GetAttribute("TankRuptured") == true
	local empty = num(tank, "GasLeft") <= 0
	-- Prázdná nádrž už nehrozí roztržením, chladit se nemusí
	local cooled = empty or (car:GetAttribute("TankSprayed") == true and num(tank, "SurfaceTemp") <= Config.Fire.TEMP_LPG_RESEAT)
	setStep(car, "TankDone", not ruptured and cooled)
	setStep(car, "GasDone", not ruptured and (empty or flame:GetAttribute("Leaking") == false))
end

local function stepCar(car: Model, body: BasePart, drive: string, people: { Crew })
	stepRoad(car)
	stepSurvey(car, body, drive, people)
	latch(car, "WaterDone", NozzleServerService.IsChargedLineNear(body.Position))
	latch(car, "CoverDone", ExtinguisherService.StepCover(car, body.Position, Config.Extinguisher.READY_DIST * Config.STUDS_PER_METER, car:GetAttribute("WaterDone") == true))
	for _, who in ipairs(people) do
		local off = (who.Root.Position - body.Position) * Vector3.new(1, 0, 1)
		latch(car, "MaskDone", off.Magnitude < CAR_DIST and masked(who.Player))
	end
	if drive == "LPG" then
		stepLpg(car)
	elseif drive == "EV" then
		setStep(car, "ChargerDone", car:GetAttribute("EvChargerOn") == false and car:GetAttribute("EvPluggedIn") == false)
		setStep(car, "HvDone", car:GetAttribute("EvHvDisabled") == true)
		setStep(car, "BatteryDone", car:GetAttribute("BatteryStable") == true)
	end
	local hood = car:FindFirstChild("Hood")
	if hood and drive ~= "EV" then
		setStep(car, "HoodDone", hood:GetAttribute("IsOpen") == true)
	end
	setStep(car, "Battery12vDone", car:GetAttribute("Battery12vOff") == true)
end

-- Společné kroky domu, ostatní hodnotí HouseService a podle všech dohromady zásah ukončí
local function stepHouse(house: Model)
	local door = house:FindFirstChild("HouseDoor")
	if door and door:IsA("BasePart") then
		latch(house, "WaterDone", NozzleServerService.IsChargedLineNear(door.Position))
	end
	local smoke = 0.0
	for _, name in ipairs({ "ZoneGround", "ZoneUpper" }) do
		smoke = math.max(smoke, num(house:FindFirstChild(name), "SmokeDensity"))
	end
	house:SetAttribute("Smoke", smoke)
	setStep(house, "AirDone", house:GetAttribute("FiresDone") == true and smoke <= CLEAR_SMOKE)
end

local function stepGarage(garage: Model, people: { Crew })
	local door, window = garage:FindFirstChild("MainDoor"), garage:FindFirstChild("BackWindow")
	local zone, victim = garage:FindFirstChild("CompartmentZone"), garage:FindFirstChild("Victim")
	if door and door:IsA("BasePart") then
		latch(garage, "WaterDone", NozzleServerService.IsChargedLineNear(door.Position))
		setStep(garage, "DoorDone", door:GetAttribute("IsOpen") == true)
	end
	if window then
		setStep(garage, "VentDone", window:GetAttribute("IsOpen") == true)
	end
	if zone and zone:IsA("BasePart") then
		for _, who in ipairs(people) do
			latch(garage, "EntryDone", Zones.Contains(zone, who.Root.Position) and masked(who.Player))
		end
		-- Dokud hoří, kouř přibývá, odvětráním zásah končí
		setStep(garage, "AirDone", garage:GetAttribute("FiresDone") == true and num(zone, "SmokeDensity") <= CLEAR_SMOKE)
	end
	if victim then
		garage:SetAttribute("VictimOut", victim:GetAttribute("OutOfDanger") == true)
		setStep(garage, "RescueDone", victim:GetAttribute("Rescued") == true)
	end
end

local function finish(model: Model, steps: { string }, text: string)
	for _, step in ipairs(steps) do
		if model:GetAttribute(step) ~= true then
			return
		end
	end
	setStep(model, "AllDone", true)
	for _, p in ipairs(Players:GetPlayers()) do
		InstructorService.Notify(p, "Zásah splněn", text)
	end
end

local function step()
	local active = Workspace:FindFirstChild("ActiveScenario")
	local model = active and (active:FindFirstChild("ScenarioCar") or active:FindFirstChild("ScenarioGarage") or active:FindFirstChild("ScenarioHouse"))
	if not model or not model:IsA("Model") then
		return
	end
	if model ~= current then
		current = model
		table.clear(logged)
	end
	-- Po splnění se už nic nehodnotí, družstvo může sbírat kužely a balit
	if model:GetAttribute("AllDone") == true then
		return
	end
	local isCar, isHouse = model.Name == "ScenarioCar", model.Name == "ScenarioHouse"
	-- U domu se odstup CAS měří od průčelí
	local base: Instance? = if isCar then model.PrimaryPart else model:FindFirstChild(if isHouse then "FireFront" else "GarageFloor")
	if not base or not base:IsA("BasePart") then
		return
	end
	stepCas(model, base.Position)
	if isHouse then
		stepHouse(model)
		return
	end
	local people = living()
	local left = countFires(model)
	model:SetAttribute("FiresLeft", left)
	setStep(model, "FiresDone", left == 0)
	if isCar then
		local drive = (model:GetAttribute("DriveType") or "ICE") :: string
		stepCar(model, base, drive, people)
		finish(model, CAR_STEPS[drive], if drive == "EV" then EV_DONE_TEXT else DONE_TEXT)
	else
		stepRoad(model)
		stepGarageSurvey(model, base, people)
		stepGarage(model, people)
		local gvar = (model:GetAttribute("Variant") or "Standard") :: string
		local gsteps = if gvar == "Acetylen" then GARAGE_ACETYLEN_STEPS elseif gvar == "FireOnly" then GARAGE_FIRE_ONLY_STEPS else GARAGE_STEPS
		finish(model, gsteps, DONE_TEXT)
	end
end

function ChecklistService.Init()
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < STEP then
			return
		end
		accum = 0.0
		-- Auto za úvodním menu je jen kulisa
		local simState = ReplicatedStorage:FindFirstChild("SimulationState")
		if simState and simState:GetAttribute("Phase") == "Running" then
			step()
		end
	end)
end

return ChecklistService
