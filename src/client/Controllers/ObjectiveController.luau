--!strict
-- Přehled kroků zásahu vlevo na obrazovce, každý scénář a každý pohon auta má vlastní (BŘ ML D.5, D.7, L.1, L.4, N.14, O.6, O.7, P.8, P.12, P.14).
-- Pořadí odpovídá doporučenému postupu, plnit je lze v libovolném pořadí. Splnění hodnotí HouseService, IncidentService, TransformerService a ChecklistService.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local RadioCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RadioCatalog"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local ObjectiveController = {}

local ROW = 20

type Step = { Attribute: string, Text: (Instance) -> string }

local function num(inst: Instance, name: string): number
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

-- Ustavení CAS: nejdřív odstup, potom zajištění (BŘ ML O.5)
local function casText(model: Instance, what: string): string
	local dist = num(model, "CasDistance")
	if model:GetAttribute("CasDone") == true then
		return string.format("1. CAS zajištěná, %d m od %s", dist, what)
	elseif dist < Config.Tactics.CAS_MIN_SAFE_DISTANCE then
		return string.format("1. CAS aspoň %d m od %s: %d m", Config.Tactics.CAS_MIN_SAFE_DISTANCE, what, dist)
	end
	return "1. CAS zajistit: klíny, brzda, majáky"
end

-- Osoba je venku: záchrannou službu musí velitel nejdřív přivolat
local function handOverText(): string
	if RadioCatalog.IsHere("Ambulance") then
		return "Záchrana: předat osobu záchrance"
	elseif RadioCatalog.Called("Ambulance") then
		return "Záchrana: sanitka je na cestě"
	end
	return "Záchrana: přivolat sanitku (1)"
end

local HOUSE_STEPS: { Step } = {
	{ Attribute = "CasDone", Text = function(house)
		return casText(house, "domu")
	end },
	{ Attribute = "SurveyDone", Text = function(house)
		return string.format("2. Obhlídka domu: %d ze 4 stran", num(house, "SurveySeen"))
	end },
	{ Attribute = "EnergyDone", Text = function(house)
		local power = if house:GetAttribute("PowerOn") == true then "zapnutá" else "vypnutá"
		local gas = if house:GetAttribute("GasOn") == true then "otevřený" else "zavřený"
		if house:GetAttribute("Variant") == "FVE" then
			local fve = if house:GetAttribute("FveOff") == true then "střídač vypnutý" else "střídač zapnutý"
			return string.format("3. Elektřina %s, plyn %s, %s", power, gas, fve)
		end
		return string.format("3. Elektřina %s, plyn %s", power, gas)
	end },
	{ Attribute = "LadderDone", Text = function()
		return "4. Přístup do patra (žebřík nebo schody)"
	end },
	{ Attribute = "WaterDone", Text = function()
		return "5. Proud pod tlakem připravený u dveří"
	end },
	{ Attribute = "EntryDone", Text = function()
		return "6. Vstup do domu s maskou IDP"
	end },
	{ Attribute = "RescueDone", Text = function(house)
		return if house:GetAttribute("VictimOut") == true then "7. " .. handOverText() else "7. Záchrana osoby z patra"
	end },
	{ Attribute = "FiresDone", Text = function(house)
		return string.format("8. Hašení: zbývá ohnisek %d", num(house, "FiresLeft"))
	end },
	{ Attribute = "AirDone", Text = function(house)
		return string.format("9. Odvětrání ventilátorem: kouř %d %%", math.round(num(house, "Smoke") * 100))
	end },
}

-- Trojitá ochrana na místě: voda, práškový a CO2 přístroj. Ukazuje, co ještě chybí
local function coverText(model: Instance): string
	local missing = {}
	for _, part in ipairs({ { "CoverVoda", "voda" }, { "CoverPrasek", "prášek" }, { "CoverCO2", "CO2" } }) do
		if model:GetAttribute(part[1]) ~= true then
			table.insert(missing, part[2])
		end
	end
	return if #missing == 0 then "Trojitá ochrana: voda, prášek, CO2" else "Trojitá ochrana, chybí: " .. table.concat(missing, ", ")
end

