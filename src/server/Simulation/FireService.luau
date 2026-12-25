--!strict
-- Kompartmentální simulace požáru, teplot, kouře a termálního návratu (EV/LPG)

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))
local Zones = require(Shared:WaitForChild("Zones"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))

local FireService = {}

local lastShock: { [Player]: number } = setmetatable({}, { __mode = "k" }) :: any

local function setFireVisuals(part: BasePart, active: boolean, heat: number)
	local fire = part:FindFirstChildOfClass("Fire")
	if fire then
		fire.Enabled = active
		fire.Size = math.clamp(heat / 55, 3, 16)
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

-- Aplikace vody z proudnice na konkrétní zasažený objekt (voláno z NozzleServerService)
function FireService.ApplyWaterToPart(
	hitPart: BasePart,
	pattern: Types.NozzlePattern,
	flowLpm: number,
	dt: number,
	shooter: Player
)
	local coolCfg = Config.Fire.COOLING[pattern]
	if not coolCfg or flowLpm <= 0 then
		return
	end
	local flowScale = flowLpm / Config.Water.DEFAULT_FLOW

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

	-- 3. Přímý zásah ohniska FireNode
	if not CollectionService:HasTag(hitPart, "FireNode") then
		return
	end

	local heat = (hitPart:GetAttribute("Heat") or Config.Fire.TEMP_AMBIENT) :: number
	local fuel = (hitPart:GetAttribute("Fuel") or 0) :: number
	local fuelClass = (hitPart:GetAttribute("FuelClass") or "Solid") :: Types.FuelClass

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
		local hum = shooter.Character and shooter.Character:FindFirstChildOfClass("Humanoid")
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
	if house and house:GetAttribute("PowerOn") == true then
		shockRule, shockDamage = "HOUSE_POWER_SHOCK", Config.House.SHOCK_DAMAGE
	end
	if shockRule then
		InstructorService.TriggerRule(shockRule, shooter)
		-- Proud může v jednom kroku zasáhnout víc ohnisek, šok se počítá jen jednou
		local now = os.clock()
		local first = now - (lastShock[shooter] or 0) > dt * 0.5
		local hum = shooter.Character and shooter.Character:FindFirstChildOfClass("Humanoid")
		if hum and first then
			lastShock[shooter] = now
			hum:TakeDamage(shockDamage * dt)
		end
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
	if fuelClass == "GasLeak" and hitPart:GetAttribute("Leaking") == true then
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
end

function FireService.Init()
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.5 then
			return
		end
		local stepDt = accum
		accum = 0.0

		for _, inst in ipairs(CollectionService:GetTagged("FireNode")) do
			if not inst:IsA("BasePart") then
				continue
			end
			local heat = (inst:GetAttribute("Heat") or Config.Fire.TEMP_AMBIENT) :: number
			local fuel = (inst:GetAttribute("Fuel") or 0) :: number
			local fuelClass = (inst:GetAttribute("FuelClass") or "Solid") :: Types.FuelClass
			local active = inst:GetAttribute("Active") == true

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
