--!strict
-- Vizuální model osobního auta (liftback střední třídy) pro scénáře ICE / LPG / EV
-- Místní souřadnice: vpředu -Z, y = 0 na vozovce. Ohniska, prompty a specifika pohonů přidává ProceduralBuilder.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))
local VehicleParts = require(script.Parent:WaitForChild("VehicleParts"))

local CarBuilder = {}

local DARK = Color3.fromRGB(24, 25, 28)
local BLACK = Color3.fromRGB(12, 13, 15)
local GLASS = Color3.fromRGB(30, 38, 44)
local CHROME = Color3.fromRGB(205, 209, 215)
local RIM = Color3.fromRGB(176, 181, 189)
local LAMP_WHITE = Color3.fromRGB(250, 248, 235)
local LAMP_RED = Color3.fromRGB(140, 10, 14)
local AMBER = Color3.fromRGB(240, 140, 25)
local SOOT = Color3.fromRGB(26, 23, 22)
local METAL = Enum.Material.Metal
local FLAT: ModelKit.Opts = { Shadow = false }
local PAINT: ModelKit.Opts = { Refl = 0.08 }
local GLOSS: ModelKit.Opts = { Refl = 0.18, Shadow = false }

local HALF = 2.75
local FRONT: ModelKit.Arch = { Z = -4.05, Y = 0.98, R = 1.14 }
local REAR: ModelKit.Arch = { Z = 3.75, Y = 0.98, R = 1.14 }

local function v2(x: number, y: number): Vector2
	return Vector2.new(x, y)
end

