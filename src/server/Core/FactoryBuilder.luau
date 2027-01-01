--!strict
-- Průmyslový komplex (továrna / chladírna / úpravna vody / mlýn):
-- Varianty: Amoniak (BŘ ML L.15), Chlor (BŘ ML L.16), Prach (BŘ ML P.34) a FalesnyPoplach (vadné čidlo EPS).
-- Obsahuje tlačítka CENTRAL STOP (zachová PBZ) a TOTAL STOP (vypne vše vč. PBZ) dle vyhl. č. 246/2001 Sb. od 1. 1. 2026.

local CollectionService = game:GetService("CollectionService")

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))

local FactoryBuilder = {}

local WALL = Color3.fromRGB(168, 174, 182)
local DARK = Color3.fromRGB(36, 38, 42)
local RED = Color3.fromRGB(205, 34, 30)
local YELLOW = Color3.fromRGB(240, 195, 28)
local BLUE = Color3.fromRGB(48, 118, 186)
local STEEL = Color3.fromRGB(145, 150, 158)
local METAL = Enum.Material.Metal
local CONCRETE = Enum.Material.Concrete
local FLAT: ModelKit.Opts = { Shadow = false }
local SOLID: ModelKit.Opts = { Collide = true }

local function prompt(part: BasePart, action: string, object: string, hold: number)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = hold
	p.MaxActivationDistance = 8
	p.RequiresLineOfSight = false
	p.Parent = part
	return p
end

type AddFire = (name: string, size: Vector3, cframe: CFrame, fuelClass: any, heat: number, fuel: number, blockedBy: string?, parent: Instance) -> Part

