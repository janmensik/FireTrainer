--!strict
-- Provoz kolem místa zásahu (BŘ ML O.14, N.10). Server počítá jen polohu a rychlost aut,
-- modely podle toho posouvá každý klient sám (TrafficController).
-- Dráha "s" roste ve směru jízdy: s = Z * Dir. Jezdí se vpravo, pruh +X tedy vede k -Z.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arrival = require(Shared:WaitForChild("Arrival"))
local Config = require(Shared:WaitForChild("Config"))
local Cordon = require(Shared:WaitForChild("Cordon"))
local TrafoLine = require(Shared:WaitForChild("TrafoLine"))

local Core = script.Parent.Parent:WaitForChild("Core")
local CarBuilder = require(Core:WaitForChild("CarBuilder"))
local InstructorService = require(Core:WaitForChild("InstructorService"))

local TrafficService = {}

type Car = {
	State: Configuration,
	Dir: number,
	X: number,
	S: number,
	V: number,
	Waiting: number, -- jak dlouho ho blokuje překážka mimo uzavírku
	Clearing: boolean?, -- Policie ČR vykázala vůz pryč
	LastHit: { [Player]: number },
}
type Obstacle = { S: number, X0: number, X1: number }

local STEP = 0.1
local HALF_LENGTH = 6.3
local HALF_WIDTH = 2.75
local PAINTS = {
	Color3.fromRGB(196, 199, 204),
	Color3.fromRGB(150, 32, 36),
	Color3.fromRGB(38, 62, 108),
	Color3.fromRGB(42, 44, 49),
	Color3.fromRGB(222, 219, 208),
}

local cars: { Car } = {}
local folder: Folder
local nextSpawn: { [number]: number } = {}
local untilFirst: { [number]: number? } = {} -- za jak dlouho smí první auto dojet k místu zásahu, nil = už vyjelo
local closed: { [number]: boolean } = { [1] = false, [-1] = false }
local scenario: Instance? = nil
local carCounter = 0
local policeCleared = false

-- Policie ČR uzavře komunikaci dál od místa a vykáže stojící civilní auta pryč
function TrafficService.PoliceClear()
	policeCleared = true
	folder:SetAttribute("PoliceCleared", true)
	closed[1] = true
	closed[-1] = true
	folder:SetAttribute("ClosedPlus", true)
	folder:SetAttribute("ClosedMinus", true)
	for _, car in ipairs(cars) do
		car.Clearing = true
	end
end

-- Předlohy aut: všechny díly přivařené k neviditelné karoserii, klient pak hýbe jediným dílem
local function buildTemplates()
	local store = Instance.new("Folder")
	store.Name = "TrafficCars"
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local skodaTemplate = assets and assets:FindFirstChild("SkodaOctaviaIntact")
	local BODY_PAINT_TEX = "rbxassetid://15102144520"
	for i, paint in ipairs(PAINTS) do
		local model = Instance.new("Model")
		model.Name = "Auto" .. i
		if skodaTemplate and skodaTemplate:IsA("Model") then
			local body = Instance.new("Part")
			body.Name = "CarBody"
			body.Size = Vector3.new(5.7, 2.4, 13.8)
			body.CFrame = CFrame.new(0, 1.8, 0)
			body.Transparency = 1
			body.Anchored = true
			body.CanCollide = false
			body.CanQuery = false
			body.Parent = model
			model.PrimaryPart = body
			local cloned = skodaTemplate:Clone()
			for _, d in ipairs(cloned:GetDescendants()) do
				if d:IsA("MeshPart") then
					d.CanCollide = false
					d.CanQuery = false
					if d.TextureID == BODY_PAINT_TEX then
						d.TextureID = ""
						d.Color = paint
						d.Reflectance = 0.08
						d.Material = Enum.Material.SmoothPlastic
					end
					d.Parent = model
					local weld = Instance.new("Weld")
					weld.Part0 = body
					weld.Part1 = d
					weld.C0 = body.CFrame:ToObjectSpace(d.CFrame)
					weld.Parent = d
					d.Anchored = false
					d.Massless = true
				end
			end
			cloned:Destroy()
		else
			local body = CarBuilder.Build(model, CFrame.new(), paint, "ICE")
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") then
					d.CanCollide = false
					d.CanQuery = false
					if d.Name == "Ohorelina" then
						d.Transparency = 1 -- projíždějící auto neshořelo
					elseif d.Name == "Hood" then
						d.Color = paint
					end
					if d ~= body then
						local weld = Instance.new("Weld")
						weld.Part0 = body
						weld.Part1 = d
						weld.C0 = body.CFrame:ToObjectSpace(d.CFrame)
						weld.Parent = d
						d.Anchored = false
						d.Massless = true
					end
				end
			end
		end
		model.Parent = store
	end
	store.Parent = ReplicatedStorage
