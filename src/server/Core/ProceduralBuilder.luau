--!strict
-- Procedurální stavitel modelů podle MODEL_CONTRACT.md
-- Zajišťuje, že hra běží okamžitě na jakékoli mapě bez závislosti na ručních modelech v .rbxlx

local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))
local CarBuilder = require(script.Parent:WaitForChild("CarBuilder"))
local CasBuilder = require(script.Parent:WaitForChild("CasBuilder"))
local HouseBuilder = require(script.Parent:WaitForChild("HouseBuilder"))
local IncidentBuilder = require(script.Parent:WaitForChild("IncidentBuilder"))
local TrafoBuilder = require(script.Parent:WaitForChild("TrafoBuilder"))
local GasPipeBuilder = require(script.Parent:WaitForChild("GasPipeBuilder"))
local FactoryBuilder = require(script.Parent:WaitForChild("FactoryBuilder"))
local CrashBuilder = require(script.Parent:WaitForChild("CrashBuilder"))
local VictimBuilder = require(script.Parent:WaitForChild("VictimBuilder"))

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
	light.Brightness = 0.9
	light.Parent = part

	return part
end

-- Louže benzinu: tmavá skvrna z překrývajících se kruhů, kolem ní světlejší mokrý okraj.
-- Kruhy jsou neprůhledné a bez odrazu: jinak se obkreslí každý zvlášť a hladina je modrá jako voda
local function addPetrolPool(car: Instance, center: CFrame)
	local model = Instance.new("Model")
	model.Name = "LouzeBenzinu"
	local spots = {
		-- x, z od středu louže, průměr
		{ -0.6, 0.0, 5.6 },
		{ 2.2, 0.5, 4.4 },
		{ -2.6, -0.8, 3.4 },
		{ -2.3, 1.3, 3.0 },
		{ 1.1, -1.4, 3.0 },
		{ 4.0, 0.9, 2.6 },
	}
	for i, spot in ipairs(spots) do
		for layer, look in ipairs({
			{ Grow = 0.7, Color = Color3.fromRGB(44, 38, 32) },
			{ Grow = 0.0, Color = Color3.fromRGB(14, 12, 11) },
		}) do
			-- Každý kruh leží o kousek výš, ať se plochy neperou o stejnou výšku
			local y = -0.09 + (layer - 1) * 0.05 + i * 0.004
			local disc = makeCylinder(
				if layer == 1 then "LouzeOkraj" else "Louze",
				0.04,
				spot[3] + look.Grow,
				center * CFrame.new(spot[1], y, spot[2]) * CFrame.Angles(0, 0, math.rad(90)),
				look.Color,
				Enum.Material.SmoothPlastic,
				model,
				true,
				false
			)
			disc.CastShadow = false
			disc.CanQuery = false
			disc.CanTouch = false
		end
	end
	model.Parent = car
end

-- Ohrožená osoba (37 °C pro TIC): neviditelná obálka, na které je postava z VictimBuilderu
local function addVictim(cframe: CFrame, parent: Instance, look: VictimBuilder.Look?): Part
	local victim = makePart("Victim", Vector3.new(1.8, 1.0, 4.0), cframe, Color3.fromRGB(200, 150, 120), Enum.Material.SmoothPlastic, parent)
	CollectionService:AddTag(victim, "RescueVictim")
	CollectionService:AddTag(victim, "ThermalTarget")
	victim:SetAttribute("SurfaceTemp", 37)
	victim:SetAttribute("Rescued", false)
	victim:SetAttribute("Look", look or "Man")
	victim.Transparency = 1
	victim.CanCollide = false
	VictimBuilder.SetPose(victim, "Lying")
	local rescuePrompt = Instance.new("ProximityPrompt")
	rescuePrompt.Name = "Nest"
	rescuePrompt.ActionText = "Vzít do náruče a odnést"
	rescuePrompt.RequiresLineOfSight = false
	rescuePrompt.ObjectText = "Zasažená osoba"
	rescuePrompt.HoldDuration = 0.6
	rescuePrompt.MaxActivationDistance = 7
	rescuePrompt.Parent = victim
	local dragPrompt = rescuePrompt:Clone()
	dragPrompt.Name = "Tahnout"
	dragPrompt.ActionText = "Táhnout po zemi"
	dragPrompt.KeyboardKeyCode = Enum.KeyCode.T
	dragPrompt.UIOffset = Vector2.new(0, 80)
	dragPrompt.Parent = victim
	return victim
