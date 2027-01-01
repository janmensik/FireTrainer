--!strict
-- Dodávky složek, které přivolá velitel: sanitka (zaparkovaná má otevřenou záď a vystavená nosítka), policie a technici.
-- Místní souřadnice: vpředu -Z, y = 0 na zemi.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))
local VehicleParts = require(script.Parent:WaitForChild("VehicleParts"))

local VanBuilder = {}

export type Style = {
	Paint: Color3,
	Band: Color3, -- hlavní pruh na boku
	Line: Color3, -- úzké linky kolem pruhu
	Sign: string,
	SignColor: Color3,
	Number: string,
	Plate: string,
	Beacon: Color3?, -- barva majáků, výchozí modrá
}

local DARK = Color3.fromRGB(26, 27, 30)
local BLACK = Color3.fromRGB(14, 15, 17)
local GLASS = Color3.fromRGB(30, 40, 48)
local LAMP = Color3.fromRGB(246, 242, 226)
local RED = Color3.fromRGB(165, 16, 20)
local AMBER = Color3.fromRGB(240, 140, 25)
local BLUE = Color3.fromRGB(30, 90, 255)
local STEEL = Color3.fromRGB(176, 180, 186)
local WHITE = Color3.fromRGB(240, 241, 242)
local METAL = Enum.Material.Metal
local NEON = Enum.Material.Neon
local FLAT: ModelKit.Opts = { Shadow = false }
local GLOSS: ModelKit.Opts = { Refl = 0.18, Shadow = false }
local PAINT: ModelKit.Opts = { Refl = 0.05 }
local HULL: ModelKit.Opts = { Trans = 1, Collide = true, Shadow = false }

local HALF = 2.85 -- polovina šířky
local ROOF = 7.3
local BACK = 7.0
local FRONT_ARCH: ModelKit.Arch = { Z = -5.5, Y = 1.1, R = 1.3 }
local REAR_ARCH: ModelKit.Arch = { Z = 4.0, Y = 1.1, R = 1.3 }

local function v2(x: number, y: number): Vector2
	return Vector2.new(x, y)
end

-- Deska mezi dvěma body bočního profilu přes celou šířku vozu (kapota, čelní sklo, střecha)
local function slab(k: ModelKit.Kit, name: string, z0: number, y0: number, z1: number, y1: number, width: number, thick: number, color: Color3, material: Enum.Material?, opts: ModelKit.Opts?): CFrame
	local a, b = Vector3.new(0, y0, z0), Vector3.new(0, y1, z1)
	local cf = CFrame.lookAt((a + b) / 2, a)
	k:block(name, Vector3.new(width, thick, (b - a).Magnitude + 0.04), cf, color, material, opts)
	return cf
end

-- Šesticípá modrá hvězda záchranné služby na svislé ploše boku
local function star(k: ModelKit.Kit, x: number, y: number, z: number, size: number)
	for i = 0, 2 do
		k:block("Hvezda", Vector3.new(0.04, size, size * 0.3), CFrame.new(x, y, z) * CFrame.Angles(i * math.pi / 3, 0, 0), Color3.fromRGB(24, 74, 170), nil, FLAT)
	end
	k:block("HvezdaHul", Vector3.new(0.05, size * 0.66, size * 0.07), CFrame.new(x, y, z), WHITE, nil, FLAT)
end

