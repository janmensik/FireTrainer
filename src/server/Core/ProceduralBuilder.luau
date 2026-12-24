--!strict
-- Procedurální stavitel modelů podle MODEL_CONTRACT.md
-- Zajišťuje, že hra běží okamžitě na jakékoli mapě bez závislosti na ručních modelech v .rbxlx

local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local ProceduralBuilder = {}

local function makePart(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	anchored: boolean?,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.Anchored = if anchored == nil then true else anchored
	p.CanCollide = if canCollide == nil then true else canCollide
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeCylinder(
	name: string,
	length: number,
	diameter: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	anchored: boolean?,
	canCollide: boolean?
): Part
	local p = makePart(
		name,
		Vector3.new(length, diameter, diameter),
		cframe,
		color,
		material,
		parent,
		anchored,
		canCollide
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function makeWheel(
	name: string,
	diameter: number,
	width: number,
	cframe: CFrame,
	parent: Instance,
	rimColor: Color3?
)
	makeCylinder(name, width, diameter, cframe, Color3.fromRGB(24, 24, 27), Enum.Material.Rubber, parent, true, true)
	makeCylinder(
		name .. "_Rim",
		width + 0.06,
		diameter * 0.56,
		cframe,
		rimColor or Color3.fromRGB(165, 170, 178),
		Enum.Material.Metal,
		parent,
		true,
		false
	)
	makeCylinder(
		name .. "_Hub",
		width + 0.12,
		diameter * 0.24,
		cframe,
		Color3.fromRGB(45, 48, 54),
		Enum.Material.Metal,
		parent,
		true,
		false
	)
end

local function addSocket(
	part: BasePart,
	socketId: string,
	socketKind: Types.SocketKind,
	parentEquipId: string,
	valveOpen: boolean
)
	CollectionService:AddTag(part, "WaterSocket")
	part:SetAttribute("SocketId", socketId)
	part:SetAttribute("SocketKind", socketKind)
	part:SetAttribute("ParentEquipmentId", parentEquipId)
	part:SetAttribute("ValveOpen", valveOpen)
	part:SetAttribute("ConnectedHoseId", "")
	part:SetAttribute("HasNozzle", false)

	if not part:FindFirstChild("SocketAttach") then
		local att = Instance.new("Attachment")
		att.Name = "SocketAttach"
		att.Parent = part
	end

	local prompt = part:FindFirstChildOfClass("ProximityPrompt")
	if not prompt then
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = "SocketPrompt"
		prompt.ActionText = "Připojit / Ventil"
		prompt.ObjectText = socketId
		prompt.HoldDuration = 0.25
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Parent = part
	end
end

local function addFireNode(
	name: string,
	size: Vector3,
	cframe: CFrame,
	fuelClass: Types.FuelClass,
	heat: number,
	fuel: number,
	blockedBy: string?,
	parent: Instance
): Part
	local part = makePart(name, size, cframe, Color3.fromRGB(45, 35, 30), Enum.Material.SmoothPlastic, parent, true, false)
	part.Transparency = 0.65
	CollectionService:AddTag(part, "FireNode")
	CollectionService:AddTag(part, "ThermalTarget")
	part:SetAttribute("FuelClass", fuelClass)
	part:SetAttribute("Heat", heat)
	part:SetAttribute("Fuel", fuel)
	part:SetAttribute("Active", true)
	part:SetAttribute("SurfaceTemp", heat)
	if blockedBy then
		part:SetAttribute("BlockedBy", blockedBy)
	end

	local fire = Instance.new("Fire")
	fire.Name = "FireEffect"
	fire.Size = math.clamp(size.Magnitude * 1.4, 4, 14)
	fire.Heat = 12
	fire.Parent = part

	local smoke = Instance.new("Smoke")
	smoke.Name = "SmokeEffect"
	smoke.Opacity = 0.45
	smoke.RiseVelocity = 6
	smoke.Size = 4
	smoke.Color = Color3.fromRGB(45, 45, 50)
	smoke.Parent = part

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 40)
	light.Range = 22
	light.Brightness = 2.5
	light.Parent = part

	return part
end

-- Vytvoří standardizovaný model CAS (cisterna) podle MODEL_CONTRACT.md
function ProceduralBuilder.EnsureCAS(pivotCFrame: CFrame): Model
	local existing = Workspace:FindFirstChild("CAS")
	if existing and existing:IsA("Model") then
		existing:Destroy()
	end

	local cas = Instance.new("Model")
	cas.Name = "CAS"
	cas:SetAttribute("TankCapacity", Config.Water.TANK_CAPACITY)
	cas:SetAttribute("HandbrakeSet", false)
	cas:SetAttribute("ChocksPlaced", false)
	cas:SetAttribute("BeaconsOn", false)
	cas:SetAttribute("DamageHeat", 0)

	local chassis = makePart(
		"Chassis",
		Vector3.new(6.2, 1.0, 18.4),
		pivotCFrame * CFrame.new(0, 1.5, 0),
		Color3.fromRGB(32, 34, 38),
		Enum.Material.Metal,
		cas
	)
	cas.PrimaryPart = chassis

	local redFire = Color3.fromRGB(198, 22, 24)
	local stripeWhite = Color3.fromRGB(242, 244, 248)
	local darkTrim = Color3.fromRGB(28, 30, 34)

	-- Kabina vpředu (-Z) s realistickou maskou a nárazníkem
	makePart("Cab", Vector3.new(6.4, 4.1, 5.2), pivotCFrame * CFrame.new(0, 4.35, -6.2), redFire, Enum.Material.SmoothPlastic, cas)
	makePart("CabRoof", Vector3.new(6.2, 0.35, 4.8), pivotCFrame * CFrame.new(0, 6.5, -6.1), redFire, Enum.Material.SmoothPlastic, cas)
	makePart("CabStripe", Vector3.new(6.46, 0.45, 5.24), pivotCFrame * CFrame.new(0, 3.2, -6.2), stripeWhite, Enum.Material.SmoothPlastic, cas, true, false)

	-- Čelní sklo, boční okna a sloupky
	makePart("Windshield", Vector3.new(5.6, 1.75, 0.25), pivotCFrame * CFrame.new(0, 5.0, -8.78), Color3.fromRGB(85, 130, 165), Enum.Material.Glass, cas, true, false).Transparency = 0.25
	makePart("SideWinL", Vector3.new(0.2, 1.5, 2.8), pivotCFrame * CFrame.new(-3.2, 5.0, -6.4), Color3.fromRGB(70, 110, 145), Enum.Material.Glass, cas, true, false).Transparency = 0.25
	makePart("SideWinR", Vector3.new(0.2, 1.5, 2.8), pivotCFrame * CFrame.new(3.2, 5.0, -6.4), Color3.fromRGB(70, 110, 145), Enum.Material.Glass, cas, true, false).Transparency = 0.25
	-- Zpětná zrcátka
	makePart("MirrorL", Vector3.new(0.45, 1.1, 0.35), pivotCFrame * CFrame.new(-3.6, 4.9, -8.3), darkTrim, Enum.Material.SmoothPlastic, cas, true, false)
	makePart("MirrorR", Vector3.new(0.45, 1.1, 0.35), pivotCFrame * CFrame.new(3.6, 4.9, -8.3), darkTrim, Enum.Material.SmoothPlastic, cas, true, false)

	-- Přední nárazník, maska chladiče, SPZ a světlomety
	makePart("FrontBumper", Vector3.new(6.6, 0.9, 0.8), pivotCFrame * CFrame.new(0, 1.65, -9.2), Color3.fromRGB(235, 235, 240), Enum.Material.Metal, cas)
	makePart("FrontGrille", Vector3.new(4.2, 1.1, 0.2), pivotCFrame * CFrame.new(0, 3.0, -8.82), darkTrim, Enum.Material.Metal, cas, true, false)
	makePart("GrilleBadge", Vector3.new(0.9, 0.45, 0.24), pivotCFrame * CFrame.new(0, 3.0, -8.84), Color3.fromRGB(205, 210, 220), Enum.Material.Metal, cas, true, false)
	makePart("HeadlightL", Vector3.new(0.9, 0.45, 0.25), pivotCFrame * CFrame.new(-2.4, 2.4, -8.85), Color3.fromRGB(255, 250, 225), Enum.Material.Neon, cas, true, false)
	makePart("HeadlightR", Vector3.new(0.9, 0.45, 0.25), pivotCFrame * CFrame.new(2.4, 2.4, -8.85), Color3.fromRGB(255, 250, 225), Enum.Material.Neon, cas, true, false)

	-- Nástavba vzadu (+Z) s reflexními prvky a pochozí střechou
	makePart("Body", Vector3.new(6.5, 4.6, 12.2), pivotCFrame * CFrame.new(0, 4.55, 2.7), redFire, Enum.Material.SmoothPlastic, cas)
	makePart("BodyStripe", Vector3.new(6.56, 0.45, 12.24), pivotCFrame * CFrame.new(0, 3.2, 2.7), stripeWhite, Enum.Material.SmoothPlastic, cas, true, false)
	makePart("RoofDeck", Vector3.new(6.1, 0.18, 11.8), pivotCFrame * CFrame.new(0, 6.92, 2.7), Color3.fromRGB(165, 170, 178), Enum.Material.DiamondPlate, cas)
	makePart("RoofBox", Vector3.new(1.8, 0.7, 8.5), pivotCFrame * CFrame.new(-1.6, 7.35, 2.5), Color3.fromRGB(185, 190, 198), Enum.Material.Metal, cas)
	makePart("RoofLadder", Vector3.new(1.4, 0.35, 9.2), pivotCFrame * CFrame.new(1.6, 7.2, 2.7), Color3.fromRGB(200, 205, 212), Enum.Material.Metal, cas)

	-- Blatníky a realistická válcová kola (vpředu jednoduchá, vzadu dvoumontáž)
	for _, zOff in ipairs({ -5.8, 2.5, 5.6 }) do
		for _, xOff in ipairs({ -3.0, 3.0 }) do
			local wWidth = if zOff > 0 then 1.35 else 1.0
			makeWheel("Wheel", 2.5, wWidth, pivotCFrame * CFrame.new(xOff, 1.25, zOff), cas, Color3.fromRGB(185, 190, 198))
		end
	end

	-- Výstražná rampa + oranžová alej
	local beaconBase = makePart("BeaconMount", Vector3.new(5.2, 0.18, 0.9), pivotCFrame * CFrame.new(0, 6.72, -6.2), darkTrim, Enum.Material.Metal, cas, true, false)
	local beaconBar = makePart(
		"BeaconBar",
		Vector3.new(5.4, 0.4, 0.95),
		pivotCFrame * CFrame.new(0, 6.95, -6.2),
		Color3.fromRGB(28, 115, 235),
		Enum.Material.Neon,
		cas,
		true,
		false
	)
	makePart("BeaconCenter", Vector3.new(1.4, 0.42, 0.98), pivotCFrame * CFrame.new(0, 6.95, -6.2), stripeWhite, Enum.Material.SmoothPlastic, cas, true, false)
	local beaconLight = Instance.new("PointLight")
	beaconLight.Name = "BeaconLight"
	beaconLight.Color = Color3.fromRGB(40, 130, 255)
	beaconLight.Range = 28
	beaconLight.Enabled = false
	beaconLight.Parent = beaconBar
	beaconBase:SetAttribute("Role", "BeaconMount")

	local alley = makePart(
		"AmberAlley",
		Vector3.new(4.8, 0.36, 0.28),
		pivotCFrame * CFrame.new(0, 6.5, 8.85),
		Color3.fromRGB(255, 165, 0),
		Enum.Material.Neon,
		cas,
		true,
		false
	)
	alley.Transparency = 0.45

	-- Zadní bezpečnostní šrafování
	makePart("ChevronL", Vector3.new(0.95, 2.9, 0.14), pivotCFrame * CFrame.new(-2.7, 3.6, 8.82), Color3.fromRGB(235, 195, 25), Enum.Material.SmoothPlastic, cas, true, false)
	makePart("ChevronR", Vector3.new(0.95, 2.9, 0.14), pivotCFrame * CFrame.new(2.7, 3.6, 8.82), Color3.fromRGB(235, 195, 25), Enum.Material.SmoothPlastic, cas, true, false)

	-- Zadní panel čerpadla + manometry + výtlaky se spojkami Storz
	makePart("PumpBayFrame", Vector3.new(4.5, 3.4, 0.25), pivotCFrame * CFrame.new(0, 3.6, 8.78), darkTrim, Enum.Material.Metal, cas)
	local pumpPanel = makePart(
		"PumpPanelPart",
		Vector3.new(4.1, 2.9, 0.35),
		pivotCFrame * CFrame.new(0, 3.6, 8.9),
		Color3.fromRGB(68, 74, 82),
		Enum.Material.Metal,
		cas
	)
	-- Dekorativní budíky (manometry) na panelu
	for _, gx in ipairs({ -1.2, 0, 1.2 }) do
		makeCylinder("Gauge", 0.14, 0.48, pivotCFrame * CFrame.new(gx, 4.35, 9.08) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(235, 240, 245), Enum.Material.SmoothPlastic, cas, true, false)
	end
	CollectionService:AddTag(pumpPanel, "CAS_PumpPanel")
	local pumpPrompt = Instance.new("ProximityPrompt")
	pumpPrompt.ActionText = "Otevřít panel čerpadla"
	pumpPrompt.ObjectText = "Čerpadlo CAS"
	pumpPrompt.HoldDuration = 0.2
	pumpPrompt.MaxActivationDistance = 10
	pumpPrompt.RequiresLineOfSight = false
	pumpPrompt.Parent = pumpPanel

	local outB1 = makeCylinder(
		"Outlet_B1",
		0.7,
		0.75,
		pivotCFrame * CFrame.new(-1.6, 2.35, 9.15) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(195, 200, 210),
		Enum.Material.Metal,
		cas
	)
	addSocket(outB1, "CAS_B1", "B_Out", "CAS", false)

	local outB2 = makeCylinder(
		"Outlet_B2",
		0.7,
		0.75,
		pivotCFrame * CFrame.new(1.6, 2.35, 9.15) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(195, 200, 210),
		Enum.Material.Metal,
		cas
	)
	addSocket(outB2, "CAS_B2", "B_Out", "CAS", false)

	local fillB = makeCylinder(
		"Intake_TankFill",
		0.7,
		0.75,
		pivotCFrame * CFrame.new(0, 2.35, 9.15) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(70, 155, 225),
		Enum.Material.Metal,
		cas
	)
	addSocket(fillB, "CAS_FILL", "B_In", "CAS", false)

	-- Roletové skříně s žebrováním + výstrojní skříň + klíny
	local function makeShutter(name: string, localPos: Vector3, tag: string, category: string?, text: string)
		local p = makePart(
			name,
			Vector3.new(0.28, 3.3, 4.2),
			pivotCFrame * CFrame.new(localPos),
			Color3.fromRGB(178, 184, 194),
			Enum.Material.Metal,
			cas
		)
		-- Rám a madlo rolety
		local sideSign = if localPos.X < 0 then -0.16 else 0.16
		makePart(name .. "_Handle", Vector3.new(0.12, 0.16, 3.6), pivotCFrame * CFrame.new(localPos.X + sideSign, localPos.Y - 1.4, localPos.Z), darkTrim, Enum.Material.Metal, cas, true, false)
		CollectionService:AddTag(p, tag)
		if category then
			p:SetAttribute("Category", category)
		end
		local pr = Instance.new("ProximityPrompt")
		pr.ActionText = text
		pr.ObjectText = "Nástavba CAS"
		pr.HoldDuration = 0.2
		pr.MaxActivationDistance = 10
		pr.RequiresLineOfSight = false
		pr.Parent = p
	end

	makeShutter("Shutter_Hoses", Vector3.new(-3.3, 4.1, 2.2), "CAS_Shutter", "Hoses", "Vybavení: Hadice a proudnice")
	makeShutter("Shutter_Tech", Vector3.new(3.3, 4.1, 2.2), "CAS_Shutter", "Tech", "Vybavení: TIC, PPV, Halligan, Kužely")
	makeShutter("Locker_PPE", Vector3.new(-3.3, 4.1, -1.8), "CAS_LockerPPE", nil, "Výstroj OOP / IDP / Role")

	local chockSpot = makePart(
		"WheelChockSpot",
		Vector3.new(1.3, 0.7, 1.3),
		pivotCFrame * CFrame.new(-4.2, 0.35, 5.6),
		Color3.fromRGB(240, 195, 25),
		Enum.Material.SmoothPlastic,
		cas,
		true,
		false
	)
	chockSpot.Transparency = 0.35
	CollectionService:AddTag(chockSpot, "CAS_ChockSpot")
	local chockPrompt = Instance.new("ProximityPrompt")
	chockPrompt.ActionText = "Založit klíny & zapnout majáky"
	chockPrompt.ObjectText = "Zajištění CAS (ML O.5)"
	chockPrompt.HoldDuration = 0.2
	chockPrompt.MaxActivationDistance = 10
	chockPrompt.RequiresLineOfSight = false
	chockPrompt.Parent = chockSpot

	cas.Parent = Workspace
	return cas
end

-- Zajistí pevný podklad (Baseplate) a SpawnLocation v prázdné scéně z Rojo
function ProceduralBuilder.EnsureBaseWorld()
	if not Workspace:FindFirstChild("Baseplate") then
		makePart(
			"Baseplate",
			Vector3.new(512, 4, 512),
			CFrame.new(0, -2, 0),
			Color3.fromRGB(82, 108, 72),
			Enum.Material.Grass,
			Workspace,
			true,
			true
		)
	end

	-- Starší sestavení ukládala jen Position, kterou Studio při načtení ignoruje
	-- (podklad pak ležel o 2 studs výš a zakryl vozovku)
	local base = Workspace:FindFirstChild("Baseplate")
	if base and base:IsA("BasePart") then
		base.CFrame = CFrame.new(0, -base.Size.Y / 2, 0)
	end

	if not Workspace:FindFirstChildOfClass("SpawnLocation") then
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "SpawnLocation"
		spawn.Size = Vector3.new(8, 1, 8)
		spawn.CFrame = CFrame.new(-10, 0.5, 22)
		spawn.Anchored = true
		spawn.CanCollide = true
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Color = Color3.fromRGB(130, 135, 145)
		spawn.Material = Enum.Material.Concrete
		spawn.Parent = Workspace
	end
end

-- Vytvoří základní silnici a hydrant pro všechny scénáře
function ProceduralBuilder.BuildEnvironment(container: Instance)
	ProceduralBuilder.EnsureBaseWorld()
	-- Vozovka
	makePart(
		"RoadSurface",
		Vector3.new(28, 0.2, 220),
		CFrame.new(0, 0.1, 0),
		Color3.fromRGB(48, 50, 56),
		Enum.Material.Asphalt,
		container
	)
	-- Přerušovaná středová čára a krajnice
	for z = -100, 100, 14 do
		makePart("RoadStripe", Vector3.new(0.36, 0.22, 6.5), CFrame.new(0, 0.12, z), Color3.fromRGB(235, 235, 235), Enum.Material.SmoothPlastic, container, true, false)
	end
	makePart("EdgeLineL", Vector3.new(0.3, 0.22, 220), CFrame.new(-13.2, 0.12, 0), Color3.fromRGB(225, 225, 225), Enum.Material.SmoothPlastic, container, true, false)
	makePart("EdgeLineR", Vector3.new(0.3, 0.22, 220), CFrame.new(13.2, 0.12, 0), Color3.fromRGB(225, 225, 225), Enum.Material.SmoothPlastic, container, true, false)

	-- Betonové obrubníky podél vozovky
	makePart("CurbL", Vector3.new(0.8, 0.45, 220), CFrame.new(-14.4, 0.225, 0), Color3.fromRGB(150, 152, 156), Enum.Material.Concrete, container)
	makePart("CurbR", Vector3.new(0.8, 0.45, 220), CFrame.new(14.4, 0.225, 0), Color3.fromRGB(150, 152, 156), Enum.Material.Concrete, container)

	-- Nadzemní hydrant u krajnice (český typ s přírubou a víkem)
	local hydrantModel = Instance.new("Model")
	hydrantModel.Name = "Hydrant"
	local hPos = Vector3.new(-16, 0, 22)
	makeCylinder("HydrantBase", 0.25, 1.5, CFrame.new(hPos + Vector3.new(0, 0.125, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(120, 125, 132), Enum.Material.Metal, hydrantModel)
	makeCylinder("HydrantBody", 3.1, 0.95, CFrame.new(hPos + Vector3.new(0, 1.75, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(205, 28, 28), Enum.Material.Metal, hydrantModel)
	makeCylinder("HydrantCap", 0.35, 1.12, CFrame.new(hPos + Vector3.new(0, 3.35, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(180, 24, 24), Enum.Material.Metal, hydrantModel)
	makeCylinder("HydrantNut", 0.25, 0.35, CFrame.new(hPos + Vector3.new(0, 3.6, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(190, 195, 205), Enum.Material.Metal, hydrantModel, true, false)

	local hydPort = makeCylinder(
		"HydrantOutlet",
		0.7,
		0.62,
		CFrame.new(hPos + Vector3.new(0.75, 2.2, 0)),
		Color3.fromRGB(190, 195, 205),
		Enum.Material.Metal,
		hydrantModel
	)
	addSocket(hydPort, "HYDRANT_1", "B_Out", "Hydrant", false)
	-- Druhý dekorativní výtok B
	makeCylinder("HydrantOutletSide", 0.5, 0.56, CFrame.new(hPos + Vector3.new(0, 2.2, 0.65)) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(170, 175, 185), Enum.Material.Metal, hydrantModel, true, false)
	hydrantModel.Parent = container
end

-- Scénář A: Požár osobního automobilu (ICE / LPG / EV)
function ProceduralBuilder.BuildCarScenario(container: Instance, driveType: Types.CarDriveType)
	ProceduralBuilder.BuildEnvironment(container)

	local car = Instance.new("Model")
	car.Name = "ScenarioCar"
	car:SetAttribute("DriveType", driveType)
	car:SetAttribute("EvPluggedIn", driveType == "EV")
	car:SetAttribute("EvHvDisabled", false)
	car:SetAttribute("GasValveClosed", false)

	local carCenter = CFrame.new(4, 0, -24)
	local paintColor = if driveType == "EV"
		then Color3.fromRGB(40, 125, 188)
		elseif driveType == "LPG" then Color3.fromRGB(52, 142, 78)
		else Color3.fromRGB(168, 42, 42)
	local trimColor = Color3.fromRGB(28, 30, 34)

	local body = makePart(
		"CarBody",
		Vector3.new(6.2, 1.85, 12.6),
		carCenter * CFrame.new(0, 1.75, 0),
		paintColor,
		Enum.Material.Metal,
		car
	)
	car.PrimaryPart = body
	CollectionService:AddTag(body, "ThermalTarget")
	body:SetAttribute("SurfaceTemp", 180)

	-- Nárazníky, maska, světla
	makePart("FrontBumper", Vector3.new(6.3, 0.75, 0.55), carCenter * CFrame.new(0, 1.15, -6.4), trimColor, Enum.Material.SmoothPlastic, car)
	makePart("RearBumper", Vector3.new(6.3, 0.75, 0.55), carCenter * CFrame.new(0, 1.15, 6.4), trimColor, Enum.Material.SmoothPlastic, car)
	makePart("Grille", Vector3.new(3.2, 0.65, 0.16), carCenter * CFrame.new(0, 1.65, -6.35), Color3.fromRGB(20, 22, 25), Enum.Material.Metal, car, true, false)
	makePart("HeadlightL", Vector3.new(1.0, 0.42, 0.2), carCenter * CFrame.new(-2.2, 1.85, -6.34), Color3.fromRGB(245, 240, 210), Enum.Material.Neon, car, true, false)
	makePart("HeadlightR", Vector3.new(1.0, 0.42, 0.2), carCenter * CFrame.new(2.2, 1.85, -6.34), Color3.fromRGB(245, 240, 210), Enum.Material.Neon, car, true, false)
	makePart("TaillightL", Vector3.new(1.1, 0.4, 0.2), carCenter * CFrame.new(-2.2, 1.95, 6.34), Color3.fromRGB(220, 30, 30), Enum.Material.Neon, car, true, false)
	makePart("TaillightR", Vector3.new(1.1, 0.4, 0.2), carCenter * CFrame.new(2.2, 1.95, 6.34), Color3.fromRGB(220, 30, 30), Enum.Material.Neon, car, true, false)

	-- 4 realistická kola s disky
	for _, zOff in ipairs({ -4.1, 4.1 }) do
		for _, xOff in ipairs({ -3.05, 3.05 }) do
			makeWheel("CarWheel", 2.0, 0.75, carCenter * CFrame.new(xOff, 1.0, zOff), car, Color3.fromRGB(180, 185, 192))
		end
	end

	-- Prosklená kabina + střecha + zrcátka
	local cabinGlass = makePart("CarCabin", Vector3.new(5.5, 1.65, 6.0), carCenter * CFrame.new(0, 3.5, 0.5), Color3.fromRGB(45, 55, 68), Enum.Material.Glass, car)
	cabinGlass.Transparency = 0.35
	makePart("CarRoof", Vector3.new(5.6, 0.22, 5.4), carCenter * CFrame.new(0, 4.38, 0.6), paintColor, Enum.Material.Metal, car)
	makePart("CarMirrorL", Vector3.new(0.55, 0.35, 0.3), carCenter * CFrame.new(-3.2, 2.85, -1.8), trimColor, Enum.Material.SmoothPlastic, car, true, false)
	makePart("CarMirrorR", Vector3.new(0.55, 0.35, 0.3), carCenter * CFrame.new(3.2, 2.85, -1.8), trimColor, Enum.Material.SmoothPlastic, car, true, false)

	-- Kapota (okluze motoru)
	local hood = makePart(
		"Hood",
		Vector3.new(5.8, 0.24, 4.1),
		carCenter * CFrame.new(0, 2.75, -4.3),
		Color3.fromRGB(115, 42, 42),
		Enum.Material.Metal,
		car
	)
	CollectionService:AddTag(hood, "BreachablePart")
	CollectionService:AddTag(hood, "ThermalTarget")
	hood:SetAttribute("IsOpen", false)
	hood:SetAttribute("RequiresTool", true)
	hood:SetAttribute("SurfaceTemp", 310)
	local hoodPrompt = Instance.new("ProximityPrompt")
	hoodPrompt.ActionText = "Vypáčit kapotu (Halligan)"
	hoodPrompt.ObjectText = "Kapota motoru"
	hoodPrompt.HoldDuration = 0.5
	hoodPrompt.MaxActivationDistance = 7
	hoodPrompt.Parent = hood

	-- Ohniska
	addFireNode("EngineFire", Vector3.new(3.8, 1.4, 3.0), carCenter * CFrame.new(0, 2.0, -4.3), "Solid", 650, 100, "Hood", car)
	addFireNode("CabinFire", Vector3.new(4.0, 1.4, 4.2), carCenter * CFrame.new(0, 2.8, 0.4), "Solid", 520, 85, nil, car)
	addFireNode("SpillFire", Vector3.new(4.5, 0.4, 4.5), carCenter * CFrame.new(-3.2, 0.3, -1.5), "Liquid", 480, 75, nil, car)

	-- Specifika LPG / CNG
	if driveType == "LPG" then
		local lpgTank = makePart(
			"LpgMultivalve",
			Vector3.new(2.2, 1.2, 2.2),
			carCenter * CFrame.new(0, 2.1, 4.8),
			Color3.fromRGB(220, 180, 40),
			Enum.Material.Metal,
			car
		)
		CollectionService:AddTag(lpgTank, "LpgValve")
		CollectionService:AddTag(lpgTank, "ThermalTarget")
		lpgTank:SetAttribute("SurfaceTemp", 130)
		local p = Instance.new("ProximityPrompt")
		p.ActionText = "Uzavřít multiventil LPG"
		p.ObjectText = "Tlaková nádrž LPG"
		p.HoldDuration = 0.6
		p.MaxActivationDistance = 6
		p.Parent = lpgTank

		addFireNode("LpgTankFire", Vector3.new(2.4, 1.4, 2.4), carCenter * CFrame.new(0, 2.4, 4.8), "GasLeak", 580, 100, nil, car)
	end

	-- Specifika EV
	if driveType == "EV" then
		addFireNode("EvBatteryFire", Vector3.new(4.6, 0.8, 6.4), carCenter * CFrame.new(0, 0.8, 0), "BatteryHV", 720, 100, nil, car)

		local charger = makePart(
			"ChargingPost",
			Vector3.new(1.4, 4.5, 1.4),
			carCenter * CFrame.new(7.5, 2.25, 2.0),
			Color3.fromRGB(40, 190, 110),
			Enum.Material.Metal,
			car
		)
		local plug = makePart(
			"ChargingPlug",
			Vector3.new(1.2, 1.2, 1.2),
			carCenter * CFrame.new(3.4, 2.0, 2.0),
			Color3.fromRGB(255, 140, 20),
			Enum.Material.Neon,
			car
		)
		CollectionService:AddTag(plug, "EvSafetyPoint")
		plug:SetAttribute("PointKind", "ChargingPlug")
		local p1 = Instance.new("ProximityPrompt")
		p1.ActionText = "Odpojit nabíjecí kabel (ML D.7)"
		p1.ObjectText = "Nabíječka EV"
		p1.HoldDuration = 0.4
		p1.MaxActivationDistance = 7
		p1.Parent = plug

		local hvCut = makePart(
			"HvDisconnect",
			Vector3.new(1.0, 0.8, 1.0),
			carCenter * CFrame.new(-1.5, 3.2, -3.5),
			Color3.fromRGB(255, 120, 0),
			Enum.Material.Neon,
			car
		)
		CollectionService:AddTag(hvCut, "EvSafetyPoint")
		hvCut:SetAttribute("PointKind", "HvDisconnect")
		local p2 = Instance.new("ProximityPrompt")
		p2.ActionText = "Deaktivovat HV okruh"
		p2.ObjectText = "Servisní odpojovač EV"
		p2.HoldDuration = 0.4
		p2.MaxActivationDistance = 7
		p2.Parent = hvCut

		-- Kabel mezi sloupkem a autem
		local a0 = Instance.new("Attachment", charger)
		local a1 = Instance.new("Attachment", plug)
		local cable = Instance.new("Beam")
		cable.Name = "ChargingCable"
		cable.Attachment0 = a0
		cable.Attachment1 = a1
		cable.Width0 = 0.2
		cable.Width1 = 0.2
		cable.Color = ColorSequence.new(Color3.fromRGB(255, 130, 0))
		cable.Parent = plug
	end

	car.Parent = container
end

-- Scénář B: Požár v uzavřeném prostoru – Garáž
function ProceduralBuilder.BuildGarageScenario(container: Instance)
	ProceduralBuilder.BuildEnvironment(container)

	local garage = Instance.new("Model")
	garage.Name = "ScenarioGarage"
	local origin = CFrame.new(20, 0, -28)

	-- Podlaha a stěny garáže
	makePart("GarageFloor", Vector3.new(18, 0.4, 20), origin * CFrame.new(0, 0.2, 0), Color3.fromRGB(95, 95, 100), Enum.Material.Concrete, garage)
	makePart("GarageRoof", Vector3.new(18, 0.6, 20), origin * CFrame.new(0, 9.3, 0), Color3.fromRGB(80, 80, 85), Enum.Material.Concrete, garage)
	makePart("WallBack", Vector3.new(18, 9.0, 0.8), origin * CFrame.new(0, 4.5, -9.6), Color3.fromRGB(165, 155, 145), Enum.Material.Brick, garage)
	makePart("WallLeft", Vector3.new(0.8, 9.0, 20), origin * CFrame.new(-8.6, 4.5, 0), Color3.fromRGB(165, 155, 145), Enum.Material.Brick, garage)
	makePart("WallRight", Vector3.new(0.8, 9.0, 20), origin * CFrame.new(8.6, 4.5, 0), Color3.fromRGB(165, 155, 145), Enum.Material.Brick, garage)

	-- Přední stěna s otvorem pro vrata
	makePart("WallFrontL", Vector3.new(4.5, 9.0, 0.8), origin * CFrame.new(-6.75, 4.5, 9.6), Color3.fromRGB(165, 155, 145), Enum.Material.Brick, garage)
	makePart("WallFrontR", Vector3.new(4.5, 9.0, 0.8), origin * CFrame.new(6.75, 4.5, 9.6), Color3.fromRGB(165, 155, 145), Enum.Material.Brick, garage)
	makePart("WallFrontTop", Vector3.new(9.0, 2.2, 0.8), origin * CFrame.new(0, 7.9, 9.6), Color3.fromRGB(165, 155, 145), Enum.Material.Brick, garage)

	-- Garážová vrata (přiváděcí otvor)
	local door = makePart("MainDoor", Vector3.new(9.0, 6.8, 0.4), origin * CFrame.new(0, 3.4, 9.6), Color3.fromRGB(115, 120, 128), Enum.Material.Metal, garage)
	CollectionService:AddTag(door, "GarageDoor")
	CollectionService:AddTag(door, "ThermalTarget")
	door:SetAttribute("IsOpen", false)
	door:SetAttribute("SurfaceTemp", 240)
	door:SetAttribute("OpeningRole", "Intake")
	local doorPrompt = Instance.new("ProximityPrompt")
	doorPrompt.ActionText = "Otevřít garážová vrata"
	doorPrompt.ObjectText = "Vstupní vrata (pozor na osu!)"
	doorPrompt.HoldDuration = 0.5
	doorPrompt.MaxActivationDistance = 8
	doorPrompt.Parent = door

	-- Zadní okno / odváděcí otvor pro PPV
	local backVent = makePart("BackWindow", Vector3.new(4.2, 3.2, 0.9), origin * CFrame.new(4.0, 4.8, -9.6), Color3.fromRGB(130, 175, 200), Enum.Material.Glass, garage)
	CollectionService:AddTag(backVent, "VentOpening")
	CollectionService:AddTag(backVent, "ThermalTarget")
	backVent:SetAttribute("IsOpen", false)
	backVent:SetAttribute("RequiresTool", true)
	backVent:SetAttribute("OpeningRole", "Exhaust")
	backVent:SetAttribute("SurfaceTemp", 160)
	local ventPrompt = Instance.new("ProximityPrompt")
	ventPrompt.ActionText = "Otevřít / prorazit odvod kouře"
	ventPrompt.ObjectText = "Odváděcí otvor (PPV)"
	ventPrompt.HoldDuration = 0.4
	ventPrompt.MaxActivationDistance = 8
	ventPrompt.Parent = backVent

	-- Vnitřní kompartment (kouř a stropní teplota)
	local zone = makePart("CompartmentZone", Vector3.new(16.4, 8.2, 18.4), origin * CFrame.new(0, 4.5, 0), Color3.fromRGB(30, 30, 35), Enum.Material.SmoothPlastic, garage, true, false)
	zone.Transparency = 0.72
	CollectionService:AddTag(zone, "CompartmentZone")
	zone:SetAttribute("CeilingGasTemp", 460)
	zone:SetAttribute("SmokeDensity", 0.92)
	zone:SetAttribute("BackdraftRisk", 0.75)
	zone:SetAttribute("IsVentilated", false)

	-- Ohniska uvnitř garáže
	addFireNode("GarageCarFire", Vector3.new(4.5, 1.8, 5.5), origin * CFrame.new(-1.5, 1.4, -1.0), "Solid", 680, 100, "MainDoor", garage)
	addFireNode("TireRackFire", Vector3.new(3.2, 2.2, 3.2), origin * CFrame.new(5.0, 1.6, -5.0), "Solid", 590, 90, "MainDoor", garage)

	-- Figurína ohrožené osoby uvnitř (37 °C pro TIC)
	local victim = makePart("Victim", Vector3.new(1.8, 1.0, 4.0), origin * CFrame.new(-5.2, 0.8, -5.5), Color3.fromRGB(200, 150, 120), Enum.Material.SmoothPlastic, garage)
	CollectionService:AddTag(victim, "RescueVictim")
	CollectionService:AddTag(victim, "ThermalTarget")
	victim:SetAttribute("SurfaceTemp", 37)
	victim:SetAttribute("Rescued", false)
	local rescuePrompt = Instance.new("ProximityPrompt")
	rescuePrompt.ActionText = "Evakuovat osobu z garáže"
	rescuePrompt.ObjectText = "Zasažená osoba"
	rescuePrompt.HoldDuration = 0.6
	rescuePrompt.MaxActivationDistance = 7
	rescuePrompt.Parent = victim

	garage.Parent = container
end

return ProceduralBuilder
