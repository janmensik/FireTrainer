--!strict
-- Rodinný dům se dvěma podlažími pro scénář požáru domu.
-- Místní souřadnice: průčelí se vchodem je na +Z, x < 0 je vlevo při pohledu z ulice.
-- Přízemí: kuchyň (x < -4), chodba se schodištěm, obývák (x > 4). Patro: dětský pokoj, chodba, ložnice.

local CollectionService = game:GetService("CollectionService")

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))

local HouseBuilder = {}

local HALF_W = 15 -- polovina délky průčelí
local HALF_D = 12 -- polovina hloubky domu
local FLOOR = 0.4 -- podlaha přízemí
local CEIL = 9.0 -- strop přízemí
local UPPER = 9.6 -- podlaha patra
local TOP = 18.0 -- strop patra
local WALL = 0.8
local INNER = 0.5
local SILL = UPPER + 0.5 -- parapet oken v patře, kam sahá žebřík
local LINTEL = SILL + 7.3 -- hasič v přilbě oknem projde i z horní příčky žebříku

HouseBuilder.HALF_W = HALF_W
HouseBuilder.HALF_D = HALF_D
HouseBuilder.UPPER = UPPER
HouseBuilder.SILL = SILL

local PLASTER = Color3.fromRGB(226, 214, 188)
local PLINTH = Color3.fromRGB(120, 116, 110)
local INSIDE = Color3.fromRGB(214, 208, 198)
local ROOF = Color3.fromRGB(142, 66, 48)
local WHITE = Color3.fromRGB(238, 238, 234)
local GLASS = Color3.fromRGB(140, 180, 202)
local WOOD = Color3.fromRGB(128, 92, 60)
local SOOT = Color3.fromRGB(30, 27, 25)

local CONCRETE = Enum.Material.Concrete
local PLASTIC = Enum.Material.SmoothPlastic
local WOODEN = Enum.Material.Wood
local METAL = Enum.Material.Metal

local SOLID: ModelKit.Opts = { Collide = true }
local FLAT: ModelKit.Opts = { Shadow = false }

export type Opening = { A: number, B: number, Lo: number, Hi: number }

-- Stěna podél osy X nebo Z s vynechanými otvory
local function wall(k: ModelKit.Kit, name: string, alongX: boolean, fixed: number, from: number, to: number, y0: number, y1: number, thick: number, color: Color3, openings: { Opening })
	local function piece(a: number, b: number, lo: number, hi: number)
		if b - a > 0.02 and hi - lo > 0.02 then
			local mid, y = (a + b) / 2, (lo + hi) / 2
			k:block(
				name,
				if alongX then Vector3.new(b - a, hi - lo, thick) else Vector3.new(thick, hi - lo, b - a),
				if alongX then CFrame.new(mid, y, fixed) else CFrame.new(fixed, y, mid),
				color, CONCRETE, SOLID
			)
		end
	end
	table.sort(openings, function(p, q)
		return p.A < q.A
	end)
	local at = from
	for _, o in ipairs(openings) do
		piece(at, o.A, y0, y1)
		piece(o.A, o.B, y0, o.Lo)
		piece(o.A, o.B, o.Hi, y1)
		at = o.B
	end
	piece(at, to, y0, y1)
end

local function prompt(part: BasePart, action: string, object: string, hold: number, distance: number): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = hold
	p.MaxActivationDistance = distance
	p.RequiresLineOfSight = false
	p.Parent = part
	return p
end

-- Zasklené okno, které jde prorazit Halliganem (odváděcí otvor pro PPV)
local function window(k: ModelKit.Kit, name: string, x: number, z: number, lo: number, hi: number, width: number): Part
	local glass = k:block(name, Vector3.new(width, hi - lo, 0.3), CFrame.new(x, (lo + hi) / 2, z), GLASS, Enum.Material.Glass, { Collide = true, Trans = 0.45, Shadow = false })
	CollectionService:AddTag(glass, "VentOpening")
	glass:SetAttribute("IsOpen", false)
	glass:SetAttribute("RequiresTool", true)
	glass:SetAttribute("OpeningRole", "Exhaust")
	prompt(glass, "Prorazit okno (Halligan)", "Okno", 0.5, 8)
	return glass
end