end

-- Vytvoří standardizovaný model CAS (cisterna) podle MODEL_CONTRACT.md
function ProceduralBuilder.EnsureCAS(pivotCFrame: CFrame): Model
	local existing = Workspace:FindFirstChild("CAS")
	if existing and existing:IsA("Model") then
		existing:Destroy()
	end
	return CasBuilder.Build(pivotCFrame, addSocket)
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
		base.Size = Vector3.new(Config.Road.GROUND_SIZE, base.Size.Y, Config.Road.GROUND_SIZE)
		base.CFrame = CFrame.new(0, -base.Size.Y / 2, 0)
	end

	if not Workspace:FindFirstChildOfClass("SpawnLocation") then
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "SpawnLocation"
		spawn.Size = Vector3.new(8, 1, 8)
		spawn.CFrame = CFrame.new(-23, 0.5, 26)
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
	local z0, z1 = -Config.Road.NEAR_END - 15, Config.Road.FAR_END + 15
	local length, middle = z1 - z0, (z0 + z1) / 2
	makePart(
		"RoadSurface",
		Vector3.new(28, 0.2, length),
		CFrame.new(0, 0.1, middle),
		Color3.fromRGB(48, 50, 56),
		Enum.Material.Asphalt,
		container
	)
	-- Přerušovaná středová čára a krajnice
	for z = z0 + 12, z1 - 12, 14 do
		makePart("RoadStripe", Vector3.new(0.36, 0.22, 6.5), CFrame.new(0, 0.12, z), Color3.fromRGB(235, 235, 235), Enum.Material.SmoothPlastic, container, true, false)
	end
	makePart("EdgeLineL", Vector3.new(0.3, 0.22, length), CFrame.new(-13.2, 0.12, middle), Color3.fromRGB(225, 225, 225), Enum.Material.SmoothPlastic, container, true, false)
	makePart("EdgeLineR", Vector3.new(0.3, 0.22, length), CFrame.new(13.2, 0.12, middle), Color3.fromRGB(225, 225, 225), Enum.Material.SmoothPlastic, container, true, false)

	-- Betonové obrubníky podél vozovky
	makePart("CurbL", Vector3.new(0.8, 0.45, length), CFrame.new(-14.4, 0.225, middle), Color3.fromRGB(150, 152, 156), Enum.Material.Concrete, container)
	makePart("CurbR", Vector3.new(0.8, 0.45, length), CFrame.new(14.4, 0.225, middle), Color3.fromRGB(150, 152, 156), Enum.Material.Concrete, container)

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
	hydPort:SetAttribute("SpillAxis", Vector3.xAxis)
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
	car:SetAttribute("EvChargerOn", driveType == "EV")
	car:SetAttribute("EvHvDisabled", driveType ~= "EV")
	car:SetAttribute("GasValveClosed", false)
	car:SetAttribute("Battery12vOff", false)

	local carCenter = CFrame.new(4, 0, -24)
	local paintColor = if driveType == "EV"
		then Color3.fromRGB(34, 92, 150)
		elseif driveType == "LPG" then Color3.fromRGB(46, 96, 66)
		else Color3.fromRGB(88, 95, 104)

	local body, hood = CarBuilder.Build(car, carCenter, paintColor, driveType)
	CollectionService:AddTag(body, "ThermalTarget")
	body:SetAttribute("SurfaceTemp", 180)

	-- Místa pro zakládací klíny u všech 4 kol (BŘ ML D.1 / D.7)
	for i, offset in ipairs({
		Vector3.new(-3.2, 0.5, -4.0),
		Vector3.new(3.2, 0.5, -4.0),
		Vector3.new(-3.2, 0.5, 4.0),
		Vector3.new(3.2, 0.5, 4.0),
	}) do
		local chock = makePart("VehicleChockSpot_" .. i, Vector3.new(1.2, 1.0, 2.0), carCenter * CFrame.new(offset), Color3.fromRGB(240, 195, 25), Enum.Material.SmoothPlastic, car, true, false)
		chock.Transparency = 1
		CollectionService:AddTag(chock, "VehicleChockSpot")
		local chockPrompt = Instance.new("ProximityPrompt")
		chockPrompt.ActionText = "Založit zakládací klíny"
		chockPrompt.ObjectText = "Zajištění vozidla (ML D.1 / D.7)"
		chockPrompt.KeyboardKeyCode = Enum.KeyCode.U
		chockPrompt.HoldDuration = 0.6
		chockPrompt.MaxActivationDistance = 7
		chockPrompt.RequiresLineOfSight = false
		chockPrompt.Parent = chock
	end

	-- Kapota (okluze motoru, u elektromobilu servisního odpojovače)
	CollectionService:AddTag(hood, "BreachablePart")
	CollectionService:AddTag(hood, "ThermalTarget")
	hood:SetAttribute("IsOpen", false)
	hood:SetAttribute("RequiresTool", true)
	hood:SetAttribute("SurfaceTemp", if driveType == "EV" then 70 else 310)
	local hoodPrompt = Instance.new("ProximityPrompt")
	hoodPrompt.ActionText = "Vypáčit kapotu (Halligan)"
	hoodPrompt.ObjectText = if driveType == "EV" then "Kapota, pod ní odpojovač HV" else "Kapota motoru"
	hoodPrompt.HoldDuration = 0.5
	hoodPrompt.MaxActivationDistance = 7
	hoodPrompt.RequiresLineOfSight = false
	hoodPrompt.Parent = hood

	-- 12 V akumulátor pod kapotou (u všech typů pohonu, BŘ ML D.1 / D.7)
	local bat12 = makePart(
		"CarBattery12v",
		Vector3.new(0.85, 0.55, 0.65),
		carCenter * CFrame.new(1.3, 2.25, -3.7),
		Color3.fromRGB(28, 30, 34),
		Enum.Material.SmoothPlastic,
		car
	)
	CollectionService:AddTag(bat12, "CarBattery12v")
	local batPrompt = Instance.new("ProximityPrompt")
	batPrompt.ActionText = "Odpojit 12 V akumulátor"
	batPrompt.ObjectText = "Akumulátor 12 V (ML D.1 / D.7)"
	batPrompt.HoldDuration = 0.5
	batPrompt.MaxActivationDistance = 7
	batPrompt.RequiresLineOfSight = false
	batPrompt.Enabled = false
	batPrompt.Parent = bat12

	-- Ohniska: každý pohon má jen to, co v něm skutečně může hořet
	addFireNode("CabinFire", Vector3.new(4.0, 1.4, 4.2), carCenter * CFrame.new(0, 2.8, 0.4), "Solid", 520, 85, nil, car)
	if driveType ~= "EV" then
		addFireNode("EngineFire", Vector3.new(3.8, 1.4, 3.0), carCenter * CFrame.new(0, 1.85, -4.3), "Solid", 650, 100, "Hood", car)
	end
	if driveType == "ICE" then
		-- Benzin vytekl zpod auta doleva na vozovku: většina hořící louže leží vedle auta a je vidět z dálky
		local poolCenter = carCenter * CFrame.new(-5.3, 0.3, -1.5)
		addFireNode("SpillFire", Vector3.new(8.5, 0.4, 6), poolCenter, "Liquid", 480, 75, nil, car).Transparency = 1
		addPetrolPool(car, poolCenter)
	end

	-- Specifika LPG: nádrž s multiventilem v zavazadlovém prostoru
	if driveType == "LPG" then
		local lpgTank = makePart(
			"LpgMultivalve",
			Vector3.new(3.0, 1.2, 1.2),
			carCenter * CFrame.new(0, 2.1, 4.8),
			Color3.fromRGB(70, 120, 80),
			Enum.Material.Metal,
			car
		)
		lpgTank.Shape = Enum.PartType.Cylinder
		CollectionService:AddTag(lpgTank, "LpgValve")
		CollectionService:AddTag(lpgTank, "ThermalTarget")
		lpgTank:SetAttribute("SurfaceTemp", Config.Lpg.START_TEMP)
		lpgTank:SetAttribute("GasLeft", 100)
		lpgTank:SetAttribute("ReliefOpen", false)
		lpgTank:SetAttribute("GasCloud", 0)
		local p = Instance.new("ProximityPrompt")
		p.ActionText = "Uzavřít multiventil LPG"
		p.ObjectText = "Tlaková nádrž LPG"
		p.HoldDuration = 0.6
		p.MaxActivationDistance = 6
		-- Bod je zapuštěný v karoserii, prompt proto nesmí záviset na přímé viditelnosti
		p.RequiresLineOfSight = false
		p.Parent = lpgTank

		-- Výšleh z pojistného ventilu: šikmo vzhůru za auto
		local jet = Instance.new("Attachment")
		jet.Name = "ReliefJet"
		jet.Parent = lpgTank
		jet.WorldCFrame = CFrame.lookAt(
			(carCenter * CFrame.new(0, 2.4, 5.8)).Position,
			(carCenter * CFrame.new(0, 3.4, 10)).Position
		)
		local flame = Instance.new("ParticleEmitter")
		flame.Name = "JetFlame"
		flame.Texture = "rbxasset://textures/particles/fire_main.dds"
		flame.Color = ColorSequence.new(Color3.fromRGB(255, 215, 130), Color3.fromRGB(255, 95, 25))
		flame.LightEmission = 0.9
		flame.Size = NumberSequence.new(0.9, 3.4)
		flame.Transparency = NumberSequence.new(0.1, 1)
		flame.EmissionDirection = Enum.NormalId.Front
		flame.SpreadAngle = Vector2.new(6, 6)
		flame.Speed = NumberRange.new(22, 27)
		flame.Lifetime = NumberRange.new(0.35, 0.48)
		flame.Rate = 140
		flame.Enabled = false
		flame.Parent = jet
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 150, 60)
		glow.Range = 26
		glow.Brightness = 2
		glow.Enabled = false
		glow.Parent = jet

		-- Plyn unikající bez plamene: těžší než vzduch, drží se u země
		local low = Instance.new("Attachment")
		low.Name = "Unik"
		low.Parent = lpgTank
		low.WorldPosition = (carCenter * CFrame.new(0, 0.6, 6)).Position
		local vapour = Instance.new("ParticleEmitter")
		vapour.Name = "GasVapour"
		vapour.Texture = "rbxasset://textures/particles/smoke_main.dds"
		vapour.Color = ColorSequence.new(Color3.fromRGB(235, 240, 245))
		vapour.Size = NumberSequence.new(1.5, 5)
		vapour.Transparency = NumberSequence.new(0.6, 1)
		vapour.SpreadAngle = Vector2.new(85, 10)
		vapour.Speed = NumberRange.new(2, 4)
		vapour.Lifetime = NumberRange.new(2, 3)
		vapour.Rate = 30
		vapour.Enabled = false
		vapour.Parent = low

		addFireNode("LpgTankFire", Vector3.new(2.4, 1.4, 2.4), carCenter * CFrame.new(0, 2.4, 4.8), "GasLeak", 580, 100, nil, car)
	end

	-- Specifika EV
	if driveType == "EV" then
		addFireNode("EvBatteryFire", Vector3.new(4.6, 0.8, 6.4), carCenter * CFrame.new(0, 0.8, 0), "BatteryHV", 720, 100, nil, car)

		local charger = makePart(
			"ChargingPost",
			Vector3.new(0.9, 4.4, 1.3),
			carCenter * CFrame.new(7.5, 2.2, 3.6),
			Color3.fromRGB(232, 235, 238),
			Enum.Material.SmoothPlastic,
			car
		)
		local post = ModelKit.new(car, charger.CFrame)
		post:block("StojanSokl", Vector3.new(1.2, 0.3, 1.6), CFrame.new(0, -2.05, 0), Color3.fromRGB(45, 48, 52))
		post:block("StojanPruh", Vector3.new(0.94, 0.5, 1.34), CFrame.new(0, 1.8, 0), Color3.fromRGB(40, 165, 95), nil, { Shadow = false })
		post:block("StojanDisplej", Vector3.new(0.04, 0.6, 0.8), CFrame.new(-0.46, 1.1, 0), Color3.fromRGB(25, 45, 60), Enum.Material.Glass, { Shadow = false })
		post:block("StojanKontrolka", Vector3.new(0.04, 0.08, 0.8), CFrame.new(-0.47, 0.65, 0), Color3.fromRGB(70, 230, 130), Enum.Material.Neon, { Shadow = false })
		post:cyl("StojanZasuvka", 0.16, 0.5, CFrame.new(-0.48, 0.1, 0), Color3.fromRGB(20, 21, 24))
		local stop = makePart(
			"ChargerStop",
			Vector3.new(0.3, 0.4, 0.4),
			carCenter * CFrame.new(6.95, 3.0, 4.05),
			Color3.fromRGB(215, 25, 25),
			Enum.Material.SmoothPlastic,
			car
		)
		CollectionService:AddTag(stop, "EvSafetyPoint")
		stop:SetAttribute("PointKind", "ChargerStop")
		local p0 = Instance.new("ProximityPrompt")
		p0.ActionText = "Vypnout nabíjecí stanici"
		p0.ObjectText = "Nouzové zastavení"
		p0.HoldDuration = 0.4
		p0.MaxActivationDistance = 6
		p0.RequiresLineOfSight = false
		p0.Parent = stop

		local plug = makePart(
			"ChargingPlug",
			Vector3.new(0.7, 0.42, 0.42),
			carCenter * CFrame.new(3.05, 2.4, 4.75),
			Color3.fromRGB(240, 120, 20),
			Enum.Material.SmoothPlastic,
			car
		)
		CollectionService:AddTag(plug, "EvSafetyPoint")
		plug:SetAttribute("PointKind", "ChargingPlug")
		local p1 = Instance.new("ProximityPrompt")
		p1.ActionText = "Odpojit nabíjecí kabel (ML D.7)"
		p1.ObjectText = "Nabíječka EV"
		p1.HoldDuration = 0.4
		p1.MaxActivationDistance = 7
		p1.RequiresLineOfSight = false
		p1.Parent = plug

		local hvCut = makePart(
			"HvDisconnect",
			Vector3.new(0.7, 0.3, 0.45),
			carCenter * CFrame.new(-1.3, 2.3, -3.6),
			Color3.fromRGB(240, 120, 20),
			Enum.Material.SmoothPlastic,
			car
		)
		CollectionService:AddTag(hvCut, "EvSafetyPoint")
		hvCut:SetAttribute("PointKind", "HvDisconnect")
		local p2 = Instance.new("ProximityPrompt")
		p2.ActionText = "Odpojit HV část"
		p2.Enabled = false -- povolí se po otevření kapoty
		p2.ObjectText = "Servisní odpojovač EV"
		p2.HoldDuration = 0.4
		p2.MaxActivationDistance = 7
		p2.RequiresLineOfSight = false
		p2.Parent = hvCut

		-- Kabel mezi sloupkem a autem
		local a0 = Instance.new("Attachment", charger)
		a0.CFrame = CFrame.new(-0.55, 0.1, 0) * CFrame.Angles(0, 0, math.rad(-90))
		local a1 = Instance.new("Attachment", plug)
		a1.CFrame = CFrame.new(0.35, 0, 0) * CFrame.Angles(0, 0, math.rad(-90))
		local cable = Instance.new("Beam")
		cable.Name = "ChargingCable"
		cable.Attachment0 = a0
		cable.Attachment1 = a1
		cable.Width0 = 0.16
		cable.Width1 = 0.16
		cable.FaceCamera = true
		cable.Transparency = NumberSequence.new(0)
		cable.LightInfluence = 1
		cable.Segments = 24
		cable.CurveSize0 = 2.2 -- prověšení směrem k zemi
		cable.CurveSize1 = -2.2
		cable.Color = ColorSequence.new(Color3.fromRGB(255, 130, 0))
		cable.Parent = plug
	end

	car.Parent = container