local INCIDENT_STEPS: { Step } = {
	{ Attribute = "DistanceDone", Text = function(site)
		if site:GetAttribute("CasFar") ~= true then
			return string.format("1. CAS aspoň 100 m daleko: %d m", num(site, "CasDistance"))
		elseif site:GetAttribute("DistanceDone") ~= true then
			return "1. CAS zajistit: klíny, brzda, majáky"
		end
		return string.format("1. CAS zajištěná, %d m daleko", num(site, "CasDistance"))
	end },
	{ Attribute = "UpwindDone", Text = function()
		return "2. CAS na návětrné straně"
	end },
	{ Attribute = "RearDone", Text = function()
		return "3. CAS zádí k místu úniku"
	end },
	{ Attribute = "RoadDone", Text = function(site)
		return string.format("4. Silnice uzavřená před zónou: %d ze 2", num(site, "RoadClosed"))
	end },
	{ Attribute = "IdentifyDone", Text = function()
		return "5. Rozpoznat látku (dalekohled na ADR)"
	end },
	{ Attribute = "ZoneDone", Text = function(site)
		return string.format("6. Zóna 15 m vytyčená páskou: %d %%", num(site, "ZonePercent"))
	end },
	{ Attribute = "DeconBuilt", Text = function(site)
		local water = if site:GetAttribute("DeconWater") == true then "voda připojena" else "připojit hadici C"
		return "7. Dekontaminace předem: " .. water
	end },
	{ Attribute = "CoverDone", Text = function(site)
		return "8. " .. coverText(site)
	end },
	{ Attribute = "MaskDone", Text = function()
		return "9. Do zóny jen s maskou IDP"
	end },
	{ Attribute = "RescueDone", Text = function()
		return "10. Řidič vynesený mimo zónu"
	end },
	{ Attribute = "DriverDone", Text = function(site)
		if site:GetAttribute("RescueDone") == true and site:GetAttribute("DriverDone") ~= true then
			return "11. " .. handOverText()
		end
		return "11. Řidič předaný záchrance"
	end },
	{ Attribute = "LeakStopped", Text = function()
		return "12. Provizorně zastavit únik (těsnicí klín)"
	end },
	{ Attribute = "AroundDone", Text = function(site)
		return string.format("13. Dům, vpusť, akumulátor: %d ze 3", num(site, "AroundCount"))
	end },
	{ Attribute = "WindDone", Text = function()
		return "14. Změna větru zkontrolovaná"
	end },
	{ Attribute = "DeconDone", Text = function(site)
		return string.format("15. Oplach po odchodu ze zóny: zbývá %d", num(site, "DeconLeft"))
	end },
	{ Attribute = "AllDone", Text = function(site)
		if site:GetAttribute("UnitHere") == true then
			return "16. Předat místo předurčené jednotce"
		end
		return if site:GetAttribute("UnitComing") == true then "16. Předání: jednotka je na cestě" else "16. Předání: přivolat jednotku (1)"
	end },
}

-- Kroky společné pro všechna hořící auta
local function carSteps(rest: { Step }): { Step }
	local steps: { Step } = {
		{ Attribute = "CasDone", Text = function(car)
			return casText(car, "auta")
		end },
		{ Attribute = "RoadDone", Text = function(car)
			local needed = num(car, "RoadNeeded")
			return string.format("2. Silnice uzavřená kužely: %d %s %d", num(car, "RoadClosed"), if needed == 1 then "z" else "ze", needed)
		end },
		{ Attribute = "MaskDone", Text = function()
			return "3. K autu s nasazenou maskou IDP"
		end },
		{ Attribute = "SurveyDone", Text = function(car)
			return string.format("4. Průzkum, druh pohonu: %d ze 2 boků", num(car, "SurveySeen"))
		end },
		{ Attribute = "WaterDone", Text = function()
			return "5. Proud pod tlakem připravený u auta"
		end },
		{ Attribute = "CoverDone", Text = function(car)
			return "6. " .. coverText(car)
		end },
	}
	for _, step in ipairs(rest) do
		table.insert(steps, step)
	end
	return steps
end

