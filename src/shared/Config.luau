--!strict
-- Konfigurační konstanty pro simulátor FireTrainer v2 (JPO ČR)

local Config = {}

-- Hydraulika a vodní síť
Config.Water = {
	TANK_CAPACITY = 4000.0, -- litry v nádrži CAS
	HYDRANT_REFILL_RATE = 750.0, -- l/min při otevřeném hydrantu
	FLOW_RATES = { 50, 100, 150, 200, 250 }, -- l/min na kombinované proudnici C52
	DEFAULT_FLOW = 150,

	RPM = {
		MIN = 800,
		MAX = 2800,
		STEP = 100,
	},

	PRESSURE = {
		MIN_WORKING = 4.0, -- bar
		OPTIMAL_MIN = 6.0, -- bar
		OPTIMAL_MAX = 8.0, -- bar
		RECOIL_WARN = 8.0, -- bar
		DANGER_KNOCKDOWN = 10.0, -- bar
		BURST_THRESHOLD = 12.0, -- bar (po překročení hrozí prasknutí hadice)
		BURST_TIME_SEC = 4.0, -- jak dlouho musí tlak překračovat mez prasknutí
	},

	HOSE = {
		MAX_LENGTH_B = 20.0, -- m (jedna hadice B75)
		MAX_LENGTH_C = 20.0, -- m (jedna hadice C52)
		MAX_SECTIONS = 3, -- kolik hadic lze spojit za sebou v jednom vedení
		SAMPLE_INTERVAL = 1.5, -- m (rozestup bodů křivky při tažení)
		FRICTION_B_PER_20M = 0.6, -- bar při 400 l/min
		FRICTION_C_PER_20M = 1.2, -- bar při 250 l/min
	},

	RECOIL = {
		DANGER_FLOW = 150.0, -- l/min
		DANGER_PRESSURE = 8.0, -- bar
		KNOCKDOWN_DELAY = 3.0, -- s bez jištění H2 před pádem
	},
}

-- Tvary proudu proudnice
Config.NozzlePatterns = {
	COMPACT = "Compact",
	FOG = "Fog",
	SHIELD = "Shield",
}

-- Účinky hašení a chlazení podle tvaru proudu
Config.Fire = {
	TEMP_AMBIENT = 22.0, -- °C
	TEMP_IGNITION = 240.0, -- °C (pod touto teplotou plamen dočasně zhasne)
	TEMP_BOIL_EXPLOSION = 250.0, -- °C (vzkypění kapaliny kompaktním proudem)
	TEMP_EV_SAFE = 60.0, -- °C (hranice proti thermal runaway u EV baterie)
	TEMP_LPG_RELIEF = 95.0, -- °C (otevření pojistného ventilu LPG/CNG nádrže)
	TEMP_LPG_BLEVE = 220.0, -- °C (kritické přehřátí nádrže bez chlazení)

	TEMP_LPG_RESEAT = 70.0, -- °C (pojistný ventil se po ochlazení zase zavře)
	TEMP_LPG_VALVE_MELT = 180.0, -- °C (multiventil už nejde uzavřít, plyn musí vyhořet)

	RADIANT_DANGER_DIST = 6.5, -- m (sálavé teplo bez clony)
	RADIANT_SHIELD_FACTOR = 0.15, -- vodní clona 120° propustí jen 15 % sálání

	COOLING = {
		Compact = {
			HeatReduction = 18.0,
			FuelReduction = 3.0,
			GasCooling = 4.0,
			Distance = 20.0,
			HalfAngleDeg = 4.0,
		},
		Fog = {
			HeatReduction = 42.0,
			FuelReduction = 1.5,
			GasCooling = 36.0,
			Distance = 10.0,
			HalfAngleDeg = 25.0,
		},
		Shield = {
			HeatReduction = 12.0,
			FuelReduction = 0.0,
			GasCooling = 18.0,
			Distance = 3.5,
			HalfAngleDeg = 60.0,
		},
	},
}

-- Nádrž LPG (BŘ ML D.5). Časy jsou zkrácené, aby se scénář stihl za jedno cvičení
Config.Lpg = {
	START_TEMP = 40.0, -- °C na začátku scénáře
	HEAT_BY_FIRE = { -- °C/s od jednotlivých hořících ohnisek
		CabinFire = 0.15,
		EngineFire = 0.06,
		LpgTankFire = 0.19,
	},
	NATURAL_COOLING = 0.1, -- °C/s, když nic nehoří
	WATER_COOLING = { Compact = 3.0, Fog = 4.5, Shield = 1.5 }, -- °C/s při 150 l/min
	LEAK_PER_SEC = 0.2, -- % náplně/s při úniku z armatury
	RELIEF_PER_SEC = 0.6, -- % náplně/s přes otevřený pojistný ventil
	CLOUD_FILL_SEC = 14.0, -- za jak dlouho nehořící únik vytvoří výbušný oblak
	CLOUD_CLEAR_SEC = 25.0, -- za jak dlouho se oblak po uzavření rozptýlí
	JET_LENGTH = 11.0, -- studs, výšleh z pojistného ventilu dozadu od auta
	JET_RADIUS = 2.6,
	JET_DAMAGE = 20.0, -- za sekundu
	CLOUD_DAMAGE = 45.0,
	CLOUD_RADIUS = 11.0,
	BLEVE_DAMAGE = 110.0,
	BLEVE_RADIUS = 26.0,
}

-- Elektromobil (BŘ ML D.7)
Config.Ev = {
	SHOCK_DAMAGE = 15.0, -- za sekundu hašení vozidla pod napětím ze stanice
	TOXIC_DIST = 12.0, -- studs od hořící baterie
	TOXIC_DAMAGE = 3.0, -- za sekundu bez nasazené masky
	STABLE_WATCH_SEC = 30.0, -- sledování ochlazené baterie (ve skutečnosti 45 minut)
}

-- Backdraft v uzavřené garáži (BŘ ML P.14)
Config.Backdraft = {
	MIN_GAS_TEMP = 250.0, -- °C, pod touto teplotou nehrozí
	FULL_GAS_TEMP = 450.0,
	TRIGGER_RISK = 0.35,
	DELAY_SEC = 1.6, -- od otevření vrat do výšlehu
	LENGTH = 15.0, -- studs před vraty
	HALF_WIDTH = 5.0,
	DAMAGE = 70.0,
}

-- Dýchací technika (IDP / SCBA) a nebezpečí
Config.SCBA = {
	MAX_PRESSURE_BAR = 300.0,
	WARN_PRESSURE_BAR = 55.0, -- spuštění varovné píšťalky
	BASE_DRAIN_PER_SEC = 0.45, -- bar/s v klidu
	WORK_DRAIN_PER_SEC = 0.90, -- bar/s při běhu nebo práci s nářadím
	SMOKE_DAMAGE_PER_SEC = 8.0, -- poškození za sekundu v hustém kouři bez IDP
}

-- Taktická pravidla pro CAS a perimetr (BŘ ML O.5, O.14)
Config.Tactics = {
	CAS_MIN_SAFE_DISTANCE = 10.0, -- m (minimální bezpečný odstup CAS)
	CAS_LPG_SAFE_DISTANCE = 15.0, -- m (zvýšený odstup při plynu)
	CONE_MIN_COUNT = 2, -- minimální počet kuželů pro zpomalení AI provozu
	TRAFFIC_SPEED = 24.0, -- studs/s
	TRAFFIC_INTERVAL = 9.0, -- s mezi auty
}

return Config