function FactoryBuilder.Build(container: Instance, origin: CFrame, variant: string?, addFire: AddFire?): Model
	local mode = if variant == "FalesnyPoplach" or variant == "Chlor" or variant == "Prach" then variant else "Amoniak"
	local model = Instance.new("Model")
	model.Name = "ScenarioFactory"
	model:SetAttribute("Variant", mode)
	model:SetAttribute("PowerOff", false)
	model:SetAttribute("PbzAlive", true)
	model:SetAttribute("DrainsSealed", 0)
	model:SetAttribute("CasDistance", 0)
	model:SetAttribute("ZonePercent", 0)
	model:SetAttribute("CasUpwind", false)
	model:SetAttribute("DeconBuilt", false)
	model:SetAttribute("DeconWater", false)
	model:SetAttribute("DeconLeft", 0)
	if mode == "Chlor" then
		model:SetAttribute("LeakStopped", false)
		model:SetAttribute("ShelterDone", false)
		model:SetAttribute("PlacardSeen", false)
		model:SetAttribute("GasMeasured", false)
		model:SetAttribute("SurveyCount", 0)
	elseif mode == "Prach" then
		model:SetAttribute("FiresLeft", 3)
		model:SetAttribute("ThermalDone", false)
		model:SetAttribute("WaterDone", false)
	end

	local k = ModelKit.new(model, origin)
	local anchor = k:block("FactoryPoint", Vector3.one, CFrame.new(0, 0.5, 0), WALL, nil, { Trans = 1, Shadow = false })
	model.PrimaryPart = anchor

	-- Podlaha, střecha a stěny průmyslové haly (průčelí s vraty míří k -X, tedy k silnici)
	k:block("Floor", Vector3.new(28, 0.4, 36), CFrame.new(0, 0.2, 0), Color3.fromRGB(110, 112, 118), CONCRETE, SOLID)
	k:block("Roof", Vector3.new(29, 0.8, 37), CFrame.new(0, 14.4, 0), DARK, METAL, SOLID)
	k:block("WallBack", Vector3.new(0.8, 14, 36), CFrame.new(13.6, 7, 0), WALL, CONCRETE, SOLID)
	k:block("WallN", Vector3.new(28, 14, 0.8), CFrame.new(0, 7, -17.6), WALL, CONCRETE, SOLID)
	k:block("WallS", Vector3.new(28, 14, 0.8), CFrame.new(0, 7, 17.6), WALL, CONCRETE, SOLID)
	-- Přední stěna s velkým otvorem pro vrata
	k:block("WallFrontL", Vector3.new(0.8, 14, 12), CFrame.new(-13.6, 7, -12), WALL, CONCRETE, SOLID)
	k:block("WallFrontR", Vector3.new(0.8, 14, 12), CFrame.new(-13.6, 7, 12), WALL, CONCRETE, SOLID)
	k:block("WallFrontTop", Vector3.new(0.8, 4.4, 12), CFrame.new(-13.6, 11.8, 0), WALL, CONCRETE, SOLID)
	-- Nápis na fasádě podle varianty
	local signText = if mode == "Chlor"
		then "ÚPRAVNA VODY & CHLOROVNA"
		elseif mode == "Prach" then "MLÝN & ZPRACOVÁNÍ DŘEVA"
		else "CHLADÍRNY & POTRAVINY a.s."
	local signColor = if mode == "Chlor"
		then Color3.fromRGB(60, 128, 120)
		elseif mode == "Prach" then Color3.fromRGB(132, 92, 52)
		else BLUE
	local sign = k:block("FactorySign", Vector3.new(0.15, 2.2, 16), CFrame.new(-14.1, 12.2, 0), signColor, nil, FLAT)
	ModelKit.label(sign, Enum.NormalId.Left, signText, Color3.new(1, 1, 1))

	-- Ústředna EPS a blikající maják u vstupu
	local eps = k:block("EpsPanel", Vector3.new(0.6, 2.6, 1.8), CFrame.new(-14.2, 4.2, -9), Color3.fromRGB(220, 222, 226), METAL, SOLID)
	ModelKit.label(eps, Enum.NormalId.Left, "EPS", RED)
	prompt(eps, if mode == "FalesnyPoplach" then "Zkontrolovat / resetovat EPS" else "Zkontrolovat ústřednu EPS", "Ústředna EPS", 0.6)
	local beacon = k:block("EpsBeacon", Vector3.new(0.6, 0.9, 0.6), CFrame.new(-14.2, 6.2, -9), RED, Enum.Material.Neon, FLAT)
	beacon.Name = "EpsBeacon"

	-- Prvky PBZ pro vypnutí elektřiny při požáru (vyhl. č. 246/2001 Sb. od 1. 1. 2026)
	local centralBtn = k:block("CentralStopBtn", Vector3.new(0.6, 1.8, 1.8), CFrame.new(-14.2, 4.2, 8.2), YELLOW, METAL, SOLID)
	ModelKit.label(centralBtn, Enum.NormalId.Left, "CENTRAL\nSTOP", Color3.new(0, 0, 0))
	prompt(centralBtn, "Stisknout CENTRAL STOP (zachová PBZ)", "Vypnutí běžných spotřebičů (vyhl. 246/2001 Sb.)", 0.6)

	local totalBtn = k:block("TotalStopBtn", Vector3.new(0.6, 1.8, 1.8), CFrame.new(-14.2, 4.2, 11.4), RED, METAL, SOLID)
	ModelKit.label(totalBtn, Enum.NormalId.Left, "TOTAL\nSTOP", Color3.new(1, 1, 1))
	prompt(totalBtn, "Stisknout TOTAL STOP (vypne VŠE vč. PBZ)", "Nouzové vypnutí všeho (vyhl. 246/2001 Sb.)", 0.6)

	-- Jedna kanálová vpusť na nádvoří
	local drain = k:block("Drain1", Vector3.new(2.0, 0.14, 2.0), CFrame.new(-18.5, 0.12, 0), Color3.fromRGB(22, 24, 28), METAL, SOLID)
	prompt(drain, "Utěsnit vpusť (rychloucpávka)", "Kanálová vpusť", 1.0)

	-- Zásobník, chladicí agregát, potrubí a ventil čpavku (jen v chladírně: Amoniak a EPS)
	local valve: Part? = nil
	if mode == "Amoniak" or mode == "FalesnyPoplach" then
		k:cyl("AmmoniaTank", 10, 4.4, CFrame.new(6, 3.2, -7), STEEL, METAL)
		k:block("ChillerUnit", Vector3.new(3.2, 4.6, 4.2), CFrame.new(-10.5, 2.5, -7), STEEL, METAL, SOLID)
		k:block("ChillerGrille", Vector3.new(0.15, 2.8, 3.0), CFrame.new(-12.15, 2.7, -7), DARK, METAL, FLAT)
		k:post("ChillerGauge", 0.16, 0.55, CFrame.new(-10.5, 5.05, -7), Color3.fromRGB(238, 240, 236), METAL, FLAT)
		k:cyl("ChillerFlange", 0.22, 1.3, CFrame.new(-8.85, 2.8, -7), BLUE, METAL)

		if mode == "Amoniak" then
			-- Poškozené potrubí mezi ventilem a chladicím agregátem
			k:cyl("AmmoniaPipe", 7.8, 0.6, CFrame.new(-2.9, 2.8, -7), YELLOW, METAL)
			local pBreak = k:cyl("PipeBreak", 0.25, 0.72, CFrame.new(-6.85, 2.8, -7), DARK, METAL)
			local jet = Instance.new("ParticleEmitter")
			jet.Name = "UnikCpevku"
			jet.Texture = "rbxasset://textures/particles/smoke_main.dds"
			jet.Color = ColorSequence.new(Color3.fromRGB(240, 248, 255), Color3.fromRGB(205, 224, 238))
			jet.Transparency = NumberSequence.new(0.35, 1)
			jet.Size = NumberSequence.new(0.5, 3.6)
			jet.Speed = NumberRange.new(12, 18)
			jet.SpreadAngle = Vector2.new(25, 25)
			jet.Lifetime = NumberRange.new(0.8, 1.6)
			jet.Rate = 60
			jet.Parent = pBreak
			k:cyl("AmmoniaPipeBroken", 1.6, 0.6, CFrame.new(-8.2, 2.55, -6.9) * CFrame.Angles(0, 0, math.rad(16)), YELLOW, METAL)
		else
			-- Ve variantě s planým poplachem EPS je potrubí nepoškozené
			k:cyl("AmmoniaPipe", 10, 0.6, CFrame.new(-4, 2.8, -7), YELLOW, METAL)
		end

		-- Modrý přírubový šoupátkový ventil s otáčivým ručním kolem
		local VALVE_BLUE = Color3.fromRGB(28, 78, 178)
		for _, fx in ipairs({ -4.65, -3.35 }) do
			k:cyl("ValveFlange", 0.22, 1.55, CFrame.new(fx, 2.8, -7), VALVE_BLUE, METAL)
		end
		valve = k:block("AmmoniaValve", Vector3.new(1.15, 1.45, 1.15), CFrame.new(-4, 3.0, -7), VALVE_BLUE, METAL, SOLID)
		k:block("ValveBonnet", Vector3.new(0.85, 0.55, 0.85), CFrame.new(-4, 3.85, -7), VALVE_BLUE, METAL, FLAT)
		for _, bx in ipairs({ -0.32, 0.32 }) do
			for _, bz in ipairs({ -0.32, 0.32 }) do
				k:post("ValveBolt", 0.1, 0.12, CFrame.new(-4 + bx, 4.17, -7 + bz), STEEL, METAL, FLAT)
			end
		end
		k:post("ValveStem", 0.5, 0.24, CFrame.new(-4, 4.25, -7), Color3.fromRGB(165, 132, 62), METAL)
		local wheelModel = Instance.new("Model")
		wheelModel.Name = "ValveWheel"
		local wk = ModelKit.new(wheelModel, origin)
		local pivot = wk:block("WheelPivot", Vector3.new(0.1, 0.1, 0.1), CFrame.new(-4, 4.48, -7), VALVE_BLUE, METAL, { Trans = 1, Shadow = false })
		wheelModel.PrimaryPart = pivot
		wk:post("WheelHub", 0.2, 0.34, CFrame.new(-4, 4.48, -7), VALVE_BLUE, METAL)
		wk:post("WheelNut", 0.12, 0.16, CFrame.new(-4, 4.6, -7), STEEL, METAL, FLAT)
		for i = 0, 2 do
			local a = math.rad(i * 120)
			wk:block("WheelSpoke", Vector3.new(0.14, 0.12, 0.9), CFrame.new(-4 + math.sin(a) * 0.42, 4.48, -7 + math.cos(a) * 0.42) * CFrame.Angles(0, a, 0), VALVE_BLUE, METAL, FLAT)
		end
		for i = 0, 11 do
			local a = i * (math.pi * 2 / 12)
			wk:block("WheelRim", Vector3.new(0.48, 0.15, 0.16), CFrame.new(-4 + math.cos(a) * 0.85, 4.48, -7 + math.sin(a) * 0.85) * CFrame.Angles(0, -a + math.pi / 2, 0), VALVE_BLUE, METAL, FLAT)
		end
		wheelModel.Parent = model
	end

	if mode == "Amoniak" then
		if valve then
			prompt(valve, "Uzavřít ventil čpavku (s IDP)", "Přívod amoniaku (NH3)", 1.2)
		end
		-- Mrak amoniaku (lehčí než vzduch — stoupá vzhůru; sráží se vodní mlhou)
		local cloud = k:block("AmmoniaCloud", Vector3.new(12, 7, 12), CFrame.new(-7.0, 3.2, -5.5), Color3.fromRGB(235, 245, 250), nil, { Trans = 1, Shadow = false, Query = true })
		CollectionService:AddTag(cloud, "AmmoniaCloud")
		cloud:SetAttribute("Concentration", 100)
		local vapor = Instance.new("ParticleEmitter")
		vapor.Name = "CpevekPary"
		vapor.Texture = "rbxasset://textures/particles/smoke_main.dds"
		vapor.Color = ColorSequence.new(Color3.fromRGB(236, 246, 250), Color3.fromRGB(210, 224, 232))
		vapor.Transparency = NumberSequence.new(0.45, 1)
		vapor.Size = NumberSequence.new(4.0, 9.0)
		vapor.Speed = NumberRange.new(3, 6)
		vapor.Acceleration = Vector3.new(0, 2.5, 0) -- lehčí než vzduch
		vapor.Lifetime = NumberRange.new(2.5, 4.0)
		vapor.Rate = 55
		vapor.Parent = cloud

		-- Větrný rukáv mimo silnici (x ≈ 17, obrubník je na 14,8)
		local pole = k:post("WindPole", 10, 0.24, CFrame.new(-21, 5, 18), Color3.fromRGB(238, 238, 240), METAL, SOLID)
		local sock = Instance.new("Model")
		sock.Name = "Rukav"
		local sk = ModelKit.new(sock, origin * CFrame.new(-21, 9.8, 18))
		local hub = sk:block("Osa", Vector3.one * 0.3, CFrame.identity, DARK, METAL, FLAT)
		sock.PrimaryPart = hub
		for i = 0, 3 do
			sk:cyl("Dil", 1.1, 1.4 - i * 0.2, CFrame.new(0, 0, -0.8 - i * 1.1) * CFrame.Angles(0, math.rad(90), 0), if i % 2 == 0 then Color3.fromRGB(200, 30, 30) else Color3.new(1, 1, 1), nil, FLAT)
		end
		sock.Parent = model
		pole.Name = "WindPole"
	elseif mode == "Chlor" then
		-- Větrný rukáv mimo silnici (x ≈ 17, obrubník je na 14,8)
		local pole = k:post("WindPole", 10, 0.24, CFrame.new(-21, 5, 18), Color3.fromRGB(238, 238, 240), METAL, SOLID)
		local sock = Instance.new("Model")
		sock.Name = "Rukav"
		local sk = ModelKit.new(sock, origin * CFrame.new(-21, 9.8, 18))
		local hub = sk:block("Osa", Vector3.one * 0.3, CFrame.identity, DARK, METAL, FLAT)
		sock.PrimaryPart = hub
		for i = 0, 3 do
			sk:cyl("Dil", 1.1, 1.4 - i * 0.2, CFrame.new(0, 0, -0.8 - i * 1.1) * CFrame.Angles(0, math.rad(90), 0), if i % 2 == 0 then Color3.fromRGB(200, 30, 30) else Color3.new(1, 1, 1), nil, FLAT)
		end
		sock.Parent = model
		pole.Name = "WindPole"

		-- Dveře do provozní budovy: varovat osoby k přesunu do horních pater (ML L.16 odst. 8c)
		local adminDoor = k:block("AdminDoor", Vector3.new(0.35, 6.4, 3.0), CFrame.new(-14.1, 3.4, -14.2), Color3.fromRGB(96, 62, 40), Enum.Material.Wood, SOLID)
		prompt(adminDoor, "Varovat osoby (přesun do horních pater)", "Provozní budova (ML L.16)", 1.0)

		-- Šedý tlakový sud s chlorem na ocelových podložkách (žlutý a tyrkysový pruh dle ML L.16 odst. 5a, UN 1017 / 265)
		for _, cx in ipairs({ -5.0, -2.0 }) do
			k:block("DrumCradle", Vector3.new(0.5, 0.9, 3.4), CFrame.new(cx, 0.85, -5.0), DARK, METAL, SOLID)
		end
		local drum = k:cyl("ChlorineDrum", 6.2, 3.2, CFrame.new(-3.5, 2.0, -5.0), Color3.fromRGB(142, 146, 152), METAL)
		k:cyl("ChlorineBandYellow", 0.7, 3.28, CFrame.new(-5.8, 2.0, -5.0), Color3.fromRGB(238, 202, 32), METAL, FLAT)
		k:cyl("ChlorineBandTeal", 0.5, 3.28, CFrame.new(-6.35, 2.0, -5.0), Color3.fromRGB(48, 168, 178), METAL, FLAT)
		k:post("ChlorineSignPost", 4.6, 0.16, CFrame.new(-7.6, 2.5, -1.6), STEEL, METAL, SOLID)
		local placard = k:block("ChlorinePlacard", Vector3.new(0.12, 1.5, 2.2), CFrame.new(-7.75, 4.2, -1.6), Color3.fromRGB(240, 128, 22), nil, FLAT)
		ModelKit.label(placard, Enum.NormalId.Left, "265\n1017", Color3.new(0, 0, 0))
		local pp = prompt(placard, "Přečíst výstražný štítek (265 / 1017)", "Výstražná tabulka ADR", 0.5)
		pp.MaxActivationDistance = 10
		drum.Name = "ChlorineDrum"

		-- Prasklá armatura na čele sudu (utěsnění těsnicím klínem)
		local leak = k:post("ChlorineLeak", 0.9, 0.7, CFrame.new(-6.8, 1.9, -5.0), DARK, METAL, SOLID)
		local lp = prompt(leak, "Utěsnit únik chloru (těsnicí klín)", "Armatura sudu s chlorem (Cl2)", 1.2)
		lp.MaxActivationDistance = 9
		local cjet = Instance.new("ParticleEmitter")
		cjet.Name = "ChlorJet"
		cjet.Texture = "rbxasset://textures/particles/smoke_main.dds"
		cjet.Color = ColorSequence.new(Color3.fromRGB(186, 220, 68), Color3.fromRGB(148, 188, 52))
		cjet.Transparency = NumberSequence.new(0.35, 1)
		cjet.Size = NumberSequence.new(0.8, 3.8)
		cjet.Speed = NumberRange.new(8, 13)
		cjet.Acceleration = Vector3.new(0, -2.0, 0) -- těžší než vzduch
		cjet.SpreadAngle = Vector2.new(25, 25)
		cjet.Lifetime = NumberRange.new(1.0, 1.8)
		cjet.Rate = 55
		cjet.Parent = leak

		-- Louže zkapalněného chloru pod sudem: ZÁKAZ stříkat vodu! (ML L.16 odst. 10c)
		local pool = k:post("ChlorinePool", 0.08, 7.6, CFrame.new(-7.0, 0.44, -4.6), Color3.fromRGB(184, 212, 82), Enum.Material.SmoothPlastic, { Trans = 0.2, Refl = 0.2, Shadow = false, Query = true })
		CollectionService:AddTag(pool, "ChlorinePool")

		-- Nízký žlutozelený mrak plynného chloru (2,5× těžší než vzduch — drží se u země!)
		local cloud = k:block("ChlorineCloud", Vector3.new(14, 4.5, 14), CFrame.new(-5.0, 1.8, -4.0), Color3.fromRGB(178, 214, 72), nil, { Trans = 1, Shadow = false, Query = true })
		CollectionService:AddTag(cloud, "ChlorineCloud")
		cloud:SetAttribute("Concentration", 100)
		local vapor = Instance.new("ParticleEmitter")
		vapor.Name = "ChlorPary"
		vapor.Texture = "rbxasset://textures/particles/smoke_main.dds"
		vapor.Color = ColorSequence.new(Color3.fromRGB(178, 214, 72), Color3.fromRGB(132, 168, 48))
		vapor.Transparency = NumberSequence.new(0.4, 1)
		vapor.Size = NumberSequence.new(4.2, 8.5)
		vapor.Speed = NumberRange.new(2, 4.5)
		vapor.Acceleration = Vector3.new(0, -1.5, 0) -- těžší než vzduch: klesá k zemi
		vapor.Lifetime = NumberRange.new(2.5, 4.2)
		vapor.Rate = 60
		vapor.Parent = cloud
	elseif mode == "Prach" then
		-- Silo na piliny/mouku, dřevoobráběcí stroj, odsávací potrubí a usazená vrstva prachu
		local silo = k:post("DustSilo", 12.0, 6.2, CFrame.new(6, 6.2, -8), STEEL, METAL, SOLID)
		CollectionService:AddTag(silo, "ThermalTarget")
		silo:SetAttribute("SurfaceTemp", 120)
		local machine = k:block("WoodMachine", Vector3.new(4.6, 3.8, 5.2), CFrame.new(-4, 2.2, 6), Color3.fromRGB(64, 96, 128), METAL, SOLID)
		machine.Name = "WoodMachine"
		local duct = k:tube("ExtractionDuct", Vector3.new(-4, 4.2, 6), Vector3.new(5.5, 6.8, -7.5), 0.75, STEEL, METAL)
		CollectionService:AddTag(duct, "ThermalTarget")
		duct:SetAttribute("SurfaceTemp", 110)
		k:block("DustLayer", Vector3.new(12, 0.12, 14), CFrame.new(-1, 0.44, 1.5), Color3.fromRGB(194, 162, 114), Enum.Material.Sand, FLAT)
		if addFire then
			for _, f in ipairs({
				{ Name = "DustFloorFire", Size = Vector3.new(4.2, 1.2, 4.2), Pos = CFrame.new(-3.5, 1.1, 3.0), Heat = 540, Fuel = 65 },
				{ Name = "DustDuctFire", Size = Vector3.new(3.0, 1.8, 3.0), Pos = CFrame.new(1.5, 5.2, -1.0), Heat = 580, Fuel = 55 },
				{ Name = "DustSiloFire", Size = Vector3.new(3.8, 2.0, 3.8), Pos = CFrame.new(4.2, 2.2, -6.0), Heat = 600, Fuel = 60 },
			}) do
				local node = addFire(f.Name, f.Size, origin * f.Pos, "Solid", f.Heat, f.Fuel, nil, model)
				node:SetAttribute("IsDust", true)
				CollectionService:AddTag(node, "DustFire")
			end
		end
	else
		-- Planý poplach EPS: vadné čidlo č. 4 uvnitř haly
		local sensor = k:post("FaultySensor", 0.5, 1.1, CFrame.new(2, 13.6, 4), Color3.fromRGB(240, 240, 240), nil, FLAT)
		local led = k:block("SensorLed", Vector3.new(0.35, 0.35, 0.35), CFrame.new(2, 13.2, 4), RED, Enum.Material.Neon, FLAT)
		led.Name = "SensorLed"
		-- Výzva ve výšce očí přímo pod čidlem
		local check = k:block("SensorCheck", Vector3.new(1.6, 1.6, 1.6), CFrame.new(2, 3.0, 4), RED, nil, { Trans = 1, Shadow = false })
		prompt(check, "Zkontrolovat čidlo EPS č. 4", "Hlásič č. 4 — Chladírna", 0.8)
		sensor.Name = "FaultySensor"
	end

	model.Parent = container
	return model
end

return FactoryBuilder