local ICE_STEPS = carSteps({
	{ Attribute = "HoodDone", Text = function()
		return "7. Vypáčit kapotu Halliganem"
	end },
	{ Attribute = "Battery12vDone", Text = function()
		return "8. Odpojit 12 V akumulátor pod kapotou"
	end },
	{ Attribute = "FiresDone", Text = function(car)
		return string.format("9. Hašení: zbývá ohnisek %d", num(car, "FiresLeft"))
	end },
})

local LPG_STEPS = carSteps({
	{ Attribute = "TankDone", Text = function(car)
		local tank = car:FindFirstChild("LpgMultivalve")
		if car:GetAttribute("TankRuptured") == true then
			return "7. Nádrž LPG se bez chlazení roztrhla"
		end
		return string.format("7. Nádrž LPG chladit vodou: %d °C", if tank then num(tank, "SurfaceTemp") else 0)
	end },
	{ Attribute = "GasDone", Text = function(car)
		local tank, flame = car:FindFirstChild("LpgMultivalve"), car:FindFirstChild("LpgTankFire")
		if car:GetAttribute("TankRuptured") == true then
			return "8. Plyn unikl při roztržení nádrže"
		elseif car:GetAttribute("GasDone") == true then
			return "8. Plyn z nádrže už neuniká"
		elseif flame and flame:GetAttribute("Active") ~= true then
			return "8. Plyn uniká bez plamene: zavřít ventil"
		end
		return string.format("8. Plyn nechat vyhořet: zbývá %d %%", if tank then math.ceil(num(tank, "GasLeft")) else 0)
	end },
	{ Attribute = "HoodDone", Text = function()
		return "9. Vypáčit kapotu Halliganem"
	end },
	{ Attribute = "Battery12vDone", Text = function()
		return "10. Odpojit 12 V akumulátor pod kapotou"
	end },
	{ Attribute = "FiresDone", Text = function(car)
		return string.format("11. Hašení auta: zbývá ohnisek %d", num(car, "FiresLeft"))
	end },
})

local EV_STEPS = carSteps({
	{ Attribute = "ChargerDone", Text = function(car)
		return if car:GetAttribute("EvChargerOn") == true then "7. Vypnout nabíjecí stanici" else "7. Odpojit nabíjecí kabel od auta"
	end },
	{ Attribute = "HvDone", Text = function()
		return "8. Odpojit HV část pod kapotou"
	end },
	{ Attribute = "Battery12vDone", Text = function()
		return "9. Odpojit 12 V akumulátor pod kapotou"
	end },
	{ Attribute = "FiresDone", Text = function(car)
		return string.format("10. Hašení: zbývá ohnisek %d", num(car, "FiresLeft"))
	end },
	{ Attribute = "BatteryDone", Text = function(car)
		local watch = num(car, "BatteryWatchSec")
		if watch > 0 then
			return string.format("11. Sledovat baterii: %d ze %d s", math.min(watch, Config.Ev.STABLE_WATCH_SEC), Config.Ev.STABLE_WATCH_SEC)
		end
		local battery = car:FindFirstChild("EvBatteryFire")
		return string.format("11. Baterii chladit pod %d °C: %d °C", Config.Fire.TEMP_EV_SAFE, if battery then num(battery, "Heat") else 0)
	end },
})

local GARAGE_STEPS: { Step } = {
	{ Attribute = "CasDone", Text = function(garage)
		return casText(garage, "garáže")
	end },
	{ Attribute = "RoadDone", Text = function(g)
		return string.format("2. Silnice uzavřená kužely: %d ze 2", num(g, "RoadClosed"))
	end },
	{ Attribute = "SurveyDone", Text = function(garage)
		return string.format("3. Průzkum od vrat a zezadu: %d ze 2", num(garage, "SurveySeen"))
	end },
	{ Attribute = "WaterDone", Text = function()
		return "4. Proud pod tlakem připravený u vrat"
	end },
	{ Attribute = "VentDone", Text = function()
		return "5. Odvod kouře: prorazit okno vzadu"
	end },
	{ Attribute = "DoorDone", Text = function()
		return "6. Otevřít vrata, stát mimo jejich osu"
	end },
	{ Attribute = "EntryDone", Text = function()
		return "7. Vstup do garáže s maskou IDP"
	end },
	{ Attribute = "RescueDone", Text = function(garage)
		return if garage:GetAttribute("VictimOut") == true then "8. " .. handOverText() else "8. Záchrana osoby z garáže"
	end },
	{ Attribute = "FiresDone", Text = function(garage)
		return string.format("9. Hašení: zbývá ohnisek %d", num(garage, "FiresLeft"))
	end },
	{ Attribute = "AirDone", Text = function(garage)
		local zone = garage:FindFirstChild("CompartmentZone")
		return string.format("10. Odvětrání ventilátorem: kouř %d %%", if zone then math.round(num(zone, "SmokeDensity") * 100) else 0)
	end },
}

