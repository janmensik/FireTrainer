--!strict
-- Kompartmentální simulace požáru, teplot, kouře a termálního návratu (EV/LPG)

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Arrival = require(Shared:WaitForChild("Arrival"))
local Types = require(Shared:WaitForChild("Types"))
local Zones = require(Shared:WaitForChild("Zones"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))

local FireService = {}

local lastShock: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any
local lastHosing: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any

-- Hasí hráč právě teď hořící ohnisko? (HazardService podle toho kontroluje IDP)
function FireService.IsFighting(player: Player): boolean
	local at = lastHosing[player]
	return at ~= nil and os.clock() - at < 0.6
end

-- Dokud pro osobu v domě nikdo nejde, má záchrana přednost před hašením (BŘ ML O.7)
local function checkRescueFirst(house: Instance, shooter: Player?)
	local victim = house:FindFirstChild("Victim")
	if not victim or victim:GetAttribute("OutOfDanger") == true or victim:FindFirstChild("CarryWeld") then
		return
	end
	for _, zone in ipairs(house:GetChildren()) do
		if zone:IsA("BasePart") and CollectionService:HasTag(zone, "CompartmentZone") then
			for _, other in ipairs(Players:GetPlayers()) do
				local root = other ~= shooter and other.Character and other.Character.PrimaryPart
				if root and Zones.Contains(zone, root.Position) then
					return -- kolega je uvnitř, proud ho kryje
				end
			end
		end
	end
	InstructorService.TriggerRule("HOUSE_RESCUE_FIRST", shooter)
end

-- Díly, na které právě dopadá voda. Klient podle WaterLpm a WaterPattern kreslí páru a sražený plamen
local hits: { [BasePart]: { At: number, Lpm: number } } = {}
local HIT_HOLD_SEC = 0.35

local function markHit(part: BasePart, pattern: Types.NozzlePattern, flowLpm: number)
	local now = os.clock()
	local hit = hits[part]
	-- Při zásahu více proudy platí ten nejsilnější
	if not hit or flowLpm >= hit.Lpm then
		hits[part] = { At = now, Lpm = flowLpm }
		part:SetAttribute("WaterLpm", math.round(flowLpm / 10) * 10)
		part:SetAttribute("WaterPattern", pattern)
	elseif now - hit.At > HIT_HOLD_SEC then
		hits[part] = nil
	end
end

local function clearOldHits()
	local now = os.clock()
	for part, hit in pairs(hits) do
		if now - hit.At > HIT_HOLD_SEC then
			hits[part] = nil
			part:SetAttribute("WaterLpm", 0)
		end
	end
end

-- Ohniska sražená hasicím přístrojem: plamen nemají, ale žhnou a po uplynutí času se znovu rozhoří.
-- Atribut Glowing čtou přehledy kroků, takové ohnisko ještě není uhašené
-- Tabulka drží ohniska pevně: ze slabé by je úklid paměti smazal dřív, než se rozhoří. Zrušená ohniska maže Init
local glowing: { [BasePart]: number } = {}

local function setGlow(part: BasePart, seconds: number?)
	glowing[part] = seconds
	part:SetAttribute("Glowing", if seconds then true else nil)
end

-- Hoří ohnisko, nebo pod sraženým plamenem ještě žhne?
function FireService.IsBurning(node: Instance): boolean
	return node:GetAttribute("Active") == true or node:GetAttribute("Glowing") == true
end

-- Velikost plamene kreslí klient (FireEffectsController)
local function setFireVisuals(part: BasePart, active: boolean, heat: number)
	local fire = part:FindFirstChildOfClass("Fire")
	if fire then
		fire.Enabled = active
	end
	local smoke = part:FindFirstChildOfClass("Smoke")
	if smoke then
		smoke.Enabled = active or heat > 110
	end
	local light = part:FindFirstChildOfClass("PointLight")
	if light then
		light.Enabled = active
	end
end