local function side(k: ModelKit.Kit, s: number, style: Style)
	local profile = { v2(-8.0, 3.0), v2(-7.5, 3.55), v2(-5.7, 4.05), v2(-3.6, 6.75), v2(-2.6, ROOF - 0.15), v2(-1.4, ROOF), v2(BACK, ROOF) }
	k:sidePanel("Bok", profile, 0.95, { FRONT_ARCH, REAR_ARCH }, s * (HALF - 0.1), 0.2, style.Paint, nil, PAINT)
	for _, arch in ipairs({ FRONT_ARCH, REAR_ARCH }) do
		k:archTrim("LemBlatniku", arch, s * (HALF - 0.08), 0.26, 0.12, DARK)
		k:block("Podbeh", Vector3.new(0.1, 1.5, 2.6), CFrame.new(s * (HALF - 1.05), 1.7, arch.Z), BLACK, nil, FLAT)
		VehicleParts.TruckWheel(k, "Kolo", 2.2, 0.75, CFrame.new(s * (HALF - 0.45), 1.1, arch.Z), s, false)
	end
	local x = s * (HALF + 0.01)
	local face = if s < 0 then Enum.NormalId.Left else Enum.NormalId.Right
	k:block("Prah", Vector3.new(0.24, 0.34, 6.7), CFrame.new(s * (HALF - 0.06), 0.95, -0.75), DARK, nil, FLAT)

	-- Okno předních dveří a trojúhelníkové okénko před ním
	local plane = ModelKit.sidePlane(x)
	k:poly("BocniSklo", { v2(-5.0, 4.15), v2(-1.9, 4.15), v2(-1.9, 6.3), v2(-3.45, 6.3) }, 0.05, plane, GLASS, Enum.Material.Glass, GLOSS)
	k:block("RamOkna", Vector3.new(0.07, 2.2, 0.08), CFrame.new(x, 5.2, -4.0 + 0.1), DARK, nil, FLAT)
	-- Mléčné okno posuvných dveří
	k:block("OknoAmbulance", Vector3.new(0.05, 1.3, 2.5), CFrame.new(x, 5.45, 0.1), Color3.fromRGB(196, 206, 212), Enum.Material.Glass, GLOSS)
	-- Spáry dveří, vodicí lišta a kliky
	for _, z in ipairs({ -4.95, -1.6, 1.75 }) do
		k:block("SparaDveri", Vector3.new(0.03, if z < -4 then 2.6 else 5.6, 0.05), CFrame.new(x, if z < -4 then 2.85 else 4.1, z), BLACK, nil, FLAT)
	end
	k:block("ListaDveri", Vector3.new(0.05, 0.1, 5.0), CFrame.new(x, 4.55, 4.3), DARK, nil, FLAT)
	for _, z in ipairs({ -2.1, -1.1 }) do
		k:block("Klika", Vector3.new(0.12, 0.14, 0.6), CFrame.new(x + s * 0.03, 3.75, z), DARK, nil, FLAT)
	end

	-- Reflexní pruh s linkami, nápis, číslo a znak
	for _, band in ipairs({ { -7.35, -6.85 }, { -4.15, 2.65 }, { 5.35, BACK - 0.05 } }) do
		local mid, len = (band[1] + band[2]) / 2, band[2] - band[1]
		k:block("Pruh", Vector3.new(0.03, 0.75, len), CFrame.new(x, 2.45, mid), style.Band, nil, FLAT)
	end
	k:block("PruhNadKolem", Vector3.new(0.03, 0.24, 2.8), CFrame.new(x, 2.7, 4.0), style.Band, nil, FLAT)
	k:block("Linka", Vector3.new(0.03, 0.1, 11.1), CFrame.new(x, 2.94, 1.4), style.Line, nil, FLAT)
	k:block("Linka", Vector3.new(0.03, 0.1, 6.8), CFrame.new(x, 1.96, -0.75), style.Line, nil, FLAT)
	local sign = k:block("NapisDeska", Vector3.new(0.03, 0.62, 7.0), CFrame.new(x, 6.62, 2.7), style.Paint, nil, FLAT)
	ModelKit.label(sign, face, style.Sign, style.SignColor)
	local number = k:block("CisloDeska", Vector3.new(0.03, 1.25, 2.6), CFrame.new(x, 3.65, 5.35), style.Paint, nil, FLAT)
	ModelKit.label(number, face, style.Number, style.SignColor)

	-- Zrcátko, obrysová světla
	k:tube("ZrcatkoRameno", Vector3.new(s * HALF, 4.4, -4.7), Vector3.new(s * (HALF + 0.55), 4.7, -4.85), 0.14, DARK, nil, FLAT)
	k:block("Zrcatko", Vector3.new(0.5, 1.05, 0.35), CFrame.new(s * (HALF + 0.6), 4.95, -4.9), DARK, nil, FLAT)
	k:block("ZrcatkoSklo", Vector3.new(0.4, 0.9, 0.04), CFrame.new(s * (HALF + 0.6), 4.95, -4.71), Color3.fromRGB(170, 185, 195), Enum.Material.Glass, GLOSS)
	k:block("Odrazka", Vector3.new(0.03, 0.12, 0.3), CFrame.new(x, 1.45, 1.9), AMBER, nil, FLAT)
	k:block("BocniMajak", Vector3.new(0.12, 0.22, 0.9), CFrame.new(x, 6.95, 5.9), style.Beacon or BLUE, NEON, FLAT)