local GARAGE_ACETYLEN_STEPS: { Step } = {
	GARAGE_STEPS[1], GARAGE_STEPS[2], GARAGE_STEPS[3], GARAGE_STEPS[4], GARAGE_STEPS[5],
	{ Attribute = "BottleDone", Text = function(garage)
		if garage:GetAttribute("BottleExploded") == true then
			return "6. Acetylenová láhev vybuchla"
		end
		local watch = num(garage, "AcetyleneWatchSec")
		if watch > 0 then
			return string.format("6. Sledovat láhev: %d ze %d s", math.min(math.floor(watch), Config.Acetylene.WATCH_SEC), Config.Acetylene.WATCH_SEC)
		end
		return string.format("6. Láhev chladit pod %d °C: %d °C", Config.Acetylene.SAFE_TEMP, num(garage, "BottleTemp"))
	end },
	{ Attribute = "FiresDone", Text = function(garage)
		return string.format("7. Hašení: zbývá ohnisek %d", num(garage, "FiresLeft"))
	end },
	{ Attribute = "AirDone", Text = function(garage)
		local zone = garage:FindFirstChild("CompartmentZone")
		return string.format("8. Odvětrání ventilátorem: kouř %d %%", if zone then math.round(num(zone, "SmokeDensity") * 100) else 0)
	end },
}

local GARAGE_FIRE_ONLY_STEPS: { Step } = {
	GARAGE_STEPS[1], GARAGE_STEPS[2], GARAGE_STEPS[3], GARAGE_STEPS[4], GARAGE_STEPS[5], GARAGE_STEPS[6], GARAGE_STEPS[7],
	{ Attribute = "FiresDone", Text = function(garage)
		return string.format("8. Hašení: zbývá ohnisek %d", num(garage, "FiresLeft"))
	end },
	{ Attribute = "AirDone", Text = function(garage)
		local zone = garage:FindFirstChild("CompartmentZone")
		return string.format("9. Odvětrání ventilátorem: kouř %d %%", if zone then math.round(num(zone, "SmokeDensity") * 100) else 0)
	end },
}

local TRAFO_STEPS: { Step } = {
	{ Attribute = "CasDone", Text = function(site)
		if site:GetAttribute("CasFar") ~= true then
			return string.format("1. CAS aspoň 30 m od vodiče: %d m", num(site, "CasDistance"))
		elseif site:GetAttribute("CasDone") ~= true then
			return "1. CAS zajistit: klíny, brzda, majáky"
		end
		return string.format("1. CAS zajištěná, %d m od vodiče", num(site, "CasDistance"))
	end },
	{ Attribute = "RoadDone", Text = function(site)
		return string.format("2. Silnice uzavřená před zónou: %d ze 2", num(site, "RoadClosed"))
	end },
	{ Attribute = "SurveyDone", Text = function(site)
		return string.format("3. Průzkum zpoza 30 m: %d ze 2 stran", num(site, "SurveySeen"))
	end },
	{ Attribute = "ZoneDone", Text = function(site)
		return string.format("4. Zóna 30 m vytyčená páskou: %d %%", num(site, "ZonePercent"))
	end },
	{ Attribute = "UtilityHere", Text = function(site)
		if site:GetAttribute("UtilityHere") == true then
			return "5. Provozovatel sítě je na místě"
		elseif site:GetAttribute("UtilityCalled") == true then
			return "5. Provozovatel sítě je na cestě"
		end
		return "5. Vysílačkou (1) přivolat technika elektřiny"
	end },
	{ Attribute = "CoverDone", Text = function(site)
		return "6. " .. coverText(site)
	end },
	{ Attribute = "OffDone", Text = function(site)
		if site:GetAttribute("OffDone") == true then
			return "7. Vedení je vypnuté a zajištěné"
		elseif site:GetAttribute("UtilityHere") ~= true then
			return "7. Nehasit, počkat na vypnutí vedení"
		elseif num(site, "SwitchSec") > 0 then
			return string.format("7. Technik vypíná vedení: %d s", math.ceil(num(site, "SwitchSec")))
		end
		return "7. Převzít pracoviště od technika"
	end },
	{ Attribute = "MaskDone", Text = function()
		return "8. Ke stanici s nasazenou maskou IDP"
	end },
	{ Attribute = "FiresDone", Text = function(site)
		return string.format("9. CO2 a mlha: zbývá ohnisek %d", num(site, "FiresLeft"))
	end },
	{ Attribute = "AllDone", Text = function()
		return "10. Předat místo provozovateli sítě"
	end },
}

