--!strict
-- Požár stožárové trafostanice a spadlý vodič vn 22 kV (BŘ ML N.14, P.25, O.5, N.10).
-- Dokud provozovatel sítě vedení nevypne a nezajistí, platí zákaz vstupu do 30 m od vodiče a voda se nesmí použít.
-- Stav kroků je v atributech modelu ScenarioTrafo, čte je ObjectiveController.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Arrival = require(Shared:WaitForChild("Arrival"))
local Cordon = require(Shared:WaitForChild("Cordon"))
local TrafoLine = require(Shared:WaitForChild("TrafoLine"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))
local VanBuilder = require(Core:WaitForChild("VanBuilder"))
local ServiceVehicle = require(Core:WaitForChild("ServiceVehicle"))

local ExtinguisherService = require(script.Parent:WaitForChild("ExtinguisherService"))
local FireService = require(script.Parent:WaitForChild("FireService"))
local NozzleServerService = require(script.Parent:WaitForChild("NozzleServerService"))
local RadioService = require(script.Parent:WaitForChild("RadioService"))

local TransformerService = {}

local STEP = 0.25
local FLAT = Vector3.new(1, 0, 1)
local STEPS = { "CasDone", "RoadDone", "SurveyDone", "ZoneDone", "UtilityHere", "CoverDone", "OffDone", "MaskDone", "FiresDone" }
local MESSAGES: { [string]: string } = {
	CasDone = "CAS stojí mimo nebezpečnou zónu a je zajištěná.",
	RoadDone = "Silnice je uzavřená v obou směrech.",
	SurveyDone = "Průzkum z bezpečné vzdálenosti je hotový.",
	ZoneDone = "Nebezpečná zóna 30 m od spadlého vodiče je vytyčená páskou.",
	UtilityHere = "Provozovatel sítě je na místě.",
	CoverDone = "Trojitá ochrana je připravená: voda, práškový a CO2 hasicí přístroj.",
	OffDone = "Vedení je vypnuté a zajištěné, pracoviště je předané hasičům.",
	MaskDone = "Hasič zasahuje u trafostanice s nasazenou maskou IDP.",
	FiresDone = "Ohniska jsou uhašená.",
	AllDone = "Zásah splněn. Místo převzal provozovatel sítě.",
}
local MISSING: { [string]: string } = {
	CasDone = "ustavení a zajištění CAS",
	RoadDone = "uzavření silnice",
	SurveyDone = "průzkum",
	ZoneDone = "vytyčení zóny",
	CoverDone = "trojitá ochrana",
	OffDone = "převzetí vypnutého pracoviště",
	MaskDone = "maska IDP u trafostanice",
	FiresDone = "uhašení všech ohnisek",
}
-- Přivolané vozy parkují za CAS na krajnici na druhé straně silnice, než vede vedení. Přijíždějí levou
-- polovinou vozovky, v pravém pruhu čekají civilní auta před uzavírkou
local OTHER_UNITS = { "Police", "Ambulance", "Gas", "Hazmat" }
local OTHER_GAP = 30.0
local PARK_X = -21.0
local SURVEY_TEXT = {
	Front = "Průzkum od příjezdu: na silnici leží přetržený vodič. Tři vodiče na izolátorech přes 30 cm znamenají vysoké napětí. Vedení berte jako živé.",
	Back = "Průzkum z druhé strany: hoří transformátor na stožáru, vytéká z něj olej a hoří i pod ním. Číslo stanice pro provozovatele: TS 2214.",
}

local current: Model? = nil
local logged: { [string]: boolean } = {}
local judgedTapes: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local outSec: { [Instance]: number } = {} -- jak dlouho je ohnisko pod napětím uhašené

local function metres(studs: number): number
	return studs / Config.STUDS_PER_METER
end

local function isLive(model: Instance): boolean
	return model:GetAttribute("PowerOn") == true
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

type Crew = { Player: Player, Hum: Humanoid, Root: BasePart }

local function living(): { Crew }
	local list: { Crew } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char.PrimaryPart
		if hum and root and hum.Health > 0 and not hum.SeatPart then
			table.insert(list, { Player = p, Hum = hum, Root = root })
		end
	end
	return list
end

