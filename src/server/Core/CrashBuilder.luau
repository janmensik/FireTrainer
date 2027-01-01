--!strict
-- Scénář Automobilová dopravní nehoda (BŘ ML D.1 + D.2 + D.4):
-- osobní automobil narazil do stromu u krajnice, unikají provozní kapaliny.
-- Varianta BezZraneni: zajištění místa, klíny, odpojení 12 V baterie, sorbent + úklid.
-- Varianta SeZranenim: totéž + otevření zaseknutých dveří Halliganem a záchrana 1 osoby.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CarBuilder = require(script.Parent:WaitForChild("CarBuilder"))
local VictimBuilder = require(script.Parent:WaitForChild("VictimBuilder"))

local CrashBuilder = {}

CrashBuilder.CENTER = Vector3.new(21, 0, -28)
CrashBuilder.CAR_POS = Vector3.new(17.5, 0, -27)
CrashBuilder.TREE_POS = Vector3.new(24.5, 0, -27.5)

local function makePart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, canCollide: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = if canCollide == nil then true else canCollide
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makePrompt(parent: Instance, name: string, action: string, objectText: string, key: Enum.KeyCode, hold: number, dist: number): ProximityPrompt
	local pr = Instance.new("ProximityPrompt")
	pr.Name = name
	pr.ActionText = action
	pr.ObjectText = objectText
	pr.KeyboardKeyCode = key
	pr.HoldDuration = hold
	pr.MaxActivationDistance = dist
	pr.RequiresLineOfSight = false
	pr.Parent = parent
	return pr
end