local GASPIPE_STEPS: { Step } = {
	{ Attribute = "CasDone", Text = function(s) return string.format("1. CAS ≥ 50 m návětrně: %d m", num(s, "CasDistance")) end },
	{ Attribute = "RoadDone", Text = function(s) return string.format("2. Silnice uzavřená: %d ze 2", num(s, "RoadClosed")) end },
	{ Attribute = "MeasureDone", Text = function() return "3. Změřit % DMV detektorem plynů" end },
	{ Attribute = "ZoneDone", Text = function(s) return string.format("4. Zóna 25 m páskou: %d %%", num(s, "ZonePercent")) end },
	{ Attribute = "MaskDone", Text = function() return "5. Do zóny jen s maskou IDP" end },
	{ Attribute = "SafetyDone", Text = function(s) return string.format("6. Elektřina v domě a evakuace: %d ze 2", num(s, "SafetyCount")) end },
	{ Attribute = "CoverDone", Text = function(s) return "7. " .. coverText(s) end },
	{ Attribute = "GasTechHere", Text = function() return "8. Přivolat technika plynu (vysílačka 1)" end },
	{ Attribute = "ValveDone", Text = function() return "9. Uzavřít plyn u vozu plynáren (24)" end },
	{ Attribute = "AllDone", Text = function() return "10. Místo předáno plynárnám" end },
}

local FACTORY_AMMONIA_STEPS: { Step } = {
	{ Attribute = "CasDone", Text = function(s) return string.format("1. CAS ≥ 50 m návětrně: %d m", num(s, "CasDistance")) end },
	{ Attribute = "SurveyDone", Text = function() return "2. Průzkum úniku amoniaku" end },
	{ Attribute = "ZoneDone", Text = function(s) return string.format("3. Zóna 20 m páskou: %d %%", num(s, "ZonePercent")) end },
	{ Attribute = "DeconBuilt", Text = function(s)
		local water = if s:GetAttribute("DeconWater") == true then "voda připojena" else "připojit hadici C"
		return "4. Dekontaminace předem: " .. water
	end },
	{ Attribute = "DrainsDone", Text = function() return "5. Utěsnit kanálovou vpusť rychloucpávkou" end },
	{ Attribute = "PowerDone", Text = function() return "6. Vypnout elektřinu (CENTRAL STOP)" end },
	{ Attribute = "MaskDone", Text = function() return "7. Do mraku jen s maskou IDP" end },
	{ Attribute = "KnockdownDone", Text = function(s) return string.format("8. Srazit páry mlhou: %d %%", num(s, "AmmoniaPercent")) end },
	{ Attribute = "ValveDone", Text = function() return "9. Uzavřít ventil čpavku" end },
	{ Attribute = "DeconDone", Text = function(s) return string.format("10. Oplach po odchodu ze zóny: zbývá %d", num(s, "DeconLeft")) end },
	{ Attribute = "AllDone", Text = function() return "11. Únik zlikvidován" end },
}