local function frame(k: ModelKit.Kit, x: number, z: number, lo: number, hi: number, width: number)
	local out = math.sign(z)
	local f = z + out * 0.42
	k:block("Ram", Vector3.new(width + 0.6, 0.3, 0.12), CFrame.new(x, hi + 0.15, f), WHITE, PLASTIC, FLAT)
	k:block("Ram", Vector3.new(0.3, hi - lo, 0.12), CFrame.new(x - width / 2 - 0.15, (lo + hi) / 2, f), WHITE, PLASTIC, FLAT)
	k:block("Ram", Vector3.new(0.3, hi - lo, 0.12), CFrame.new(x + width / 2 + 0.15, (lo + hi) / 2, f), WHITE, PLASTIC, FLAT)
	k:block("Parapet", Vector3.new(width + 0.8, 0.14, 0.4), CFrame.new(x, lo - 0.07, z + out * 0.55), PLINTH, METAL, FLAT)
end

local function zone(k: ModelKit.Kit, name: string, y0: number, y1: number, gasTemp: number, smoke: number)
	local z = k:block(name, Vector3.new(2 * (HALF_W - WALL) - 0.1, y1 - y0, 2 * (HALF_D - WALL) - 0.1), CFrame.new(0, (y0 + y1) / 2, 0),
		Color3.fromRGB(30, 30, 35), PLASTIC, { Trans = 0.75, Query = true, Shadow = false })
	CollectionService:AddTag(z, "CompartmentZone")
	z:SetAttribute("CeilingGasTemp", gasTemp)
	z:SetAttribute("SmokeDensity", smoke)
	z:SetAttribute("BackdraftRisk", 0)
	z:SetAttribute("IsVentilated", false)
end

local function lamp(k: ModelKit.Kit, x: number, y: number, z: number)
	local l = k:ell("Svetlo", Vector3.new(1, 0.5, 1), CFrame.new(x, y, z), Color3.fromRGB(255, 236, 190), Enum.Material.Neon, FLAT)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 226, 170)
	light.Range = 14
	light.Brightness = 0.8
	light.Parent = l
end