end

local function laneX(dir: number): number?
	if not scenario then
		return nil
	end
	if dir == 1 then
		return -Config.Traffic.LANE_X
	end
	if scenario:FindFirstChild("ScenarioIncident") then
		return Config.Traffic.LANE_X -- havarované auto pruh blokuje, viz obstaclesFor
	end
	if scenario:FindFirstChild("ScenarioGarage") then
		return Config.Traffic.LANE_X_GARAGE
	end
	local car = scenario:FindFirstChild("ScenarioCar")
	if car and car:FindFirstChild("ChargingPost") then
		return nil -- nabíjecí stání zabírá celý pravý pruh
	end
	return Config.Traffic.LANE_X
end

local function casObstacle(cas: Model, dir: number): Obstacle?
	local chassis = cas.PrimaryPart
	if not chassis then
		return nil
	end
	local o: Obstacle = { S = math.huge, X0 = math.huge, X1 = -math.huge }
	for _, c in ipairs({ Vector3.new(-3.5, 0, -10.8), Vector3.new(3.5, 0, -10.8), Vector3.new(-3.5, 0, 10.8), Vector3.new(3.5, 0, 10.8) }) do
		local p = chassis.CFrame:PointToWorldSpace(c)
		o.S = math.min(o.S, p.Z * dir)
		o.X0 = math.min(o.X0, p.X)
		o.X1 = math.max(o.X1, p.X)
	end
	return o
end

-- Kde ve směru jízdy začíná místo zásahu
local function sceneStart(dir: number, cas: Obstacle?): number
	local start = -18 * dir - 5
	local car = scenario and scenario:FindFirstChild("ScenarioCar")
	if car and car:IsA("Model") and car.PrimaryPart then
		start = car.PrimaryPart.Position.Z * dir - HALF_LENGTH
	end
	local crash = scenario and scenario:FindFirstChild("ScenarioCrash")
	local crashCar = crash and crash:FindFirstChild("CrashCar")
	if crashCar and crashCar:IsA("Model") and crashCar.PrimaryPart then
		start = crashCar.PrimaryPart.Position.Z * dir - HALF_LENGTH
	end
	local incident = scenario and scenario:FindFirstChild("ScenarioIncident")
	if incident and incident:IsA("Model") and incident.PrimaryPart then
		-- CAS tu stojí daleko od nehody. Uzavírka platí kdekoli před nebezpečnou zónou, i mezi zónou a CAS.
		return incident.PrimaryPart.Position.Z * dir - Config.Incident.ZONE_RADIUS * Config.STUDS_PER_METER
	end
	local trafo = TrafoLine.Scenario()
	if trafo then
		return TrafoLine.ZoneStart(trafo, dir) -- uzavírka platí kdekoli před zónou 30 m
	end
	local house = scenario and scenario:FindFirstChild("ScenarioHouse")
	local front = house and house:FindFirstChild("FireFront")
	if front and front:IsA("BasePart") then
		start = front.Position.Z * dir - 17 -- celá šířka průčelí
	end
	if cas and cas.X0 < 15 and cas.X1 > -15 then
		start = math.min(start, cas.S)
	end
	return start
end

