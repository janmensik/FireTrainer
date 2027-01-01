--!strict
-- Detailní model CAS 20 na dvounápravovém podvozku s kabinou 1+5
-- Barvy podle technických podmínek HZS ČR: červená RAL 3000, bílý vodorovný pruh s obrysovým
-- značením, bílý nárazník, nápis HASIČI na čele, oranžová alej na zádi.
-- Místní souřadnice: vpředu -Z, y = 0 na vozovce. Názvy, tagy a porty viz docs/MODEL_CONTRACT.md.

local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ModelKit = require(script.Parent:WaitForChild("ModelKit"))
local VehicleParts = require(script.Parent:WaitForChild("VehicleParts"))

local CasBuilder = {}

local RED = Color3.fromRGB(176, 18, 22)
local WHITE = Color3.fromRGB(240, 242, 245)
local DARK = Color3.fromRGB(24, 25, 28)
local BLACK = Color3.fromRGB(12, 13, 15)
local GLASS = Color3.fromRGB(28, 38, 46)
local ALU = Color3.fromRGB(184, 189, 196)
local STEEL = Color3.fromRGB(150, 155, 163)
local AMBER = Color3.fromRGB(255, 150, 20)
local LAMP_WHITE = Color3.fromRGB(250, 248, 235)
local YELLOW = Color3.fromRGB(240, 205, 30)
local METAL = Enum.Material.Metal
local NEON = Enum.Material.Neon
local FLAT: ModelKit.Opts = { Shadow = false }
local PAINT: ModelKit.Opts = { Refl = 0.05 }
local GLOSS: ModelKit.Opts = { Refl = 0.18, Shadow = false }

local HALF = 3.5 -- polovina šířky vozu
local FRONT_AXLE: ModelKit.Arch = { Z = -8.9, Y = 1.45, R = 1.72 }
local REAR_AXLE: ModelKit.Arch = { Z = 4.6, Y = 1.45, R = 1.72 }

export type AddSocket = (part: BasePart, socketId: string, kind: any, parentId: string, open: boolean) -> ()

local function v2(x: number, y: number): Vector2
	return Vector2.new(x, y)
end

