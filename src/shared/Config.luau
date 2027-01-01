--!strict
-- Konfigurační konstanty pro simulátor FireTrainer v2 (JPO ČR)

local Config = {}

-- Měřítko světa: postava má 5,2 studs (1,8 m) a auto 12,6 studs (4,6 m)
Config.STUDS_PER_METER = 2.8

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

	-- Čerpadlo podle návodu k nástavbě THT CAS 30 (PKA 3000)
	PUMP = {
		PTO_MAX_RPM = 1000, -- pomocný pohon se zapíná jen při volnoběžných otáčkách
		PRIME_SEC = 6.0, -- zavodnění čerpadla samospádem z nádrže
		PRIME_VACUUM_SEC = 2.0, -- zavodnění s vývěvou v poloze AUT
		DRAIN_SEC = 3.0, -- za jak dlouho běžící čerpadlo bez přívodu ztratí vodu
		DRY_WARN_SEC = 30.0,
		DRY_LIMIT_SEC = 60.0, -- čerpadlo smí běžet bez vody nejvýš 60 s
		PRESETS = { 4, 6, 8 }, -- bar, předvolby automatické regulace tlaku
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
		SECTION_METERS = 20.0, -- m, délka jedné hadice B75 i C52
		SECTION_LENGTH = 20.0 * 2.8, -- studs, tatáž délka v měřítku světa
		MAX_SECTIONS = 6, -- kolik hadic lze spojit za sebou v jednom vedení (tolik jich od každého typu veze CAS)
		SAMPLE_INTERVAL = 2.5, -- studs (rozestup bodů křivky při tažení)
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

	RADIANT_DANGER_DIST = 6.5, -- studs (sálavé teplo bez clony)
	RADIANT_SHIELD_FACTOR = 0.15, -- vodní clona 120° propustí jen 15 % sálání

	COOLING = {
		-- Plný proud: průrazný, ohnisko hasí podobně rychle jako mlha, ale musí se do něj trefit.
		-- Letí po balistické dráze (WaterJet), dostřik určuje tlak
		Compact = {
			HeatReduction = 30.0,
			FuelReduction = 6.0,
			GasCooling = 4.0,
			Distance = 160.0, -- studs, nejdelší počítaná dráha
			HalfAngleDeg = 2.5, -- tříštění proudu s délkou dráhy
		},
		Fog = {
			HeatReduction = 42.0,
			FuelReduction = 1.5,
			GasCooling = 36.0,
			Distance = 9.0 * 2.8, -- studs, tedy 9 m
			FullDistance = 10.0, -- studs, do této vzdálenosti má plný účinek
			FarEffect = 0.75, -- podíl účinku na konci dosahu: kapky se cestou rozptýlí a odpaří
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

type ExtinguisherAgent = {
	SPRAY_SEC: number,
	Distance: number,
	HalfAngleDeg: number,
	HeatLoss: { [string]: number },
	FuelLoss: { [string]: number },
	ENCLOSED_HEAT_LOSS: number?,
	REKINDLE_SEC: number,
}

-- Přenosné hasicí přístroje. HeatLoss (°C/s) a FuelLoss (jednotky paliva/s) podle druhu požáru.
-- Prášek ani CO2 nechladí: pevná látka po sražení plamene žhne a bez vody se znovu rozhoří
Config.Extinguisher = {
	Agents = {
		HasiciPrasek = {
			SPRAY_SEC = 18.0, -- na jak dlouho vystačí celá náplň 6 kg
			Distance = 5.5 * 2.8, -- studs, tedy 5,5 m
			HalfAngleDeg = 11.0,
			HeatLoss = { Solid = 120.0, Liquid = 120.0, GasLeak = 170.0, BatteryHV = 60.0 },
			FuelLoss = { Solid = 2.0, Liquid = 13.0 },
			REKINDLE_SEC = 25.0,
		},
		HasiciCO2 = {
			SPRAY_SEC = 14.0, -- náplň 5 kg
			Distance = 3.0 * 2.8, -- studs, tedy 3 m
			HalfAngleDeg = 14.0,
			HeatLoss = { Solid = 60.0, Liquid = 100.0, GasLeak = 40.0, BatteryHV = 40.0 },
			FuelLoss = { Liquid = 9.0 },
			ENCLOSED_HEAT_LOSS = 110.0, -- uzavřený motorový prostor, kde se plyn drží
			REKINDLE_SEC = 12.0,
		},
	} :: { [string]: ExtinguisherAgent },
	FLAME_FLOOR = 280.0, -- °C, níž hasivo nesrazí baterii (a CO2 ani hořící únik plynu)
	GLOW_HEAT = 225.0, -- °C, teplota žhnoucího ohniska bez plamene
	GLOW_SAFE = 120.0, -- °C, pod touto teplotou je ohnisko dohašené vodou
	REKINDLE_HEAT = 330.0, -- °C po opětovném rozhoření
	READY_DIST = 10.0, -- m od auta, kde musí přístroj ležet jako připravená ochrana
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
	LEAK_PER_SEC = 0.5, -- % náplně/s při úniku z armatury; hořící plyn tak vyhoří asi za 3,5 minuty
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
	STABLE_WATCH_SEC = 30.0, -- sledování ochlazené baterie (ve skutečnosti 45 minut)
}

-- Backdraft v uzavřené garáži (BŘ ML P.14)
Config.Backdraft = {
	MIN_GAS_TEMP = 250.0, -- °C, pod touto teplotou nehrozí
	FULL_GAS_TEMP = 450.0,
	TRIGGER_RISK = 0.35,
	DELAY_SEC = 4.5, -- od otevření vrat (silný černý dým) do výšlehu
	LENGTH = 15.0, -- studs před vraty
	HALF_WIDTH = 5.0,
	DAMAGE = 70.0,
}

-- Nastavovací žebřík (CŘ DR5/14). Délky ve studs
Config.Ladder = {
	SNAP_DISTANCE = 9.0, -- jak daleko od okna lze kliknout, aby se žebřík ustavil pod něj
	LEAN_DEG = 14.0, -- sklon od svislice
	OVERLAP = 1.5, -- přesah nad parapet
	CLIMB_HEIGHT = 4.6, -- od této výšky těla je hasič na žebříku, ne na zemi
	DONE_HEIGHT = 9.0, -- výstup k oknu v patře
	HOLD_DISTANCE = 7.0, -- kolega jistící patky
	FLAME_DAMAGE = 9.0, -- za sekundu nad hořícím oknem
}

-- Požár rodinného domu (BŘ ML O.6, P.12, N.14)
Config.House = {
	SURVEY_RADIUS = 8.0, -- studs od středu každé strany domu
	SHOCK_DAMAGE = 8.0, -- za sekundu hašení vodou při zapnuté elektřině
	FVE_SAFE_DIST = 14.0, -- studs (5 m) pro hašení FVE roztříštěným proudem (BŘ ML P.47 / P.25)
	CLOUD_FILL_SEC = 14.0, -- sražený plamen při otevřeném HUP: doba do výbušné směsi
	CLOUD_CLEAR_SEC = 20.0,
	CLOUD_DAMAGE = 60.0,
	CLOUD_RADIUS = 18.0,
	ALONE_SEC = 6.0, -- jak dlouho může být v domě jediný hasič bez upozornění
}

-- Tlaková láhev acetylenu v požáru dílny (BŘ ML P.33)
Config.Acetylene = {
	HEAT_PER_FIRE = 0.30, -- °C/s na každé hořící ohnisko po otevření vrat (3+ minuty do výbuchu)
	CLOSED_FACTOR = 0.4, -- pomalejší ohřev při zavřených vratech
	DECOMP_TEMP = 100.0, -- °C, práh samovolného tepelného rozkladu
	SELF_HEAT_RATE = 0.20, -- °C/s při rozkladu i bez ohně
	COOLING_RATE = 0.8, -- °C/s přirozené chladnutí pod prahem rozkladu
	HOT_WARN_TEMP = 95.0, -- °C, varování při přiblížení
	EXPLODE_TEMP = 240.0, -- °C, výbuch láhve
	SAFE_TEMP = 50.0, -- °C, bezpečná teplota pro sledování
	WATCH_SEC = 15.0, -- s sledování stability teploty po uhašení
}

-- Nehoda nákladního auta s únikem neznámé látky (BŘ ML L.1)
Config.Incident = {
	SITE_Z = -120.0, -- studs, blíž ke konci silnice, aby se CAS vešla do odstupu
	CAS_DISTANCE = 100.0, -- m, odstup CAS, dokud látka není určená
	ZONE_RADIUS = 15.0, -- m, předběžná nebezpečná zóna, páska musí stát aspoň tak daleko
	ZONE_BINS = 72, -- na kolik výsečí se obvod dělí při kontrole pásky
	ZONE_GAP_BINS = 2, -- kolik výsečí smí zůstat bez pásky (mezera u posledního sloupku)
	DECON_BAND = 8.0, -- m, jak daleko za hranicí zóny smí stát dekontaminační stanoviště
	WIND_SHIFT_SEC = 240.0, -- od začátku zásahu, kdy se vítr začne stáčet
	WIND_TURN_SEC = 20.0, -- jak dlouho se vítr stáčí
	WIND_TURN_DEG = 75.0,
	WIND_CHECK_SEC = 45.0, -- do kdy si má družstvo změny větru všimnout bez upozornění
	UNIT_SEC = 120.0, -- od přivolání do příjezdu předurčené jednotky (zkrácený čas)
	UNIT_GAP = 30.0, -- studs mezi středem první CAS a středem vozu, který zastaví za ní
	UNIT_RUN = 150.0, -- studs, z jaké dálky vůz předurčené jednotky přijíždí
	UNIT_SPEED = 22.0, -- studs/s, průměr při příjezdu
	HAZARD_DAMAGE = 6.0, -- poškození/s v nebezpečné zóně bez masky IDP
	PUDDLE_DAMAGE = 8.0, -- poškození/s při stání v uniklé žíravině
}

-- Vysílačka velitele (RadioService)
Config.Radio = {
	TALK_SEC = 1.6, -- s mezi replikami hovoru s KOPIS
	ARRIVAL_REMIND_SEC = 60.0, -- od zaparkování CAS do upozornění, že chybí hlášení o příjezdu
	AMBULANCE_REMIND_SEC = 15.0, -- od vynesení osoby do upozornění, že nikdo nevolal záchrannou službu
	LOCALIZED_SHARE = 0.5, -- lokalizace: hoří nejvýš tento podíl původních ohnisek
}

-- Únik plynu z poškozeného plynovodu / výkopu (BŘ ML P.45, N.16)
Config.GasPipe = {
	CAS_DISTANCE = 50.0, -- m, odstup CAS na návětrné straně
	ZONE_RADIUS = 25.0, -- m, nebezpečná zóna
	LEL_RADIUS = 32.0, -- m, dosah měřitelné koncentrace % DMV
}

-- Průmyslový komplex (továrna): únik amoniaku (ML L.15), chloru (ML L.16), hořlavých prachů (ML P.34) a planý poplach EPS
Config.Factory = {
	CAS_DISTANCE = 50.0, -- m
	ZONE_RADIUS = 20.0, -- m, nebezpečná zóna při úniku amoniaku
	AMMONIA_RADIUS = 22.0, -- m, dosah čpavkového mraku
	AMMONIA_DAMAGE = 7.0, -- poškození/s bez masky IDP v mraku
	CHLORINE_ZONE_RADIUS = 30.0, -- m, předběžná nebezpečná zóna chloru (ML L.16)
	CHLORINE_RADIUS = 26.0, -- m, dosah chlorového mraku (těžší než vzduch)
	CHLORINE_DAMAGE = 9.0, -- poškození/s bez masky IDP v mraku chloru
	DUST_CAS_DISTANCE = 25.0, -- m, odstup CAS u požáru hořlavých prachů (ML P.34)
}

-- Požár trafostanice a spadlý vodič vn 22 kV (BŘ ML N.14). Vzdálenosti v metrech, časy jsou zkrácené
Config.Trafo = {
	LINE_X = 24.0, -- studs, osa vedení podél silnice (TrafoBuilder)
	ZONE_RADIUS = 30.0, -- m, zákaz přístupu ke spadlému vodiči vn; do 30 m od vedení se nesmí ani plným proudem
	ZONE_TOLERANCE = 1.0, -- m, o kolik smí hasič hranici přešlápnout při natahování pásky bez upozornění
	ZONE_BINS = 72,
	ZONE_GAP_BINS = 2,
	STEP_RADIUS = 20.0, -- m, dosah krokového napětí
	STEP_DAMAGE = 45.0, -- za sekundu běžné chůze těsně u vodiče
	SAFE_SPEED = 5.0, -- studs/s, krátké kroky pod touto rychlostí neškodí
	SHORT_STEP_SPEED = 3.5, -- studs/s
	TOUCH_DIST = 1.26, -- m, minimální vzdálenost Dv u 22 kV pro osoby bez elektrotechnické kvalifikace
	TOUCH_DAMAGE = 200.0,
	WATER_DAMAGE = 40.0, -- za sekundu hašení vodou pod napětím
	STATION_ZONE = 7.0, -- m, ochranné pásmo stožárové stanice
	REIGNITE_SEC = 8.0, -- za jak dlouho oblouk znovu zapálí olej, dokud je stanice pod napětím
	SURVEY_FAR = 70.0, -- m od vodiče, odkud je ještě vše vidět
	COVER_REACH = 50.0, -- m od středu zóny, kde čeká trojitá ochrana
	MASK_DIST = 34.0, -- studs od trafostanice
	UTILITY_SEC = 45.0, -- příjezd provozovatele sítě od zavolání
	SWITCH_SEC = 20.0, -- vypnutí, zajištění a zkratování vedení
	UTILITY_GAP = 26.0, -- studs za středem CAS
	UTILITY_RUN = 150.0,
	UTILITY_SPEED = 22.0,
}

-- Dýchací technika (IDP / SCBA) a nebezpečí
Config.SCBA = {
	MAX_PRESSURE_BAR = 300.0,
	WARN_PRESSURE_BAR = 55.0, -- tlak v lahvi, od kterého píská varovná píšťala
	BASE_DRAIN_PER_SEC = 0.45, -- bar/s v klidu
	WORK_DRAIN_PER_SEC = 0.90, -- bar/s při běhu nebo práci s nářadím
	SUFFOCATION_DAMAGE_PER_SEC = 8.0, -- s nasazenou maskou a prázdnou lahví, kdekoli
	SMOKE_DAMAGE_PER_SEC = 8.0, -- poškození za sekundu v hustém kouři bez IDP
}

-- Zplodiny u hořícího auta a při hašení venku (BŘ ML N.3, N.13)
Config.FireSmoke = {
	CAR_DIST = 12.0, -- studs od hořícího ohniska auta
	DAMAGE_PER_SEC = 3.0, -- bez nasazené masky IDP
}

-- Otevírání dveří a vrat do hořícího prostoru (BŘ ML P.8)
Config.Entry = {
	CHARGED_LINE_DIST = 18.0, -- studs od dveří, kde musí být proudnice pod tlakem
}

-- Taktická pravidla pro CAS a perimetr (BŘ ML O.5, O.14)
Config.Tactics = {
	CAS_MIN_SAFE_DISTANCE = 10.0, -- m (minimální bezpečný odstup CAS)
	TAPE_MAX_SPAN = 24.0, -- studs mezi dvěma sloupky pásky
}

-- Silnice vede podél osy Z; na straně +Z je delší, aby bylo odkud přijet
Config.Road = {
	NEAR_END = 235.0, -- studs od středu k -Z
	FAR_END = 535.0, -- studs od středu k +Z
	GROUND_SIZE = 1400.0,
}

-- Zjednodušené řízení CAS (DriveService, DriveController). Délky ve studs, rychlosti ve studs/s
Config.Drive = {
	START = Vector3.new(7, 0, 470), -- začátek jízdy v pravém pruhu, čelem k místu zásahu
	CHASSIS_Y = 1.6, -- podvozek vůči středu vozu na vozovce, viz CasBuilder.Build
	CHASSIS_Z = -1.4,
	WHEELBASE = 13.5,
	REAR_AXLE = 6.0, -- zadní náprava za podvozkem
	MAX_SPEED = 38.9, -- 50 km/h
	MAX_REVERSE = 11.7, -- 15 km/h
	ACCEL = 9.0,
	BRAKE = 24.0,
	COAST = 3.5, -- zpomalení bez plynu
	STEER_DEG = 34.0, -- rejd při nízké rychlosti
	STEER_RATE = 1.9, -- změna rejdu za sekundu (1 = plný rejd)
	LATERAL = 13.0, -- největší dostředivé zrychlení, za rychlé jízdy omezuje rejd
	EDGE = 640.0, -- kam až od středu mapy jde dojet
	PARK_SPEED = 1.5, -- pod touto rychlostí jde zařadit P
}

-- Provoz na silnici (BŘ ML O.14, N.10). Vzdálenosti ve studs, rychlosti ve studs/s
Config.Traffic = {
	FIRST_CAR_SEC = 40.0, -- s od zaparkování CAS, než k místu zásahu dojede první auto (z druhého směru o 5 s později)
	INTERVAL_MIN = 7.0, -- s mezi auty v jednom směru
	INTERVAL_MAX = 14.0,
	MAX_PER_DIRECTION = 4,
	LANE_X = 10.9, -- objíždění místa zásahu krajem vozovky
	LANE_X_GARAGE = 7.0, -- vpravo zasahuje do krajnice zeď garáže
	SPEED = 36.0, -- 46 km/h
	SPEED_BEACONS = 20.0, -- řidič vidí majáky CAS
	ACCEL = 9.0,
	BRAKE = 20.0,
	SIGHT = 55.0, -- na jakou vzdálenost si řidič všimne překážky bez výstrahy
	GAP = 9.0, -- odstup od nárazníku k překážce
	CLOSE_MARKERS = 2, -- kolik kuželů nebo sloupků pásky uzavře směr
	MARKER_MIN_AHEAD = 6.0, -- o kolik musí stát před místem zásahu
	HIT_DAMAGE = 1.6, -- poškození na studs/s rychlosti auta
}

return Config