-- Čára, před kterou auta zastaví, nebo nil, když směr není uzavřený
local function closureLine(dir: number, lane: number, start: number): number?
	local count, line = 0, math.huge
	for _, marker in ipairs(CollectionService:GetTagged("SafetyPerimeter")) do
		if marker:IsA("Model") and marker.PrimaryPart and marker:IsDescendantOf(Workspace) then
			local p = marker.PrimaryPart.Position
			local s = p.Z * dir
			if p.X * lane > 0 and math.abs(p.X) < 15 and s < start - Config.Traffic.MARKER_MIN_AHEAD then
				count += 1
				line = math.min(line, s)
			end
		end
	end
	return if count >= Config.Traffic.CLOSE_MARKERS then line else nil
end

local function inLane(o: Obstacle, x: number): boolean
	return o.X0 < x + HALF_WIDTH + 0.6 and o.X1 > x - HALF_WIDTH - 0.6
end

-- Část pásky, která vede přes jízdní pruh
local function tapeObstacle(a: Vector3, b: Vector3, dir: number, lane: number): Obstacle?
	local x0, x1 = lane - HALF_WIDTH - 0.6, lane + HALF_WIDTH + 0.6
	if math.max(a.X, b.X) < x0 or math.min(a.X, b.X) > x1 then
		return nil
	end
	local function zAt(x: number): number
		return if math.abs(b.X - a.X) < 0.01 then a.Z else a.Z + (b.Z - a.Z) * math.clamp((x - a.X) / (b.X - a.X), 0, 1)
	end
	local s = math.min(zAt(x0) * dir, zAt(x1) * dir)
	if math.abs(b.X - a.X) < 0.01 then
		s = math.min(a.Z * dir, b.Z * dir)
	end
	return { S = s, X0 = math.min(a.X, b.X), X1 = math.max(a.X, b.X) }
end

-- Tělo hasiče, který stojí na zemi; posádku v kabině CAS auta neohrožují
local function onFoot(player: Player): BasePart?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return if char and hum and not hum.SeatPart then char.PrimaryPart else nil
end

local function obstaclesFor(dir: number, lane: number, cas: Obstacle?): { Obstacle }
	local list: { Obstacle } = {}
	local function add(p: Vector3, half: number)
		table.insert(list, { S = p.Z * dir - half, X0 = p.X - half, X1 = p.X + half })
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local root = onFoot(player)
		if root then
			add(root.Position, 1)
		end
	end
	if scenario then
		local incident = scenario:FindFirstChild("ScenarioIncident")
		if incident and incident:IsA("Model") and incident.PrimaryPart then
			local p = incident.PrimaryPart.Position
			-- Nákladní auto i s nákladem vypadlým za ním
			table.insert(list, { S = p.Z * dir - 18, X0 = p.X - 6, X1 = p.X + 6 })
		end
		-- Spadlý vodič na vozovce řidič vidí a zastaví před ním
		local trafo = TrafoLine.Scenario()
		local spans: { Cordon.Span } = if trafo then TrafoLine.Spans(trafo) else {}
		for _, span in ipairs(spans) do
			table.insert(list, {
				S = math.min(span.A.Z * dir, span.B.Z * dir),
				X0 = math.min(span.A.X, span.B.X),
				X1 = math.max(span.A.X, span.B.X),
			})
		end
		local unit = scenario:FindFirstChild("SpecialUnit", true)
		local truck = if unit and unit:IsA("Model") then casObstacle(unit, dir) else nil
		if truck then
			table.insert(list, truck)
		end
		for _, m in ipairs(scenario:GetChildren()) do
			if (m.Name == "PlacedDistributor" or m.Name == "PlacedPPV") and m:IsA("Model") and m.PrimaryPart then
				add(m.PrimaryPart.Position, 1.2)
			elseif m.Name == "DeployedTape" then
				local a, b = m:GetAttribute("From"), m:GetAttribute("To")
				local tape = if typeof(a) == "Vector3" and typeof(b) == "Vector3" then tapeObstacle(a, b, dir, lane) else nil
				if tape then
					table.insert(list, tape)
				end
			end
		end
	end
	-- Kužel nebo sloupek v pruhu řidič nepřejede, ani když směr ještě není uzavřený
	for _, marker in ipairs(CollectionService:GetTagged("SafetyPerimeter")) do
		if marker:IsA("Model") and marker.PrimaryPart and marker:IsDescendantOf(Workspace) then
			add(marker.PrimaryPart.Position, 0.7)
		end
	end
	if cas then
		table.insert(list, cas)
	end
	return list