-- Úraz proudem přes vodu. Proud může v jednom kroku zasáhnout víc ohnisek, šok se počítá jen jednou
local function shock(shooter: Player, rule: string, damage: number, dt: number)
	InstructorService.TriggerRule(rule, shooter)
	local now = os.clock()
	local last: number = lastShock[shooter] or 0
	local first = now - last > dt * 0.5
	local hum = shooter.Character and shooter.Character:FindFirstChildOfClass("Humanoid")
	if hum and first then
		lastShock[shooter] = now
		hum:TakeDamage(damage * dt)
	end
end

-- Aplikace vody z proudnice na konkrétní zasažený objekt (voláno z NozzleServerService).
-- shooter je nil u proudnice, která leží na zemi: nikoho pak nemůže zranit proud ani odražený plamen
function FireService.ApplyWaterToPart(
	hitPart: BasePart,
	pattern: Types.NozzlePattern,
	flowLpm: number,
	dt: number,
	shooter: Player?
)
	local coolCfg = Config.Fire.COOLING[pattern]
	if not coolCfg or flowLpm <= 0 then
		return
	end
	local flowScale = flowLpm / Config.Water.DEFAULT_FLOW
	if hitPart:GetAttribute("SurfaceTemp") ~= nil or CollectionService:HasTag(hitPart, "CompartmentZone") or CollectionService:HasTag(hitPart, "AmmoniaCloud") or CollectionService:HasTag(hitPart, "ChlorineCloud") then
		markHit(hitPart, pattern, flowLpm)
	end

	-- Nádrž LPG má velkou tepelnou setrvačnost, chladne pomaleji než plech
	if CollectionService:HasTag(hitPart, "LpgValve") then
		local temp = (hitPart:GetAttribute("SurfaceTemp") or Config.Fire.TEMP_AMBIENT) :: number
		local rate = Config.Lpg.WATER_COOLING[pattern] * flowScale
		hitPart:SetAttribute("SurfaceTemp", math.max(Config.Fire.TEMP_AMBIENT, temp - rate * dt))
		return
	end

	-- 1. Chlazení překážky / povrchu (kapota, dveře, vrata)
	local surfTemp = hitPart:GetAttribute("SurfaceTemp")
	if typeof(surfTemp) == "number" then
		local nextSurf = math.max(Config.Fire.TEMP_AMBIENT, surfTemp - coolCfg.HeatReduction * flowScale * dt)
		hitPart:SetAttribute("SurfaceTemp", nextSurf)
	end

	-- 2. Chlazení kompartmentu (stropní kouřová vrstva v garáži)
	if CollectionService:HasTag(hitPart, "CompartmentZone") then
		local gasTemp = (hitPart:GetAttribute("CeilingGasTemp") or Config.Fire.TEMP_AMBIENT) :: number
		if pattern == Config.NozzlePatterns.COMPACT and gasTemp > 300 then
			-- Dlouhý kompaktní proud do horké stropní vrstvy vyvolá opaření parou
			InstructorService.TriggerRule("STEAM_SCALD", shooter)
		end
		local nextGas = math.max(Config.Fire.TEMP_AMBIENT, gasTemp - coolCfg.GasCooling * flowScale * dt)
		hitPart:SetAttribute("CeilingGasTemp", nextGas)
		return
	end

	-- 2b. Chlazení tlakové láhve acetylenu (BŘ ML P.33)
	if CollectionService:HasTag(hitPart, "AcetyleneBottle") then
		local temp = (hitPart:GetAttribute("SurfaceTemp") or Config.Fire.TEMP_AMBIENT) :: number
		local nextTemp = math.max(Config.Fire.TEMP_AMBIENT, temp - 14.0 * flowScale * dt)
		hitPart:SetAttribute("SurfaceTemp", nextTemp)
		return
	end

	-- 2c. Srážení par amoniaku vodní mlhou / clonou (BŘ ML L.15)
	if CollectionService:HasTag(hitPart, "AmmoniaCloud") then
		if pattern == Config.NozzlePatterns.FOG or pattern == Config.NozzlePatterns.SHIELD then
			local conc = (hitPart:GetAttribute("Concentration") or 0) :: number
			hitPart:SetAttribute("Concentration", math.max(0, conc - 28.0 * flowScale * dt))
		end
		local factory = hitPart:FindFirstAncestor("ScenarioFactory")
		if factory and factory:GetAttribute("DrainsDone") ~= true then
			InstructorService.TriggerRule("AMMONIA_DRAIN_POLLUTION", shooter)
		end
		return
	end

	-- 2d. Louže zkapalněného chloru reaguje s vodou — zrychluje odpařování (BŘ ML L.16 odst. 10c)
	if CollectionService:HasTag(hitPart, "ChlorinePool") then
		InstructorService.TriggerRule("CHLORINE_WATER_POOL", shooter)
		local factory = hitPart:FindFirstAncestor("ScenarioFactory")
		local cloud = factory and factory:FindFirstChild("ChlorineCloud")
		if cloud then
			local conc = (cloud:GetAttribute("Concentration") or 0) :: number
			cloud:SetAttribute("Concentration", math.min(100, conc + 25.0 * dt))
		end
		return
	end

	-- 2e. Ředění mraku plynného chloru vodní mlhou / clonou (BŘ ML L.16 odst. 9b)
	if CollectionService:HasTag(hitPart, "ChlorineCloud") then
		if pattern == Config.NozzlePatterns.FOG or pattern == Config.NozzlePatterns.SHIELD then
			local conc = (hitPart:GetAttribute("Concentration") or 0) :: number
			hitPart:SetAttribute("Concentration", math.max(0, conc - 24.0 * flowScale * dt))
		end
		local factory = hitPart:FindFirstAncestor("ScenarioFactory")
		if factory and factory:GetAttribute("DrainsDone") ~= true then
			InstructorService.TriggerRule("CHLORINE_DRAIN_POLLUTION", shooter)
		end
		return
	end

	-- 3. Přímý zásah ohniska FireNode
	if not CollectionService:HasTag(hitPart, "FireNode") then
		return
	end

	local heat = (hitPart:GetAttribute("Heat") or Config.Fire.TEMP_AMBIENT) :: number
	local fuel = (hitPart:GetAttribute("Fuel") or 0) :: number
	local fuelClass = (hitPart:GetAttribute("FuelClass") or "Solid") :: Types.FuelClass

	if shooter and FireService.IsBurning(hitPart) then
		lastHosing[shooter] = os.clock()
	end

	-- Trafostanice pod vysokým napětím: voda vede proud v každém tvaru proudu (BŘ ML N.14, P.25)
	local trafo = hitPart:FindFirstAncestor("ScenarioTrafo")
	if trafo and trafo:GetAttribute("PowerOn") == true and shooter then
		shock(shooter, "TRAFO_WATER_LIVE", Config.Trafo.WATER_DAMAGE, dt)
	end

	-- Speciální nebezpečí: požár hořlavých prachů + kompaktní proud = výbuch prachovzdušné směsi (BŘ ML P.34)
	if hitPart:GetAttribute("IsDust") == true and pattern == Config.NozzlePatterns.COMPACT then
		InstructorService.TriggerRule("DUST_EXPLOSION_STREAM", shooter)
		hitPart:SetAttribute("Heat", math.min(900, heat + 140 * dt))
		local exp = Instance.new("Explosion")
		exp.Position = hitPart.Position
		exp.BlastRadius = 10
		exp.BlastPressure = 0
		exp.DestroyJointRadiusPercent = 0
		exp.ExplosionType = Enum.ExplosionType.NoCraters
		exp.Parent = Workspace
		if shooter and shooter.Character then
			local hum = shooter.Character:FindFirstChildOfClass("Humanoid")
			if hum then
				hum:TakeDamage(18 * dt)
			end
		end
		return
	end

	-- Speciální nebezpečí: vzkypění horkého kapalného paliva kompaktním proudem
	if fuelClass == "Liquid" and pattern == Config.NozzlePatterns.COMPACT and heat > Config.Fire.TEMP_BOIL_EXPLOSION then
		InstructorService.TriggerRule("LIQUID_BOILOVER", shooter)
		hitPart:SetAttribute("Heat", math.min(900, heat + 120 * dt))
		local exp = Instance.new("Explosion")
		exp.Position = hitPart.Position
		exp.BlastRadius = 5
		exp.BlastPressure = 0
		exp.DestroyJointRadiusPercent = 0 -- jinak výbuch rovnou zabije každého v dosahu
		exp.Parent = Workspace
		local hum = shooter and shooter.Character and shooter.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			hum:TakeDamage(30 * dt)
		end
		return
	end

	-- Pod napětím: elektromobil na nabíječce nebo dům se zapnutou elektřinou
	local shockRule: string? = nil
	local shockDamage = 0.0
	local car = hitPart:FindFirstAncestor("ScenarioCar")
	if car and car:GetAttribute("DriveType") == "EV" and car:GetAttribute("EvPluggedIn") == true and car:GetAttribute("EvChargerOn") == true then
		shockRule, shockDamage = "EV_CHARGING_SHOCK", Config.Ev.SHOCK_DAMAGE
	end
	local house = hitPart:FindFirstAncestor("ScenarioHouse")
	if house and hitPart:GetAttribute("Active") == true then
		checkRescueFirst(house, shooter)
	end
	if house and house:GetAttribute("PowerOn") == true then
		shockRule, shockDamage = "HOUSE_POWER_SHOCK", Config.House.SHOCK_DAMAGE
	end
	if house and hitPart:GetAttribute("IsFve") == true and house:GetAttribute("FvePanelsLive") == true and shooter then
		local root = shooter.Character and shooter.Character.PrimaryPart
		local dist = if root then (root.Position - hitPart.Position).Magnitude else 0
		if pattern == Config.NozzlePatterns.COMPACT or dist < Config.House.FVE_SAFE_DIST then
			shockRule, shockDamage = "HOUSE_FVE_SHOCK", Config.House.SHOCK_DAMAGE
		end
	end
	if shockRule and shooter then
		shock(shooter, shockRule, shockDamage, dt)
	end

	local nextHeat = math.max(Config.Fire.TEMP_AMBIENT, heat - coolCfg.HeatReduction * flowScale * dt)
	local nextFuel = math.max(0.0, fuel - coolCfg.FuelReduction * flowScale * dt)

	-- Trakční baterie nemá palivo, které by voda odebrala: rozhoduje jen ochlazení pod bezpečnou teplotu
	if fuelClass == "BatteryHV" then
		nextFuel = fuel
		if pattern ~= Config.NozzlePatterns.SHIELD then
			nextHeat = math.max(Config.Fire.TEMP_AMBIENT, heat - 36.0 * flowScale * dt)
		end
	end

	-- Hořící únik plynu: mlha ani clona ho nezhasí, silný kompaktní proud plamen srazí,
	-- plyn ale uniká dál (výbušnou směs řeší GasTankService)
	-- Nehořící únik voda nezapálí, proto se to týká jen hořícího plynu.
	if fuelClass == "GasLeak" and hitPart:GetAttribute("Leaking") == true and hitPart:GetAttribute("Active") == true then
		nextFuel = fuel
		nextHeat = if pattern == Config.NozzlePatterns.COMPACT
			then math.max(Config.Fire.TEMP_AMBIENT, heat - 110.0 * flowScale * dt)
			else math.max(320.0, nextHeat)
	end

	hitPart:SetAttribute("Heat", nextHeat)
	hitPart:SetAttribute("SurfaceTemp", nextHeat)
	hitPart:SetAttribute("Fuel", nextFuel)

	local isActive = nextHeat > Config.Fire.TEMP_IGNITION and nextFuel > 2.0
	hitPart:SetAttribute("Active", isActive)
	setFireVisuals(hitPart, isActive, nextHeat)
	if glowing[hitPart] and (nextHeat <= Config.Extinguisher.GLOW_SAFE or nextFuel <= 2.0) then
		setGlow(hitPart, nil) -- dohašeno vodou
	end
