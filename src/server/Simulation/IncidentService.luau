--!strict
-- Zajištění místa nehody s únikem látky: odstup a natočení CAS, uzavření silnice, vytyčení zóny páskou,
-- záchrana řidiče, ochrana okolí, sledování větru a předání místa předurčené jednotce.
-- Stav kroků je v atributech modelu ScenarioIncident, čte je ObjectiveController (BŘ ML L.1).

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Arrival = require(Shared:WaitForChild("Arrival"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Ground = require(Shared:WaitForChild("Ground"))
local Cordon = require(Shared:WaitForChild("Cordon"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))
local DeconBuilder = require(Core:WaitForChild("DeconBuilder"))
local ServiceVehicle = require(Core:WaitForChild("ServiceVehicle"))
local UnitTruckBuilder = require(Core:WaitForChild("UnitTruckBuilder"))

local ExtinguisherService = require(script.Parent:WaitForChild("ExtinguisherService"))
local HoseService = require(script.Parent:WaitForChild("HoseService"))
local NozzleServerService = require(script.Parent:WaitForChild("NozzleServerService"))
local RadioService = require(script.Parent:WaitForChild("RadioService"))

local IncidentService = {}

local STEP = 0.25
local STEPS = { "DistanceDone", "UpwindDone", "RearDone", "RoadDone", "IdentifyDone", "ZoneDone", "CoverDone", "MaskDone", "RescueDone", "DriverDone", "LeakStopped", "AroundDone", "WindDone", "DeconDone" }
local MESSAGES: { [string]: string } = {
	DistanceDone = "CAS stojí v odstupu aspoň 100 m a je zajištěná.",
	UpwindDone = "CAS stojí na návětrné straně.",
	RearDone = "CAS stojí zádí k místu úniku.",
	RoadDone = "Silnice je uzavřená v obou směrech.",
	IdentifyDone = "Rozpoznána látka: Kemler 80 / UN 1789 (žíravá kapalina).",
	ZoneDone = "Předběžná nebezpečná zóna 15 m je vytyčená páskou.",
	MaskDone = "Hasič vstoupil do zóny s nasazenou maskou IDP.",
	RescueDone = "Řidič je mimo nebezpečnou zónu.",
	DriverDone = "Řidič je předaný zdravotnické záchranné službě.",
	LeakStopped = "Únik z IBC kontejneru byl provizorně zastaven těsnicím klínem.",
	AroundDone = "Obyvatelé jsou varovaní, vpusť utěsněná a akumulátor odpojený.",
	CoverDone = "Trojitá ochrana je připravená: voda, práškový a CO2 hasicí přístroj.",
	WindDone = "Změna větru je zkontrolovaná.",
	DeconDone = "Hasiči, kteří byli v zóně, prošli dekontaminačním stanovištěm.",
	AllDone = "Místo zásahu převzala předurčená jednotka, která zastaví únik.",
}

local MISSING: { [string]: string } = {
	DistanceDone = "odstup a zajištění CAS (klíny, brzda, majáky)",
	UpwindDone = "CAS na návětrné straně",
	RearDone = "natočení CAS",
	RoadDone = "uzavření silnice",
	IdentifyDone = "rozpoznání látky (dalekohled na ADR tabulku)",
	ZoneDone = "vytyčení zóny",
	CoverDone = "trojitá ochrana (voda, práškový a CO2 přístroj)",
	MaskDone = "vstup do zóny s maskou IDP",
	RescueDone = "záchrana řidiče",
	DriverDone = "předání řidiče",
	LeakStopped = "provizorní zastavení úniku",
	AroundDone = "ochrana okolí",
	WindDone = "kontrola větru",
	DeconDone = "dekontaminační stanoviště s vodou a oplach hasičů ze zóny",
}

local elapsed = 0.0 -- s od začátku zásahu
local windFrom: Vector3? = nil -- směr větru před změnou

local exposed: { [Player]: boolean } = {} -- hasiči, kteří byli v zóně a ještě neprošli oplachem
local inZone: { [Player]: boolean } = {} -- byl hráč v minulém kroku uvnitř zóny?
local rinsed = 0

local logged: { [string]: boolean } = {}
local judgedTapes: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function site(): (Model?, Vector3)
	local active = Workspace:FindFirstChild("ActiveScenario")
	local model = active and active:FindFirstChild("ScenarioIncident")
	if model and model:IsA("Model") then
		local point = model.PrimaryPart
		if point then
			return model, point.Position
		end
	end
	return nil, Vector3.zero
end

-- Splnění platí jen po dobu, kdy stav trvá: CAS jde přestavit a pásku sebrat
local function setStep(model: Model, step: string, done: boolean)
	model:SetAttribute(step, done)
	if done and not logged[step] then
		logged[step] = true
		InstructorService.LogEvent(MESSAGES[step])
	end
end

-- Vodorovná vzdálenost CAS (m), poloha vůči větru a natočení zádě k místu úniku
local function judgeCas(center: Vector3): (number, boolean, boolean)
	local cas = Workspace:FindFirstChild("CAS")
	local chassis = cas and cas:IsA("Model") and cas.PrimaryPart
	local active = Workspace:FindFirstChild("ActiveScenario")
	local wind = active and active:GetAttribute("WindDirection")
	if not chassis or typeof(wind) ~= "Vector3" then
		return 0, false, false
	end
	local toCas = (chassis.Position - center) * Vector3.new(1, 0, 1)
	if toCas.Magnitude < 1 then
		return 0, false, false
	end
	return toCas.Magnitude / Config.STUDS_PER_METER, toCas.Unit:Dot(wind) < 0, chassis.CFrame.LookVector:Dot(toCas.Unit) > 0.7
end

local function stepZone(model: Model, center: Vector3)
	local radius = Config.Incident.ZONE_RADIUS * Config.STUDS_PER_METER
	local spans: { Cordon.Span } = {}
	for _, tape in ipairs((model.Parent :: Instance):GetChildren()) do
		local a, b = tape:GetAttribute("From"), tape:GetAttribute("To")
		if tape.Name == "DeployedTape" and typeof(a) == "Vector3" and typeof(b) == "Vector3" then
			local span = { A = a, B = b }
			table.insert(spans, span)
			if not judgedTapes[tape] then
				judgedTapes[tape] = true
				if Cordon.Distance(center, span) < radius then
					InstructorService.TriggerRule("INCIDENT_TAPE_CLOSE")
				end
			end
		end
	end
	local bins = Config.Incident.ZONE_BINS
	local covered = Cordon.Covered(center, spans, radius, bins)
	local done = covered >= bins - Config.Incident.ZONE_GAP_BINS
	model:SetAttribute("ZonePercent", if done then 100 else math.floor(covered / bins * 100))
	setStep(model, "ZoneDone", done)
end

-- Řidiče nese a záchrance předává GarageService
local function stepDriver(model: Model)
	local victim = model:FindFirstChild("Victim")
	if victim then
		setStep(model, "RescueDone", victim:GetAttribute("OutOfDanger") == true)
		setStep(model, "DriverDone", victim:GetAttribute("Rescued") == true)
	end
end

-- Vítr se jednou za zásah stočí; rukáv ukazuje směr stále
local function stepWind(model: Model)
	local cfg = Config.Incident
	local active = model.Parent :: Instance
	local wind = active:GetAttribute("WindDirection")
	if typeof(wind) ~= "Vector3" then
		return
	end
	if elapsed >= cfg.WIND_SHIFT_SEC and model:GetAttribute("WindShifted") ~= true then
		local from = windFrom or wind
		windFrom = from
		local part = math.clamp((elapsed - cfg.WIND_SHIFT_SEC) / cfg.WIND_TURN_SEC, 0, 1)
		wind = IncidentService.TurnWind(from, cfg.WIND_TURN_DEG * part)
		active:SetAttribute("WindDirection", wind)
		if part >= 1 then
			model:SetAttribute("WindShifted", true)
			local simState = ReplicatedStorage:FindFirstChild("SimulationState")
			if simState then
				simState:SetAttribute("WindDirection", wind)
			end
		end
	end
	local sock = model:FindFirstChild("Rukav")
	if sock and sock:IsA("Model") then
		local at = sock:GetPivot().Position
		sock:PivotTo(CFrame.lookAt(at, at + wind))
	end
	if elapsed >= cfg.WIND_SHIFT_SEC + cfg.WIND_TURN_SEC + cfg.WIND_CHECK_SEC and model:GetAttribute("WindDone") ~= true then
		InstructorService.TriggerRule("INCIDENT_WIND_SHIFT")
	end
end

local function handOver(model: Model, player: Player)
	local missing = {}
	for _, name in ipairs(STEPS) do
		if model:GetAttribute(name) ~= true then
			table.insert(missing, MISSING[name])
		end
	end
	if #missing > 0 then
		InstructorService.Notify(player, "Předání místa", "Před předáním ještě chybí: " .. table.concat(missing, ", ") .. ".")
		return
	end
	setStep(model, "AllDone", true)
end

-- Vůz předurčené jednotky přijede po silnici od konce, na kterém stojí CAS, a zastaví za ní
local function unitArrives(model: Model, center: Vector3)
	local cfg = Config.Incident
	local cas = Workspace:FindFirstChild("CAS")
	local at = if cas and cas:IsA("Model") then cas:GetPivot().Position else center + Vector3.new(0, 0, 100)
	local away = if at.Z >= center.Z then 1 else -1
	local x = math.clamp(at.X, -9, 9)
	local stopZ = at.Z + away * cfg.UNIT_GAP
	local roadEnd = if away > 0 then Config.Road.FAR_END else Config.Road.NEAR_END
	if math.abs(stopZ) > roadEnd then
		-- Za CAS už není silnice, vůz zastaví vedle ní
		stopZ = away * roadEnd
		x = if at.X > 0 then -8 else 8
	end
	local startZ = away * math.min(roadEnd + 6, math.abs(stopZ) + cfg.UNIT_RUN)
	local turn = CFrame.Angles(0, if away > 0 then 0 else math.pi, 0) -- čelem k místu zásahu
	InstructorService.LogEvent("Přijíždí předurčená jednotka.")
	local truck, chassis = ServiceVehicle.Travel({
		Side = away,
		StartZ = startZ,
		Lane = x,
		HalfLength = 11.5,
		Speed = cfg.UNIT_SPEED,
		Goals = { CFrame.new(x, 0, stopZ) * turn },
		Obstacles = ServiceVehicle.Obstacles,
	}, function(from)
		return UnitTruckBuilder.Build(model, from)
	end)
	if not truck or not chassis then
		return -- mezitím se načetl jiný scénář
	end
	model:SetAttribute("UnitHere", true)
	InstructorService.LogEvent("Předurčená jednotka je na místě, stojí za první CAS.")
	for _, player in ipairs(Players:GetPlayers()) do
		InstructorService.Notify(player, "Předurčená jednotka", "Jednotka zastavila za první CAS. Předejte jí místo zásahu.")
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Předat místo zásahu"
	prompt.ObjectText = "Velitel předurčené jednotky"
	prompt.HoldDuration = 1.0
	prompt.MaxActivationDistance = 13
	prompt.RequiresLineOfSight = false
	prompt.Parent = chassis
	prompt.Triggered:Connect(function(player)
		handOver(model, player)
		prompt.Enabled = model:GetAttribute("AllDone") ~= true
	end)
end

local function flatDistance(a: Vector3, b: Vector3): number
	return ((a - b) * Vector3.new(1, 0, 1)).Magnitude
end

local function hasDeconWater(model: Model): boolean
	if model:GetAttribute("DeconWaterForce") == true then
		return true
	end
	local station = model:FindFirstChild("DeconStation")
	local inlet = station and station:FindFirstChild("DeconInlet")
	local pressure = inlet and inlet:GetAttribute("PressureBar")
	return typeof(pressure) == "number" and pressure >= 2.0
end

local function inPuddle(model: Model, pos: Vector3): boolean
	local folder = model:FindFirstChild("Louze")
	if not folder then
		return false
	end
	for _, disc in ipairs(folder:GetChildren()) do
		if disc:IsA("BasePart") then
			if flatDistance(pos, disc.Position) < disc.Size.Y / 2 + 0.5 then
				return true
			end
		end
	end
	return false
end

-- Kdo vstoupil do zóny, musí po odchodu projít oplachem (mimo přímou záchranu osoby)
local function stepDecon(model: Model, center: Vector3, dt: number)
	local radius = Config.Incident.ZONE_RADIUS * Config.STUDS_PER_METER
	local station = model:FindFirstChild("DeconStation")
	local deconPos = if station and station:IsA("Model") and station.PrimaryPart then station.PrimaryPart.Position else nil
	local deconWater = hasDeconWater(model)
	model:SetAttribute("DeconWater", deconWater)

	local left = 0
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local root = char and char.PrimaryPart
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local inside = false
		if root and hum and hum.Health > 0 then
			local dist = flatDistance(root.Position, center)
			inside = dist < radius
			if inside then
				exposed[player] = true
				local air = player:GetAttribute("ScbaAirBar")
				local masked = player:GetAttribute("ScbaMaskOn") == true and typeof(air) == "number" and air > 0
				if masked then
					if model:GetAttribute("MaskDone") ~= true then
						setStep(model, "MaskDone", true)
					end
				else
					InstructorService.TriggerRule("INCIDENT_NO_MASK", player)
					hum:TakeDamage(Config.Incident.HAZARD_DAMAGE * dt)
				end
				if inPuddle(model, root.Position) then
					InstructorService.TriggerRule("INCIDENT_PUDDLE", player)
					hum:TakeDamage(Config.Incident.PUDDLE_DAMAGE * dt)
				end
			elseif inZone[player] and exposed[player] and dist >= radius + 2 then
				-- Hasič opustil nebezpečnou zónu: bez záchrany osoby smí jen přes dekontaminační stanoviště
				local rescuing = char:GetAttribute("CarryMode") ~= nil
				local viaDecon = deconPos ~= nil and flatDistance(root.Position, deconPos) <= 14
				if not rescuing and not viaDecon then
					InstructorService.TriggerRule("INCIDENT_LEFT_NO_DECON", player)
				end
			end
		end
		inZone[player] = inside
		-- Na padlého se nečeká, po obnovení nastoupí s čistou výstrojí
		if player:GetAttribute("Down") == true then
			exposed[player] = nil
			inZone[player] = nil
		end
		if exposed[player] then
			left += 1
		end
	end
	model:SetAttribute("DeconLeft", left)
	setStep(model, "DeconDone", model:GetAttribute("DeconBuilt") == true and deconWater and rinsed > 0 and left == 0)
end

-- Stanoviště stojí těsně za hranicí zóny na návětrné straně, další kliknutí ho přesune
local function placeDecon(player: Player, target: Vector3)
	local model, center = site()
	local char = player.Character
	local root = char and char.PrimaryPart
	if not model or not char or not root or not char:FindFirstChild("Dekontaminace") or (root.Position - target).Magnitude > 18 then
		return
	end
	local cfg = Config.Incident
	local out = (target - center) * Vector3.new(1, 0, 1)
	local metres = out.Magnitude / Config.STUDS_PER_METER
	if metres < cfg.ZONE_RADIUS or metres > cfg.ZONE_RADIUS + cfg.DECON_BAND then
		InstructorService.Notify(player, "Dekontaminace", string.format("Stanoviště patří na hranici zóny, 15 až %d m od místa úniku. Tady je to %d m.", cfg.ZONE_RADIUS + cfg.DECON_BAND, math.floor(metres)))
		return
	end
	local active = model.Parent :: Instance
	local wind = active:GetAttribute("WindDirection")
	if typeof(wind) == "Vector3" and out.Unit:Dot(wind) > 0 then
		InstructorService.Notify(player, "Dekontaminace", "Tady fouká vítr od místa úniku. Postavte stanoviště na návětrné straně.")
		return
	end
	local old = model:FindFirstChild("DeconStation")
	if old then
		old:Destroy()
	end
	local ground = Ground.Snap(target)
	local station, basin = DeconBuilder.Build(model, CFrame.lookAt(ground, ground - out.Unit))
	HoseService.RefreshSockets()
	model:SetAttribute("DeconBuilt", true)
	InstructorService.LogEvent(string.format("%s postavil improvizované dekontaminační stanoviště na hranici zóny.", player.Name))
	local prompt = basin:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	prompt.PromptButtonHoldBegan:Connect(function()
		if hasDeconWater(model) then
			DeconBuilder.Spray(station, true)
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function()
		DeconBuilder.Spray(station, false)
	end)
	prompt.Triggered:Connect(function(who)
		if not exposed[who] then
			InstructorService.Notify(who, "Dekontaminace", "V zóně jste nebyli, oplach nepotřebujete.")
			return
		end
		if not hasDeconWater(model) then
			InstructorService.Notify(who, "Dekontaminace", "Dekontaminace nemá vodu. Připojte hadici C pod tlakem (spojka u čisté strany).")
			return
		end
		exposed[who] = nil
		rinsed += 1
		InstructorService.LogEvent(string.format("%s prošel oplachem na dekontaminačním stanovišti.", who.Name))
	end)
end

local function step(model: Model, center: Vector3, dt: number)
	local dist, upwind, rear = judgeCas(center)
	model:SetAttribute("CasDistance", math.floor(dist))
	-- Místo CAS se hodnotí, až vůz stojí se zařazeným P (i po dalším přejetí); za jízdy se mění jen vzdálenost
	local cas = Workspace:FindFirstChild("CAS")
	local placed = not Arrival.EnRoute() and cas ~= nil and cas:GetAttribute("Gear") == "P"
	local secured = cas ~= nil and cas:GetAttribute("ChocksPlaced") == true and cas:GetAttribute("HandbrakeSet") == true and cas:GetAttribute("BeaconsOn") == true
	model:SetAttribute("CasFar", placed and dist >= Config.Incident.CAS_DISTANCE)
	setStep(model, "DistanceDone", placed and secured and dist >= Config.Incident.CAS_DISTANCE)
	setStep(model, "UpwindDone", placed and upwind)
	setStep(model, "RearDone", placed and rear)

	local traffic = ReplicatedStorage:FindFirstChild("Traffic")
	local closed = 0
	for _, name in ipairs({ "ClosedPlus", "ClosedMinus" }) do
		if traffic and traffic:GetAttribute(name) == true then
			closed += 1
		end
	end
	model:SetAttribute("RoadClosed", closed)
	setStep(model, "RoadDone", closed == 2)
	stepZone(model, center)
	stepDriver(model)
	stepWind(model)
	stepDecon(model, center, dt)
	-- Hasební prostředky pro případ vznícení úniku čekají u hranice zóny (BŘ ML L.1)
	if model:GetAttribute("CoverDone") ~= true then
		local reach = (Config.Incident.ZONE_RADIUS + Config.Incident.DECON_BAND) * Config.STUDS_PER_METER
		setStep(model, "CoverDone", ExtinguisherService.StepCover(model, center, reach, NozzleServerService.IsChargedLineNear(center, reach)))
	end
end

-- Předurčenou jednotku přivolá velitel vysílačkou, vyjede za Config.Incident.UNIT_SEC
local function callUnit(): boolean
	local model, center = site()
	if not model or model:GetAttribute("UnitComing") == true then
		return false
	end
	model:SetAttribute("UnitComing", true)
	task.delay(Config.Incident.UNIT_SEC, function()
		if model:IsDescendantOf(Workspace) then
			unitArrives(model, center)
		end
	end)
	return true
end

-- Upozornění hned po zaparkování CAS (volá DriveService)
function IncidentService.CheckCas()
	local model, center = site()
	if not model then
		return
	end
	local dist, upwind = judgeCas(center)
	if dist < Config.Incident.CAS_DISTANCE then
		InstructorService.TriggerRule("INCIDENT_CAS_CLOSE")
	end
	if not upwind then
		InstructorService.TriggerRule("INCIDENT_CAS_DOWNWIND")
	end
end

local function bindPrompt(model: Model, name: string, onUsed: (Player, BasePart) -> boolean)
	local part = model:FindFirstChild(name)
	local prompt = part and part:FindFirstChildOfClass("ProximityPrompt")
	if prompt and part and part:IsA("BasePart") then
		prompt.Triggered:Connect(function(player)
			if prompt.Enabled and onUsed(player, part) then
				prompt.Enabled = false
			end
		end)
	end
end

-- Tři nezávislé úkoly ochrany okolí
local function aroundTask(model: Model, message: string)
	local count = ((model:GetAttribute("AroundCount") or 0) :: number) + 1
	model:SetAttribute("AroundCount", count)
	InstructorService.LogEvent(message)
	setStep(model, "AroundDone", count >= 3)
end

-- Napojí ovládání právě postaveného místa nehody (volá ScenarioService)
function IncidentService.Bind(model: Model)
	table.clear(logged)
	elapsed = 0
	windFrom = nil
	table.clear(exposed)
	table.clear(inZone)
	rinsed = 0

	bindPrompt(model, "Vytok", function(player, stream)
		local wedge = player.Character and player.Character:FindFirstChild("TesniciKlin")
		if not wedge then
			InstructorService.Notify(player, "Vybavení", "K provizornímu zastavení úniku vezměte těsnicí klín / bandáž (pravá roleta CAS).")
			return false
		end
		wedge:Destroy()
		stream.Transparency = 1
		setStep(model, "LeakStopped", true)
		return true
	end)

	bindPrompt(model, "HomeDoor", function(player)
		aroundTask(model, string.format("%s varoval obyvatele domu: zavřít okna, vypnout větrání a zůstat uvnitř.", player.Name))
		InstructorService.Notify(player, "Obyvatelé domu", "Obyvatelé zavírají okna, vypínají větrání a zůstávají uvnitř.")
		return true
	end)
	bindPrompt(model, "Battery", function(player)
		aroundTask(model, string.format("%s odpojil akumulátor vozidla.", player.Name))
		return true
	end)
	bindPrompt(model, "Drain", function(player, drain)
		local plug = player.Character and player.Character:FindFirstChild("Ucpavka")
		if not plug then
			InstructorService.Notify(player, "Vybavení", "K utěsnění vezměte do ruky rychloucpávku (pravá roleta CAS).")
			return false
		end
		plug:Destroy()
		drain.Size = Vector3.new(2, 0.16, 1.6)
		drain.CFrame *= CFrame.new(0, 0.1, 0)
		drain.Color = Color3.fromRGB(190, 40, 36)
		drain.Material = Enum.Material.Rubber
		aroundTask(model, string.format("%s utěsnil kanálovou vpusť.", player.Name))
		return true
	end)
	bindPrompt(model, "WindPole", function(player)
		if model:GetAttribute("WindShifted") == true then
			InstructorService.Notify(player, "Vítr", "Vítr se stočil. Závětrná strana je teď jinde, upravte podle ní pohyb družstva.")
			setStep(model, "WindDone", true)
			return true
		end
		InstructorService.Notify(player, "Vítr", "Rukáv ukazuje, kam vítr fouká. Zatím se směr nezměnil, sledujte ho dál.")
		return false
	end)
end

-- Otočí směr větru kolem svislé osy (kladný úhel na mapě od +X přes -Z k -X)
function IncidentService.TurnWind(from: Vector3, deg: number): Vector3
	local r = math.rad(deg)
	return Vector3.new(from.X * math.cos(r) + from.Z * math.sin(r), 0, from.Z * math.cos(r) - from.X * math.sin(r)).Unit
end

function IncidentService.Init()
	RadioService.SetHandler("Hazmat", { Model = "ScenarioIncident", Here = "UnitHere", Call = callUnit })
	Remotes.Get("PlaceEquipment").OnServerEvent:Connect(function(player, kind, cf)
		if kind == "Dekontaminace" and typeof(cf) == "CFrame" then
			placeDecon(player, cf.Position)
		end
	end)
	Remotes.Get("BinocularsSpot").OnServerEvent:Connect(function(player, target)
		local model = site()
		if not model or model:GetAttribute("IdentifyDone") == true then
			return
		end
		if typeof(target) == "Instance" and target.Name == "AdrPlate" and target:IsDescendantOf(model) then
			setStep(model, "IdentifyDone", true)
			InstructorService.Notify(player, "Rozpoznaná látka", "ADR 80 / UN 1789 — žíravá kapalina.")
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		exposed[player] = nil
		inZone[player] = nil
	end)

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < STEP then
			return
		end
		local stepDt = accum
		accum = 0.0
		local model, center = site()
		if model then
			if not Arrival.EnRoute() then
				elapsed += stepDt
			end
			step(model, center, stepDt)
		end
	end)
end

return IncidentService