end

local function nose(k: ModelKit.Kit, style: Style)
	local w = HALF * 2 - 0.3
	slab(k, "Kapota", -7.5, 3.52, -5.65, 4.02, w, 0.14, style.Paint, nil, PAINT)
	k:block("CeloHorni", Vector3.new(w, 0.8, 0.5), CFrame.new(0, 3.1, -7.62), style.Paint, nil, PAINT)
	k:plan("Naraznik", HALF * 2 + 0.04, 0.95, 1.5, 0.5, CFrame.new(0, 1.35, -7.45), DARK, nil, FLAT)
	k:plan("NaraznikHorni", HALF * 2, 0.95, 1.2, 0.45, CFrame.new(0, 2.3, -7.4), style.Paint, nil, PAINT)
	k:block("Maska", Vector3.new(2.9, 0.95, 0.1), CFrame.new(0, 2.75, -8.02), BLACK, nil, FLAT)
	for i = 0, 2 do
		k:block("ZebroMasky", Vector3.new(2.8, 0.07, 0.08), CFrame.new(0, 2.45 + i * 0.3, -8.07), STEEL, METAL, FLAT)
	end
	for _, s in ipairs({ -1, 1 }) do
		k:block("Svetlomet", Vector3.new(1.05, 0.85, 0.12), CFrame.new(s * 2.05, 2.85, -7.98), Color3.fromRGB(60, 66, 74), Enum.Material.Glass, GLOSS)
		k:cyl("SvetlometCocka", 0.08, 0.5, CFrame.new(s * 1.95, 2.9, -8.05) * CFrame.Angles(0, math.rad(90), 0), LAMP, NEON, FLAT)
		k:block("Blinkr", Vector3.new(0.95, 0.12, 0.06), CFrame.new(s * 2.05, 2.5, -8.05), AMBER, nil, FLAT)
		k:block("PredniMajak", Vector3.new(0.5, 0.18, 0.08), CFrame.new(s * 1.0, 2.05, -8.04), style.Beacon or BLUE, NEON, FLAT)
		k:cyl("Mlhovka", 0.06, 0.34, CFrame.new(s * 2.0, 1.35, -8.22) * CFrame.Angles(0, math.rad(90), 0), LAMP, Enum.Material.Glass, GLOSS)
	end
	VehicleParts.Plate(k, CFrame.new(0, 1.4, -8.24), style.Plate, false)

	-- Čelní sklo se stěrači, kabina za ním, nástavba střechy
	slab(k, "CelniRam", -5.7, 4.0, -3.55, 6.78, w, 0.12, style.Paint, nil, PAINT)
	local glass = slab(k, "CelniSklo", -5.5, 4.34, -3.75, 6.6, w - 0.35, 0.1, GLASS, Enum.Material.Glass, GLOSS)
	k:block("CelniSkloLesk", Vector3.new(w - 0.35, 0.04, 2.8), glass * CFrame.new(0, 0.06, 0), GLASS, Enum.Material.Glass, GLOSS)
	for _, x in ipairs({ -1.9, 0.3 }) do
		k:tube("Sterac", (glass * CFrame.new(x, 0.12, -1.38)).Position, (glass * CFrame.new(x + 1.7, 0.12, -0.95)).Position, 0.06, BLACK, nil, FLAT)
	end
	k:block("PalubniDeska", Vector3.new(w, 0.5, 1.2), CFrame.new(0, 3.85, -5.1), BLACK, nil, FLAT)
	for _, x in ipairs({ -1.4, 1.4 }) do
		k:block("Sedadlo", Vector3.new(1.4, 2.2, 0.4), CFrame.new(x, 4.0, -2.4), DARK, Enum.Material.Fabric, FLAT)
	end
	slab(k, "Strecha", -3.6, 6.76, -2.6, ROOF - 0.14, w, 0.14, style.Paint, nil, PAINT)
	slab(k, "Strecha", -2.6, ROOF - 0.14, -1.4, ROOF, w, 0.14, style.Paint, nil, PAINT)

	-- Majáková rampa: tmavý střed s nápisem a modré kryty po stranách
	k:block("RampaPatka", Vector3.new(4.2, 0.2, 0.7), CFrame.new(0, ROOF + 0.05, -1.5), DARK, nil, FLAT)
	local bar = k:block("RampaStred", Vector3.new(2.4, 0.5, 0.8), CFrame.new(0, ROOF + 0.4, -1.5), style.Paint, nil, FLAT)
	ModelKit.label(bar, Enum.NormalId.Front, style.Number, style.SignColor)
	for _, s in ipairs({ -1, 1 }) do
		k:plan("Majak", 1.25, 0.5, 0.9, 0.3, CFrame.new(s * 1.8, ROOF + 0.4, -1.5), style.Beacon or BLUE, NEON, FLAT)
	end