local FACTORY_CHLORINE_STEPS: { Step } = {
	{ Attribute = "CasDone", Text = function(s) return string.format("1. CAS ≥ 50 m návětrně: %d m", num(s, "CasDistance")) end },
	{ Attribute = "SurveyDone", Text = function(s) return string.format("2. Průzkum: štítek + detektor (%d ze 2)", num(s, "SurveyCount")) end },
	{ Attribute = "ZoneDone", Text = function(s) return string.format("3. Zóna 30 m páskou: %d %%", num(s, "ZonePercent")) end },
	{ Attribute = "DeconBuilt", Text = function(s)
		local water = if s:GetAttribute("DeconWater") == true then "voda připojena" else "připojit hadici C"
		return "4. Dekontaminace předem: " .. water
	end },
	{ Attribute = "DrainsDone", Text = function() return "5. Utěsnit kanálovou vpusť rychloucpávkou" end },
	{ Attribute = "ShelterDone", Text = function() return "6. Varovat osoby (horní patra)" end },
	{ Attribute = "MaskDone", Text = function() return "7. Do mraku jen s maskou IDP" end },
	{ Attribute = "LeakStopped", Text = function() return "8. Utěsnit únik chloru (těsnicí klín)" end },
	{ Attribute = "KnockdownDone", Text = function(s) return string.format("9. Zředit mrak mlhou: %d %%", num(s, "ChlorinePercent")) end },
	{ Attribute = "DeconDone", Text = function(s) return string.format("10. Oplach po odchodu ze zóny: zbývá %d", num(s, "DeconLeft")) end },
	{ Attribute = "AllDone", Text = function() return "11. Únik chloru zlikvidován" end },
}

local FACTORY_DUST_STEPS: { Step } = {
	{ Attribute = "CasDone", Text = function(s) return string.format("1. CAS aspoň 25 m daleko: %d m", num(s, "CasDistance")) end },
	{ Attribute = "SurveyDone", Text = function() return "2. Průzkum požáru prachů (ML P.34)" end },
	{ Attribute = "PowerDone", Text = function() return "3. Vypnout odsávání (CENTRAL STOP)" end },
	{ Attribute = "MaskDone", Text = function() return "4. Do haly s maskou IDP" end },
	{ Attribute = "WaterDone", Text = function() return "5. Mlhový proud pod tlakem u haly" end },
	{ Attribute = "FiresDone", Text = function(s) return string.format("6. Hašení jen mlhou: zbývá ohnisek %d", num(s, "FiresLeft")) end },
	{ Attribute = "ThermalDone", Text = function() return "7. Kontrola sila termokamerou" end },
	{ Attribute = "AllDone", Text = function() return "8. Požár prachů zlikvidován" end },
}

local FACTORY_FALSE_ALARM_STEPS: { Step } = {
	{ Attribute = "CasDone", Text = function(s) return string.format("1. CAS aspoň 10 m daleko: %d m", num(s, "CasDistance")) end },
	{ Attribute = "EpsChecked", Text = function() return "2. Zkontrolovat ústřednu EPS" end },
	{ Attribute = "SurveyDone", Text = function() return "3. Průzkum hlásiče č. 4 uvnitř haly" end },
	{ Attribute = "ResetDone", Text = function() return "4. Resetovat EPS (planý poplach)" end },
	{ Attribute = "AllDone", Text = function() return "5. Objekt předán uživateli (58)" end },
}

local function crashRoadText(s: Instance): string
	if s:GetAttribute("RoadDone") == true then
		return "1. Pravý pruh uzavřen (CAS + kužely)"
	elseif s:GetAttribute("CasDone") ~= true then
		return "1. Přehradit pravý pruh CAS (klíny, brzda, majáky)"
	elseif s:GetAttribute("ClosedRight") ~= true then
		return "1. Uzavřít pravý pruh kužely před CAS"
	end
	return "1. Přehradit pravý pruh CAS nebo uzavřít oba směry"
end