local function buildShell(k: ModelKit.Kit)
	-- Podlahy; v patře je nad schodištěm otvor (x 0 až 3,75, z -7 až 3), aby hasič s osobou na zádech nenarazil hlavou
	k:block("FloorGround", Vector3.new(2 * HALF_W, FLOOR, 2 * HALF_D), CFrame.new(0, FLOOR / 2, 0), Color3.fromRGB(150, 132, 108), Enum.Material.WoodPlanks, SOLID)
	local slabY, slabH = (CEIL + UPPER) / 2, UPPER - CEIL
	local function slab(x0: number, x1: number, z0: number, z1: number)
		k:block("FloorUpper", Vector3.new(x1 - x0, slabH, z1 - z0), CFrame.new((x0 + x1) / 2, slabY, (z0 + z1) / 2), Color3.fromRGB(160, 140, 112), Enum.Material.WoodPlanks, SOLID)
	end
	slab(-HALF_W, 0, -HALF_D, HALF_D)
	slab(3.75, HALF_W, -HALF_D, HALF_D)
	slab(0, 3.75, 3, HALF_D)
	slab(0, 3.75, -HALF_D, -7)
	k:block("CeilingTop", Vector3.new(2 * HALF_W, 0.4, 2 * HALF_D), CFrame.new(0, TOP + 0.2, 0), INSIDE, CONCRETE, SOLID)

	-- Obvodové zdi
	local zf, zb = HALF_D - WALL / 2, -(HALF_D - WALL / 2)
	local xw = HALF_W - WALL / 2
	wall(k, "WallFront", true, zf, -HALF_W, HALF_W, FLOOR, CEIL, WALL, PLASTER, {
		{ A = -11.2, B = -6.8, Lo = 3.4, Hi = 6.8 }, -- kuchyň, okno už prasklo
		{ A = -2.2, B = 2.2, Lo = FLOOR, Hi = 7.6 }, -- vchod
		{ A = 6.8, B = 11.2, Lo = 3.4, Hi = 6.8 }, -- obývák
	})
	wall(k, "WallBack", true, zb, -HALF_W, HALF_W, FLOOR, CEIL, WALL, PLASTER, {})
	wall(k, "WallFrontUp", true, zf, -HALF_W, HALF_W, UPPER, TOP, WALL, PLASTER, {
		{ A = -11.2, B = -6.8, Lo = SILL, Hi = LINTEL },
		{ A = 6.8, B = 11.2, Lo = SILL, Hi = LINTEL },
	})
	wall(k, "WallBackUp", true, zb, -HALF_W, HALF_W, UPPER, TOP, WALL, PLASTER, {
		{ A = 6.8, B = 11.2, Lo = SILL, Hi = LINTEL },
	})
	for _, s in ipairs({ -1, 1 }) do
		wall(k, "WallSide", false, s * xw, -HALF_D + WALL, HALF_D - WALL, FLOOR, CEIL, WALL, PLASTER, {})
		wall(k, "WallSideUp", false, s * xw, -HALF_D + WALL, HALF_D - WALL, UPPER, TOP, WALL, PLASTER, {})
		-- Štít
		k:poly("WallGable", { Vector2.new(-HALF_D, TOP + 0.4), Vector2.new(HALF_D, TOP + 0.4), Vector2.new(0, TOP + 7) }, 0.5, ModelKit.sidePlane(s * xw), PLASTER, CONCRETE, SOLID)
	end

	-- Římsy zakrývají čela stropů
	for _, y in ipairs({ slabY, TOP + 0.2 }) do
		for _, side in ipairs({ -1, 1 }) do
			k:block("Rimsa", Vector3.new(2 * HALF_W + 0.24, slabH + 0.1, 0.12), CFrame.new(0, y, side * (HALF_D + 0.04)), WHITE, CONCRETE, FLAT)
			k:block("Rimsa", Vector3.new(0.12, slabH + 0.1, 2 * HALF_D + 0.24), CFrame.new(side * (HALF_W + 0.04), y, 0), WHITE, CONCRETE, FLAT)
		end
	end

	-- Vnitřní příčky s průchody
	local iz = HALF_D - WALL
	wall(k, "WallInner", false, -4.25, -iz, iz, FLOOR, CEIL, INNER, INSIDE, {
		{ A = 2, B = 6.2, Lo = FLOOR, Hi = 7.6 },
		{ A = -9, B = -5, Lo = FLOOR, Hi = 7.6 },
	})
	wall(k, "WallInner", true, -2, -HALF_W + WALL, -4.5, FLOOR, CEIL, INNER, INSIDE, {})
	wall(k, "WallInner", false, 4.25, -iz, iz, FLOOR, CEIL, INNER, INSIDE, { { A = 5, B = 9.2, Lo = FLOOR, Hi = 7.6 } })
	wall(k, "WallInner", false, -4.25, -iz, iz, UPPER, TOP, INNER, INSIDE, { { A = 3.8, B = 8, Lo = UPPER, Hi = 16.8 } })
	wall(k, "WallInner", false, 4.25, -iz, iz, UPPER, TOP, INNER, INSIDE, { { A = 3.8, B = 8, Lo = UPPER, Hi = 16.8 } })

	-- Schodiště: po neviditelné rampě se chodí plynule, stupně jsou jen vidět
	local foot, head = Vector3.new(1.95, FLOOR, 4), Vector3.new(1.95, UPPER, -7)
	local rampDir = (head - foot)
	local ramp = k:block("StairRamp", Vector3.new(3.6, 0.3, rampDir.Magnitude), CFrame.lookAt((foot + head) / 2, head) * CFrame.new(0, -0.15, 0), WOOD, WOODEN, { Collide = true, Trans = 1, Shadow = false })
	ramp.CanTouch = false
	local steps = 11
	for i = 1, steps do
		local h = (UPPER - FLOOR) * i / steps
		k:block("Stupen", Vector3.new(3.6, 0.25, 1.15), CFrame.new(1.95, FLOOR + h - 0.42, 4 - (i - 0.5)), WOOD, WOODEN)
	end
	k:block("RailStairs", Vector3.new(0.15, 3, 10), CFrame.new(-0.05, UPPER + 1.5, -2), WOOD, WOODEN, { Collide = true, Trans = 0.15 })
	k:block("RailStairs", Vector3.new(3.75, 3, 0.15), CFrame.new(1.9, UPPER + 1.5, 3.05), WOOD, WOODEN, { Collide = true, Trans = 0.15 })

	-- Sedlová střecha a komín
	local rise = 7
	local half = HALF_D + 1.3
	local slope = math.atan2(rise, HALF_D)
	local length = half / math.cos(slope)
	for _, s in ipairs({ -1, 1 }) do
		local cf = CFrame.new(0, TOP + 0.4 + rise + 0.2, 0) * CFrame.Angles(s * slope, 0, 0) * CFrame.new(0, 0, s * length / 2)
		k:block("Roof", Vector3.new(2 * HALF_W + 1.6, 0.45, length), cf, ROOF, Enum.Material.ClayRoofTiles, SOLID)
	end
	k:block("Komin", Vector3.new(1.8, 5, 1.8), CFrame.new(-7, TOP + 6.6, -3), Color3.fromRGB(140, 80, 65), Enum.Material.Brick)
	for _, s in ipairs({ -1, 1 }) do
		k:block("Sokl", Vector3.new(0.12, 1.2, 2 * HALF_D + 0.2), CFrame.new(s * (HALF_W + 0.03), 0.6, 0), PLINTH, CONCRETE, FLAT)
	end
	k:block("Sokl", Vector3.new(2 * HALF_W + 0.2, 1.2, 0.12), CFrame.new(0, 0.6, -HALF_D - 0.03), PLINTH, CONCRETE, FLAT)
	for _, s in ipairs({ -1, 1 }) do
		k:block("Sokl", Vector3.new(HALF_W - 2.3, 1.2, 0.12), CFrame.new(s * (HALF_W + 2.3) / 2, 0.6, HALF_D + 0.03), PLINTH, CONCRETE, FLAT)
	end