local function addPrompt(part: BasePart, action: string, object: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = 0.2
	p.MaxActivationDistance = 10
	p.RequiresLineOfSight = false
	p.Parent = part
	return p
end

-- Výstražné světlo; bliká na klientu (VehicleLightsController)
local function beacon(k: ModelKit.Kit, size: Vector3, offset: CFrame, color: Color3, phase: number)
	local p = k:block("Majak", size, offset, color:Lerp(BLACK, 0.45), Enum.Material.Glass, GLOSS)
	p:SetAttribute("OnColor", color)
	p:SetAttribute("Phase", phase)
	CollectionService:AddTag(p, "CAS_Beacon")
end

local BLUE_LAMP = Color3.fromRGB(30, 110, 255)
local RED_LAMP = Color3.fromRGB(255, 35, 30)

local function buildCab(k: ModelKit.Kit)
	local top = { v2(-11.78, 5.05), v2(-11.02, 7.75), v2(-10.6, 8.1), v2(-4.75, 8.2) }
	k:sidePanel("Cab", top, 1.95, { FRONT_AXLE }, 0, HALF * 2 - 0.04, RED, nil, PAINT)
	k:block("CabVnitrek", Vector3.new(5.0, 2.2, 6.6), CFrame.new(0, 2.7, -8.2), BLACK, nil, FLAT)
	for _, s in ipairs({ -1, 1 }) do
		k:archTrim("LemBlatniku", FRONT_AXLE, s * (HALF - 0.55), 1.2, 0.13, DARK)
	end

	-- Čelní sklo na šikmé ploše, černý rám, stěrače
	local a, b = Vector3.new(0, 5.05, -11.78), Vector3.new(0, 7.75, -11.02)
	local up = (b - a).Unit
	local screen = CFrame.fromMatrix((a + b) / 2, -Vector3.xAxis, up) -- +Z desky míří ven (dopředu)
	k:block("CelniRam", Vector3.new(6.7, 2.74, 0.08), screen, BLACK, nil, FLAT)
	k:poly("Windshield", { v2(-3.18, -1.22), v2(3.18, -1.22), v2(3.05, 1.2), v2(-3.05, 1.2) }, 0.08, screen * CFrame.new(0, 0, 0.03), GLASS, Enum.Material.Glass, GLOSS)
	for _, x in ipairs({ -1.9, 0.5 }) do
		k:tube("Sterac", (screen * CFrame.new(x, -1.2, 0.1)).Position, (screen * CFrame.new(x + 1.5, -0.5, 0.1)).Position, 0.06, BLACK, nil, FLAT)
	end
	-- Sluneční clona
	k:block("SlunecniClona", Vector3.new(6.5, 0.1, 0.75), CFrame.new(0, 7.86, -11.32) * CFrame.Angles(math.rad(-14), 0, 0), DARK, nil, { Trans = 0.12, Shadow = false })

	-- Čelo: bílá lišta s nápisem, maska chladiče, světlomety a bílý nárazník
	local sign = k:block("CeloNapis", Vector3.new(6.5, 0.62, 0.1), CFrame.new(0, 4.66, -11.8), WHITE, nil, FLAT)
	ModelKit.label(sign, Enum.NormalId.Front, "HASIČI", RED)
	k:block("FrontGrille", Vector3.new(5.0, 1.7, 0.12), CFrame.new(0, 3.42, -11.8), BLACK, nil, FLAT)
	for i = 0, 4 do
		k:block("Lamela", Vector3.new(4.7, 0.13, 0.16), CFrame.new(0, 2.8 + i * 0.32, -11.86) * CFrame.Angles(math.rad(-18), 0, 0), Color3.fromRGB(52, 54, 59), METAL, FLAT)
	end
	k:ell("GrilleBadge", Vector3.new(0.5, 0.5, 0.1), CFrame.new(0, 4.08, -11.92), Color3.fromRGB(205, 210, 218), METAL, GLOSS)
	k:plan("FrontBumper", HALF * 2 + 0.1, 1.35, 1.5, 0.35, CFrame.new(0, 1.75, -11.35), WHITE, nil, { Collide = true })
	k:block("NaraznikSpodek", Vector3.new(6.2, 0.3, 1.2), CFrame.new(0, 0.98, -11.3), DARK, nil, FLAT)
	k:block("NaraznikVstup", Vector3.new(3.2, 0.4, 0.08), CFrame.new(0, 1.35, -12.08), BLACK, nil, FLAT)
	VehicleParts.Plate(k, CFrame.new(0, 1.9, -12.12), "2H6 0150", false)
	for _, s in ipairs({ -1, 1 }) do
		local x = s * 2.65
		k:block("SvetlometRam", Vector3.new(1.35, 0.72, 0.1), CFrame.new(x, 1.92, -12.08), BLACK, nil, FLAT)
		k:cyl(if s < 0 then "HeadlightL" else "HeadlightR", 0.08, 0.52, CFrame.new(x + s * 0.28, 1.94, -12.12) * CFrame.Angles(0, math.rad(90), 0), LAMP_WHITE, NEON, FLAT)
		k:cyl("SvetlometDalkovy", 0.08, 0.44, CFrame.new(x - s * 0.28, 1.94, -12.12) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(200, 208, 216), Enum.Material.Glass, GLOSS)
		k:block("DenniSviceni", Vector3.new(1.2, 0.06, 0.08), CFrame.new(x, 1.61, -12.12), LAMP_WHITE, NEON, FLAT)
		k:block("Blinkr", Vector3.new(0.06, 0.22, 0.4), CFrame.new(s * (HALF + 0.04), 1.95, -11.3), AMBER, nil, FLAT)
		beacon(k, Vector3.new(0.7, 0.2, 0.12), CFrame.new(s * 1.7, 4.12, -11.9), BLUE_LAMP, if s < 0 then 0 else 1)
	end

	for _, s in ipairs({ -1, 1 }) do
		local x = s * HALF
		local plane = ModelKit.sidePlane(x)
		-- Černý pás oken a skla obou dveří
		k:poly("OkenniPas", { v2(-11.2, 4.85), v2(-5.1, 4.85), v2(-5.1, 7.45), v2(-10.55, 7.45) }, 0.05, plane, BLACK, nil, FLAT)
		local glass = if s < 0 then "SideWinL" else "SideWinR"
		k:poly(glass, { v2(-11.0, 5.0), v2(-8.75, 5.0), v2(-8.75, 7.3), v2(-10.42, 7.3) }, 0.09, plane, GLASS, Enum.Material.Glass, GLOSS)
		k:poly(glass, { v2(-8.35, 5.0), v2(-5.95, 5.0), v2(-5.95, 7.3), v2(-8.35, 7.3) }, 0.09, plane, GLASS, Enum.Material.Glass, GLOSS)
		-- Spáry dveří, madla, kliky a schůdky
		for _, z in ipairs({ -8.55, -5.7 }) do
			k:block("SparaDveri", Vector3.new(0.05, 4.2, 0.05), CFrame.new(x, 5.4, z), BLACK, nil, FLAT)
		end
		for _, z in ipairs({ -8.95, -6.25 }) do
			k:block("Klika", Vector3.new(0.12, 0.13, 0.42), CFrame.new(x + s * 0.05, 4.62, z), BLACK, nil, FLAT)
		end
		k:tube("Madlo", Vector3.new(x + s * 0.14, 4.7, -5.4), Vector3.new(x + s * 0.14, 7.0, -5.4), 0.1, YELLOW, nil, FLAT)
		for i = 0, 1 do
			k:block("Schudek", Vector3.new(0.5, 0.12, 2.0), CFrame.new(x - s * 0.2, 1.2 + i * 0.62, -5.9), STEEL, Enum.Material.DiamondPlate, FLAT)
		end
		k:block("PrahKabiny", Vector3.new(0.3, 0.9, 2.2), CFrame.new(x - s * 0.35, 1.5, -5.9), DARK, nil, FLAT)
		-- Bílý pruh přes dveře a znak sboru
		k:block("CabStripe", Vector3.new(0.05, 0.95, 6.95), CFrame.new(x + s * 0.01, 3.93, -8.26), WHITE, nil, FLAT)
		local door = k:block("NapisDvere", Vector3.new(0.05, 0.62, 2.7), CFrame.new(x + s * 0.03, 3.93, -7.15), WHITE, nil, FLAT)
		ModelKit.label(door, if s < 0 then Enum.NormalId.Left else Enum.NormalId.Right, "HASIČSKÝ\nZÁCHRANNÝ SBOR", Color3.fromRGB(20, 22, 26))
		-- Zpětná zrcátka na ramenech
		k:tube("RamenoZrcatka", Vector3.new(x, 7.3, -11.0), Vector3.new(x + s * 0.55, 7.2, -11.7), 0.09, BLACK, nil, FLAT)
		k:tube("RamenoZrcatka", Vector3.new(x, 5.2, -11.3), Vector3.new(x + s * 0.55, 5.4, -11.7), 0.09, BLACK, nil, FLAT)
		k:plan(if s < 0 then "MirrorL" else "MirrorR", 0.62, 1.9, 0.34, 0.14, CFrame.new(x + s * 0.55, 6.3, -11.72), DARK)
		k:block("ZrcatkoSklo", Vector3.new(0.5, 1.3, 0.03), CFrame.new(x + s * 0.55, 6.5, -11.54), Color3.fromRGB(170, 185, 195), Enum.Material.Glass, { Refl = 0.45, Shadow = false })
	end

	-- Světelná rampa na střeše
	k:block("BeaconMount", Vector3.new(4.4, 0.14, 0.5), CFrame.new(0, 8.2, -9.9), BLACK, nil, FLAT)
	local bar = k:block("BeaconBar", Vector3.new(6.1, 0.12, 0.85), CFrame.new(0, 8.32, -9.9), BLACK, nil, FLAT)
	local light = Instance.new("PointLight")
	light.Name = "BeaconLight"
	light.Color = BLUE_LAMP
	light.Range = 28
	light.Enabled = false
	light.Parent = bar
	local mid = k:block("BeaconCenter", Vector3.new(1.5, 0.42, 0.8), CFrame.new(0, 8.58, -9.9), WHITE, nil, FLAT)
	ModelKit.label(mid, Enum.NormalId.Front, "150", RED)
	for i, x in ipairs({ -2.62, -1.72, -1.05, 1.05, 1.72, 2.62 }) do
		beacon(k, Vector3.new(if math.abs(x) > 2 then 0.86 else 0.62, 0.42, 0.8), CFrame.new(x, 8.58, -9.9), if math.abs(x) < 1.2 then RED_LAMP else BLUE_LAMP, i % 2)
	end
	k:tube("AntenaCAS", Vector3.new(-1.6, 8.2, -6.4), Vector3.new(-1.6, 10.2, -6.1), 0.05, BLACK, nil, FLAT)
	k:block("Klimatizace", Vector3.new(2.6, 0.35, 1.8), CFrame.new(0.6, 8.35, -6.8), WHITE)
end

local function buildShutter(k: ModelKit.Kit, name: string, s: number, z: number, w: number, y0: number, y1: number): BasePart
	local x = s * (HALF + 0.03)
	local h = y1 - y0
	k:block("RamRolety", Vector3.new(0.1, h + 0.24, w + 0.24), CFrame.new(x - s * 0.02, (y0 + y1) / 2, z), DARK, nil, FLAT)
	local p = k:block(name, Vector3.new(0.14, h, w), CFrame.new(x, (y0 + y1) / 2, z), ALU, METAL, { Query = true, Shadow = false })
	local n = math.floor(h / 0.34)
	for i = 1, n do
		k:block("LamelaRolety", Vector3.new(0.16, 0.035, w), CFrame.new(x, y0 + i * h / (n + 1), z), Color3.fromRGB(118, 123, 131), METAL, FLAT)
	end
	k:block("MadloRolety", Vector3.new(0.24, 0.14, w * 0.96), CFrame.new(x + s * 0.03, y0 + 0.12, z), BLACK, nil, FLAT)
	return p
end

local function buildBody(k: ModelKit.Kit)
	local top = { v2(-4.35, 8.4), v2(9.0, 8.4) }
	for _, s in ipairs({ -1, 1 }) do
		k:sidePanel("BodySide", top, 1.5, { REAR_AXLE }, s * (HALF - 0.25), 0.5, RED, nil, PAINT)
		k:archTrim("LemBlatniku", REAR_AXLE, s * (HALF - 0.55), 1.2, 0.13, DARK)
	end
	k:block("Body", Vector3.new(6.2, 5.0, 12.3), CFrame.new(0, 5.9, 1.8), RED)
	k:block("BodyPodlaha", Vector3.new(5.0, 1.5, 7.0), CFrame.new(0, 2.6, -0.8), DARK, nil, FLAT)

	for _, s in ipairs({ -1, 1 }) do
		local first = buildShutter(k, if s < 0 then "Locker_PPE" else "Locker_PPE_R", s, -2.55, 3.05, 1.9, 7.45)
		local second = buildShutter(k, if s < 0 then "Shutter_Hoses" else "Shutter_Tech", s, 0.95, 3.3, 1.9, 7.45)
		buildShutter(k, "Roleta", s, 4.6, 3.3, 4.6, 7.45)
		buildShutter(k, "Roleta", s, 7.65, 2.0, 3.6, 7.45) -- pod ní je výtlak čerpadla (buildRear)
		CollectionService:AddTag(first, "CAS_LockerPPE")
		-- IDP, roleta a klíny mají každý svou klávesu (P, E, U)
		local gear = addPrompt(first, "Obléci výstroj a IDP", "Výstrojní skříň CAS")
		gear.KeyboardKeyCode = Enum.KeyCode.P
		gear.HoldDuration = 0.4
		gear.MaxActivationDistance = 9
		if s < 0 then
			CollectionService:AddTag(second, "CAS_Shutter")
			second:SetAttribute("Side", "Left")
			addPrompt(second, "Otevřít roletu", "Hadice, proudnice, hasicí přístroje").MaxActivationDistance = 13
		else
			CollectionService:AddTag(second, "CAS_Shutter")
			second:SetAttribute("Side", "Right")
			addPrompt(second, "Otevřít roletu", "Nářadí, ventilátor, kužely, páska").MaxActivationDistance = 13
		end

		-- Bílý pruh s retroreflexním obrysem přes celou nástavbu včetně rolet
		local x = s * (HALF + 0.15)
		k:block("BodyStripe", Vector3.new(0.05, 0.95, 13.35), CFrame.new(x, 3.93, 2.32), WHITE, nil, FLAT)
		for _, y in ipairs({ 3.5, 4.36 }) do
			k:block("ObrysoveZnaceni", Vector3.new(0.06, 0.07, 13.35), CFrame.new(x, y, 2.32), Color3.fromRGB(215, 220, 228), nil, { Refl = 0.25, Shadow = false })
		end
		local big = k:block("NapisNastavba", Vector3.new(0.05, 0.8, 3.6), CFrame.new(x + s * 0.02, 3.93, 0.95), WHITE, nil, FLAT)
		ModelKit.label(big, if s < 0 then Enum.NormalId.Left else Enum.NormalId.Right, "HASIČI", RED)
		local num = k:block("NapisTisnove", Vector3.new(0.05, 0.8, 1.6), CFrame.new(x + s * 0.02, 3.93, 7.65), WHITE, nil, FLAT)
		ModelKit.label(num, if s < 0 then Enum.NormalId.Left else Enum.NormalId.Right, "150", RED)

		-- Osvětlení okolí vozidla, boční obrysovky a zásahové majáky v horních rozích
		for _, z in ipairs({ -2.55, 2.6, 7.3 }) do
			k:block("OsvetleniOkoli", Vector3.new(0.1, 0.16, 1.1), CFrame.new(s * (HALF + 0.03), 7.98, z), LAMP_WHITE, NEON, FLAT)
		end
		for _, z in ipairs({ -4.1, 2.7, 6.45 }) do
			k:block("Obrysovka", Vector3.new(0.06, 0.12, 0.26), CFrame.new(s * (HALF + 0.02), 1.7, z), AMBER, nil, FLAT)
		end
		beacon(k, Vector3.new(0.5, 0.42, 0.5), CFrame.new(s * 3.2, 8.12, 8.85), BLUE_LAMP, if s < 0 then 0 else 1)
	end

	-- Střecha: protiskluzová plocha, zábradlí, bedna, žebřík, savice a lafetová proudnice
	k:block("RoofDeck", Vector3.new(6.7, 0.12, 13.1), CFrame.new(0, 8.44, 2.32), ALU, Enum.Material.DiamondPlate, { Collide = true })
	for _, s in ipairs({ -1, 1 }) do
		k:tube("Zabradli", Vector3.new(s * 3.3, 8.85, -4.1), Vector3.new(s * 3.3, 8.85, 8.8), 0.1, ALU, METAL)
		for z = -4, 8.8, 3.2 do
			k:post("ZabradliSloupek", 0.42, 0.09, CFrame.new(s * 3.3, 8.66, z), ALU, METAL, FLAT)
		end
	end
	local roofBox = k:block("RoofBox", Vector3.new(1.7, 0.8, 7.4), CFrame.new(-2.05, 8.88, 3.6), ALU, METAL)
	roofBox:SetAttribute("Side", "RoofBox")
	CollectionService:AddTag(roofBox, "CAS_Shutter")
	addPrompt(roofBox, "Otevřít bednu", "Střešní bedna (sorbent, smeták, nosítka)")
	local roofBoxPrompt = roofBox:FindFirstChildOfClass("ProximityPrompt")
	if roofBoxPrompt then
		roofBoxPrompt.HoldDuration = 0.2
		roofBoxPrompt.MaxActivationDistance = 7
	end
	k:block("RoofBoxViko", Vector3.new(1.8, 0.1, 7.5), CFrame.new(-2.05, 9.31, 3.6), Color3.fromRGB(205, 209, 215), Enum.Material.DiamondPlate)
	for layer = 0, 1 do
		local y = 8.82 + layer * 0.3
		local half = 0.72 - layer * 0.13
		for _, s in ipairs({ -1, 1 }) do
			k:block("RoofLadder", Vector3.new(0.12, 0.24, 10.4), CFrame.new(1.95 + s * half, y, 2.4), Color3.fromRGB(205, 210, 216), METAL)
		end
		for z = -2.5, 7.4, 0.9 do
			k:cyl("Pricka", half * 2, 0.12, CFrame.new(1.95, y, z), Color3.fromRGB(205, 210, 216), METAL, FLAT)
		end
	end
	-- Výzva u žebříku na střeše; dosáhne na ni jen ten, kdo vylezl nahoru (EquipmentService)
	local ladderSpot = k:block("ZebrikStrecha", Vector3.new(1, 0.4, 1), CFrame.new(1.95, 9.8, 5), ALU, nil, { Trans = 1, Shadow = false })
	addPrompt(ladderSpot, "Vzít / vrátit žebřík", "Nastavovací žebřík")
	local ladderPrompt = ladderSpot:FindFirstChildOfClass("ProximityPrompt")
	if ladderPrompt then
		ladderPrompt.HoldDuration = 0.6
		ladderPrompt.MaxActivationDistance = 6
	end
	-- Zdravotnická nosítka jsou nově uložena ve střešní bedně (RoofBox)
	for _, x in ipairs({ -0.75, -0.3 }) do
		k:tube("Savice", Vector3.new(x, 8.78, -1.6), Vector3.new(x, 8.78, 7.8), 0.42, BLACK, Enum.Material.Rubber)
		for _, z in ipairs({ -1.6, 7.8 }) do
			k:tube("SaviceSpojka", Vector3.new(x, 8.78, z - 0.15), Vector3.new(x, 8.78, z + 0.15), 0.5, STEEL, METAL, FLAT)
		end
	end
	k:post("LafetaPodstavec", 0.6, 0.5, CFrame.new(-0.4, 8.75, -2.9), STEEL, METAL)
	k:tube("Lafeta", Vector3.new(-0.4, 9.1, -2.5), Vector3.new(-0.4, 9.5, -4.4), 0.32, RED, nil)
	k:tube("LafetaHubice", Vector3.new(-0.4, 9.48, -4.3), Vector3.new(-0.4, 9.58, -4.8), 0.42, BLACK, nil)
	-- Osvětlovací stožár za kabinou
	k:post("Stozar", 7.0, 0.35, CFrame.new(2.2, 5.0, -4.55), STEEL, METAL)
	k:block("StozarHlava", Vector3.new(1.6, 0.5, 0.45), CFrame.new(2.2, 8.78, -4.4), DARK)
	for _, dx in ipairs({ -0.4, 0.4 }) do
		k:block("StozarSvetlo", Vector3.new(0.66, 0.36, 0.05), CFrame.new(2.2 + dx, 8.78, -4.64), Color3.fromRGB(225, 230, 235), Enum.Material.Glass, GLOSS)
	end
end

local function buildRear(k: ModelKit.Kit, addSocket: AddSocket)
	-- Rohové sloupky, překlad a otevřená schrána čerpadla
	for _, s in ipairs({ -1, 1 }) do
		k:block("ZadSloupek", Vector3.new(1.0, 6.9, 1.05), CFrame.new(s * 2.75, 4.95, 8.47), RED)
		-- Šikmé výstražné pruhy
		k:block(if s < 0 then "ChevronL" else "ChevronR", Vector3.new(1.05, 4.3, 0.04), CFrame.new(s * 2.8, 4.85, 9.01), YELLOW, nil, FLAT)
		for i = 0, 4 do
			local y = 2.75 + i * 0.82
			k:poly("Srafovani", if s < 0 then { v2(-0.52, y + 0.45), v2(0.52, y), v2(0.52, y + 0.41), v2(-0.52, y + 0.86) } else { v2(-0.52, y), v2(0.52, y + 0.45), v2(0.52, y + 0.86), v2(-0.52, y + 0.41) }, 0.05, CFrame.new(s * 2.8, 0, 9.02), RED, nil, FLAT)
		end
		-- Sdružené svítilny
		k:block("SvitilnaRam", Vector3.new(1.0, 0.95, 0.12), CFrame.new(s * 2.8, 2.05, 9.02), BLACK, nil, FLAT)
		k:block("BrzdoveSvetlo", Vector3.new(0.86, 0.26, 0.06), CFrame.new(s * 2.8, 2.34, 9.1), Color3.fromRGB(165, 14, 16), nil, FLAT)
		k:block("ZadniBlinkr", Vector3.new(0.86, 0.22, 0.06), CFrame.new(s * 2.8, 2.05, 9.1), AMBER, nil, FLAT)
		k:block("Zpatecka", Vector3.new(0.86, 0.18, 0.06), CFrame.new(s * 2.8, 1.79, 9.1), LAMP_WHITE, nil, GLOSS)
		-- Obrysové značení zádi
		k:block("ObrysZad", Vector3.new(0.09, 6.6, 0.04), CFrame.new(s * 3.42, 5.0, 9.02), Color3.fromRGB(225, 30, 30), nil, { Refl = 0.15, Shadow = false })
	end
	k:block("ObrysZad", Vector3.new(6.9, 0.09, 0.04), CFrame.new(0, 8.3, 9.02), Color3.fromRGB(225, 30, 30), nil, { Refl = 0.15, Shadow = false })
	k:block("ZadPreklad", Vector3.new(4.6, 1.35, 1.05), CFrame.new(0, 7.72, 8.47), RED)
	k:block("ZadPodlaha", Vector3.new(4.6, 0.25, 1.05), CFrame.new(0, 1.85, 8.47), ALU, Enum.Material.DiamondPlate)
	k:block("PumpBayFrame", Vector3.new(4.5, 5.2, 0.1), CFrame.new(0, 4.5, 8.0), BLACK, nil, FLAT)
	for _, s in ipairs({ -1, 1 }) do
		k:block("SchranaLed", Vector3.new(0.06, 4.6, 0.1), CFrame.new(s * 2.2, 4.6, 8.8), LAMP_WHITE, NEON, FLAT)
	end
	-- Vyhrnutá roleta zádi
	k:tube("RoletaRole", Vector3.new(-2.2, 6.82, 8.75), Vector3.new(2.2, 6.82, 8.75), 0.42, ALU, METAL)

	-- Průtokový naviják s hadicí
	k:cyl("Navijak", 2.5, 1.0, CFrame.new(0, 6.0, 8.45), Color3.fromRGB(190, 30, 30), Enum.Material.Rubber)
	for i = -5, 5 do
		k:cyl("NavijakZavit", 0.13, 1.08, CFrame.new(i * 0.22, 6.0, 8.45), Color3.fromRGB(150, 22, 22), Enum.Material.Rubber, FLAT)
	end
	for _, s in ipairs({ -1, 1 }) do
		k:cyl("NavijakBok", 0.08, 1.35, CFrame.new(s * 1.28, 6.0, 8.45), ALU, METAL)
	end

	-- Panel čerpadla: manometry, displej, kolečka a páky ventilů
	local panel = k:block("PumpPanelPart", Vector3.new(4.1, 2.9, 0.35), CFrame.new(0, 3.75, 8.6), Color3.fromRGB(74, 79, 87), METAL, { Query = true })
	CollectionService:AddTag(panel, "CAS_PumpPanel")
	addPrompt(panel, "Otevřít panel čerpadla", "Čerpadlo CAS")
	-- Vlastní klávesa: výzvy spojek těsně pod panelem (E) by jinak tu pro panel zakryly
	local panelPrompt = panel:FindFirstChildOfClass("ProximityPrompt")
	if panelPrompt then
		panelPrompt.KeyboardKeyCode = Enum.KeyCode.F
		panelPrompt.UIOffset = Vector2.new(0, -135)
	end
	local faceCf = CFrame.new(0, 0, 8.79) * CFrame.Angles(0, math.rad(90), 0)
	for _, gx in ipairs({ -1.4, -0.7, 0.7, 1.4 }) do
		k:cyl("GaugeRam", 0.1, 0.6, CFrame.new(gx, 4.75, 0) * faceCf, Color3.fromRGB(205, 210, 216), METAL, FLAT)
		local dial = k:cyl("Gauge", 0.11, 0.5, CFrame.new(gx, 4.75, 0.012) * faceCf, WHITE, nil, FLAT)
		dial.Name = "Gauge"
		k:block("Rucicka", Vector3.new(0.035, 0.2, 0.02), CFrame.new(gx, 4.75, 8.86) * CFrame.Angles(0, 0, math.rad(50 - gx * 25)) * CFrame.new(0, 0.08, 0), Color3.fromRGB(210, 25, 25), nil, FLAT)
	end
	local display = k:block("DisplejCerpadla", Vector3.new(0.62, 0.42, 0.06), CFrame.new(0, 4.75, 8.8), Color3.fromRGB(14, 34, 28), nil, FLAT)
	ModelKit.label(display, Enum.NormalId.Back, "8,0 bar", Color3.fromRGB(90, 255, 150), Enum.Font.Code, true)
	for i, color in ipairs({ Color3.fromRGB(40, 190, 80), Color3.fromRGB(210, 35, 35), YELLOW, Color3.fromRGB(45, 120, 215), WHITE }) do
		k:cyl("Tlacitko", 0.08, 0.16, CFrame.new(-1.3 + (i - 1) * 0.65, 4.15, 0.02) * faceCf, color, nil, FLAT)
	end
	-- Jediné kolo na zádi patří plnicímu hrdlu pod ním, výtlaky mají svá kola na bocích
	k:cyl("VentilKolo", 0.1, 0.62, CFrame.new(0, 3.45, 0.14) * faceCf, Color3.fromRGB(45, 120, 215), nil, FLAT)
	k:cyl("VentilHridel", 0.3, 0.14, CFrame.new(0, 3.45, 0.06) * faceCf, STEEL, METAL, FLAT)

	-- Výtlaky na bocích zádi a plnicí hrdlo vzadu, spojky Storz (porty vodní sítě). Osa hrdla +X míří do vozu
	local function outlet(name: string, c: CFrame, color: Color3, id: string, kind: string)
		local p = k:cyl(name, 0.7, 0.62, c, Color3.fromRGB(195, 200, 210), METAL, { Collide = true })
		k:cyl(name .. "_Spojka", 0.2, 0.78, c * CFrame.new(-0.24, 0, 0), STEEL, METAL, FLAT)
		k:cyl(name .. "_Barva", 0.1, 0.72, c * CFrame.new(0.05, 0, 0), color, nil, FLAT)
		for _, r in ipairs({ 0, math.pi }) do
			k:block(name .. "_Ozub", Vector3.new(0.14, 0.12, 0.26), c * CFrame.Angles(r, 0, 0) * CFrame.new(-0.36, 0.28, 0), STEEL, METAL, FLAT)
		end
		addSocket(p, id, kind, "CAS", false)
		p:SetAttribute("SpillAxis", -Vector3.xAxis)
	end
	for _, s in ipairs({ -1, 1 }) do
		local x = s * (HALF + 0.02)
		local id = if s < 0 then "B1" else "B2"
		k:block("VytlakRam", Vector3.new(0.08, 1.5, 2.1), CFrame.new(x, 2.6, 7.65), DARK, nil, FLAT)
		k:block("VytlakDeska", Vector3.new(0.12, 1.36, 1.96), CFrame.new(x, 2.6, 7.65), ALU, METAL, FLAT)
		outlet("Outlet_" .. id, CFrame.new(s * (HALF + 0.38), 2.4, 7.65) * CFrame.Angles(0, if s < 0 then 0 else math.pi, 0), Color3.fromRGB(205, 30, 30), "CAS_" .. id, "B_Out")
		-- Kolo uzávěru vedle hrdla a štítek
		local wheel = CFrame.new(s * (HALF + 0.24), 2.75, 8.3)
		k:cyl("VytlakHridel", 0.3, 0.12, wheel, STEEL, METAL, FLAT)
		k:cyl("VytlakKolo", 0.08, 0.5, wheel * CFrame.new(s * 0.12, 0, 0), Color3.fromRGB(205, 30, 30), nil, FLAT)
		local tag = k:block("VytlakStitek", Vector3.new(0.04, 0.3, 0.9), CFrame.new(s * (HALF + 0.1), 3.08, 7.5), RED, nil, FLAT)
		ModelKit.label(tag, if s < 0 then Enum.NormalId.Left else Enum.NormalId.Right, "VÝTLAK " .. id, WHITE)
	end
	outlet("Intake_TankFill", CFrame.new(0, 2.35, 9.15) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(45, 120, 215), "CAS_FILL", "B_In")

	-- Výstražná alej, žebřík na střechu, nárazník, značka a tažné zařízení
	k:block("AmberAlley", Vector3.new(4.5, 0.36, 0.14), CFrame.new(0, 7.95, 9.05), BLACK, nil, FLAT)
	for i = 1, 6 do
		local lamp = k:block("AlejSvetlo", Vector3.new(0.6, 0.24, 0.08), CFrame.new(-1.84 + (i - 1) * 0.736, 7.95, 9.12), AMBER:Lerp(BLACK, 0.5), Enum.Material.Glass, GLOSS)
		lamp:SetAttribute("OnColor", AMBER)
		lamp:SetAttribute("Index", i)
		CollectionService:AddTag(lamp, "CAS_Alley")
	end
	local sign = k:block("NapisZad", Vector3.new(3.2, 0.52, 0.05), CFrame.new(0, 7.42, 9.01), WHITE, nil, FLAT)
	ModelKit.label(sign, Enum.NormalId.Back, "HASIČI", RED)
	for _, x in ipairs({ 2.55, 3.05 }) do
		k:post("ZebrikZad", 6.0, 0.09, CFrame.new(x, 5.6, 9.28), ALU, METAL, FLAT)
	end
	for y = 3.1, 8.4, 0.62 do
		k:cyl("ZebrikPricka", 0.5, 0.08, CFrame.new(2.8, y, 9.28), ALU, METAL, FLAT)
	end
	-- Neviditelná šplhací část, po které se leze na střechu; končí v její úrovni
	local climb = Instance.new("TrussPart")
	climb.Name = "ZebrikZadSplh"
	climb.Size = Vector3.new(2, 8, 2)
	climb.CFrame = k.Base * CFrame.new(2.8, 4.5, 8.8)
	climb.Transparency = 1
	climb.CastShadow = false
	climb.CanQuery = false
	climb.Anchored = true
	climb.Parent = k.Parent
	k:block("ZadniNaraznik", Vector3.new(6.6, 0.34, 0.5), CFrame.new(0, 1.3, 8.85), STEEL, METAL, { Collide = true })
	VehicleParts.Plate(k, CFrame.new(-1.0, 1.31, 9.13), "2H6 0150", true)
	k:block("TazneZarizeni", Vector3.new(0.5, 0.36, 0.5), CFrame.new(0.6, 0.95, 9.0), DARK, METAL, FLAT)
end

-- Zakládací klín pod nákladní kolo. Počátek je na ose kola ve výšce y = 0, klín leží směrem +Z
-- a jeho čelo kopíruje oblouk pneumatiky, takže k ní přiléhá celou plochou.
local CHOCK_GROUND = 0.2 -- povrch vozovky
local CHOCK_FACE = { 0.82, 1.0, 1.15, 1.27, 1.36 } -- vzdálenosti od osy kola, mezi nimi jsou rovné plošky
local CHOCK_W = 0.56

local function wheelChock(k: ModelKit.Kit, name: string, base: CFrame, trans: number)
	local plastic: ModelKit.Opts = { Trans = trans }
	local detail: ModelKit.Opts = { Trans = trans, Shadow = false }
	local function rise(z: number): number
		return REAR_AXLE.Y - math.sqrt(1.48 ^ 2 - z * z) - CHOCK_GROUND
	end
	local function at(y: number, z: number): CFrame
		return base * CFrame.new(0, CHOCK_GROUND + y, z)
	end
	for i = 1, #CHOCK_FACE - 1 do
		local z0, z1 = CHOCK_FACE[i], CHOCK_FACE[i + 1]
		local h0, h1 = rise(z0), rise(z1)
		k:block(name, Vector3.new(CHOCK_W, h0, z1 - z0), at(h0 / 2, (z0 + z1) / 2), YELLOW, nil, plastic)
		k:wedge(name, Vector3.new(CHOCK_W, h1 - h0, z1 - z0), at((h0 + h1) / 2, (z0 + z1) / 2), YELLOW, nil, plastic)
		-- Protiskluzové žebro na čele
		k:block(name, Vector3.new(CHOCK_W * 0.9, 0.03, 0.03), at(h1 - 0.005, z1 - 0.01), BLACK, Enum.Material.Rubber, detail)
	end
	local top = CHOCK_FACE[#CHOCK_FACE]
	local h = rise(top)
	k:block(name, Vector3.new(CHOCK_W, h, 0.12), at(h / 2, top + 0.06), YELLOW, nil, plastic)
	-- Strmá zadní stěna s výztuhami, pryžová pata a ocelové madlo
	k:wedge(name, Vector3.new(CHOCK_W * 0.8, h * 0.94, 0.34), at(h * 0.47, top + 0.29) * CFrame.Angles(0, math.pi, 0), YELLOW:Lerp(BLACK, 0.25), nil, plastic)
	for _, x in ipairs({ -1, 1 }) do
		k:wedge(name, Vector3.new(0.07, h, 0.38), at(h / 2, top + 0.31) * CFrame.new(x * (CHOCK_W / 2 - 0.035), 0, 0) * CFrame.Angles(0, math.pi, 0), YELLOW, nil, plastic)
		-- Odlehčovací otvor v boku
		k:cyl(name, 0.01, 0.24, at(h * 0.36, top - 0.02) * CFrame.new(x * (CHOCK_W / 2 + 0.002), 0, 0), BLACK, nil, detail)
	end
	k:block(name, Vector3.new(CHOCK_W + 0.02, 0.05, 1.0), at(0.025, top - 0.02), BLACK, Enum.Material.Rubber, detail)
	k:cyl(name, CHOCK_W * 0.7, 0.05, at(h * 0.72, top + 0.36), STEEL, METAL, detail)
end

function CasBuilder.Build(pivot: CFrame, addSocket: AddSocket): Model
	local cas = Instance.new("Model")
	cas.Name = "CAS"
	cas:SetAttribute("TankCapacity", Config.Water.TANK_CAPACITY)
	cas:SetAttribute("HandbrakeSet", false)
	cas:SetAttribute("ChocksPlaced", false)
	cas:SetAttribute("BeaconsOn", false)
	cas:SetAttribute("AlleyMode", "Off")
	cas:SetAttribute("DamageHeat", 0)

	local k = ModelKit.new(cas, pivot)
	local chassis = k:block("Chassis", Vector3.new(3.0, 0.7, 19.6), CFrame.new(0, 1.6, -1.4), DARK, METAL, { Collide = true })
	cas.PrimaryPart = chassis

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local ftTemplate = assets and assets:FindFirstChild("FiretruckCAS")
	if ftTemplate and ftTemplate:IsA("Model") then
		-- Vizuální model z FiretruckCAS (Cand_Firetruck1) včetně kol/pneumatik, otočený předkem k -Z
		local ftClone = ftTemplate:Clone()
		local ftPivot = pivot * CFrame.Angles(0, math.rad(90), 0)
		local BEACON_PHASE: { [string]: number } = { P1 = 0, F1 = 0, D1 = 0, P2 = 1, F2 = 1, D2 = 1 }
		for _, d in ipairs(ftClone:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CFrame = ftPivot * d.CFrame
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				local phase = BEACON_PHASE[d.Name]
				if phase ~= nil then
					if d:IsA("UnionOperation") then
						d.UsePartColor = true
					end
					d:SetAttribute("OnColor", BLUE_LAMP)
					d:SetAttribute("Phase", phase)
					CollectionService:AddTag(d, "CAS_Beacon")
				elseif d.Name == "G1" or d.Name == "G2" then
					-- Skrýt statickou zadní lištu a nahradit ji 6 funkčními segmenty světelné aleje
					d.Transparency = 1
				elseif d.Name == "skel_mesh.037" then
					d.Transparency = 0.62
					d.Material = Enum.Material.Glass
					d.Color = Color3.fromRGB(40, 110, 220)
				end
			end
		end
		ftClone.Parent = cas

		-- Kolizní obálky, pochozí střecha a zadní žebřík (+32 % velikost)
		k:block("CabKolize", Vector3.new(9.8, 8.7, 9.0), CFrame.new(0, 5.7, -9.46), DARK, nil, { Trans = 1, Collide = true, Shadow = false })
		k:block("BodyKolize", Vector3.new(10.0, 9.2, 17.9), CFrame.new(0, 5.7, 3.96), DARK, nil, { Trans = 1, Collide = true, Shadow = false })
		k:block("RoofDeck", Vector3.new(9.5, 0.25, 16.9), CFrame.new(0, 10.45, 3.74), ALU, nil, { Trans = 1, Collide = true, Shadow = false })

		local climb = Instance.new("TrussPart")
		climb.Name = "ZebrikZadSplh"
		climb.Size = Vector3.new(2.4, 10.56, 2.4)
		climb.CFrame = pivot * CFrame.new(3.69, 5.5, 13.97)
		climb.Transparency = 1
		climb.CastShadow = false
		climb.CanQuery = false
		climb.Anchored = true
		climb.Parent = cas

		-- Neviditelný držák pro světelný efekt majáků na pozici skutečné rampy (+32 %)
		local bar = k:block("BeaconBar", Vector3.new(0.4, 0.4, 0.4), CFrame.new(0, 10.30, -11.35), DARK, nil, { Trans = 1, Shadow = false })
		local light = Instance.new("PointLight")
		light.Name = "BeaconLight"
		light.Color = BLUE_LAMP
		light.Range = 18
		light.Brightness = 0
		light.Enabled = false
		light.Parent = bar

		-- Výrazné modré majáky uvnitř rampy, v masce a na zadních rozích (+32 %)
		for _, s in ipairs({ -1, 1 }) do
			local phase = if s < 0 then 0 else 1
			beacon(k, Vector3.new(1.70, 0.46, 0.97), CFrame.new(s * 1.87, 10.29, -11.39), BLUE_LAMP, phase)
			beacon(k, Vector3.new(0.77, 0.29, 0.15), CFrame.new(s * 1.87, 4.42, -13.73), BLUE_LAMP, phase)
			beacon(k, Vector3.new(0.55, 0.40, 0.26), CFrame.new(s * 4.47, 8.14, 13.86), BLUE_LAMP, phase)
		end

		-- Funkční oranžová světelná alej přesně v místě vestavěné lišty G1/G2 (+32 %)
		for i = 1, 6 do
			local lamp = k:block("AlejSvetlo", Vector3.new(0.90, 0.31, 0.11), CFrame.new(-2.77 + (i - 1) * 1.109, 9.24, 13.79), AMBER:Lerp(BLACK, 0.5), Enum.Material.Glass, GLOSS)
			lamp:SetAttribute("OnColor", AMBER)
			lamp:SetAttribute("Index", i)
			CollectionService:AddTag(lamp, "CAS_Alley")
		end

		-- Rolety, výstrojní skříň IDP, střešní bedna, žebřík a ovládací panel čerpadla (+32 %)
		for _, s in ipairs({ -1, 1 }) do
			local sideName = if s < 0 then "Left" else "Right"
			local shutter = k:block("Shutter_" .. sideName, Vector3.new(0.3, 6.05, 14.0), CFrame.new(s * 5.15, 5.68, 3.43), ALU, nil, { Trans = 1, Shadow = false, Query = true })
			shutter:SetAttribute("Side", sideName)
			CollectionService:AddTag(shutter, "CAS_Shutter")
			addPrompt(shutter, "Otevřít roletu", if s < 0 then "Levá roleta (hadice, přístroje)" else "Pravá roleta (nářadí, klíny, kužely)")

			local cabDoor = k:block(if s < 0 then "CabDoor" else "CabDoor_R", Vector3.new(0.3, 5.5, 5.5), CFrame.new(s * 5.15, 5.81, -9.50), RED, nil, { Trans = 1, Shadow = false, Query = true })
			CollectionService:AddTag(cabDoor, "CAS_LockerPPE")
			addPrompt(cabDoor, "Vybavit se (IDP)", "Výstrojní skříň kabiny")
		end

		local roofBox = k:block("RoofBox", Vector3.new(2.6, 1.0, 9.2), CFrame.new(-2.64, 10.96, 4.22), ALU, nil, { Trans = 1, Shadow = false, Query = true })
		roofBox:SetAttribute("Side", "RoofBox")
		CollectionService:AddTag(roofBox, "CAS_Shutter")
		local rbp = addPrompt(roofBox, "Otevřít bednu", "Střešní bedna (sorbent, smeták, nosítka)")
		rbp.HoldDuration = 0.2
		rbp.MaxActivationDistance = 7

		local ladderSpot = k:block("ZebrikStrecha", Vector3.new(1.2, 0.5, 1.2), CFrame.new(2.64, 11.35, 6.34), ALU, nil, { Trans = 1, Shadow = false })
		local lp = addPrompt(ladderSpot, "Vzít / vrátit žebřík", "Nastavovací žebřík")
		lp.HoldDuration = 0.6
		lp.MaxActivationDistance = 6

		local panel = k:block("PumpPanel", Vector3.new(5.5, 2.86, 0.3), CFrame.new(0, 5.54, 14.06), DARK, nil, { Trans = 1, Shadow = false, Query = true })
		CollectionService:AddTag(panel, "CAS_PumpPanel")
		local pp = addPrompt(panel, "Ovládání čerpadla", "Čerpadlo CAS")
		pp.KeyboardKeyCode = Enum.KeyCode.F
		pp.UIOffset = Vector2.new(0, -135)

		-- Výtlaky B a plnicí hrdlo (neviditelné, model už má vlastní armatury)
		local function ftOutlet(name: string, c: CFrame, id: string, kind: string)
			local p = k:cyl(name, 0.7, 0.62, c, Color3.fromRGB(195, 200, 210), METAL, { Trans = 1, Collide = false, Shadow = false, Query = true })
			addSocket(p, id, kind, "CAS", false)
			p:SetAttribute("SpillAxis", -Vector3.xAxis)
		end
		ftOutlet("Outlet_B1", CFrame.new(-5.21, 3.17, 10.56), "CAS_B1", "B_Out")
		ftOutlet("Outlet_B2", CFrame.new(5.21, 3.17, 10.56) * CFrame.Angles(0, math.pi, 0), "CAS_B2", "B_Out")
		ftOutlet("Intake_TankFill", CFrame.new(0, 3.10, 14.19) * CFrame.Angles(0, math.rad(90), 0), "CAS_FILL", "B_In")

		-- Zakládací klíny k oběma zadním kolům (+32 %)
		local spotPrompts: { ProximityPrompt } = {}
		for _, s in ipairs({ -1, 1 }) do
			local spot = k:block(if s < 0 then "WheelChockSpot" else "WheelChockSpot_R", Vector3.new(1.6, 0.14, 6.0), CFrame.new(s * 5.68, 0.30, REAR_AXLE.Z * 1.32), YELLOW, nil, { Trans = 1, Shadow = false, Query = true })
			CollectionService:AddTag(spot, "CAS_ChockSpot")
			local sp = addPrompt(spot, "", "Zajištění CAS (ML O.5)")
			sp.KeyboardKeyCode = Enum.KeyCode.U
			sp.MaxActivationDistance = 7
			table.insert(spotPrompts, sp)
		end
		local function describeChocks()
			local placed = cas:GetAttribute("ChocksPlaced") == true
			for _, sp in ipairs(spotPrompts) do
				sp.ActionText = if placed then "Odebrat klíny a vypnout majáky" else "Založit klíny a zapnout majáky"
				sp.HoldDuration = if placed then 1.2 else 0.4
			end
		end
		describeChocks()
		cas:GetAttributeChangedSignal("ChocksPlaced"):Connect(describeChocks)
		for _, s in ipairs({ -1, 1 }) do
			for _, dir in ipairs({ -1, 1 }) do
				wheelChock(k, "ZakladaciKlin", CFrame.new(s * 4.09, 0, REAR_AXLE.Z * 1.32) * CFrame.Angles(0, if dir > 0 then 0 else math.pi, 0), 1)
			end
		end

		cas.Parent = Workspace
		return cas
	end

	-- Neviditelné kolizní obálky; viditelné detaily nekolidují
	k:block("CabKolize", Vector3.new(7.0, 6.2, 7.0), CFrame.new(0, 5.05, -8.2), DARK, nil, { Trans = 1, Collide = true, Shadow = false })
	k:block("BodyKolize", Vector3.new(7.0, 6.9, 12.6), CFrame.new(0, 4.95, 1.95), DARK, nil, { Trans = 1, Collide = true, Shadow = false })

	buildCab(k)
	buildBody(k)
	buildRear(k, addSocket)

	for _, s in ipairs({ -1, 1 }) do
		VehicleParts.TruckWheel(k, "Wheel", 2.9, 1.0, CFrame.new(s * 2.92, 1.45, FRONT_AXLE.Z), s, false)
		VehicleParts.TruckWheel(k, "Wheel", 2.9, 1.7, CFrame.new(s * 2.57, 1.45, REAR_AXLE.Z), s, true)
		k:block("Zasterka", Vector3.new(1.6, 1.1, 0.06), CFrame.new(s * 2.6, 1.0, 6.5), BLACK, Enum.Material.Rubber, FLAT)
	end
	for _, z in ipairs({ FRONT_AXLE.Z, REAR_AXLE.Z }) do
		k:cyl("Naprava", 4.6, 0.5, CFrame.new(0, 1.45, z), DARK, METAL, FLAT)
	end

	-- Zakládací klíny k oběma zadním kolům: po založení se objeví u obou pneumatik
	local spotPrompts: { ProximityPrompt } = {}
	for _, s in ipairs({ -1, 1 }) do
		local spot = k:block(if s < 0 then "WheelChockSpot" else "WheelChockSpot_R", Vector3.new(1.3, 0.12, 4.6), CFrame.new(s * 4.2, 0.27, REAR_AXLE.Z), YELLOW, nil, { Trans = 1, Shadow = false, Query = true })
		CollectionService:AddTag(spot, "CAS_ChockSpot")
		local spotPrompt = addPrompt(spot, "", "Zajištění CAS (ML O.5)")
		spotPrompt.KeyboardKeyCode = Enum.KeyCode.U
		spotPrompt.MaxActivationDistance = 7
		table.insert(spotPrompts, spotPrompt)
	end
	local function describeChocks()
		local placed = cas:GetAttribute("ChocksPlaced") == true
		for _, spotPrompt in ipairs(spotPrompts) do
			spotPrompt.ActionText = if placed then "Odebrat klíny a vypnout majáky" else "Založit klíny a zapnout majáky"
			spotPrompt.HoldDuration = if placed then 1.2 else 0.4
		end
	end
	describeChocks()
	cas:GetAttributeChangedSignal("ChocksPlaced"):Connect(describeChocks)
	for _, s in ipairs({ -1, 1 }) do
		for i, dir in ipairs({ -1, 1 }) do
			local turn = CFrame.Angles(0, if dir > 0 then 0 else math.pi, 0)
			wheelChock(k, "ZakladaciKlin", CFrame.new(s * 2.95, 0, REAR_AXLE.Z) * turn, 1)
			if s < 0 then
				-- V držáku stojí klín na výšku, základnou k vozu
				local slot = CFrame.new(-2.85, 0.95, 6.35 + i * 0.75)
				wheelChock(k, "KlinVDrzaku", slot * CFrame.Angles(math.rad(90), 0, 0) * CFrame.Angles(0, 0, math.rad(90)) * CFrame.new(0, -CHOCK_GROUND, -1.35), 0)
				k:block("DrzakKlinu", Vector3.new(0.08, 1.0, 0.62), slot * CFrame.new(0.05, 0.1, 0), DARK, METAL, FLAT)
			end
		end
	end

	cas.Parent = Workspace
	return cas
end

-- Stejný model zakládacích klínů jako u CAS, pro jakékoli jiné vozidlo
function CasBuilder.PlaceWheelChocks(parent: Instance, wheelBase: CFrame)
	local k = ModelKit.new(parent, wheelBase)
	for _, dir in ipairs({ -1, 1 }) do
		local turn = CFrame.Angles(0, if dir > 0 then 0 else math.pi, 0)
		wheelChock(k, "ZalozenyKlin", turn, 0)
	end
end

return CasBuilder