local CRASH_NO_INJURY_STEPS: { Step } = {
	{ Attribute = "RoadDone", Text = crashRoadText },
	{ Attribute = "SurveyDone", Text = function() return "2. Průzkum u havarovaného vozu" end },
	{ Attribute = "ChockDone", Text = function() return "3. Založit klíny pod kola (U)" end },
	{ Attribute = "BatteryDone", Text = function() return "4. Otevřít kapotu a odpojit 12 V" end },
	{ Attribute = "CoverDone", Text = function() return "5. Zasypat únik sorbentem (střešní bedna)" end },
	{ Attribute = "CleanupDone", Text = function() return "6. Smést sorbent smetákem (střešní bedna)" end },
	{ Attribute = "AllDone", Text = function() return "7. Předat místo Policii ČR (59)" end },
}

local CRASH_INJURY_STEPS: { Step } = {
	{ Attribute = "RoadDone", Text = crashRoadText },
	{ Attribute = "SurveyDone", Text = function() return "2. Průzkum u havarovaného vozu" end },
	{ Attribute = "ChockDone", Text = function() return "3. Stabilizovat vůz klíny (U)" end },
	{ Attribute = "BatteryDone", Text = function() return "4. Otevřít kapotu a odpojit 12 V" end },
	{ Attribute = "DoorBreached", Text = function() return "5. Otevřít dveře řidiče (Halligan)" end },
	{ Attribute = "RescueDone", Text = function(s)
		if s:GetAttribute("RescueDone") == true then
			return "6. Záchrana: osoba předána záchrance"
		elseif s:GetAttribute("Extricated") ~= true then
			return "6. Vyprostit osobu z vozidla"
		end
		return "6. " .. handOverText()
	end },
	{ Attribute = "CoverDone", Text = function() return "7. Zasypat únik sorbentem (střešní bedna)" end },
	{ Attribute = "CleanupDone", Text = function() return "8. Smést sorbent smetákem (střešní bedna)" end },
	{ Attribute = "AllDone", Text = function() return "9. Předat místo Policii ČR (59)" end },
}

type Panel = { Model: string, Drive: string?, Variant: string?, Title: string, Done: string, Steps: { Step } }

local PANELS: { Panel } = {
	{ Model = "ScenarioHouse", Variant = "FVE", Title = "POŽÁR DOMU S FVE", Done = "ZÁSAH SPLNĚN", Steps = HOUSE_STEPS },
	{ Model = "ScenarioHouse", Title = "POŽÁR RODINNÉHO DOMU", Done = "ZÁSAH SPLNĚN", Steps = HOUSE_STEPS },
	{ Model = "ScenarioIncident", Title = "ÚNIK NEBEZPEČNÉ LÁTKY", Done = "MÍSTO ZÁSAHU PŘEDÁNO", Steps = INCIDENT_STEPS },
	{ Model = "ScenarioGasPipe", Title = "ÚNIK PLYNU Z PLYNOVODU", Done = "MÍSTO PŘEDÁNO PLYNÁRNÁM", Steps = GASPIPE_STEPS },
	{ Model = "ScenarioFactory", Variant = "FalesnyPoplach", Title = "TOVÁRNA: PLANÝ POPLACH EPS", Done = "PLANÝ POPLACH VYŘEŠEN", Steps = FACTORY_FALSE_ALARM_STEPS },
	{ Model = "ScenarioFactory", Variant = "Chlor", Title = "TOVÁRNA: ÚNIK CHLORU", Done = "ÚNIK CHLORU ZLIKVIDOVÁN", Steps = FACTORY_CHLORINE_STEPS },
	{ Model = "ScenarioFactory", Variant = "Prach", Title = "TOVÁRNA: HOŘLAVÉ PRACHY", Done = "POŽÁR PRACHŮ ZLIKVIDOVÁN", Steps = FACTORY_DUST_STEPS },
	{ Model = "ScenarioFactory", Title = "TOVÁRNA: ÚNIK AMONIAKU", Done = "ÚNIK ZLIKVIDOVÁN", Steps = FACTORY_AMMONIA_STEPS },
	{ Model = "ScenarioCrash", Variant = "SeZranenim", Title = "NEHODA: SE ZRANĚNÍM", Done = "MÍSTO PŘEDÁNO POLICII ČR", Steps = CRASH_INJURY_STEPS },
	{ Model = "ScenarioCrash", Title = "NEHODA: BEZ ZRANĚNÍ", Done = "MÍSTO PŘEDÁNO POLICII ČR", Steps = CRASH_NO_INJURY_STEPS },
	{ Model = "ScenarioCar", Drive = "ICE", Title = "POŽÁR AUTA: BENZIN", Done = "ZÁSAH SPLNĚN", Steps = ICE_STEPS },
	{ Model = "ScenarioCar", Drive = "LPG", Title = "POŽÁR AUTA: LPG", Done = "ZÁSAH SPLNĚN", Steps = LPG_STEPS },
	{ Model = "ScenarioCar", Drive = "EV", Title = "POŽÁR AUTA: ELEKTROMOBIL", Done = "ZÁSAH SPLNĚN", Steps = EV_STEPS },
	{ Model = "ScenarioTrafo", Title = "POŽÁR TRAFOSTANICE", Done = "MÍSTO ZÁSAHU PŘEDÁNO", Steps = TRAFO_STEPS },
	{ Model = "ScenarioGarage", Variant = "Acetylen", Title = "POŽÁR DÍLNY: ACETYLEN", Done = "ZÁSAH SPLNĚN", Steps = GARAGE_ACETYLEN_STEPS },
	{ Model = "ScenarioGarage", Variant = "FireOnly", Title = "POŽÁR V GARÁŽI (JEN POŽÁR)", Done = "ZÁSAH SPLNĚN", Steps = GARAGE_FIRE_ONLY_STEPS },
	{ Model = "ScenarioGarage", Title = "POŽÁR V GARÁŽI", Done = "ZÁSAH SPLNĚN", Steps = GARAGE_STEPS },
}