-- Krokové napětí roste s délkou kroku a s blízkostí vodiče, dotyk je smrtelný
local function stepVoltage(model: Model, people: { Crew }, dt: number)
	local cfg = Config.Trafo
	for _, who in ipairs(people) do
		local dist = metres(TrafoLine.Distance(model, who.Root.Position))
		if dist >= cfg.ZONE_RADIUS - cfg.ZONE_TOLERANCE then
			continue
		end
		if dist < cfg.TOUCH_DIST then
			InstructorService.TriggerRule("TRAFO_WIRE_TOUCH", who.Player)
			who.Hum:TakeDamage(cfg.TOUCH_DAMAGE)
			continue
		end
		InstructorService.TriggerRule("TRAFO_ZONE_ENTRY", who.Player)
		local speed = (who.Root.AssemblyLinearVelocity * FLAT).Magnitude
		if dist < cfg.STEP_RADIUS and speed > cfg.SAFE_SPEED then
			local near = 1 - dist / cfg.STEP_RADIUS
			InstructorService.TriggerRule("TRAFO_STEP_VOLTAGE", who.Player)
			who.Hum:TakeDamage(cfg.STEP_DAMAGE * (0.15 + near * near) * math.min(speed / 16, 1.5) * dt)
		end
	end
end

-- Plný proud je u holého vedení nad 400 V zakázaný do 30 m, i když míří jinam (BŘ ML N.14 odst. 17)
local function checkCompact(model: Model, people: { Crew })
	local station = model:FindFirstChild("Transformator")
	if not station or not station:IsA("BasePart") then
		return
	end
	for _, who in ipairs(people) do
		local char = who.Player.Character
		local nozzle = char and char:FindFirstChild("Proudnice")
		local flow = nozzle and nozzle:GetAttribute("EffectiveFlow")
		if nozzle and nozzle:GetAttribute("NozzleOpen") == true and typeof(flow) == "number" and flow > 0 and nozzle:GetAttribute("Pattern") == "Compact" then
			-- Vedení běží podél celé silnice, rozhoduje vzdálenost kolmo k němu
			if metres(math.abs(who.Root.Position.X - Config.Trafo.LINE_X)) < Config.Trafo.ZONE_RADIUS then
				InstructorService.TriggerRule("TRAFO_COMPACT_LINE", who.Player)
			end
		end
	end
end

-- Pod napětím se olej od oblouku znovu zapálí
local function reignite(model: Model, dt: number)
	for _, name in ipairs({ "TrafoFire", "OlejFire" }) do
		local node = model:FindFirstChild(name)
		if node then
			outSec[node] = if FireService.IsBurning(node) then 0 else (outSec[node] or 0) + dt
			if outSec[node] >= Config.Trafo.REIGNITE_SEC then
				outSec[node] = 0
				node:SetAttribute("Heat", 420)
				node:SetAttribute("Fuel", node:GetAttribute("StartFuel"))
				node:SetAttribute("Active", true)
				InstructorService.TriggerRule("TRAFO_REIGNITE")
			end
		end
	end
end

local function stepCas(model: Model)
	local cas = Workspace:FindFirstChild("CAS")
	local chassis = cas and cas:IsA("Model") and cas.PrimaryPart
	if not cas or not chassis then
		return
	end
	local dist = metres(TrafoLine.Distance(model, chassis.Position))
	model:SetAttribute("CasDistance", math.floor(dist))
	local secured = cas:GetAttribute("ChocksPlaced") == true and cas:GetAttribute("HandbrakeSet") == true and cas:GetAttribute("BeaconsOn") == true
	local placed = not Arrival.EnRoute() and cas:GetAttribute("Gear") == "P"
	model:SetAttribute("CasFar", dist >= Config.Trafo.ZONE_RADIUS)
	setStep(model, "CasDone", placed and secured and dist >= Config.Trafo.ZONE_RADIUS)
end

local function stepRoad(model: Model)
	local traffic = ReplicatedStorage:FindFirstChild("Traffic")
	local closed = 0
	for _, name in ipairs({ "ClosedPlus", "ClosedMinus" }) do
		if traffic and traffic:GetAttribute(name) == true then
			closed += 1
		end
	end
	model:SetAttribute("RoadClosed", closed)
	setStep(model, "RoadDone", closed == 2)
end

-- Průzkum se dělá zpoza hranice 30 m, ze dvou protilehlých stran
local function stepSurvey(model: Model, center: Vector3, people: { Crew })
	local cfg = Config.Trafo
	for _, who in ipairs(people) do
		local pos = who.Root.Position
		local dist = metres(TrafoLine.Distance(model, pos))
		local side = if pos.Z > center.Z + 30 then "Front" elseif pos.Z < center.Z - 30 then "Back" else nil
		if side and dist >= cfg.ZONE_RADIUS and dist <= cfg.SURVEY_FAR and model:GetAttribute("Survey" .. side) ~= true then
			model:SetAttribute("Survey" .. side, true)
			local text = if side == "Front" then SURVEY_TEXT.Front else SURVEY_TEXT.Back
			InstructorService.LogEvent(text)
			InstructorService.Notify(who.Player, "Průzkum", text)
		end
	end
	local seen = (if model:GetAttribute("SurveyFront") == true then 1 else 0) + (if model:GetAttribute("SurveyBack") == true then 1 else 0)
	model:SetAttribute("SurveySeen", seen)
	setStep(model, "SurveyDone", seen == 2)