end

local function buildFurniture(k: ModelKit.Kit)
	-- Kuchyň: linka, sporák, stůl
	local steel = Color3.fromRGB(150, 154, 160)
	k:block("Linka", Vector3.new(2.2, 2.8, 8), CFrame.new(-13, FLOOR + 1.4, 7), WHITE, WOODEN)
	k:block("Linka", Vector3.new(2.3, 0.2, 8.1), CFrame.new(-13, FLOOR + 2.9, 7), Color3.fromRGB(70, 66, 62), Enum.Material.Granite)
	k:block("Sporak", Vector3.new(2.2, 3, 2.2), CFrame.new(-13, FLOOR + 1.5, 1.7), steel, METAL)
	k:block("Stul", Vector3.new(4, 0.2, 2.6), CFrame.new(-8.6, FLOOR + 2.5, 8.2), WOOD, WOODEN)
	for _, x in ipairs({ -10.3, -6.9 }) do
		for _, z in ipairs({ 7.2, 9.2 }) do
			k:block("StulNoha", Vector3.new(0.25, 2.4, 0.25), CFrame.new(x, FLOOR + 1.2, z), WOOD, WOODEN)
		end
	end
	-- Obývák
	local sofa = Color3.fromRGB(92, 98, 116)
	k:block("Pohovka", Vector3.new(6, 1.2, 2.6), CFrame.new(9.5, FLOOR + 0.8, -6), sofa, Enum.Material.Fabric)
	k:block("Pohovka", Vector3.new(6, 1.8, 0.7), CFrame.new(9.5, FLOOR + 2, -7.2), sofa, Enum.Material.Fabric)
	k:block("Televize", Vector3.new(0.2, 2.2, 4), CFrame.new(14, FLOOR + 4, 1), Color3.fromRGB(18, 18, 20), PLASTIC)
	-- Patro: dětská postel, manželská postel, skříně
	k:block("Postel", Vector3.new(3, 1.2, 5.6), CFrame.new(-10, UPPER + 0.6, 2.5), Color3.fromRGB(96, 140, 170), Enum.Material.Fabric)
	k:block("Skrin", Vector3.new(4, 6, 1.8), CFrame.new(-9, UPPER + 3, -10), WOOD, WOODEN)
	k:block("Postel", Vector3.new(5.4, 1.2, 5.8), CFrame.new(11, UPPER + 0.6, -4), Color3.fromRGB(190, 180, 165), Enum.Material.Fabric)
	k:block("Skrin", Vector3.new(1.8, 6, 5), CFrame.new(5.5, UPPER + 3, -6), WOOD, WOODEN)
end