-- Vrátí díl kapoty; na něj ProceduralBuilder naváže tagy a prompt
function CarBuilder.Build(car: Model, center: CFrame, paint: Color3, driveType: string, crashCabin: boolean?): (BasePart, BasePart)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local skodaTemplate = assets and assets:FindFirstChild("SkodaOctaviaIntact")
	if skodaTemplate and skodaTemplate:IsA("Model") and not crashCabin then
		local BODY_PAINT_TEX = "rbxassetid://15102144520"
		local skoda = skodaTemplate:Clone()
		local body = Instance.new("Part")
		body.Name = "CarBody"
		body.Size = Vector3.new(5.7, 2.4, 13.8)
		body.CFrame = center * CFrame.new(0, 1.98, 0)
		body.Transparency = 1
		body.Anchored = true
		body.CanCollide = true
		body.CanQuery = true
		body.Parent = car
		car.PrimaryPart = body

		local hood = Instance.new("Part")
		hood.Name = "Hood"
		hood.Size = Vector3.new(4.46, 1.16, 3.61)
		hood.CFrame = center * CFrame.new(-0.02, 2.36, -5.15)
		hood.Transparency = 1
		hood.Anchored = true
		hood.CanCollide = true
		hood.CanQuery = true
		hood:SetAttribute("HingeZ", 1.81)
		hood.Parent = car

		for _, d in ipairs(skoda:GetDescendants()) do
			if d:IsA("MeshPart") then
				d.CFrame = center * d.CFrame
				d.Anchored = true
				d.CanCollide = false
				if d.TextureID == BODY_PAINT_TEX then
					d.TextureID = ""
					d.Color = paint
					d.Reflectance = 0.08
					d.Material = Enum.Material.SmoothPlastic
				end
				if string.sub(d.Name, 1, 9) == "bonnet_ok" then
					d.Parent = hood
				else
					d.Parent = car
				end
			end
		end
		skoda:Destroy()

		-- Česká SPZ a výrazné označení pohonu vzadu (LPG / EV / 1.5 TSI)
		local k = ModelKit.new(car, center)
		local plate = if driveType == "EV" then "EL 781 5A" else "4H2 7815"
		VehicleParts.Plate(k, CFrame.new(0, 1.48, -7.20), plate, false)
		VehicleParts.Plate(k, CFrame.new(0, 2.52, 7.12), plate, true)
		if driveType == "LPG" then
			local badge = k:block("OznaceniPohonu", Vector3.new(0.95, 0.34, 0.04), CFrame.new(1.65, 3.05, 7.05), Color3.fromRGB(25, 130, 60), nil, FLAT)
			ModelKit.label(badge, Enum.NormalId.Back, "LPG", Color3.new(1, 1, 1))
			local sticker = k:block("NalepkaLPG", Vector3.new(0.72, 0.38, 0.04), CFrame.new(1.55, 3.85, 5.75) * CFrame.Angles(math.rad(-26), 0, 0), Color3.fromRGB(25, 130, 60), nil, FLAT)
			ModelKit.label(sticker, Enum.NormalId.Back, "LPG", Color3.new(1, 1, 1))
		elseif driveType == "EV" then
			local badge = k:block("OznaceniPohonu", Vector3.new(0.95, 0.34, 0.04), CFrame.new(1.65, 3.05, 7.05), Color3.fromRGB(28, 128, 210), nil, FLAT)
			ModelKit.label(badge, Enum.NormalId.Back, "EV", Color3.new(1, 1, 1))
		else
			local badge = k:block("OznaceniPohonu", Vector3.new(0.95, 0.28, 0.04), CFrame.new(1.65, 3.05, 7.05), DARK, nil, FLAT)
			ModelKit.label(badge, Enum.NormalId.Back, "1.5 TSI", CHROME)
		end

		return body, hood
	end

	local k = ModelKit.new(car, center)
	local shade = paint:Lerp(BLACK, 0.35)
	-- Značka "EL" pomáhá elektromobil poznat (BŘ ML D.7)
	local plate = if driveType == "EV" then "EL 781 5A" else "4H2 7815"

	-- Neviditelné obálky: kolize, zásah vodou a silueta pro termokameru
	local body = k:block("CarBody", Vector3.new(5.5, 1.6, 12.6), CFrame.new(0, 1.6, 0), paint, nil, { Trans = 1, Collide = true, Shadow = false })
	car.PrimaryPart = body
	k:block("CarCabin", Vector3.new(4.6, 1.5, 6.4), CFrame.new(0, 3.55, 1.2), GLASS, nil, { Trans = 1, Collide = true, Shadow = false })

	-- Podvozek a vnitřek motorového prostoru
	k:block("Podlaha", Vector3.new(4.2, 0.35, 11.6), CFrame.new(0, 0.85, 0), BLACK, nil, FLAT)
	if crashCabin then
		-- Jednoduchý otevřený interiér kabiny pro dopravní nehodu (palubovka, volant, sedadla)
		local trim = Color3.fromRGB(42, 44, 48)
		local seatCol = Color3.fromRGB(58, 62, 68)
		k:block("PodlahaKabiny", Vector3.new(4.6, 0.14, 5.4), CFrame.new(0, 1.02, 0.6), Color3.fromRGB(28, 29, 32), Enum.Material.Fabric, FLAT)
		k:block("ZadniPrepazka", Vector3.new(4.5, 1.8, 0.2), CFrame.new(0, 1.9, 3.8), trim, nil, FLAT)
		k:block("Palubovka", Vector3.new(4.6, 0.72, 0.95), CFrame.new(0, 2.42, -1.65), trim, nil, FLAT)
		k:block("Budiky", Vector3.new(1.0, 0.32, 0.14), CFrame.new(-1.05, 2.62, -1.2), Color3.fromRGB(16, 20, 26), nil, FLAT)
		k:block("StredovyTunel", Vector3.new(0.75, 0.48, 2.4), CFrame.new(0, 1.32, 0.15), trim, nil, FLAT)
		k:tube("Radicka", Vector3.new(0, 1.56, -0.35), Vector3.new(0, 2.12, -0.25), 0.08, BLACK, nil, FLAT)
		k:ell("RadickaKoule", Vector3.new(0.18, 0.18, 0.18), CFrame.new(0, 2.15, -0.24), DARK, nil, FLAT)
		-- Volant a sloupek řízení
		k:tube("SloupekRizeni", Vector3.new(-1.05, 2.35, -1.75), Vector3.new(-1.05, 2.58, -1.08), 0.18, BLACK, nil, FLAT)
		local wheelCf = CFrame.new(-1.05, 2.62, -1.02) * CFrame.Angles(math.rad(-22), 0, 0)
		for i = 0, 11 do
			local a0 = math.rad(i * 30)
			local a1 = math.rad((i + 1) * 30)
			local p0 = (wheelCf * CFrame.new(math.cos(a0) * 0.46, math.sin(a0) * 0.46, 0)).Position
			local p1 = (wheelCf * CFrame.new(math.cos(a1) * 0.46, math.sin(a1) * 0.46, 0)).Position
			k:tube("Volant", p0, p1, 0.09, DARK, Enum.Material.Rubber, FLAT)
		end
		k:cyl("VolantStred", 0.12, 0.30, wheelCf * CFrame.Angles(0, math.rad(90), 0), trim, nil, FLAT)
		-- Přední sedadla (řidič vlevo -X, spolujezdec vpravo +X)
		for _, sx in ipairs({ -1.05, 1.05 }) do
			local prefix = if sx < 0 then "SedadloRidic" else "SedadloSpolujezdec"
			k:block(prefix, Vector3.new(1.38, 0.28, 1.38), CFrame.new(sx, 1.24, 0.05), seatCol, Enum.Material.Fabric, FLAT)
			k:block(prefix .. "Operadlo", Vector3.new(1.34, 1.48, 0.28), CFrame.new(sx, 2.02, 0.78) * CFrame.Angles(math.rad(-12), 0, 0), seatCol, Enum.Material.Fabric, FLAT)
			k:block(prefix .. "OperkaHlavy", Vector3.new(0.68, 0.46, 0.22), CFrame.new(sx, 2.98, 0.94) * CFrame.Angles(math.rad(-10), 0, 0), seatCol, Enum.Material.Fabric, FLAT)
		end
		-- Zadní lavice
		k:block("ZadniSedadlo", Vector3.new(4.1, 0.32, 1.15), CFrame.new(0, 1.30, 2.38), seatCol, Enum.Material.Fabric, FLAT)
		k:block("ZadniOperadlo", Vector3.new(4.1, 1.45, 0.32), CFrame.new(0, 2.08, 3.02) * CFrame.Angles(math.rad(-12), 0, 0), seatCol, Enum.Material.Fabric, FLAT)
	else
		k:block("PrahInterieru", Vector3.new(4.3, 1.5, 7.6), CFrame.new(0, 1.7, 1.75), BLACK, nil, FLAT)
	end
	local ev = driveType == "EV"
	if ev then
		-- Střídač a oranžové vysokonapěťové kabely místo spalovacího motoru
		k:block("Stridac", Vector3.new(2.4, 0.7, 1.8), CFrame.new(0.3, 1.6, -4.3), Color3.fromRGB(150, 155, 162), METAL)
		k:block("StridacKryt", Vector3.new(2.0, 0.12, 1.4), CFrame.new(0.3, 2.0, -4.3), Color3.fromRGB(60, 64, 70))
		k:hose("KabelHV", { Vector3.new(-0.6, 1.9, -4.8), Vector3.new(-1.2, 2.05, -4.3), Vector3.new(-1.3, 2.15, -3.6) }, 0.16, Color3.fromRGB(255, 120, 10), Enum.Material.Rubber)
		k:hose("KabelHV", { Vector3.new(1.2, 1.9, -3.6), Vector3.new(1.4, 1.8, -2.9), Vector3.new(1.2, 1.3, -2.4) }, 0.16, Color3.fromRGB(255, 120, 10), Enum.Material.Rubber)
	else
		k:block("Motor", Vector3.new(2.2, 0.95, 1.7), CFrame.new(0.3, 1.6, -4.4), SOOT, METAL)
		k:block("MotorKryt", Vector3.new(1.7, 0.16, 1.3), CFrame.new(0.3, 2.14, -4.4), BLACK)
	end
	k:block("Baterie", Vector3.new(0.75, 0.7, 0.6), CFrame.new(-1.5, 1.8, -3.4), Color3.fromRGB(35, 36, 40))
	if not ev then
		k:hose("HadiceMotoru", { Vector3.new(-0.9, 1.9, -5.4), Vector3.new(-1.1, 2.1, -4.6), Vector3.new(-0.5, 2.15, -4.0) }, 0.16, BLACK, Enum.Material.Rubber)
	end
	k:block("Prepazka", Vector3.new(4.2, 1.6, 0.12), CFrame.new(0, 1.9, -2.2), SOOT, nil, FLAT)

	-- Bočnice s výřezy pro kola: blatník, dveře, zadní blatník
	local belt = { v2(-6.05, 2.3), v2(-5.3, 2.52), v2(-2.3, 2.88), v2(1.0, 3.0), v2(4.4, 3.12), v2(6.0, 3.06) }
	for _, s in ipairs({ -1, 1 }) do
		if crashCabin and s < 0 then
			-- Výřez pro otevíratelné dveře řidiče (Z = -2.35 .. 0.35)
			k:sidePanel("Bocnice", { v2(-6.05, 2.3), v2(-5.3, 2.52), v2(-2.35, 2.87) }, 0.85, { FRONT }, s * (HALF - 0.3), 0.6, paint, nil, PAINT)
			k:sidePanel("Bocnice", { v2(0.35, 2.98), v2(1.0, 3.0), v2(4.4, 3.12), v2(6.0, 3.06) }, 0.85, { REAR }, s * (HALF - 0.3), 0.6, paint, nil, PAINT)
		else
			k:sidePanel("Bocnice", belt, 0.85, { FRONT, REAR }, s * (HALF - 0.3), 0.6, paint, nil, PAINT)
		end
		k:archTrim("LemBlatniku", FRONT, s * (HALF - 0.27), 0.62, 0.09, BLACK)
		k:archTrim("LemBlatniku", REAR, s * (HALF - 0.27), 0.62, 0.09, BLACK)
		local x = s * HALF
		-- Práh, prolis, spáry dveří, kliky, víčko nádrže / nabíjení
		k:block("Prah", Vector3.new(0.3, 0.34, 5.4), CFrame.new(x - s * 0.1, 0.78, -0.15), DARK, nil, FLAT)
		if not (crashCabin and s < 0) then
			k:block("ProlisDveri", Vector3.new(0.05, 0.07, 5.2), CFrame.new(x, 1.35, -0.15), shade, nil, FLAT)
			k:block("ProlisBoku", Vector3.new(0.05, 0.06, 11.4), CFrame.new(x, 2.42, 0.1) * CFrame.Angles(math.rad(-1.6), 0, 0), shade, nil, FLAT)
		end
		for _, z in ipairs({ -2.35, 0.35 }) do
			k:block("SparaDveri", Vector3.new(0.03, 2.0, 0.045), CFrame.new(x, 1.92, z), BLACK, nil, FLAT)
		end
		k:block("SparaDveri", Vector3.new(0.03, 1.0, 0.045), CFrame.new(x, 2.55, 2.75), BLACK, nil, FLAT)
		for _, z in ipairs({ 0.0, 2.35 }) do
			if not (crashCabin and s < 0 and z == 0.0) then
				k:block("Klika", Vector3.new(0.09, 0.09, 0.44), CFrame.new(x + s * 0.03, 2.62, z), paint, nil, PAINT)
			end
		end
		k:block("ListaOken", Vector3.new(0.06, 0.05, 6.6), CFrame.new(x - s * 0.02, 2.99, 1.2) * CFrame.Angles(math.rad(-2), 0, 0), CHROME, METAL, FLAT)
	end
	k:cyl(if ev then "NabijeciZasuvka" else "VickoNadrze", 0.05, 0.42, CFrame.new(HALF, 2.4, 4.75), if ev then BLACK else shade, nil, FLAT)
	if driveType == "LPG" then
		-- Plnicí hrdlo a zelená nálepka LPG v rohu zadního skla (BŘ ML D.5)
		k:cyl("PlniciHrdloLPG", 0.08, 0.2, CFrame.new(HALF, 2.0, 4.75), CHROME, METAL, FLAT)
		local sticker = k:block("NalepkaLPG", Vector3.new(0.6, 0.34, 0.03), CFrame.new(1.45, 3.62, 4.78) * CFrame.Angles(math.rad(-61), 0, 0), Color3.fromRGB(25, 130, 60), nil, FLAT)
		ModelKit.label(sticker, Enum.NormalId.Back, "LPG", Color3.new(1, 1, 1))
	end

	-- Čelo: nárazník se zaoblenými rohy, maska, světla, mlhovky, značka
	k:plan("FrontBumper", HALF * 2 + 0.02, 0.75, 1.4, 0.55, CFrame.new(0, 1.1, -5.85), paint, nil, PAINT)
	k:plan("NaraznikHorni", HALF * 2 - 0.04, 0.85, 1.2, 0.5, CFrame.new(0, 1.88, -5.8), paint, nil, PAINT)
	k:plan("Spojler", HALF * 2 - 0.1, 0.16, 1.4, 0.55, CFrame.new(0, 0.7, -5.88), BLACK, nil, FLAT)
	if ev then
		-- Elektromobil nemá masku chladiče, jen plné čelo se světelnou linkou
		k:block("CeloEV", Vector3.new(2.5, 0.66, 0.1), CFrame.new(0, 1.92, -6.39), paint, nil, PAINT)
		k:block("LinkaEV", Vector3.new(2.6, 0.05, 0.04), CFrame.new(0, 2.12, -6.45), LAMP_WHITE, Enum.Material.Neon, FLAT)
	else
		k:block("MaskaRam", Vector3.new(2.5, 0.66, 0.1), CFrame.new(0, 1.92, -6.39), CHROME, METAL, FLAT)
		k:block("Grille", Vector3.new(2.36, 0.54, 0.1), CFrame.new(0, 1.92, -6.42), BLACK, nil, FLAT)
		for i = -5, 5 do
			k:block("ZebroMasky", Vector3.new(0.05, 0.52, 0.06), CFrame.new(i * 0.21, 1.92, -6.47), Color3.fromRGB(60, 62, 67), nil, FLAT)
		end
	end
	k:block("DolniMrizka", Vector3.new(3.4, 0.36, 0.08), CFrame.new(0, 0.98, -6.53), BLACK, nil, FLAT)
	VehicleParts.Plate(k, CFrame.new(0, 1.38, -6.58), plate, false)
	for _, s in ipairs({ -1, 1 }) do
		-- Světlomet přetažený do blatníku
		k:block(if s < 0 then "HeadlightL" else "HeadlightR", Vector3.new(0.95, 0.4, 0.14), CFrame.new(s * 1.78, 1.98, -6.36), Color3.fromRGB(36, 40, 46), Enum.Material.Glass, GLOSS)
		k:block("SvetlometBok", Vector3.new(0.75, 0.38, 0.14), CFrame.new(s * 2.4, 1.99, -6.14) * CFrame.Angles(0, -s * math.rad(42), 0), Color3.fromRGB(36, 40, 46), Enum.Material.Glass, GLOSS)
		k:cyl("SvetlometCocka", 0.08, 0.28, CFrame.new(s * 1.66, 1.98, -6.41) * CFrame.Angles(0, math.rad(90), 0), LAMP_WHITE, Enum.Material.Neon, FLAT)
		k:block("DenniSviceni", Vector3.new(0.92, 0.05, 0.06), CFrame.new(s * 1.78, 1.8, -6.43), LAMP_WHITE, Enum.Material.Neon, FLAT)
		k:cyl("Mlhovka", 0.06, 0.24, CFrame.new(s * 2.0, 1.0, -6.53) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(190, 198, 206), Enum.Material.Glass, GLOSS)
	end

	-- Kapota: jeden díl kvůli vypáčení, motor je pod ní skutečně vidět
	local hood = k:block("Hood", Vector3.new(4.36, 0.14, 4.0), CFrame.new(0, 2.68, -4.2) * CFrame.Angles(math.rad(-6.5), 0, 0), if ev then paint else paint:Lerp(SOOT, 0.42), METAL, { Collide = true })
	hood:SetAttribute("HingeZ", 2.0) -- závěsy u čelního skla
	local soot = ModelKit.new(hood, hood.CFrame)
	if not ev then
		soot:ell("Ohorelina", Vector3.new(3.2, 0.05, 2.7), CFrame.new(0.3, 0.06, 0.2), SOOT, nil, FLAT)
		soot:ell("Ohorelina", Vector3.new(1.7, 0.06, 1.5), CFrame.new(-1.0, 0.06, -0.8), Color3.fromRGB(44, 36, 33), nil, FLAT)
	end
	for _, s in ipairs({ -1, 1 }) do
		soot:block("ProlisKapoty", Vector3.new(0.07, 0.05, 3.7), CFrame.new(s * 1.45, 0.07, 0.1) * CFrame.Angles(0, s * math.rad(4), 0), shade, nil, FLAT)
	end
	k:block("Torpedo", Vector3.new(4.4, 0.12, 0.5), CFrame.new(0, 2.9, -2.1), BLACK, nil, FLAT)

	-- Čelní sklo, zadní sklo a střecha
	local function screen(name: string, z0: number, y0: number, z1: number, y1: number, w0: number, w1: number, front: boolean)
		local a, b = Vector3.new(0, y0, z0), Vector3.new(0, y1, z1)
		local up = (b - a).Unit
		local cf = CFrame.fromMatrix((a + b) / 2, if front then -Vector3.xAxis else Vector3.xAxis, up)
		local h = (b - a).Magnitude / 2
		if crashCabin then
			local clearGlass: ModelKit.Opts = { Trans = 0.65, Refl = 0.18, Shadow = false }
			local glassCol = Color3.fromRGB(165, 190, 205)
			k:poly(name .. "Ram", { v2(-w0, -h), v2(-w0 + 0.22, -h), v2(-w1 + 0.18, h), v2(-w1, h) }, 0.09, cf, paint, nil, PAINT)
			k:poly(name .. "Ram", { v2(w0 - 0.22, -h), v2(w0, -h), v2(w1, h), v2(w1 - 0.18, h) }, 0.09, cf, paint, nil, PAINT)
			k:poly(name .. "Ram", { v2(-w1, h - 0.12), v2(w1, h - 0.12), v2(w1, h), v2(-w1, h) }, 0.09, cf, paint, nil, PAINT)
			k:poly(name .. "Ram", { v2(-w0, -h), v2(w0, -h), v2(w0, -h + 0.10), v2(-w0, -h + 0.10) }, 0.09, cf, paint, nil, PAINT)
			k:poly(name, { v2(-w0 + 0.22, -h + 0.10), v2(w0 - 0.22, -h + 0.10), v2(w1 - 0.18, h - 0.12), v2(-w1 + 0.18, h - 0.12) }, 0.06, cf * CFrame.new(0, 0, 0.02), glassCol, Enum.Material.Glass, clearGlass)
		else
			k:poly(name .. "Ram", { v2(-w0, -h), v2(w0, -h), v2(w1, h), v2(-w1, h) }, 0.08, cf, paint, nil, PAINT)
			k:poly(name, { v2(-w0 + 0.2, -h + 0.08), v2(w0 - 0.2, -h + 0.08), v2(w1 - 0.16, h - 0.1), v2(-w1 + 0.16, h - 0.1) }, 0.08, cf * CFrame.new(0, 0, 0.025), GLASS, Enum.Material.Glass, GLOSS)
		end
		return cf, h
	end
	local wind = screen("CelniSklo", -2.3, 2.9, 0.0, 4.36, 2.4, 1.98, true)
	if crashCabin then
		-- Pavučina prasklin na rozbitém čelním skle
		for _, d in ipairs(car:GetChildren()) do
			if d:IsA("BasePart") and d.Name == "CelniSklo" then
				d.Transparency = 0.45
				d.Color = Color3.fromRGB(165, 185, 198)
			end
		end
		local crackColor = Color3.fromRGB(238, 244, 248)
		local origin = Vector3.new(0.35, 0.15, 0.08)
		for i = 0, 7 do
			local a = math.rad(i * 45 + 12)
			local len = 0.85 + (i % 3) * 0.35
			local tip = origin + Vector3.new(math.cos(a) * len, math.sin(a) * len * 0.85, 0)
			k:tube("PrasklinaSkla", (wind * CFrame.new(origin)).Position, (wind * CFrame.new(tip)).Position, 0.035, crackColor, Enum.Material.Glass, FLAT)
		end
	end
	screen("ZadniSklo", 5.5, 3.14, 3.4, 4.3, 2.36, 1.96, false)
	for _, x in ipairs({ -1.7, 0.2 }) do
		k:tube("Sterac", (wind * CFrame.new(x, -1.28, 0.08)).Position, (wind * CFrame.new(x + 1.5, -0.95, 0.08)).Position, 0.05, BLACK, nil, FLAT)
	end
	local roof = { v2(0.0, 4.36), v2(0.9, 4.5), v2(2.1, 4.48), v2(3.4, 4.3) }
	for i = 1, 3 do
		local a, b = roof[i], roof[i + 1]
		local p0, p1 = Vector3.new(0, a.Y, a.X), Vector3.new(0, b.Y, b.X)
		k:block("CarRoof", Vector3.new(3.98, 0.1, (p1 - p0).Magnitude + 0.05), CFrame.lookAt((p0 + p1) / 2, p1) * CFrame.new(0, -0.03, 0), paint, nil, PAINT)
	end
	k:poly("AntenaPloutev", { v2(2.7, 4.36), v2(3.3, 4.3), v2(3.25, 4.62) }, 0.12, ModelKit.sidePlane(0), paint, nil, PAINT)
	k:block("Stropnice", Vector3.new(3.7, 0.06, 3.2), CFrame.new(0, 4.24, 1.7), BLACK, nil, FLAT)

	-- Boční okna v rovině skloněné dovnitř (sloupky B a C v barvě vozu / černé)
	local lean = math.atan2(HALF - 0.06 - 1.98, 1.42)
	for _, s in ipairs({ -1, 1 }) do
		local plane = CFrame.new(s * (HALF - 0.1), 2.94, 0) * CFrame.Angles(0, 0, s * lean) * ModelKit.sidePlane(0)
		local h = 1.42 / math.cos(lean)
		if crashCabin then
			-- Tenké sloupky a střešní lišta místo plné stěny, aby byla kabina průhledná
			k:poly("SloupekA", { v2(-2.25, 0), v2(-1.95, 0), v2(0.18, h), v2(-0.08, h) }, 0.09, plane, paint, nil, PAINT)
			k:poly("ListaStrechy", { v2(-0.08, h - 0.12), v2(0.9, h * 0.96), v2(0.9, h * 1.08), v2(-0.08, h) }, 0.09, plane, paint, nil, PAINT)
			k:poly("ListaStrechy", { v2(0.9, h * 0.96), v2(2.1, h * 0.96), v2(2.1, h * 1.08), v2(0.9, h * 1.08) }, 0.09, plane, paint, nil, PAINT)
			k:poly("ListaStrechy", { v2(2.1, h * 0.96), v2(3.4, h * 0.84), v2(3.4, h * 0.95), v2(2.1, h * 1.08) }, 0.09, plane, paint, nil, PAINT)
			k:poly("SloupekC", { v2(4.45, 0.2), v2(5.4, 0.2), v2(3.4, h * 0.95), v2(3.25, h * 0.92) }, 0.09, plane, paint, nil, PAINT)
		else
			k:poly("RamOken", { v2(-2.2, 0), v2(5.4, 0.2), v2(3.4, h * 0.95), v2(2.1, h * 1.08), v2(0.9, h * 1.08), v2(0.0, h) }, 0.08, plane, paint, nil, PAINT)
		end
		-- Rovina bočnice má tloušťku podél -X světa, sklo proto vystupuje podle strany
		local out = plane * CFrame.new(0, 0, -s * 0.03)
		local sideGlassOpts = if crashCabin then { Trans = 0.65, Refl = 0.18, Shadow = false } else GLOSS
		local sideGlassCol = if crashCabin then Color3.fromRGB(165, 190, 205) else GLASS
		if not (crashCabin and s < 0) then
			k:poly("BocniSklo", { v2(-1.55, 0.14), v2(0.2, 0.17), v2(0.2, h * 0.93), v2(0.12, h * 0.93) }, 0.06, out, sideGlassCol, Enum.Material.Glass, sideGlassOpts)
		end
		k:poly("BocniSklo", { v2(0.42, 0.17), v2(2.55, 0.22), v2(2.55, h * 0.93), v2(0.42, h * 0.94) }, 0.06, out, sideGlassCol, Enum.Material.Glass, sideGlassOpts)
		k:poly("BocniSklo", { v2(2.72, 0.24), v2(4.45, 0.34), v2(3.3, h * 0.84), v2(2.72, h * 0.91) }, 0.06, out, sideGlassCol, Enum.Material.Glass, sideGlassOpts)
		k:poly("SloupekB", { v2(0.18, 0.12), v2(0.44, 0.12), v2(0.44, h * 0.95), v2(0.18, h * 0.95) }, 0.085, out, BLACK, nil, FLAT)
		-- Zrcátko s blinkrem
		k:tube("ZrcatkoRameno", Vector3.new(s * (HALF - 0.15), 2.98, -1.45), Vector3.new(s * (HALF + 0.2), 3.1, -1.5), 0.12, BLACK, nil, FLAT)
		k:ell(if s < 0 then "CarMirrorL" else "CarMirrorR", Vector3.new(0.62, 0.42, 0.36), CFrame.new(s * (HALF + 0.32), 3.18, -1.5), paint, nil, PAINT)
		k:block("ZrcatkoSklo", Vector3.new(0.42, 0.28, 0.03), CFrame.new(s * (HALF + 0.32), 3.18, -1.33), Color3.fromRGB(170, 185, 195), Enum.Material.Glass, { Refl = 0.45, Shadow = false })
	end

	-- Záď: víko kufru, světla do tvaru C, nárazník, značka, výfuk
	k:block("VikoKufru", Vector3.new(4.5, 0.12, 0.75), CFrame.new(0, 3.12, 5.72) * CFrame.Angles(math.rad(4), 0, 0), paint, nil, PAINT)
	k:block("ZadniCelo", Vector3.new(4.6, 1.5, 0.3), CFrame.new(0, 2.35, 5.95), paint, nil, PAINT)
	k:plan("RearBumper", HALF * 2 + 0.02, 0.8, 1.4, 0.5, CFrame.new(0, 1.15, 5.8), paint, nil, PAINT)
	k:plan("DifuzorZadni", HALF * 2 - 0.1, 0.24, 1.36, 0.5, CFrame.new(0, 0.74, 5.84), BLACK, nil, FLAT)
	for _, s in ipairs({ -1, 1 }) do
		k:block(if s < 0 then "TaillightL" else "TaillightR", Vector3.new(1.15, 0.46, 0.12), CFrame.new(s * 1.86, 2.5, 6.08), LAMP_RED, nil, FLAT)
		k:block("ZadniSvetloBok", Vector3.new(0.12, 0.46, 0.7), CFrame.new(s * (HALF - 0.03), 2.5, 5.72), LAMP_RED, nil, FLAT)
		k:block("ZadniSvetloLinka", Vector3.new(0.9, 0.06, 0.04), CFrame.new(s * 1.86, 2.62, 6.16), Color3.fromRGB(255, 45, 40), Enum.Material.Neon, FLAT)
		k:block("ZadniBlinkr", Vector3.new(0.5, 0.1, 0.04), CFrame.new(s * 2.1, 2.36, 6.16), AMBER, nil, FLAT)
		k:block("OdrazkaZadni", Vector3.new(0.7, 0.1, 0.04), CFrame.new(s * 1.95, 1.0, 6.51), LAMP_RED, nil, FLAT)
	end
	VehicleParts.Plate(k, CFrame.new(0, 2.16, 6.12), plate, true)
	if driveType ~= "EV" then
		for _, s in ipairs({ -1, 1 }) do
			k:tube("Vyfuk", Vector3.new(s * 1.6, 0.72, 5.9), Vector3.new(s * 1.6, 0.72, 6.62), 0.24, CHROME, METAL, FLAT)
		end
	end
	local badge = k:block("OznaceniPohonu", Vector3.new(0.7, 0.2, 0.03), CFrame.new(1.5, 2.95, 6.11), paint, nil, FLAT)
	ModelKit.label(badge, Enum.NormalId.Back, if driveType == "EV" then "ELECTRIC" elseif driveType == "LPG" then "LPG" else "1.5 TSI", CHROME)

	-- Kola
	for _, axle in ipairs({ FRONT, REAR }) do
		for _, s in ipairs({ -1, 1 }) do
			VehicleParts.CarWheel(k, "CarWheel", 1.96, 0.66, CFrame.new(s * (HALF - 0.36), 0.98, axle.Z), s, RIM)
		end
	end

	return body, hood
end

return CarBuilder
