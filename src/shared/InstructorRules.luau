--!strict
-- Katalog pravidel Bojového řádu JPO ČR pro instruktorská upozornění (Toasty)

local Types = require(script.Parent:WaitForChild("Types"))

local InstructorRules = {}

InstructorRules.Rules = {
	CAS_TOO_CLOSE = {
		Id = "CAS_TOO_CLOSE",
		MlCode = "BŘ ML O.5",
		Message = "CAS ustavena příliš blízko požáru (< 10 m) – technika je ohrožena sálavým teplem.",
		Severity = "Warning",
		CooldownSec = 18,
	},
	CAS_DOWNWIND = {
		Id = "CAS_DOWNWIND",
		MlCode = "BŘ ML O.5",
		Message = "CAS stojí po větru – kouř a zplodiny zaplavují stanoviště strojníka.",
		Severity = "Warning",
		CooldownSec = 20,
	},
	CAS_UNSECURED = {
		Id = "CAS_UNSECURED",
		MlCode = "BŘ ML O.5",
		Message = "CAS není zajištěna klíny/brzdou nebo nemá zapnutou výstražnou alej.",
		Severity = "Warning",
		CooldownSec = 15,
	},
	NO_PERIMETER_CONES = {
		Id = "NO_PERIMETER_CONES",
		MlCode = "BŘ ML O.14 / N.10",
		Message = "Zasahujete v neuzavřené komunikaci bez výstražných kuželů – hrozí střet s provozem!",
		Severity = "Danger",
		CooldownSec = 16,
	},
	SMOKE_NO_SCBA = {
		Id = "SMOKE_NO_SCBA",
		MlCode = "BŘ ML N.3 / N.13",
		Message = "Pobyt v hustém kouři bez nasazené masky IDP – dochází k intoxikaci! (maska: klávesa M)",
		Severity = "Danger",
		CooldownSec = 8,
	},
	SCBA_LOW_AIR = {
		Id = "SCBA_LOW_AIR",
		MlCode = "BŘ ML N.13",
		Message = "Nízká zásoba vzduchu v IDP (< 55 bar) – okamžitě opusťte zakouřený prostor!",
		Severity = "Danger",
		CooldownSec = 12,
	},
	LIQUID_BOILOVER = {
		Id = "LIQUID_BOILOVER",
		MlCode = "BŘ ML P.2 / N.5",
		Message = "Vzkypění horkého kapalného paliva kompaktním proudem! Použijte roztříštěný proud.",
		Severity = "Danger",
		CooldownSec = 10,
	},
	STEAM_SCALD = {
		Id = "STEAM_SCALD",
		MlCode = "BŘ ML N.5",
		Message = "Prudká tvorba horké páry – hrozí opaření zasahujících! Chlaďte stropní vrstvu krátkými vstřiky.",
		Severity = "Danger",
		CooldownSec = 10,
	},
	LPG_NO_SHIELD = {
		Id = "LPG_NO_SHIELD",
		MlCode = "BŘ ML D.5",
		Message = "Přístup k přehřáté nádrži LPG/CNG bez vodní clony (120°) – hrozí popálení!",
		Severity = "Danger",
		CooldownSec = 10,
	},
	LPG_BLEVE_RISK = {
		Id = "LPG_BLEVE_RISK",
		MlCode = "BŘ ML D.5 / N.16",
		Message = "Nádrž LPG/CNG se nebezpečně přehřívá! Okamžitě nádrž intenzivně chlaďte.",
		Severity = "Danger",
		CooldownSec = 12,
	},
	EV_CHARGING_SHOCK = {
		Id = "EV_CHARGING_SHOCK",
		MlCode = "BŘ ML D.7 / N.14",
		Message = "EV je stále připojeno k nabíjecí stanici – nebezpečí úrazu elektrickým proudem při hašení!",
		Severity = "Danger",
		CooldownSec = 10,
	},
	EV_THERMAL_RUNAWAY = {
		Id = "EV_THERMAL_RUNAWAY",
		MlCode = "BŘ ML D.7",
		Message = "Trakční baterie EV zůstává horká (> 60 °C) – hrozí opětovné vzplanutí (thermal runaway).",
		Severity = "Warning",
		CooldownSec = 15,
	},
	GARAGE_DOOR_AXIS = {
		Id = "GARAGE_DOOR_AXIS",
		MlCode = "BŘ ML P.14",
		Message = "Otevírání vrat přímo v ose vstupu bez kontroly teploty – riziko výšlehu a popálení!",
		Severity = "Danger",
		CooldownSec = 12,
	},
	PPV_NO_EXHAUST = {
		Id = "PPV_NO_EXHAUST",
		MlCode = "BŘ ML P.9",
		Message = "PPV ventilátor spuštěn bez vytvořeného odváděcího otvoru – kouř nemá kudy unikat.",
		Severity = "Warning",
		CooldownSec = 15,
	},
	PUMP_OVERPRESSURE = {
		Id = "PUMP_OVERPRESSURE",
		MlCode = "BŘ ML P.2",
		Message = "Nadměrný tlak čerpadla (> 10 bar) – hrozí pád hasiče zpětným rázem nebo prasknutí hadice!",
		Severity = "Danger",
		CooldownSec = 10,
	},
	NOZZLE_UNBRACED = {
		Id = "NOZZLE_UNBRACED",
		MlCode = "BŘ ML P.2",
		Message = "Vysoký průtok a tlak bez jištění druhým hasičem – hrozí vytržení proudnice!",
		Severity = "Warning",
		CooldownSec = 8,
	},
	HOSE_BURST = {
		Id = "HOSE_BURST",
		MlCode = "BŘ ML P.2",
		Message = "Hadice praskla vlivem nadměrného tlaku (> 12 bar)! Snižte otáčky a vyměňte vedení.",
		Severity = "Danger",
		CooldownSec = 15,
	},
} :: { [string]: Types.InstructorRuleDef }

return InstructorRules