local MAX_ROWS = 0
for _, info in ipairs(PANELS) do
	MAX_ROWS = math.max(MAX_ROWS, #info.Steps)
end

-- Auto za úvodním menu je jen kulisa, přehled patří až k zahájenému zásahu
local function running(): boolean
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	return simState ~= nil and simState:GetAttribute("Phase") == "Running"
end

function ObjectiveController.Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ObjectiveGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Size = UDim2.fromOffset(270, 34 + MAX_ROWS * ROW + 6)
	panel.Position = UDim2.fromOffset(14, 162)
	panel.BackgroundColor3 = Theme.Colors.BgDark
	panel.BackgroundTransparency = 0.12
	panel.Visible = false
	panel.Parent = gui
	Theme.Corner(panel, 8)
	Theme.Stroke(panel)

	local function line(y: number, size: number): TextLabel
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.SourceSansBold
		l.TextSize = size
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextColor3 = Theme.Colors.TextMain
		l.Position = UDim2.fromOffset(10, y)
		l.Size = UDim2.new(1, -20, 0, ROW)
		l.Parent = panel
		return l
	end
	local title = line(6, 15)
	title.TextColor3 = Theme.Colors.AccentAmber
	local rows: { TextLabel } = {}
	for i = 1, MAX_ROWS do
		rows[i] = line(32 + (i - 1) * ROW, 14)
	end

	task.spawn(function()
		while true do
			local active = running() and Workspace:FindFirstChild("ActiveScenario") or nil
			local shown = false
			for _, info in ipairs(PANELS) do
				local model = active and active:FindFirstChild(info.Model)
				if model and (not info.Drive or model:GetAttribute("DriveType") == info.Drive) and (not info.Variant or model:GetAttribute("Variant") == info.Variant) then
					shown = true
					panel.Size = UDim2.fromOffset(270, 34 + #info.Steps * ROW + 6)
					title.Text = if model:GetAttribute("AllDone") == true then info.Done else info.Title
					for i, row in ipairs(rows) do
						local step = info.Steps[i]
						row.Visible = step ~= nil
						if step then
							local done = model:GetAttribute(step.Attribute) == true
							row.Text = (if done then "✓  " else "○  ") .. step.Text(model)
							row.TextColor3 = if done then Theme.Colors.AccentGreen else Theme.Colors.TextMain
						end
					end
					break
				end
			end
			panel.Visible = shown
			task.wait(0.3)
		end
	end)
end

return ObjectiveController