end

local function stepZone(model: Model, center: Vector3)
	-- Po prokázaném vypnutí už zákaz vstupu neplatí a páska se může sbalit
	if not isLive(model) and model:GetAttribute("ZoneDone") == true then
		return
	end
	local cfg = Config.Trafo
	local spans: { Cordon.Span } = {}
	for _, tape in ipairs((model.Parent :: Instance):GetChildren()) do
		local a, b = tape:GetAttribute("From"), tape:GetAttribute("To")
		if tape.Name == "DeployedTape" and typeof(a) == "Vector3" and typeof(b) == "Vector3" then
			local span = { A = a, B = b }
			local far = metres(TrafoLine.TapeDistance(model, span)) >= cfg.ZONE_RADIUS
			if far then
				table.insert(spans, span)
			end
			if not judgedTapes[tape] then
				judgedTapes[tape] = true
				if not far then
					InstructorService.TriggerRule("TRAFO_TAPE_CLOSE")
				end
			end
		end
	end
	local covered = Cordon.Covered(center, spans, 0, cfg.ZONE_BINS)
	local done = covered >= cfg.ZONE_BINS - cfg.ZONE_GAP_BINS
	model:SetAttribute("ZonePercent", if done then 100 else math.floor(covered / cfg.ZONE_BINS * 100))
	setStep(model, "ZoneDone", done)
end

local function stepFires(model: Model)
	local left = 0
	for _, node in ipairs(model:GetChildren()) do
		if node:HasTag("FireNode") and FireService.IsBurning(node) then
			left += 1
		end
	end
	model:SetAttribute("FiresLeft", left)
	-- Uhašené pod napětím se nepočítá, oblouk olej znovu zapálí
	setStep(model, "FiresDone", left == 0 and not isLive(model))
end

local function switchOff(model: Model)
	model:SetAttribute("PowerOn", false)
	for _, d in ipairs(model:GetDescendants()) do
		if d.Name == "Jiskry" and d:IsA("ParticleEmitter") then
			d.Enabled = false
		elseif d.Name == "Oblouk" and d:IsA("PointLight") then
			d.Enabled = false
		end
	end
end

local function handOver(model: Model, player: Player)
	local missing = {}
	for _, name in ipairs(STEPS) do
		if model:GetAttribute(name) ~= true and MISSING[name] then
			table.insert(missing, MISSING[name])
		end
	end
	if #missing > 0 then
		InstructorService.Notify(player, "Předání místa", "Před předáním ještě chybí: " .. table.concat(missing, ", ") .. ".")
		return
	end
	setStep(model, "AllDone", true)
	for _, p in ipairs(Players:GetPlayers()) do
		InstructorService.Notify(p, "Zásah splněn", "Místo převzal provozovatel sítě. Průběh najdete v deníku (Tab).")
	end
end

-- Technik nejdřív vedení vypne, zajistí proti zapnutí a zkratuje, pak předá pracoviště a nakonec převezme místo
local function bindUtility(model: Model, body: BasePart)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Provozovatel"
	prompt.ActionText = "Převzít vypnuté pracoviště"
	prompt.ObjectText = "Technik provozovatele sítě"
	prompt.HoldDuration = 1.0
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	prompt.Triggered:Connect(function(player)
		if ((model:GetAttribute("SwitchSec") or 0) :: number) > 0 then
			InstructorService.Notify(player, "Provozovatel sítě", "Vedení se ještě vypíná a zajišťuje. Do zóny zatím nikdo nesmí.")
		elseif isLive(model) then
			switchOff(model)
			setStep(model, "OffDone", true)
			prompt.ActionText = "Předat místo zásahu"
			for _, p in ipairs(Players:GetPlayers()) do
				InstructorService.Notify(p, "Vedení je vypnuté", "Technik předvedl beznapěťový stav a dohlíží na zásah. Haste CO2 a roztříštěným proudem.")
			end
		else
			handOver(model, player)
			prompt.Enabled = model:GetAttribute("AllDone") ~= true
		end
	end)
end

-- Vůz provozovatele zastaví za CAS, vždy mimo nebezpečnou zónu
local function utilityStop(model: Model): number
	local cas = Workspace:FindFirstChild("CAS")
	local edge = -TrafoLine.ZoneStart(model, -1)
	local casZ = if cas and cas:IsA("Model") then cas:GetPivot().Position.Z else edge
	return math.clamp(math.max(edge + 16, casZ + Config.Trafo.UTILITY_GAP), 0, Config.Road.FAR_END - 40)
end

local function reserveSpots(model: Model)
	local stopZ = utilityStop(model)
	for i, id in ipairs(OTHER_UNITS) do
		local place = CFrame.new(PARK_X, 0, stopZ + i * OTHER_GAP);
		(model.Parent :: Instance):SetAttribute("Spot_" .. id, place)
	end