end

-- open: otevřené zadní dveře a vybavený ošetřovací prostor sanitky
local function back(k: ModelKit.Kit, style: Style, open: boolean?)
	local w = HALF * 2 - 0.3
	k:block("Strecha", Vector3.new(w, 0.16, BACK + 1.42), CFrame.new(0, ROOF - 0.06, (BACK - 1.42) / 2), style.Paint, nil, PAINT)
	k:block("Podlaha", Vector3.new(w, 0.3, BACK + 6), CFrame.new(0, 1.45, (BACK - 6) / 2), DARK, nil, FLAT)
	k:block("Podvozek", Vector3.new(2.8, 0.6, 13), CFrame.new(0, 1.0, -0.4), BLACK, METAL, FLAT)
	k:block("Prepazka", Vector3.new(w, 5.5, 0.12), CFrame.new(0, 4.4, -1.85), WHITE, nil, FLAT)
	k:block("Klimatizace", Vector3.new(2.6, 0.35, 2.2), CFrame.new(0, ROOF + 0.17, 2.4), WHITE, nil)
	k:plan("NaraznikZadni", HALF * 2, 0.6, 0.9, 0.3, CFrame.new(0, 1.15, BACK + 0.1), DARK, nil, FLAT)
	VehicleParts.Plate(k, CFrame.new(0, 1.18, BACK + 0.57), style.Plate, true)
	k:block("ZadniMajak", Vector3.new(3.6, 0.28, 0.2), CFrame.new(0, ROOF + 0.12, BACK - 0.1), style.Beacon or BLUE, NEON, FLAT)
	k:block("ZadniPreklad", Vector3.new(w, 0.5, 0.16), CFrame.new(0, ROOF - 0.35, BACK - 0.06), style.Paint, nil, PAINT)
	for _, s in ipairs({ -1, 1 }) do
		k:block("ZadniSloupek", Vector3.new(0.35, 5.6, 0.16), CFrame.new(s * (HALF - 0.17), 4.4, BACK - 0.04), style.Paint, nil, PAINT)
		k:block("ZadniSvetlo", Vector3.new(0.3, 1.0, 0.1), CFrame.new(s * (HALF - 0.17), 2.9, BACK + 0.08), RED, nil, FLAT)
		k:block("ZadniBlinkr", Vector3.new(0.3, 0.35, 0.1), CFrame.new(s * (HALF - 0.17), 3.6, BACK + 0.08), AMBER, nil, FLAT)
		-- Dveřní křídlo: počátek v závěsu, otevřené se odklopí ven podél boku
		local width = HALF - 0.36
		local hinge = CFrame.new(s * (HALF - 0.34), 4.3, BACK + 0.02) * CFrame.Angles(0, if open then s * math.rad(100) else 0, 0)
		local door = hinge * CFrame.new(-s * width / 2, 0, 0)
		k:block("ZadniDvere", Vector3.new(width - 0.03, 5.3, 0.16), door, style.Paint, nil, PAINT)
		k:block("ZadniOkno", Vector3.new(width - 0.7, 1.7, 0.2), door * CFrame.new(0, 1.25, 0), GLASS, Enum.Material.Glass, GLOSS)
		k:block("ZadniPruh", Vector3.new(width - 0.05, 0.75, 0.2), door * CFrame.new(0, -1.85, 0), style.Band, nil, FLAT)
		k:block("ZadniKlika", Vector3.new(0.14, 0.7, 0.26), door * CFrame.new(-s * (width / 2 - 0.25), -0.6, 0), DARK, nil, FLAT)
	end
	if not open then
		return
	end
	-- Ošetřovací prostor: skříňky, police, sedačka, kyslík a stropní světlo
	k:block("Interier", Vector3.new(0.08, 5.3, BACK + 1.7), CFrame.new(-(HALF - 0.26), 4.4, 2.6), WHITE, nil, FLAT)
	k:block("Interier", Vector3.new(0.08, 5.3, BACK + 1.7), CFrame.new(HALF - 0.26, 4.4, 2.6), WHITE, nil, FLAT)
	k:block("PodlahaInterieru", Vector3.new(w - 0.2, 0.06, BACK + 1.7), CFrame.new(0, 1.64, 2.6), Color3.fromRGB(96, 116, 130), nil, FLAT)
	k:block("Skrinka", Vector3.new(1.0, 2.2, 5.6), CFrame.new(-2.05, 2.75, 1.6), Color3.fromRGB(214, 220, 224), nil, FLAT)
	k:block("SkrinkaHorni", Vector3.new(0.9, 1.1, 7), CFrame.new(-2.1, 6.2, 2.2), Color3.fromRGB(214, 220, 224), nil, FLAT)
	for i = 0, 3 do
		k:block("Zasuvka", Vector3.new(0.05, 0.06, 1.2), CFrame.new(-1.53, 2.3 + (i % 2) * 0.8, 0.2 + math.floor(i / 2) * 2.6), DARK, nil, FLAT)
	end
	k:block("Sedacka", Vector3.new(1.3, 0.35, 1.5), CFrame.new(1.8, 3.0, 1.4), Color3.fromRGB(40, 70, 120), nil, FLAT)
	k:block("SedackaOpera", Vector3.new(0.3, 2.0, 1.5), CFrame.new(2.35, 4.1, 1.4), Color3.fromRGB(40, 70, 120), nil, FLAT)
	k:post("Kyslik", 2.6, 0.55, CFrame.new(2.1, 3.0, -1.2), Color3.fromRGB(236, 238, 240), METAL, FLAT)
	local lamp = k:block("StropniSvetlo", Vector3.new(0.7, 0.06, 5), CFrame.new(0, ROOF - 0.2, 2.8), LAMP, NEON, FLAT)
	local light = Instance.new("PointLight")
	light.Range = 12
	light.Brightness = 0.9
	light.Parent = lamp