-- Elektrický rozvaděč na pravé straně a hlavní uzávěr plynu (HUP) na levé straně domu
local function buildEnergy(k: ModelKit.Kit)
	local function cabinet(name: string, x: number, z: number, color: Color3, label: string, labelColor: Color3, kind: string, action: string, object: string)
		local s = math.sign(x)
		local box = k:block(name, Vector3.new(0.7, 2.6, 2), CFrame.new(x + s * 0.35, 3.4, z), color, METAL, { Query = true })
		CollectionService:AddTag(box, "HouseSafetyPoint")
		box:SetAttribute("PointKind", kind)
		box:SetAttribute("Done", false)
		ModelKit.label(box, if s > 0 then Enum.NormalId.Right else Enum.NormalId.Left, label, labelColor)
		prompt(box, action, object, 0.8, 7)
	end
	cabinet("PowerBox", HALF_W, 4, Color3.fromRGB(196, 200, 204), "⚡ HLAVNÍ VYPÍNAČ", Color3.fromRGB(200, 30, 30), "Power", "Vypnout elektřinu v domě", "Elektroměrový rozvaděč")
	cabinet("GasBox", -HALF_W, 5, Color3.fromRGB(236, 196, 40), "HUP", Color3.fromRGB(20, 20, 20), "Gas", "Uzavřít přívod plynu", "Hlavní uzávěr plynu (HUP)")
	k:tube("PlynTrubka", Vector3.new(-HALF_W - 0.3, 0, 5), Vector3.new(-HALF_W - 0.3, 2.2, 5), 0.25, Color3.fromRGB(236, 196, 40), METAL)
	k:tube("ElTrubka", Vector3.new(HALF_W + 0.3, 0, 4), Vector3.new(HALF_W + 0.3, 2.2, 4), 0.2, Color3.fromRGB(90, 92, 96), PLASTIC)
end

local function buildGarden(k: ModelKit.Kit)
	k:block("Chodnik", Vector3.new(4.5, 0.08, 13), CFrame.new(0, 0.04, HALF_D + 6.5), Color3.fromRGB(150, 148, 142), Enum.Material.Pavement, FLAT)
	local fence = Color3.fromRGB(105, 78, 52)
	for _, s in ipairs({ -1, 1 }) do
		k:block("Plot", Vector3.new(10, 2.2, 0.2), CFrame.new(s * 11, 1.3, HALF_D + 11), fence, WOODEN, SOLID)
		for x = 6, 16, 5 do
			k:block("PlotSloupek", Vector3.new(0.4, 2.8, 0.4), CFrame.new(s * x, 1.4, HALF_D + 11), fence, WOODEN)
		end
	end
	local number = k:block("CisloDomu", Vector3.new(1.1, 0.8, 0.08), CFrame.new(3.4, 6, HALF_D + 0.05), Color3.fromRGB(190, 30, 30), METAL, FLAT)
	ModelKit.label(number, Enum.NormalId.Back, "118", Color3.new(1, 1, 1))
end

-- Plameny a kouř z prasklého kuchyňského okna; ohrožují žebřík postavený nad ním
local function buildWindowFlames(k: ModelKit.Kit)
	k:block("Saze", Vector3.new(4.8, 2.4, 0.05), CFrame.new(-9, 8.2, HALF_D + 0.02), SOOT, CONCRETE, { Shadow = false, Trans = 0.25 })
	local source = k:block("KitchenWindowJet", Vector3.new(3.8, 0.3, 0.3), CFrame.new(-9, 6.2, HALF_D), SOOT, PLASTIC, { Trans = 1, Shadow = false })
	local flame = Instance.new("ParticleEmitter")
	flame.Name = "PlamenOkna"
	flame.Texture = "rbxasset://textures/particles/fire_main.dds"
	flame.Color = ColorSequence.new(Color3.fromRGB(255, 200, 110), Color3.fromRGB(255, 90, 25))
	flame.LightEmission = 0.8
	flame.Size = NumberSequence.new(1.6, 0.4)
	flame.Transparency = NumberSequence.new(0.2, 1)
	flame.EmissionDirection = Enum.NormalId.Top
	flame.SpreadAngle = Vector2.new(18, 12)
	flame.Speed = NumberRange.new(5, 8)
	flame.Lifetime = NumberRange.new(0.4, 0.7)
	flame.Rate = 60
	flame.Parent = source
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "KourOkna"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(38, 36, 36))
	smoke.Size = NumberSequence.new(2, 7)
	smoke.Transparency = NumberSequence.new(0.35, 1)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.SpreadAngle = Vector2.new(20, 20)
	smoke.Speed = NumberRange.new(5, 9)
	smoke.Lifetime = NumberRange.new(2.5, 4)
	smoke.Rate = 22
	smoke.Parent = source