end

-- Zásah ohniska hasicím přístrojem (volá ExtinguisherService). Hasivo sráží plamen, ale nechladí,
-- nevede proud a na plochu kolem ohniska nemá účinek
function FireService.ApplyAgentToPart(node: BasePart, agentId: string, dt: number, shooter: Player)
	local cfg = Config.Extinguisher
	local agent = cfg.Agents[agentId]
	if not agent or not CollectionService:HasTag(node, "FireNode") then
		return
	end
	if glowing[node] then
		setGlow(node, agent.REKINDLE_SEC) -- vrstva hasiva rozhoření jen oddálí
		return
	end
	if node:GetAttribute("Active") ~= true then
		return
	end
	if node:GetAttribute("IsDust") == true then
		InstructorService.TriggerRule("DUST_EXPLOSION_EXT", shooter)
		node:SetAttribute("Heat", math.min(900, (node:GetAttribute("Heat") or 400) :: number + 60 * dt))
		return
	end
	lastHosing[shooter] = os.clock()
	local house = node:FindFirstAncestor("ScenarioHouse")
	if house then
		checkRescueFirst(house, shooter)
	end
	local trafo = node:FindFirstAncestor("ScenarioTrafo")
	if trafo and trafo:GetAttribute("PowerOn") == true then
		InstructorService.TriggerRule("TRAFO_AGENT_CLOSE", shooter)
	end

	local heat = (node:GetAttribute("Heat") or Config.Fire.TEMP_AMBIENT) :: number
	local fuel = (node:GetAttribute("Fuel") or 0) :: number
	local fuelClass = (node:GetAttribute("FuelClass") or "Solid") :: Types.FuelClass
	local heatLoss = agent.HeatLoss[fuelClass] or 0
	if fuelClass == "Solid" and node:GetAttribute("BlockedBy") and agent.ENCLOSED_HEAT_LOSS then
		heatLoss = agent.ENCLOSED_HEAT_LOSS
	end
	local floor = Config.Fire.TEMP_AMBIENT
	if fuelClass == "BatteryHV" then
		floor = cfg.FLAME_FLOOR
		InstructorService.TriggerRule("EXT_BATTERY", shooter)
	elseif fuelClass == "GasLeak" and agentId == "HasiciCO2" and node:GetAttribute("Leaking") == true then
		floor = cfg.FLAME_FLOOR
		InstructorService.TriggerRule("EXT_CO2_GAS", shooter)
	end
	heat = math.min(heat, math.max(floor, heat - heatLoss * dt))
	fuel = math.max(0, fuel - (agent.FuelLoss[fuelClass] or 0) * dt)

	local active = heat > Config.Fire.TEMP_IGNITION and fuel > 2.0
	if not active and fuel > 2.0 and fuelClass == "Solid" then
		heat = cfg.GLOW_HEAT
		setGlow(node, agent.REKINDLE_SEC)
		InstructorService.TriggerRule("EXT_GLOWING", shooter)
	elseif not active and fuelClass == "Liquid" then
		fuel = 0 -- souvislá vrstva hasiva hořící kapalinu udusí úplně
	end
	node:SetAttribute("Heat", heat)
	node:SetAttribute("SurfaceTemp", heat)
	node:SetAttribute("Fuel", fuel)
	node:SetAttribute("Active", active)
	setFireVisuals(node, active, heat)