end

local ASSET_FOR_SIGN: { [string]: { Name: string, Hull: Vector3, HullY: number } } = {
	["POLICIE"] = { Name = "PoliceCar", Hull = Vector3.new(6.4, 4.7, 14.4), HullY = 2.4 },
	["ZDRAVOTNICKÁ ZÁCHRANNÁ SLUŽBA"] = { Name = "AmbulanceVan", Hull = Vector3.new(6.9, 7.2, 15.9), HullY = 3.6 },
	["ELEKTŘINA - PORUCHOVÁ SLUŽBA"] = { Name = "UtilityVan", Hull = Vector3.new(6.0, 6.5, 16.4), HullY = 3.3 },
	["PLYN - POHOTOVOSTNÍ SLUŽBA"] = { Name = "UtilityVan", Hull = Vector3.new(6.0, 6.5, 16.4), HullY = 3.3 },
}

local function build(parent: Instance, name: string, base: CFrame, style: Style, open: boolean?): BasePart
	local van = Instance.new("Model")
	van.Name = name
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local spec = ASSET_FOR_SIGN[style.Sign]
	local template = spec and assets and assets:FindFirstChild(spec.Name)
	if template and template:IsA("Model") then
		-- Jedna pevná neviditelná kolizní obálka: do sanitky ani jiného vozu nejde vlézt dovnitř a uvíznout
		local body = Instance.new("Part")
		body.Name = "Obalka"
		body.Size = spec.Hull
		body.CFrame = base * CFrame.new(0, spec.HullY, 0)
		body.Transparency = 1
		body.Anchored = true
		body.CanCollide = true
		body.CanQuery = true
		body.CanTouch = false
		body.Parent = van
		van.PrimaryPart = body

		local cloned = template:Clone()
		for _, d in ipairs(cloned:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CFrame = base * d.CFrame
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
		cloned.Parent = van
		van.Parent = parent
		return body
	end

	local k = ModelKit.new(van, base)
	-- Neviditelné obálky pro kolize
	local body = k:block("Obalka", Vector3.new(HALF * 2, 6.2, BACK + 4.6), CFrame.new(0, 4.1, (BACK - 4.6) / 2), style.Paint, nil, HULL)
	van.PrimaryPart = body
	k:block("ObalkaPredek", Vector3.new(HALF * 2, 3, 3.5), CFrame.new(0, 2.4, -6.3), style.Paint, nil, HULL)
	for _, s in ipairs({ -1, 1 }) do
		side(k, s, style)
	end
	nose(k, style)
	back(k, style, open)
	van.Parent = parent
	return body
end

VanBuilder.Styles = {
	Ambulance = {
		Paint = Color3.fromRGB(246, 206, 20),
		Band = Color3.fromRGB(200, 24, 28),
		Line = WHITE,
		Sign = "ZDRAVOTNICKÁ ZÁCHRANNÁ SLUŽBA",
		SignColor = Color3.fromRGB(190, 20, 24),
		Number = "155",
		Plate = "4K5 1550",
		Beacon = BLUE,
	},
	Police = {
		Paint = Color3.fromRGB(198, 202, 207),
		Band = Color3.fromRGB(20, 72, 160),
		Line = Color3.fromRGB(214, 226, 50),
		Sign = "POLICIE",
		SignColor = Color3.fromRGB(20, 60, 140),
		Number = "158",
		Plate = "4K5 1580",
		Beacon = BLUE,
	},
	Electric = {
		Paint = WHITE,
		Band = Color3.fromRGB(236, 120, 24),
		Line = DARK,
		Sign = "ELEKTŘINA - PORUCHOVÁ SLUŽBA",
		SignColor = Color3.fromRGB(196, 84, 10),
		Number = "PORUCHY",
		Plate = "4K5 2300",
		Beacon = AMBER,
	},
	Gas = {
		Paint = WHITE,
		Band = Color3.fromRGB(240, 190, 20),
		Line = Color3.fromRGB(30, 80, 160),
		Sign = "PLYN - POHOTOVOSTNÍ SLUŽBA",
		SignColor = Color3.fromRGB(30, 80, 160),
		Number = "1239",
		Plate = "4K5 1239",
		Beacon = AMBER,
	},
} :: { [string]: Style }

local function stars(model: Instance, base: CFrame)
	local k = ModelKit.new(model, base)
	for _, s in ipairs({ -1, 1 }) do
		star(k, s * (HALF + 0.03), 3.65, 2.95, 1.25)
	end
end

-- Dodávka se zavřenou zádí; takto složky přijíždějí. Vrací karoserii (PrimaryPart modelu).
function VanBuilder.Van(parent: Instance, name: string, base: CFrame, style: Style): BasePart
	local body = build(parent, name, base, style, false)
	if style == VanBuilder.Styles.Ambulance then
		stars(body.Parent :: Instance, base)
	end
	return body
end

-- Zaparkovaný vůz zdravotnické záchranné služby s nosítky za zádí. Prompt na díle "Nositka" ovládá GarageService.
function VanBuilder.Ambulance(parent: Instance, base: CFrame): BasePart
	local body = build(parent, "Ambulance", base, VanBuilder.Styles.Ambulance, true)
	stars(body.Parent :: Instance, base)
	local k = ModelKit.new(body.Parent :: Instance, base)
	local bed = k:block("Nositka", Vector3.new(2.2, 0.35, 5), CFrame.new(0, 2, 11.2), Color3.fromRGB(196, 92, 30), nil, { Collide = true })
	k:block("NositkaPolstar", Vector3.new(1.8, 0.16, 1), CFrame.new(0, 2.25, 9.4), WHITE, nil, FLAT)
	k:block("NositkaRam", Vector3.new(2.4, 0.14, 5.2), CFrame.new(0, 1.76, 11.2), STEEL, METAL)
	for _, s in ipairs({ -1, 1 }) do
		k:tube("NositkaZabradli", Vector3.new(s * 1.15, 2.6, 10), Vector3.new(s * 1.15, 2.6, 12.4), 0.1, STEEL, METAL)
		k:tube("NositkaNoha", Vector3.new(s * 0.95, 1.7, 9.4), Vector3.new(s * 0.95, 0.45, 12.8), 0.14, STEEL, METAL)
		k:tube("NositkaNoha", Vector3.new(s * 0.95, 1.7, 12.8), Vector3.new(s * 0.95, 0.45, 9.4), 0.14, STEEL, METAL)
		for _, z in ipairs({ 9.4, 12.8 }) do
			k:tube("NositkaZabradli", Vector3.new(s * 1.15, 1.8, if z < 10 then 10 else 12.4), Vector3.new(s * 1.15, 2.6, if z < 10 then 10 else 12.4), 0.1, STEEL, METAL)
			k:cyl("NositkaKolo", 0.2, 0.6, CFrame.new(s * 0.95, 0.3, z), DARK)
		end
	end
	bed:AddTag("AmbulanceBed")
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Předat osobu záchrance"
	prompt.ObjectText = "Zdravotnická záchranná služba"
	prompt.HoldDuration = 1.0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = bed
	return bed
end

-- Vůz provozovatele sítě ve scénáři trafostanice. Díly jsou přivařené k ukotvené obálce, za jízdy se posouvá jen ona
function VanBuilder.Utility(parent: Instance, base: CFrame): (Model, BasePart)
	local body = VanBuilder.Van(parent, "UtilityVan", base, VanBuilder.Styles.Electric)
	local van = body.Parent :: Model
	for _, d in ipairs(van:GetDescendants()) do
		if d:IsA("BasePart") and d ~= body then
			local weld = Instance.new("Weld")
			weld.Part0 = body
			weld.Part1 = d
			weld.C0 = body.CFrame:ToObjectSpace(d.CFrame)
			weld.Parent = d
			d.Massless = true
			d.Anchored = false
		end
	end
	return van, body
end

return VanBuilder