end

local function utilityArrives(model: Model)
	local cfg = Config.Trafo
	task.wait(cfg.UTILITY_SEC)
	if not model:IsDescendantOf(Workspace) then
		return
	end
	local stopZ = utilityStop(model)
	InstructorService.LogEvent("Přijíždí provozovatel sítě.")
	local van, body, _, reached = ServiceVehicle.Travel({
		Side = 1,
		StartZ = math.min(Config.Road.FAR_END, stopZ + cfg.UTILITY_RUN),
		Lane = -7,
		HalfLength = 8.3,
		Speed = cfg.UTILITY_SPEED,
		Goals = { CFrame.new(PARK_X, 0, stopZ), CFrame.new(PARK_X, 0, stopZ + 9) },
		Obstacles = function()
			return ServiceVehicle.Obstacles("Electric")
		end,
		Heading = function(stop)
			ServiceVehicle.Reserve("Electric", stop)
		end,
	}, function(from)
		return VanBuilder.Utility(model, from)
	end)
	if not van or not body then
		return -- mezitím se načetl jiný scénář
	end
	model:SetAttribute("SwitchSec", cfg.SWITCH_SEC)
	setStep(model, "UtilityHere", true)
	bindUtility(model, body)
	for _, p in ipairs(Players:GetPlayers()) do
		InstructorService.Notify(p, "Provozovatel sítě", if reached then "Technik je u CAS a vypíná vedení. Až ho zajistí, převezměte od něj pracoviště." else "Technik zastavil před uzávěrou a vypíná vedení. Až ho zajistí, převezměte od něj pracoviště.")
	end
end

-- Velitel vysílačkou přivolal technika elektřiny. Vrací true, když provozovatel sítě právě vyjel
function TransformerService.CallUtility(_player: Player?): boolean
	local model = TrafoLine.Scenario()
	if not model or model:GetAttribute("UtilityCalled") == true then
		return false
	end
	model:SetAttribute("UtilityCalled", true)
	InstructorService.LogEvent("KOPIS žádá provozovatele sítě o vypnutí vedení vn u stanice TS 2214.")
	task.spawn(utilityArrives, model)
	return true
end

-- Upozornění hned po zaparkování CAS (volá DriveService)
function TransformerService.CheckCas()
	local model = TrafoLine.Scenario()
	local cas = Workspace:FindFirstChild("CAS")
	local chassis = cas and cas:IsA("Model") and cas.PrimaryPart
	if model and chassis and metres(TrafoLine.Distance(model, chassis.Position)) < Config.Trafo.ZONE_RADIUS then
		InstructorService.TriggerRule("TRAFO_CAS_CLOSE")
	end
end

local function step(model: Model, center: Vector3, dt: number)
	if model:GetAttribute("AllDone") == true then
		return
	end
	local people = living()
	if isLive(model) then
		stepVoltage(model, people, dt)
		checkCompact(model, people)
		reignite(model, dt)
	end
	stepCas(model)
	reserveSpots(model)
	stepRoad(model)
	stepSurvey(model, center, people)
	stepZone(model, center)
	stepFires(model)
	local reach = Config.Trafo.COVER_REACH * Config.STUDS_PER_METER
	latch(model, "CoverDone", ExtinguisherService.StepCover(model, center, reach, NozzleServerService.IsChargedLineNear(center, reach)))

	local station = model:FindFirstChild("Transformator")
	for _, who in ipairs(people) do
		local p = who.Player
		local air = p:GetAttribute("ScbaAirBar")
		local masked = p:GetAttribute("HasSCBA") == true and p:GetAttribute("ScbaMaskOn") == true and typeof(air) == "number" and air > 0
		if masked and station and station:IsA("BasePart") and not isLive(model) then
			latch(model, "MaskDone", ((who.Root.Position - station.Position) * FLAT).Magnitude < Config.Trafo.MASK_DIST)
		end
	end

	local left = (model:GetAttribute("SwitchSec") or 0) :: number
	if left > 0 then
		model:SetAttribute("SwitchSec", math.max(0, left - dt))
		if left <= dt then
			InstructorService.LogEvent("Vedení vn je vypnuté, zajištěné proti zapnutí a zkratované. Technik čeká na předání pracoviště.")
		end
	end
end

function TransformerService.Init()
	RadioService.SetHandler("Electric", { Model = "ScenarioTrafo", Here = "UtilityHere", Call = TransformerService.CallUtility })

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < STEP then
			return
		end
		local stepDt = accum
		accum = 0.0
		local model = TrafoLine.Scenario()
		if model ~= current then
			current = model
			table.clear(logged)
			table.clear(outSec)
		end
		if model and model.PrimaryPart and not Arrival.EnRoute() then
			step(model, model.PrimaryPart.Position, stepDt)
		end
	end)
end

return TransformerService