local function buildTree(parent: Instance, pos: Vector3)
	local tree = Instance.new("Model")
	tree.Name = "CrashTree"
	tree.Parent = parent
	local trunk = makePart(tree, "Trunk", Vector3.new(12, 2.2, 2.2), CFrame.new(pos + Vector3.new(0, 6, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(98, 70, 44), Enum.Material.Wood, true)
	trunk.Shape = Enum.PartType.Cylinder
	local crown = makePart(tree, "Crown", Vector3.new(11, 9.5, 11), CFrame.new(pos + Vector3.new(0, 14.5, 0)), Color3.fromRGB(54, 96, 48), Enum.Material.Grass, false)
	crown.Shape = Enum.PartType.Ball
	local crown2 = makePart(tree, "Crown2", Vector3.new(8.5, 7.5, 8.5), CFrame.new(pos + Vector3.new(2.2, 17, 1.5)), Color3.fromRGB(62, 108, 52), Enum.Material.Grass, false)
	crown2.Shape = Enum.PartType.Ball
	tree.PrimaryPart = trunk
end

function CrashBuilder.Build(parent: Instance, variant: string, addVictim: (CFrame, Instance, any?) -> Part): Model
	local isInjury = variant == "SeZranenim"
	local root = Instance.new("Model")
	root.Name = "ScenarioCrash"
	root:SetAttribute("Variant", if isInjury then "SeZranenim" else "BezZraneni")
	root:SetAttribute("CasDone", false)
	root:SetAttribute("RoadDone", false)
	root:SetAttribute("SurveyDone", false)
	root:SetAttribute("ChockDone", false)
	root:SetAttribute("BatteryDone", false)
	root:SetAttribute("CoverDone", false)
	root:SetAttribute("CleanupDone", false)
	root:SetAttribute("DoorBreached", not isInjury)
	root:SetAttribute("Extricated", not isInjury)
	root:SetAttribute("RescueDone", not isInjury)
	root:SetAttribute("AllDone", false)
	root.Parent = parent

	-- Místa příjezdu pro IZS
	parent:SetAttribute("Spot_Ambulance", CFrame.new(-10, 0, -56) * CFrame.Angles(0, math.pi, 0))
	parent:SetAttribute("Spot_Police", CFrame.new(10, 0, -68) * CFrame.Angles(0, math.pi, 0))

	-- Strom u krajnice
	buildTree(root, CrashBuilder.TREE_POS)

	-- Havarované osobní auto čelem ke stromu (natočené šikmo z vozovky)
	local carCf = CFrame.new(CrashBuilder.CAR_POS) * CFrame.Angles(0, math.rad(-90), 0)
	local car = Instance.new("Model")
	car.Name = "CrashCar"
	car:SetAttribute("VehicleChocked", false)
	car.Parent = root

	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local skodaTemplate = if assets then assets:FindFirstChild("SkodaOctaviaCrash") else nil
	local carColor = Color3.fromRGB(48, 92, 148)
	local BODY_PAINT_TEX = "rbxassetid://15102144520"
	local hood: BasePart
	local door: Part? = nil
	local chockOffsets: { Vector3 }
	local battOffset: Vector3
	local steamOffset: Vector3

	if skodaTemplate and skodaTemplate:IsA("Model") then
		-- Použít importovaný model 2005 Škoda Octavia VRS (s reálnou kabinou, motorem, kapotou a dveřmi)
		local skoda = skodaTemplate:Clone()
		local body = makePart(car, "CarBody", Vector3.new(5.7, 2.4, 13.8), carCf * CFrame.new(0, 1.98, 0), Color3.fromRGB(48, 92, 148), nil, true)
		body.Transparency = 1
		body.CanQuery = true
		car.PrimaryPart = body

		local bodyFolder = skoda:FindFirstChild("BodyParts")
		if bodyFolder then
			for _, d in ipairs(bodyFolder:GetChildren()) do
				if d:IsA("BasePart") then
					d.CFrame = carCf * d.CFrame
					d.Anchored = true
					d.CanCollide = false
					if string.sub(d.Name, 1, 8) == "dvigatel" then
						d:SetAttribute("SurfaceTemp", 98)
					elseif string.sub(d.Name, 1, 5) == "wheel" then
						d:SetAttribute("SurfaceTemp", 34)
					end
					if d.TextureID == BODY_PAINT_TEX then
						d.TextureID = ""
						d.Color = carColor
						d.Reflectance = 0.08
						d.Material = Enum.Material.SmoothPlastic
					end
					d.Parent = car
				end
			end
		end

		-- Otevíratelná kapota z dílů bonnet_dam (+10 % velikost)
		hood = makePart(car, "Hood", Vector3.new(4.46, 1.16, 3.61), carCf * CFrame.new(-0.02, 2.36, -5.15), Color3.fromRGB(48, 92, 148), Enum.Material.Metal, true)
		hood.Transparency = 1
		hood:SetAttribute("HingeZ", 1.81)
		hood:SetAttribute("SurfaceTemp", 76)
		local hoodFolder = skoda:FindFirstChild("HoodParts")
		if hoodFolder then
			for _, d in ipairs(hoodFolder:GetChildren()) do
				if d:IsA("BasePart") then
					d.CFrame = carCf * d.CFrame
					d.Anchored = true
					d.CanCollide = false
					d:SetAttribute("SurfaceTemp", 76)
					if d.TextureID == BODY_PAINT_TEX then
						d.TextureID = ""
						d.Color = carColor
						d.Reflectance = 0.08
						d.Material = Enum.Material.SmoothPlastic
					end
					d.Parent = hood
				end
			end
		end

		-- Dveře řidiče z dílů door_lf_dam (+10 % velikost): u varianty se zraněním otevíratelné
		local doorFolder = skoda:FindFirstChild("DriverDoorParts")
		if isInjury then
			local dPart = makePart(root, "CrashDoor", Vector3.new(1.40, 3.36, 3.51), carCf * CFrame.new(-2.36, 2.51, -1.23), carColor, Enum.Material.Metal, true)
			dPart.Transparency = 1
			dPart:SetAttribute("Breached", false)
			dPart:SetAttribute("HingeZ", -1.70)
			makePrompt(dPart, "BreachDoor", "Vypáčit zaseknuté dveře (Halligan)", "Dveře řidiče", Enum.KeyCode.E, 1.0, 7)
			if doorFolder then
				for _, d in ipairs(doorFolder:GetChildren()) do
					if d:IsA("BasePart") then
						d.CFrame = carCf * d.CFrame
						d.Anchored = true
						d.CanCollide = false
						if d.TextureID == BODY_PAINT_TEX then
							d.TextureID = ""
							d.Color = carColor
							d.Reflectance = 0.08
							d.Material = Enum.Material.SmoothPlastic
						end
						d.Parent = dPart
					end
				end
			end
			door = dPart
		elseif doorFolder then
			for _, d in ipairs(doorFolder:GetChildren()) do
				if d:IsA("BasePart") then
					d.CFrame = carCf * d.CFrame
					d.Anchored = true
					d.CanCollide = false
					if d.TextureID == BODY_PAINT_TEX then
						d.TextureID = ""
						d.Color = carColor
						d.Reflectance = 0.08
						d.Material = Enum.Material.SmoothPlastic
					end
					d.Parent = car
				end
			end
		end
		skoda:Destroy()

		chockOffsets = {
			Vector3.new(-3.08, 0.35, -4.51),
			Vector3.new(3.08, 0.35, -4.51),
			Vector3.new(-3.08, 0.35, 3.63),
			Vector3.new(3.08, 0.35, 3.63),
		}
		battOffset = Vector3.new(-1.21, 2.09, -5.06)
		steamOffset = Vector3.new(0, 1.98, -5.72)
	else
		local carColor = Color3.fromRGB(48, 92, 148)
		local _body, procHood = CarBuilder.Build(car, carCf, carColor, "ICE", true)
		hood = procHood
		hood.Color = carColor
		local PART_TEMPS: { [string]: number } = {
			Hood = 76,
			Motor = 102,
			MotorKryt = 94,
			Grille = 90,
			DolniMrizka = 90,
			MaskaRam = 90,
			FrontBumper = 62,
			NaraznikHorni = 62,
			CarWheel = 34,
		}
		for _, d in ipairs(car:GetDescendants()) do
			if d:IsA("BasePart") then
				if d.Name == "Ohorelina" then
					d.Transparency = 1
				end
				local t = PART_TEMPS[d.Name]
				if t then
					d:SetAttribute("SurfaceTemp", t)
				end
			end
		end
		chockOffsets = {
			Vector3.new(-3.2, 0.35, -3.7),
			Vector3.new(3.2, 0.35, -3.7),
			Vector3.new(-3.2, 0.35, 3.7),
			Vector3.new(3.2, 0.35, 3.7),
		}
		battOffset = Vector3.new(-1.2, 2.05, -4.4)
		steamOffset = Vector3.new(0, 1.8, -4.8)
	end

	-- Pára z proraženého chladiče (žádný požár, ale teplý motor na termokameře)
	local steamPart = makePart(root, "RadiatorSteam", Vector3.new(3.6, 1.4, 2.2), carCf * CFrame.new(steamOffset), Color3.fromRGB(220, 225, 232), nil, false)
	steamPart.Transparency = 1
	steamPart:SetAttribute("SurfaceTemp", 105)
	steamPart:SetAttribute("HeatFactor", 0.88)
	steamPart:SetAttribute("SteamTemp", 92)
	CollectionService:AddTag(steamPart, "ThermalHeatSource")
	local steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Color = ColorSequence.new(Color3.fromRGB(235, 238, 242))
	steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 3.2) })
	steam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	steam.Lifetime = NumberRange.new(1.2, 2.2)
	steam.Rate = 18
	steam.Speed = NumberRange.new(1.5, 3.0)
	steam.SpreadAngle = Vector2.new(18, 18)
	steam.Parent = steamPart

	-- Zakládací klíny u všech 4 kol
	for i, off in ipairs(chockOffsets) do
		local spot = makePart(car, "VehicleChockSpot_" .. tostring(i), Vector3.new(1.1, 0.7, 1.1), carCf * CFrame.new(off), Color3.fromRGB(240, 195, 25), nil, false)
		spot.Transparency = 1
		CollectionService:AddTag(spot, "VehicleChockSpot")
		spot:SetAttribute("VehicleName", "CrashCar")
		makePrompt(spot, "ChockPrompt", "Založit klín pod kolo (klíny z CAS)", "Zajištění vozidla", Enum.KeyCode.U, 0.4, 8)
	end

	-- Kapota (otevřít Halliganem) a 12 V baterie uvnitř
	hood:SetAttribute("IsOpen", false)
	hood:SetAttribute("RequiresTool", true)
	CollectionService:AddTag(hood, "BreachablePart")
	makePrompt(hood, "OpenHood", "Vypáčit kapotu (Halligan)", "Kapota", Enum.KeyCode.E, 0.8, 7)

	local batt = makePart(root, "CarBattery12v", Vector3.new(1.2, 0.9, 1.0), carCf * CFrame.new(battOffset), Color3.fromRGB(32, 34, 38), Enum.Material.SmoothPlastic, false)
	batt:SetAttribute("Disconnected", false)
	CollectionService:AddTag(batt, "CarBattery12v")
	local bp = makePrompt(batt, "DisconnectBatt", "Odpojit 12 V akumulátor", "Baterie 12 V", Enum.KeyCode.E, 0.7, 7)
	bp.Enabled = false

	-- Rozlité provozní kapaliny pod motorem
	local spill = Instance.new("Model")
	spill.Name = "OilSpill"
	spill.Parent = root
	local spillCore = makePart(spill, "OilSpillCore", Vector3.new(0.18, 6.2, 5.2), CFrame.new((carCf * CFrame.new(3.8, 0.1, -3.5)).Position) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(28, 24, 22), Enum.Material.Glass, false)
	spillCore.Shape = Enum.PartType.Cylinder
	spillCore:SetAttribute("State", "Liquid") -- Liquid -> Absorbed -> Cleaned
	spill.PrimaryPart = spillCore
	makePrompt(spillCore, "SpillPrompt", "Zasypat sorbentem (ze střešní bedny)", "Únik provozních kapalin", Enum.KeyCode.E, 0.8, 9)

	-- Zaseknuté dveře řidiče a zraněná osoba uvnitř kabiny (varianta SeZranenim)
	if isInjury then
		if not door then
			local carColor = Color3.fromRGB(48, 92, 148)
			local dPart = makePart(root, "CrashDoor", Vector3.new(0.26, 1.98, 2.70), carCf * CFrame.new(-2.62, 1.94, -1.00), carColor, Enum.Material.Metal, true)
			dPart:SetAttribute("Breached", false)
			dPart:SetAttribute("HingeZ", -1.35)
			makePrompt(dPart, "BreachDoor", "Vypáčit zaseknuté dveře (Halligan)", "Dveře řidiče", Enum.KeyCode.E, 1.0, 7)
			makePart(dPart, "Tapecirunk", Vector3.new(0.08, 1.72, 2.48), dPart.CFrame * CFrame.new(0.14, 0, 0), Color3.fromRGB(40, 42, 46), Enum.Material.Fabric, false)
			makePart(dPart, "Prolis", Vector3.new(0.06, 0.08, 2.52), dPart.CFrame * CFrame.new(-0.14, -0.35, 0), carColor:Lerp(Color3.new(0, 0, 0), 0.3), Enum.Material.Metal, false)
			makePart(dPart, "Klika", Vector3.new(0.10, 0.10, 0.42), dPart.CFrame * CFrame.new(-0.16, 0.58, 0.85), Color3.fromRGB(24, 25, 28), Enum.Material.SmoothPlastic, false)
			makePart(dPart, "Promacklina", Vector3.new(0.08, 0.72, 0.82), dPart.CFrame * CFrame.new(-0.13, -0.1, -0.32) * CFrame.Angles(0, math.rad(10), math.rad(8)), carColor:Lerp(Color3.new(0, 0, 0), 0.42), Enum.Material.Metal, false)
			local lean = math.atan2(2.75 - 0.06 - 1.98, 1.42)
			makePart(dPart, "RamOknaSloupek", Vector3.new(0.09, 1.42, 0.12), dPart.CFrame * CFrame.new(0.32, 1.62, 1.24) * CFrame.Angles(0, 0, -lean), Color3.fromRGB(24, 25, 28), Enum.Material.Metal, false)
			makePart(dPart, "RamOknaVrch", Vector3.new(0.09, 0.10, 1.80), dPart.CFrame * CFrame.new(0.64, 2.26, 0.38) * CFrame.Angles(0, 0, -lean), Color3.fromRGB(24, 25, 28), Enum.Material.Metal, false)
		end

		local victimPos = if skodaTemplate then Vector3.new(-1.08, 1.65, -0.72) else Vector3.new(-1.05, 1.46, 0.30)
		local victim = addVictim(carCf * CFrame.new(victimPos), root, "Man")
		victim:SetAttribute("Trapped", true)
		VictimBuilder.SetPose(victim, "Seated")
		for _, d in ipairs(victim:GetDescendants()) do
			if d:IsA("ProximityPrompt") then
				d.Enabled = false
			end
		end
		local extricate = makePrompt(victim, "Vyprostit", "Vyprostit osobu z vozidla", "Zraněný řidič", Enum.KeyCode.E, 1.2, 7)
		extricate.Enabled = false
	end

	return root
end

return CrashBuilder