end

function FireService.Init()
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		clearOldHits()
		accum += dt
		if accum < 0.5 then
			return
		end
		local stepDt = accum
		accum = 0.0
		if Arrival.EnRoute() then
			return -- požár se vyvíjí až od příjezdu
		end
		for part in pairs(glowing) do
			if not part.Parent then
				glowing[part] = nil -- scénář skončil
			end
		end

		for _, inst in ipairs(CollectionService:GetTagged("FireNode")) do
			if not inst:IsA("BasePart") then
				continue
			end
			local heat = (inst:GetAttribute("Heat") or Config.Fire.TEMP_AMBIENT) :: number
			local fuel = (inst:GetAttribute("Fuel") or 0) :: number
			local fuelClass = (inst:GetAttribute("FuelClass") or "Solid") :: Types.FuelClass
			local active = inst:GetAttribute("Active") == true

			local glow = glowing[inst]
			if glow then
				if active or fuel <= 2.0 then
					setGlow(inst, nil)
				elseif glow > stepDt then
					glowing[inst] = glow - stepDt
					continue -- žhne pod vrstvou hasiva, samo nechladne
				else
					setGlow(inst, nil)
					heat, active = Config.Extinguisher.REKINDLE_HEAT, true
					InstructorService.TriggerRule("EXT_REKINDLED")
				end
			end

			if active and fuel > 0 then
				-- Přirozené hoření udržuje vysokou teplotu
				heat = heat + (640.0 - heat) * 0.08 * stepDt
			elseif fuelClass == "BatteryHV" and fuel > 0 and heat > Config.Fire.TEMP_EV_SAFE then
				-- Thermal runaway EV baterie, pokud není pod 60 °C
				heat = math.min(720.0, heat + 18.0 * stepDt)
				if heat > Config.Fire.TEMP_IGNITION then
					active = true
					InstructorService.TriggerRule("EV_THERMAL_RUNAWAY")
				end
			elseif fuel <= 2.0 or heat < Config.Fire.TEMP_IGNITION then
				heat = math.max(Config.Fire.TEMP_AMBIENT, heat - 10.0 * stepDt)
			end

			if fuel <= 2.0 and fuelClass ~= "BatteryHV" then
				active = false
			end

			inst:SetAttribute("Heat", heat)
			inst:SetAttribute("SurfaceTemp", heat)
			inst:SetAttribute("Active", active)
			setFireVisuals(inst, active, heat)
		end

		-- Karoserie, kapota a vrata se ohřívají od ohnisek téhož objektu a po uhašení chladnou
		for _, inst in ipairs(CollectionService:GetTagged("ThermalTarget")) do
			local model = inst:FindFirstAncestorOfClass("Model")
			if
				not inst:IsA("BasePart")
				or not model
				or CollectionService:HasTag(inst, "FireNode")
				or CollectionService:HasTag(inst, "LpgValve")
				or CollectionService:HasTag(inst, "RescueVictim")
			then
				continue
			end
			local hottest = Config.Fire.TEMP_AMBIENT
			for _, f in ipairs(CollectionService:GetTagged("FireNode")) do
				if f:IsDescendantOf(model) then
					local share = if f:GetAttribute("Active") == true then 0.4 else 0.25
					hottest = math.max(hottest, ((f:GetAttribute("Heat") or 0) :: number) * share)
				end
			end
			local temp = (inst:GetAttribute("SurfaceTemp") or Config.Fire.TEMP_AMBIENT) :: number
			inst:SetAttribute("SurfaceTemp", temp + (hottest - temp) * math.min(1, 0.02 * stepDt))
		end

		-- Aktualizace kompartmentů (garáž, podlaží domu)
		for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
			if zone:IsA("BasePart") then
				local activeFires = 0
				for _, f in ipairs(CollectionService:GetTagged("FireNode")) do
					if f:IsA("BasePart") and f:GetAttribute("Active") == true and Zones.Contains(zone, f.Position) then
						activeFires += 1
					end
				end
				-- V zavřeném prostoru požár jen doutná bez kyslíku, po otevření vrat nebo dveří se rozhoří
				local hasAir = Zones.Openings(zone.Parent)
				if activeFires > 0 and hasAir then
					local gasTemp = (zone:GetAttribute("CeilingGasTemp") or 200) :: number
					local smoke = (zone:GetAttribute("SmokeDensity") or 0.5) :: number
					zone:SetAttribute("CeilingGasTemp", math.min(580, gasTemp + 8 * stepDt))
					zone:SetAttribute("SmokeDensity", math.min(1.0, smoke + 0.04 * stepDt))
				end
			end
		end
	end)
end

return FireService