end

export type FireNodeFn = (string, Vector3, CFrame, any, number, number, string?, Instance) -> Part
export type VictimFn = (CFrame, Instance, ("Man" | "Woman")?) -> Part

function HouseBuilder.Build(container: Instance, origin: CFrame, addFireNode: FireNodeFn, addVictim: VictimFn, variant: string?): Model
	local house = Instance.new("Model")
	house.Name = "ScenarioHouse"
	local isFve = variant == "FVE"
	house:SetAttribute("Variant", if isFve then "FVE" else "Standard")
	house:SetAttribute("PowerOn", true)
	house:SetAttribute("GasOn", true)
	house:SetAttribute("GasCloud", 0)
	if isFve then
		house:SetAttribute("FveOff", false)
		house:SetAttribute("FvePanelsLive", true)
	end

	local k = ModelKit.new(house, origin)
	buildShell(k)
	buildFurniture(k)
	buildEnergy(k)
	buildGarden(k)
	buildWindowFlames(k)

	-- Vchodové dveře
	local door = k:block("HouseDoor", Vector3.new(4.4, 7.2, 0.35), CFrame.new(0, FLOOR + 3.6, HALF_D - WALL / 2), Color3.fromRGB(88, 56, 38), WOODEN, SOLID)
	CollectionService:AddTag(door, "HouseDoor")
	CollectionService:AddTag(door, "ThermalTarget")
	door:SetAttribute("IsOpen", false)
	door:SetAttribute("SurfaceTemp", 95)
	door:SetAttribute("OpeningRole", "Intake")
	prompt(door, "Vypáčit dveře (Halligan)", "Vchodové dveře", 0.8, 8)

	-- Okna; LadderTarget = sem lze postavit žebřík
	local zf, zb = HALF_D - WALL / 2, -(HALF_D - WALL / 2)
	frame(k, -9, zf, 3.4, 6.8, 4.4)
	frame(k, 9, zf, 3.4, 6.8, 4.4)
	window(k, "WindowLiving", 9, zf, 3.4, 6.8, 4.4)
	for _, w in ipairs({
		{ Name = "WindowChild", X = -9, Z = zf, Over = true },
		{ Name = "WindowBedFront", X = 9, Z = zf, Over = false },
		{ Name = "WindowBedBack", X = 9, Z = zb, Over = false },
	}) do
		frame(k, w.X, w.Z, SILL, LINTEL, 4.4)
		local glass = window(k, w.Name, w.X, w.Z, SILL, LINTEL, 4.4)
		CollectionService:AddTag(glass, "LadderTarget")
		glass:SetAttribute("AboveFire", w.Over)
		glass:SetAttribute("OutZ", math.sign(w.Z))
		glass:SetAttribute("Ladder", false)
	end

	for _, p in ipairs({ Vector3.new(0, CEIL - 0.3, 8), Vector3.new(9.5, CEIL - 0.3, 2), Vector3.new(-1.5, TOP - 0.3, 3), Vector3.new(9.5, TOP - 0.3, 4) }) do
		lamp(k, p.X, p.Y, p.Z)
	end
	lamp(k, 0, 8.3, HALF_D + 0.5)

	zone(k, "ZoneGround", FLOOR + 0.05, CEIL - 0.05, 380, 0.85)
	zone(k, "ZoneUpper", UPPER + 0.05, TOP - 0.05, 230, 0.7)

	-- Místa obhlídky domu ze všech čtyř stran
	for _, s in ipairs({
		{ Side = "A", Pos = Vector3.new(-7, 1, HALF_D + 7) },
		{ Side = "B", Pos = Vector3.new(-HALF_W - 5, 1, 0) },
		{ Side = "C", Pos = Vector3.new(4, 1, -HALF_D - 6) },
		{ Side = "D", Pos = Vector3.new(HALF_W + 5, 1, 0) },
	}) do
		local point = k:block("SurveyPoint", Vector3.one, CFrame.new(s.Pos), WHITE, PLASTIC, { Trans = 1, Shadow = false })
		CollectionService:AddTag(point, "SurveyPoint")
		point:SetAttribute("Side", s.Side)
		point:SetAttribute("Seen", false)
	end

	-- Bod na průčelí, od kterého se měří odstup CAS
	k:block("FireFront", Vector3.one, CFrame.new(0, 1, HALF_D), WHITE, PLASTIC, { Trans = 1, Shadow = false })

	local gas = addFireNode("KitchenGasFire", Vector3.new(2.4, 1.6, 2.4), origin * CFrame.new(-12.4, 4.2, 1.7), "GasLeak", 700, 100, nil, house)
	gas:SetAttribute("Leaking", true)
	addFireNode("KitchenFire", Vector3.new(4.2, 2, 3), origin * CFrame.new(-8.6, 4, 8), "Solid", 620, 90, nil, house)
	addFireNode("SofaFire", Vector3.new(5, 1.8, 2.8), origin * CFrame.new(9.5, 2.6, -5.8), "Solid", 540, 80, nil, house)
	addFireNode("ChildRoomFire", Vector3.new(3.4, 2, 5), origin * CFrame.new(-10, UPPER + 2, 2.5), "Solid", 560, 85, nil, house)

	addVictim(origin * CFrame.new(7.6, UPPER + 0.5, 2), house, "Woman")

	if isFve then
		-- Fotovoltaické panely uložené přímo na přední střešní rovině (BŘ ML P.47)
		local rise = 7
		local slope = math.atan2(rise, HALF_D)
		local roofCf = CFrame.new(0, TOP + 0.4 + rise + 0.2, 0) * CFrame.Angles(slope, 0, 0)
		local frameColor = Color3.fromRGB(195, 200, 208)
		local cellColor = Color3.fromRGB(18, 42, 92)
		for row = 0, 1 do
			for col = -1, 1 do
				local px = col * 7.0
				local pz = 4.0 + row * 4.5
				k:block("FveFrame", Vector3.new(6.4, 0.22, 4.0), roofCf * CFrame.new(px, 0.34, pz), frameColor, METAL, { Shadow = false })
				local panel = k:block("FvePanel", Vector3.new(6.0, 0.14, 3.6), roofCf * CFrame.new(px, 0.44, pz), cellColor, Enum.Material.Glass, { Refl = 0.3, Shadow = false })
				CollectionService:AddTag(panel, "ThermalTarget")
				panel:SetAttribute("SurfaceTemp", 65)
			end
		end
		-- Střídač / DC odpojovač FVE na pravé zdi dál od hlavního vypínače (PowerBox je na Z = 4)
		local fveBox = k:block("FveBox", Vector3.new(0.6, 2.2, 1.8), CFrame.new(HALF_W + 0.3, 4.6, -2.5), Color3.fromRGB(235, 130, 20), METAL, { Collide = true, Query = true })
		CollectionService:AddTag(fveBox, "HouseSafetyPoint")
		fveBox:SetAttribute("PointKind", "Fve")
		fveBox:SetAttribute("Done", false)
		prompt(fveBox, "Vypnout střídač / DC odpojovač FVE", "Střídač FVE (ML P.47)", 0.8, 7)
		local sign = k:block("FveSign", Vector3.new(0.08, 1.0, 2.4), CFrame.new(HALF_W + 0.1, 6.6, -2.5), Color3.fromRGB(245, 200, 30), nil, { Shadow = false })
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Right
		sg.Parent = sign
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.SourceSansBold
		lbl.TextScaled = true
		lbl.TextColor3 = Color3.new(0, 0, 0)
		lbl.Text = "FVE POD NAPĚTÍM"
		lbl.Parent = sg
		-- Ohnisko na střeše přímo na dolních panelech: bezpečně hasí jen roztříštěný proud z ≥ 5 m
		local fveFire = addFireNode("FveFire", Vector3.new(5.5, 2.0, 3.8), origin * roofCf * CFrame.new(0, 1.3, 8.8), "Solid", 580, 65, nil, house)
		fveFire:SetAttribute("IsFve", true)
	end

	house.Parent = container
	return house
end

return HouseBuilder