end

-- Dráha, na které auta daného směru přijíždějí a mizí; k +Z je silnice delší kvůli příjezdu CAS
local function roadSpan(dir: number): (number, number)
	local far, near = Config.Road.FAR_END, Config.Road.NEAR_END
	return if dir == 1 then -near else -far, if dir == 1 then far else near
end

local function removeCar(i: number)
	cars[i].State:Destroy()
	table.remove(cars, i)
end

local function spawnCar(dir: number, lane: number, speed: number)
	carCounter += 1
	local state = Instance.new("Configuration")
	state.Name = "Auto_" .. carCounter
	state:SetAttribute("Dir", dir)
	state:SetAttribute("X", lane)
	state:SetAttribute("V", speed)
	state:SetAttribute("Braking", false)
	state:SetAttribute("Horn", 0)
	state:SetAttribute("Skid", 0)
	state:SetAttribute("Model", "Auto" .. math.random(1, #PAINTS))
	local s = (roadSpan(dir))
	state:SetAttribute("Z", s * dir)
	state.Parent = folder
	table.insert(cars, { State = state, Dir = dir, X = lane, S = s, V = speed, Waiting = 0, LastHit = {} })
end

local function bump(state: Configuration, name: string)
	state:SetAttribute(name, (state:GetAttribute(name) :: number) + 1)
end

local function hitPlayers(car: Car)
	if car.V < 5 then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local root = onFoot(player)
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 and math.abs(root.Position.X - car.X) < HALF_WIDTH + 0.7 and root.Position.Y < 7 then
			local ds = root.Position.Z * car.Dir - car.S
			if math.abs(ds) < HALF_LENGTH + 0.8 and os.clock() - (car.LastHit[player] or 0) > 2 then
				car.LastHit[player] = os.clock()
				hum:TakeDamage(car.V * Config.Traffic.HIT_DAMAGE)
				-- Odhození ke krajnici, ať hasič nezůstane pod autem
				root.CFrame += Vector3.new(math.sign(car.X) * (14.5 - math.abs(root.Position.X)), 0.5, 0)
				InstructorService.TriggerRule("TRAFFIC_HIT", player)
				bump(car.State, "Skid")
				car.V *= 0.4
			end
		end
	end
end

-- Kužel postavený těsně před jedoucí auto už řidič nestihne: auto ho odmrští ke krajnici, sloupek i s páskou spadne
local function knockMarkers(car: Car)
	if car.V < 5 then
		return
	end
	for _, marker in ipairs(CollectionService:GetTagged("SafetyPerimeter")) do
		local base = marker:IsA("Model") and marker:IsDescendantOf(Workspace) and marker.PrimaryPart
		if base and marker:IsA("Model") then
			local p = base.Position
			if math.abs(p.X - car.X) < HALF_WIDTH + 0.5 and math.abs(p.Z * car.Dir - car.S) < HALF_LENGTH then
				CollectionService:RemoveTag(marker, "SafetyPerimeter")
				if marker.Name == "DeployedCone" then
					marker:PivotTo(CFrame.new(math.sign(car.X) * 16, 0.6, p.Z + 5 * car.Dir) * CFrame.Angles(0, math.random() * 6, math.rad(90)))
				else
					marker:Destroy()
				end
				InstructorService.LogEvent("Auto srazilo kužel nebo sloupek postavený těsně před ním. Uzavírku stavte s předstihem.")
			end
		end
	end
end

-- První auto vyjede tak, aby k místu zásahu (nebo k CAS stojící před ním) dojelo až po odkladu od zaparkování CAS
local function holdFirstCar(dir: number, start: number, cas: Obstacle?, cruise: number): boolean
	local left = untilFirst[dir]
	if not left then
		return false
	end
	if Arrival.EnRoute() then
		return true
	end
	left -= STEP
	untilFirst[dir] = left
	local goal = if cas and cas.X0 < 15 and cas.X1 > -15 then math.min(start, cas.S) else start
	if left > (goal - (roadSpan(dir))) / cruise then
		return true
	end
	untilFirst[dir] = nil
	nextSpawn[dir] = 0
	return false
end

local function stepDirection(dir: number, cas: Obstacle?, beacons: boolean)
	local cfg = Config.Traffic
	local lane = laneX(dir)
	if not lane then
		return
	end
	local start = sceneStart(dir, cas)
	local line = closureLine(dir, lane, start)
	if (line ~= nil) ~= closed[dir] then
		closed[dir] = line ~= nil
		folder:SetAttribute(if dir == 1 then "ClosedPlus" else "ClosedMinus", closed[dir])
		InstructorService.LogEvent(
			if line then "Jeden směr komunikace je uzavřen, auta zastaví před kužely nebo páskou." else "Jeden směr komunikace je znovu průjezdný."
		)
	end
	-- U trafostanice stejně neprojedou: počkají už za CAS, aby se nemačkala mezi ni a krajnici
	if cas and TrafoLine.Scenario() and (cas.X0 + cas.X1) * lane > 0 then
		cas = { S = cas.S, X0 = math.min(cas.X0, lane), X1 = math.max(cas.X1, lane) }
		if line then
			line = math.min(line, cas.S)
		end
	end
	-- U dopravní nehody stačí přehradit pravý pruh (+X) pomocí CAS
	if cas and scenario and scenario:FindFirstChild("ScenarioCrash") and lane > 0 and cas.X1 > 0 then
		cas = { S = cas.S, X0 = math.min(cas.X0, lane), X1 = math.max(cas.X1, lane) }
	end
	local obstacles = obstaclesFor(dir, lane, cas)
	local cruise = if beacons then cfg.SPEED_BEACONS else cfg.SPEED
	local sight = if beacons then cfg.SIGHT * 2 else cfg.SIGHT

	local count, lastS = 0, math.huge
	for _, car in ipairs(cars) do
		if car.Dir == dir then
			if car.Clearing then
				-- Vykázaná auta couvají zpět pryč z prostoru a na kraji silnice zmizí
				car.V = math.max(-22, car.V - cfg.BRAKE * STEP)
				car.S += car.V * STEP
				car.State:SetAttribute("Z", car.S * dir)
				car.State:SetAttribute("V", math.abs(car.V))
				car.State:SetAttribute("Braking", false)
				continue
			end
			count += 1
			lastS = math.min(lastS, car.S)
			-- Nejbližší místo, kde musí auto stát
			local stopS = math.huge
			local blocked = false
			local reach = car.V * car.V / (2 * cfg.BRAKE)
			if line then
				local stop = line - cfg.GAP - HALF_LENGTH
				if stop - car.S > reach - 3 then
					stopS = stop
				end
			end
			for _, other in ipairs(cars) do
				if other ~= car and other.Dir == dir and other.S > car.S then
					stopS = math.min(stopS, other.S - 2 * HALF_LENGTH - 4)
				end
			end
			for _, o in ipairs(obstacles) do
				local ahead = o.S - (car.S + HALF_LENGTH)
				if ahead > -1 and ahead < sight and inLane(o, car.X) then
					local stop = o.S - HALF_LENGTH - cfg.GAP * 0.6
					if stop < stopS then
						stopS = stop
						blocked = true
					end
				end
			end

			local wanted = math.min(cruise, math.sqrt(2 * cfg.BRAKE * 0.6 * math.max(0, stopS - car.S)))
			if stopS - car.S < 0.4 then
				wanted = 0
			end
			local before = car.V
			if wanted < car.V then
				car.V = math.max(wanted, car.V - cfg.BRAKE * STEP)
			else
				car.V = math.min(wanted, car.V + cfg.ACCEL * STEP)
			end
			car.S += car.V * STEP

			-- Řidič, kterému něco stojí v cestě, po chvíli zatroubí
			car.Waiting = if blocked and car.V < 1 then car.Waiting + STEP else 0
			if car.Waiting > 3 then
				car.Waiting = -12
				bump(car.State, "Horn")
			end
			if blocked and before > 22 and wanted < before - 12 and car.State:GetAttribute("Braking") ~= true then
				bump(car.State, "Skid")
			end
			hitPlayers(car)
			knockMarkers(car)

			-- Varování: hasič na vozovce, auto přijíždí a směr není uzavřený
			if not line and car.V > 6 then
				local isCrash = scenario ~= nil and scenario:FindFirstChild("ScenarioCrash") ~= nil
				for _, player in ipairs(Players:GetPlayers()) do
					local root = onFoot(player)
					if root and math.abs(root.Position.X) < 13.8 and (not isCrash or root.Position.X * lane > -1.5) then
						local ds = root.Position.Z * dir - car.S
						if ds > 0 and ds < 75 then
							InstructorService.TriggerRule("NO_PERIMETER_CONES", player)
						end
					end
				end
			end

			car.State:SetAttribute("Z", car.S * dir)
			car.State:SetAttribute("V", car.V)
			car.State:SetAttribute("Braking", car.V < before - 0.3 or car.V < 0.2)
		end
	end

	if policeCleared or holdFirstCar(dir, start, cas, cruise) then
		return
	end
	nextSpawn[dir] -= STEP
	if nextSpawn[dir] <= 0 then
		nextSpawn[dir] = cfg.INTERVAL_MIN + math.random() * (cfg.INTERVAL_MAX - cfg.INTERVAL_MIN)
		if count < cfg.MAX_PER_DIRECTION and lastS > (roadSpan(dir)) + 45 then
			spawnCar(dir, lane, cruise)
		end
	end
end

local function clear()
	for i = #cars, 1, -1 do
		removeCar(i)
	end
	for _, dir in ipairs({ 1, -1 }) do
		closed[dir] = false
		nextSpawn[dir] = 0
		untilFirst[dir] = Config.Traffic.FIRST_CAR_SEC + (if dir == 1 then 0 else 5)
	end
	folder:SetAttribute("ClosedPlus", false)
	folder:SetAttribute("ClosedMinus", false)
	policeCleared = false
	folder:SetAttribute("PoliceCleared", false)
end

function TrafficService.Init()
	folder = Instance.new("Folder")
	folder.Name = "Traffic"
	folder:SetAttribute("Enabled", true)
	folder.Parent = ReplicatedStorage
	buildTemplates()
	clear()

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum = math.min(accum + dt, 0.5)
		while accum >= STEP do
			accum -= STEP
			local active = Workspace:FindFirstChild("ActiveScenario")
			if active ~= scenario then
				scenario = active
				clear()
			end
			if folder:GetAttribute("Enabled") ~= true then
				if #cars > 0 then
					clear()
				end
				continue
			end
			local cas = Workspace:FindFirstChild("CAS")
			local isCas = cas ~= nil and cas:IsA("Model")
			-- Řidiče upozorní majáky i samotná sváděcí rampa
			local warned = isCas
				and ((cas :: Model):GetAttribute("BeaconsOn") == true or ((cas :: Model):GetAttribute("AlleyMode") or "Off") ~= "Off")
			for _, dir in ipairs({ 1, -1 }) do
				stepDirection(dir, if isCas then casObstacle(cas :: Model, dir) else nil, warned)
			end
			for i = #cars, 1, -1 do
				local _, finish = roadSpan(cars[i].Dir)
				if cars[i].S > finish then
					removeCar(i)
				end
			end
		end
	end)
end

return TrafficService