end

-- Scénář B: Požár v uzavřeném prostoru – Garáž / dílna (varianty: Standard = osoba, Acetylen, FireOnly)
function ProceduralBuilder.BuildGarageScenario(container: Instance, variant: string?)
	ProceduralBuilder.BuildEnvironment(container)

	local garage = Instance.new("Model")
	garage.Name = "ScenarioGarage"
	local mode = if variant == "Acetylen" or variant == "FireOnly" then variant else "Standard"
	garage:SetAttribute("Variant", mode)
	-- Posunuto mimo vozovku (levá stěna x = 16, obrubník je na x = 14,8)
	local origin = CFrame.new(25, 0, -28)

	-- Podlaha a stěny garáže
	makePart("GarageFloor", Vector3.new(18, 0.4, 20), origin * CFrame.new(0, 0.2, 0), Color3.fromRGB(95, 95, 100), Enum.Material.Concrete, garage)
	makePart("GarageRoof", Vector3.new(18, 0.6, 20), origin * CFrame.new(0, 9.3, 0), Color3.fromRGB(80, 80, 85), Enum.Material.Concrete, garage)
	-- Zadní stěna se skutečným otvorem pro okno (x 1.9 až 6.1, y 3.2 až 6.4)
	local brick = Color3.fromRGB(165, 155, 145)
	makePart("WallBackL", Vector3.new(10.9, 9.0, 0.8), origin * CFrame.new(-3.55, 4.5, -9.6), brick, Enum.Material.Brick, garage)
	makePart("WallBackR", Vector3.new(2.9, 9.0, 0.8), origin * CFrame.new(7.55, 4.5, -9.6), brick, Enum.Material.Brick, garage)
	makePart("WallBackLow", Vector3.new(4.2, 3.2, 0.8), origin * CFrame.new(4.0, 1.6, -9.6), brick, Enum.Material.Brick, garage)
	makePart("WallBackTop", Vector3.new(4.2, 2.6, 0.8), origin * CFrame.new(4.0, 7.7, -9.6), brick, Enum.Material.Brick, garage)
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

	-- Kouř tlačený spárou pod vraty: varování před backdraftem
	local gap = Instance.new("Attachment")
	gap.CFrame = CFrame.new(0, -3.2, 0.4)
	gap.Parent = door
	local seep = Instance.new("ParticleEmitter")
	seep.Name = "SparaKour"
	seep.Texture = "rbxasset://textures/particles/smoke_main.dds"
	seep.Color = ColorSequence.new(Color3.fromRGB(75, 62, 48))
	seep.Size = NumberSequence.new(1, 3.5)
	seep.Transparency = NumberSequence.new(0.45, 1)
	seep.EmissionDirection = Enum.NormalId.Back
	seep.SpreadAngle = Vector2.new(70, 15)
	seep.Speed = NumberRange.new(2, 4)
	seep.Lifetime = NumberRange.new(1.2, 2)
	seep.Rate = 25
	seep.Enabled = false
	seep.Parent = gap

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
	addFireNode("GarageCarFire", Vector3.new(4.5, 1.8, 5.5), origin * CFrame.new(-1.5, 1.4, -1.0), "Solid", 680, 100, "MainDoor|BackWindow", garage)
	addFireNode("TireRackFire", Vector3.new(3.2, 2.2, 3.2), origin * CFrame.new(5.0, 1.6, -5.0), "Solid", 590, 90, "MainDoor|BackWindow", garage)

	if mode == "Standard" then
		addVictim(origin * CFrame.new(-5.2, 0.9, -5.5), garage)
	elseif mode == "Acetylen" then
		-- Pracovní stůl a dobře viditelná kaštanově hnědá tlaková láhev acetylenu u vchodu vlevo (BŘ ML P.33)
		makePart("Workbench", Vector3.new(2.2, 2.4, 4.4), origin * CFrame.new(-6.6, 1.2, 2.5), Color3.fromRGB(122, 92, 62), Enum.Material.WoodPlanks, garage)
		local brown = Color3.fromRGB(128, 38, 30)
		local steel = Color3.fromRGB(62, 65, 70)
		local bx, bz = -4.8, 2.5
		local bottle = makeCylinder("AcetyleneBottle", 4.2, 1.45, origin * CFrame.new(bx, 2.5, bz) * CFrame.Angles(0, 0, math.rad(90)), brown, Enum.Material.Metal, garage)
		CollectionService:AddTag(bottle, "ThermalTarget")
		CollectionService:AddTag(bottle, "AcetyleneBottle")
		bottle:SetAttribute("SurfaceTemp", 45)
		bottle:SetAttribute("Exploded", false)
		garage:SetAttribute("BottleTemp", 45)
		garage:SetAttribute("AcetyleneWatchSec", 0)

		local function part(p: BasePart)
			CollectionService:AddTag(p, "AcetylenePart")
			return p
		end
		-- Zaoblené rameno (kupole), ocelový podstavec, ochranný límec, ventil a manometr
		local dome = part(makePart("AcetyleneDome", Vector3.new(1.45, 1.45, 1.45), origin * CFrame.new(bx, 4.55, bz), brown, Enum.Material.Metal, garage))
		dome.Shape = Enum.PartType.Ball
		part(makeCylinder("AcetyleneFoot", 0.3, 1.54, origin * CFrame.new(bx, 0.55, bz) * CFrame.Angles(0, 0, math.rad(90)), steel, Enum.Material.Metal, garage))
		part(makeCylinder("AcetyleneCollar", 0.4, 0.86, origin * CFrame.new(bx, 5.25, bz) * CFrame.Angles(0, 0, math.rad(90)), steel, Enum.Material.Metal, garage))
		part(makeCylinder("AcetyleneValve", 0.65, 0.38, origin * CFrame.new(bx, 5.6, bz) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(196, 178, 92), Enum.Material.Metal, garage))
		part(makeCylinder("AcetyleneGauge", 0.22, 0.5, origin * CFrame.new(bx + 0.4, 5.75, bz + 0.25) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(235, 235, 230), Enum.Material.Metal, garage))
		local band = part(makePart("AcetyleneLabel", Vector3.new(0.08, 0.9, 1.35), origin * CFrame.new(bx, 3.1, bz + 0.76), Color3.fromRGB(245, 242, 226), Enum.Material.SmoothPlastic, garage, true, false))
		local bGui = Instance.new("SurfaceGui")
		bGui.Face = Enum.NormalId.Front
		bGui.Parent = band
		local bLbl = Instance.new("TextLabel")
		bLbl.Size = UDim2.fromScale(1, 1)
		bLbl.BackgroundTransparency = 1
		bLbl.Font = Enum.Font.SourceSansBold
		bLbl.TextScaled = true
		bLbl.TextColor3 = brown
		bLbl.Text = "ACETYLEN"
		bLbl.Parent = bGui
	end

	garage.Parent = container
	-- Kam zaparkuje přivolaná sanitka: mimo osu vrat i odvod kouře zadním oknem, zádí k zásahu
	container:SetAttribute("Spot_Ambulance", CFrame.new(25, 0, 26) * CFrame.Angles(0, math.pi, 0))
end

-- Scénář C: Požár rodinného domu vpravo od silnice, průčelím k ní (varianty: Standard, FVE)
function ProceduralBuilder.BuildHouseScenario(container: Instance, variant: string?): Model
	ProceduralBuilder.BuildEnvironment(container)
	-- Přivolaná sanitka zaparkuje na návětrné straně, zádí k zásahu; nosítka jsou asi 20 m od domu, mimo práci družstva
	container:SetAttribute("Spot_Ambulance", CFrame.new(21, 0, -110))
	return HouseBuilder.Build(container, CFrame.new(40, 0, -28) * CFrame.Angles(0, math.rad(-90), 0), addFireNode, addVictim, variant)
end

-- Scénář D: nehoda nákladního auta na vzdáleném konci silnice
function ProceduralBuilder.BuildIncidentScenario(container: Instance): Model
	ProceduralBuilder.BuildEnvironment(container)
	container:SetAttribute("Spot_Ambulance", CFrame.new(-23, 0, -6) * CFrame.Angles(0, math.pi, 0))
	return IncidentBuilder.Build(container, CFrame.new(5.5, 0, Config.Incident.SITE_Z) * CFrame.Angles(0, math.rad(14), 0), addVictim)
end

-- Scénář E: hořící stožárová trafostanice a přetržený vodič vn přes silnici
function ProceduralBuilder.BuildTrafoScenario(container: Instance): Model
	ProceduralBuilder.BuildEnvironment(container)
	return TrafoBuilder.Build(container, addFireNode)
end

-- Scénář F: únik plynu z poškozeného plynovodu / výkopu (BŘ ML P.45)
function ProceduralBuilder.BuildGasPipeScenario(container: Instance): Model
	ProceduralBuilder.BuildEnvironment(container)
	return GasPipeBuilder.Build(container, CFrame.new(26, 0, -40))
end

-- Scénář G: průmyslový komplex (továrna) — únik amoniaku (ML L.15), chloru (ML L.16), hořlavých prachů (ML P.34) nebo planý poplach EPS
function ProceduralBuilder.BuildFactoryScenario(container: Instance, variant: string?): Model
	ProceduralBuilder.BuildEnvironment(container)
	return FactoryBuilder.Build(container, CFrame.new(38, 0, -36), variant, addFireNode)
end

-- Scénář H: automobilová dopravní nehoda (BŘ ML D.1 + D.2 + D.4) — BezZraneni / SeZranenim
function ProceduralBuilder.BuildCrashScenario(container: Instance, variant: string?): Model
	ProceduralBuilder.BuildEnvironment(container)
	return CrashBuilder.Build(container, variant or "BezZraneni", addVictim)
end

return ProceduralBuilder
