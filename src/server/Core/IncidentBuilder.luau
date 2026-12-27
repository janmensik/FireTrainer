--!strict
-- Havarovaný valník na vzdáleném konci silnice. Místní souřadnice: vpředu -Z, y = 0 na vozovce.
-- PrimaryPart "AccidentPoint" je střed, od kterého se měří odstup CAS a nebezpečná zóna.

local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))
local VehicleParts = require(script.Parent:WaitForChild("VehicleParts"))

local IncidentBuilder = {}

local PAINT = Color3.fromRGB(52, 88, 128)
local DARK = Color3.fromRGB(26, 27, 30)
local GLASS = Color3.fromRGB(30, 40, 48)
local ALU = Color3.fromRGB(176, 180, 186)
local WOOD = Color3.fromRGB(134, 104, 72)
local LAMP = Color3.fromRGB(246, 242, 226)
local RED = Color3.fromRGB(170, 26, 26)
local LIQUID = Color3.fromRGB(176, 188, 62)
local METAL = Enum.Material.Metal
local FLAT: ModelKit.Opts = { Shadow = false }
local SOLID: ModelKit.Opts = { Collide = true }

local function addPrompt(part: BasePart, action: string, object: string, hold: number)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = hold
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
end

-- Obydlený dům na závětrné straně; průčelí má místní osu +Z
local function buildHome(model: Model, base: CFrame)
	local k = ModelKit.new(model, base)
	local wall, roof = Color3.fromRGB(226, 214, 190), Color3.fromRGB(142, 66, 48)
	k:block("DumZdi", Vector3.new(24, 9, 18), CFrame.new(0, 4.5, 0), wall, nil, SOLID)
	k:block("DumSokl", Vector3.new(24.3, 1, 18.3), CFrame.new(0, 0.5, 0), Color3.fromRGB(120, 116, 110), Enum.Material.Concrete)
	for _, s in ipairs({ -1, 1 }) do
		k:block("DumStrecha", Vector3.new(26, 0.5, 12.6), CFrame.new(0, 12, s * 5.1) * CFrame.Angles(math.rad(s * 32), 0, 0), roof, Enum.Material.Slate)
		-- Štít pod střechou
		k:poly("DumStit", { Vector2.new(-9, 0), Vector2.new(9, 0), Vector2.new(0, 5.8) }, 0.4, CFrame.new(s * 11.8, 9, 0) * CFrame.Angles(0, math.rad(90), 0), wall)
		k:block("DumOknoRam", Vector3.new(4.4, 3.6, 0.2), CFrame.new(s * 7.2, 5, 9.05), Color3.fromRGB(240, 240, 236), nil, FLAT)
		k:block("DumOkno", Vector3.new(3.8, 3, 0.24), CFrame.new(s * 7.2, 5, 9.08), Color3.fromRGB(250, 222, 150), Enum.Material.Glass, FLAT)
	end
	k:block("DumSchod", Vector3.new(5, 0.4, 2.4), CFrame.new(0, 0.2, 10.2), Color3.fromRGB(150, 150, 152), Enum.Material.Concrete, SOLID)
	local door = k:block("HomeDoor", Vector3.new(3, 6.4, 0.3), CFrame.new(0, 3.6, 9.05), Color3.fromRGB(96, 62, 40), Enum.Material.Wood)
	addPrompt(door, "Varovat obyvatele", "Obydlený dům", 1.5)
end

-- Kanálová vpusť u obrubníku
local function buildDrain(model: Model, base: CFrame)
	local k = ModelKit.new(model, base)
	k:block("VpustRam", Vector3.new(1.9, 0.1, 1.5), CFrame.new(0, 0.22, 0), Color3.fromRGB(92, 95, 100), METAL, FLAT)
	local grate = k:block("Drain", Vector3.new(1.6, 0.1, 1.2), CFrame.new(0, 0.25, 0), Color3.fromRGB(16, 17, 19), METAL)
	for i = -3, 3 do
		k:block("VpustMriz", Vector3.new(0.08, 0.12, 1.2), CFrame.new(i * 0.22, 0.26, 0), Color3.fromRGB(110, 113, 118), METAL, FLAT)
	end
	addPrompt(grate, "Utěsnit vpusť", "Kanálová vpusť", 1.2)
end

-- Větrný rukáv: díly jsou v modelu Rukav, který IncidentService natáčí podle větru
local function buildWindsock(model: Model, base: CFrame)
	local k = ModelKit.new(model, base)
	local pole = k:post("WindPole", 11, 0.24, CFrame.new(0, 5.5, 0), Color3.fromRGB(236, 238, 240), METAL, SOLID)
	addPrompt(pole, "Zkontrolovat směr větru", "Větrný rukáv", 0.4)
	local sock = Instance.new("Model")
	sock.Name = "Rukav"
	local top = base * CFrame.new(0, 10.8, 0)
	local s = ModelKit.new(sock, top)
	local hub = s:block("Osa", Vector3.one * 0.3, CFrame.identity, DARK, METAL, FLAT)
	sock.PrimaryPart = hub
	for i = 0, 4 do
		s:cyl("RukavDil", 1.1, 1.5 - i * 0.2, CFrame.new(0, 0, -0.8 - i * 1.1) * CFrame.Angles(0, math.rad(90), 0), if i % 2 == 0 then RED else Color3.fromRGB(245, 245, 245), nil, FLAT)
	end
	sock.Parent = model
end

-- IBC kontejner (1000 l): paleta, bílá nádrž v pozinkované kleci, dole výpusť. Počátek je střed spodní plochy palety.
local function buildIbc(k: ModelKit.Kit, at: CFrame, level: number, lying: boolean): CFrame
	local cage = Color3.fromRGB(186, 191, 197)
	for _, x in ipairs({ -1.25, 0, 1.25 }) do
		k:block("IbcPaleta", Vector3.new(0.4, 0.4, 3.3), at * CFrame.new(x, 0.2, 0), DARK, nil, SOLID)
	end
	k:block("IbcPaletaDeska", Vector3.new(2.9, 0.12, 3.4), at * CFrame.new(0, 0.46, 0), cage, METAL)
	k:block("IbcNadrz", Vector3.new(2.65, 2.7, 3.15), at * CFrame.new(0, 1.9, 0), Color3.fromRGB(236, 238, 232), nil, { Trans = 0.35, Collide = true })
	-- U ležícího kontejneru míří dolů jeho strana -X
	local size = if lying then Vector3.new(2.5 * level, 2.5, 3.0) else Vector3.new(2.5, 2.5 * level, 3.0)
	local middle = if lying then Vector3.new(-1.25 * (1 - level), 1.9, 0) else Vector3.new(0, 0.62 + 1.25 * level, 0)
	k:block("IbcObsah", size, at * CFrame.new(middle), LIQUID, nil, { Trans = 0.15, Shadow = false })
	k:cyl("IbcVicko", 0.18, 0.8, at * CFrame.new(0, 3.33, 0) * CFrame.Angles(0, 0, math.rad(90)), RED)
	for _, y in ipairs({ 0.7, 1.35, 2.0, 2.65, 3.25 }) do
		for _, s in ipairs({ -1, 1 }) do
			k:block("IbcKlec", Vector3.new(2.9, 0.09, 0.09), at * CFrame.new(0, y, s * 1.65), cage, METAL, FLAT)
			k:block("IbcKlec", Vector3.new(0.09, 0.09, 3.4), at * CFrame.new(s * 1.42, y, 0), cage, METAL, FLAT)
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		for i = -2, 2 do
			k:block("IbcKlec", Vector3.new(0.09, 2.7, 0.09), at * CFrame.new(i * 0.71, 1.95, s * 1.65), cage, METAL, FLAT)
			k:block("IbcKlec", Vector3.new(0.09, 2.7, 0.09), at * CFrame.new(s * 1.42, 1.95, i * 0.82), cage, METAL, FLAT)
		end
	end
	k:block("IbcStitek", Vector3.new(0.9, 0.7, 0.05), at * CFrame.new(0.5, 2.1, -1.72), Color3.fromRGB(240, 241, 242), nil, FLAT)
	local valve = at * CFrame.new(0, 0.8, -1.75)
	k:cyl("IbcVypust", 0.6, 0.4, valve * CFrame.Angles(0, math.rad(90), 0), DARK)
	k:block("IbcPaka", Vector3.new(0.7, 0.1, 0.14), valve * CFrame.new(0.2, 0.28, 0), RED, nil, FLAT)
	return valve * CFrame.new(0, 0, -0.3)
end

-- Kontejner spadlý z valníku leží na boku a vytéká z něj látka směrem ke kanálové vpusti
local function buildSpill(model: Model, truck: CFrame, site: Vector3)
	local k = ModelKit.new(model)
	buildIbc(k, truck * CFrame.new(1.4, 3.0, 5.2), 0.9, false)
	local ground = 0.2
	-- Výpusť míří ke vpusti
	local fallen = CFrame.new(site.X - 1.5, ground + 1.47, site.Z + 16.5) * CFrame.Angles(0, math.rad(-78), 0) * CFrame.Angles(0, 0, math.rad(90))
	local mouth = buildIbc(k, fallen, 0.55, true).Position
	local stream = k:tube("Vytok", mouth, Vector3.new(mouth.X + 0.5, ground + 0.02, mouth.Z), 0.22, LIQUID, nil, { Trans = 0.2, Shadow = false })
	stream.CanQuery = true
	addPrompt(stream, "Provizorně utěsnit únik (těsnicí klín)", "Únik z IBC kontejneru", 1.5)
	-- Louže z překrývajících se kruhů se pomalu rozlévá
	local puddleFolder = Instance.new("Folder")
	puddleFolder.Name = "Louze"
	puddleFolder.Parent = model
	for i, spot in ipairs({ { 0.6, 0, 3.6 }, { 2.6, -0.7, 3.2 }, { 4.4, -1.4, 2.6 }, { 2.0, 1.2, 2.2 }, { -0.8, 1.0, 2.0 }, { 5.8, -2.0, 1.6 } }) do
		local dia = spot[3]
		local puddle = k:post("Louze", 0.03, dia * 0.5, CFrame.new(mouth.X + spot[1], ground + 0.02 + i * 0.002, mouth.Z + spot[2]), LIQUID, nil, { Trans = 0.12, Refl = 0.12, Shadow = false })
		puddle.Parent = puddleFolder
		TweenService:Create(puddle, TweenInfo.new(150, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.03, dia, dia) }):Play()
	end
end

type AddVictim = (CFrame, Instance, any) -> Part

function IncidentBuilder.Build(container: Instance, base: CFrame, addVictim: AddVictim): Model
	local model = Instance.new("Model")
	model.Name = "ScenarioIncident"
	for _, name in ipairs({ "CasDistance", "RoadClosed", "ZonePercent", "AroundCount" }) do
		model:SetAttribute(name, 0)
	end

	local point = Instance.new("Part")
	point.Name = "AccidentPoint"
	point.Size = Vector3.one
	point.CFrame = base * CFrame.new(0, 0.5, 0)
	point.Transparency = 1
	point.Anchored = true
	point.CanCollide = false
	point.CanQuery = false
	point.Parent = model
	model.PrimaryPart = point

	local k = ModelKit.new(model, base)
	-- Rám a kabina
	for _, x in ipairs({ -1.2, 1.2 }) do
		k:block("Ram", Vector3.new(0.4, 0.7, 19), CFrame.new(x, 2.1, 0), DARK, METAL)
	end
	k:block("Kabina", Vector3.new(6.4, 3.0, 4.6), CFrame.new(0, 3.6, -7.6), PAINT, nil, SOLID)
	k:block("KabinaHorni", Vector3.new(6.2, 2.4, 4.0), CFrame.new(0, 6.2, -7.3), PAINT, nil, SOLID)
	k:block("CelniSklo", Vector3.new(5.6, 1.8, 0.12), CFrame.new(0, 6.2, -9.34), GLASS, Enum.Material.Glass, FLAT)
	for _, s in ipairs({ -1, 1 }) do
		k:block("BocniSklo", Vector3.new(0.12, 1.6, 2.2), CFrame.new(s * 3.12, 6.2, -7.8), GLASS, Enum.Material.Glass, FLAT)
		k:block("Klika", Vector3.new(0.1, 0.14, 0.6), CFrame.new(s * 3.24, 4.4, -6.4), DARK, nil, FLAT)
		k:block("Svetlomet", Vector3.new(1.0, 0.6, 0.12), CFrame.new(s * 2.4, 2.9, -9.94), LAMP, nil, FLAT)
		k:block("KoncoveSvetlo", Vector3.new(0.8, 0.4, 0.12), CFrame.new(s * 2.7, 2.3, 9.86), RED, nil, FLAT)
		k:block("Zrcatko", Vector3.new(0.5, 1.2, 0.2), CFrame.new(s * 3.6, 6.2, -9.0), DARK, nil, FLAT)
		VehicleParts.TruckWheel(k, "KoloPredni", 2.8, 0.9, CFrame.new(s * 2.7, 1.4, -7.4), s, false)
		VehicleParts.TruckWheel(k, "KoloZadni", 2.8, 1.5, CFrame.new(s * 2.4, 1.4, 5.6), s, true)
	end
	k:block("Maska", Vector3.new(4.0, 1.4, 0.12), CFrame.new(0, 3.9, -9.94), DARK, nil, FLAT)
	-- Nárazník zkroucený nárazem
	k:block("Naraznik", Vector3.new(6.6, 0.9, 0.5), CFrame.new(0.2, 1.7, -10.1) * CFrame.Angles(0, math.rad(6), math.rad(5)), DARK, nil, SOLID)
	VehicleParts.Plate(k, CFrame.new(0, 2.2, 9.9), "4K2 7318", true)

	-- Oranžová výstražná tabulka ADR (Kemler 80 / UN 1789 — žíravá kapalina) čitelná dalekohledem zpoza zóny
	local adr = k:block("AdrPlate", Vector3.new(2.0, 1.5, 0.08), CFrame.new(2.0, 4.1, 9.88), Color3.fromRGB(245, 130, 18), nil, FLAT)
	for _, face in ipairs({ Enum.NormalId.Back, Enum.NormalId.Front }) do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 60
		sg.Parent = adr
		local top = Instance.new("TextLabel")
		top.Size = UDim2.new(1, 0, 0.5, -2)
		top.BackgroundTransparency = 1
		top.Font = Enum.Font.SourceSansBold
		top.TextScaled = true
		top.TextColor3 = Color3.new(0, 0, 0)
		top.Text = "80"
		top.Parent = sg
		local line = Instance.new("Frame")
		line.Position = UDim2.new(0, 0, 0.5, -2)
		line.Size = UDim2.new(1, 0, 0, 4)
		line.BackgroundColor3 = Color3.new(0, 0, 0)
		line.BorderSizePixel = 0
		line.Parent = sg
		local bot = Instance.new("TextLabel")
		bot.Position = UDim2.new(0, 0, 0.5, 2)
		bot.Size = UDim2.new(1, 0, 0.5, -2)
		bot.BackgroundTransparency = 1
		bot.Font = Enum.Font.SourceSansBold
		bot.TextScaled = true
		bot.TextColor3 = Color3.new(0, 0, 0)
		bot.Text = "1789"
		bot.Parent = sg
	end

	-- Bezpečnostní značka třídy 8 (žíravé látky): vzpřímený kosočtverec (nahoře bílá s grafikou, dole černá s číslicí 8)
	local dcx, dcy, dcz = -0.3, 4.1, 9.88
	local function dpts(r: number): { Vector2 }
		return { Vector2.new(0, r), Vector2.new(r, 0), Vector2.new(0, -r), Vector2.new(-r, 0) }
	end
	k:poly("AdrDiamondBg", dpts(1.06), 0.04, CFrame.new(dcx, dcy, dcz), Color3.new(1, 1, 1), nil, FLAT)
	k:poly("AdrDiamondBorder", dpts(0.98), 0.04, CFrame.new(dcx, dcy, dcz + 0.01), Color3.new(0, 0, 0), nil, FLAT)
	k:poly("AdrDiamondTop", { Vector2.new(0, 0.90), Vector2.new(0.90, 0), Vector2.new(-0.90, 0) }, 0.04, CFrame.new(dcx, dcy, dcz + 0.02), Color3.new(1, 1, 1), nil, FLAT)
	k:poly("AdrDiamondBottom", { Vector2.new(0.90, 0), Vector2.new(0, -0.90), Vector2.new(-0.90, 0) }, 0.04, CFrame.new(dcx, dcy, dcz + 0.02), Color3.new(0, 0, 0), nil, FLAT)

	-- Průhledná čelní plocha bez rotace pro ostrý symbol a číslici 8
	local diamond = k:block("AdrDiamond", Vector3.new(2.0, 2.0, 0.04), CFrame.new(dcx, dcy, dcz + 0.05), Color3.new(1, 1, 1), nil, { Trans = 1, Shadow = false })
	local dsg = Instance.new("SurfaceGui")
	dsg.Face = Enum.NormalId.Back
	dsg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	dsg.PixelsPerStud = 80
	dsg.Parent = diamond

	-- Číslice 8 uprostřed dolního černého trojúhelníku
	local dnum = Instance.new("TextLabel")
	dnum.AnchorPoint = Vector2.new(0.5, 0)
	dnum.Position = UDim2.fromScale(0.5, 0.58)
	dnum.Size = UDim2.fromScale(0.28, 0.26)
	dnum.BackgroundTransparency = 1
	dnum.Font = Enum.Font.SourceSansBold
	dnum.TextScaled = true
	dnum.TextColor3 = Color3.new(1, 1, 1)
	dnum.Text = "8"
	dnum.Parent = dsg

	-- Symbol zkumavek kapajících na kovový povrch a ruku v horním bílém trojúhelníku
	for _, spec in ipairs({
		{ 0.34, 0.25, 0.14, 0.045, -14 }, -- zkumavka vlevo
		{ 0.52, 0.25, 0.14, 0.045, 14 }, -- zkumavka vpravo
		{ 0.37, 0.32, 0.022, 0.05, 0 }, -- kapka vlevo
		{ 0.61, 0.32, 0.022, 0.05, 0 }, -- kapka vpravo
		{ 0.27, 0.42, 0.18, 0.04, 0 }, -- kovový povrch
		{ 0.54, 0.40, 0.18, 0.035, 0 }, -- hřbet ruky
		{ 0.56, 0.435, 0.13, 0.022, 0 }, -- prsty
	}) do
		local f = Instance.new("Frame")
		f.Position = UDim2.fromScale(spec[1], spec[2])
		f.Size = UDim2.fromScale(spec[3], spec[4])
		f.Rotation = spec[5]
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BorderSizePixel = 0
		f.Parent = dsg
	end

	-- Valník s dřevěnou podlahou a hliníkovými bočnicemi, zadní čelo je spadlé
	k:block("Podlaha", Vector3.new(6.8, 0.4, 14.4), CFrame.new(0, 2.8, 2.6), WOOD, Enum.Material.WoodPlanks, SOLID)
	for _, s in ipairs({ -1, 1 }) do
		k:block("Bocnice", Vector3.new(0.16, 1.5, 14.4), CFrame.new(s * 3.34, 3.75, 2.6), ALU, METAL, SOLID)
		for z = -4.4, 9.6, 3.5 do
			k:block("Sloupek", Vector3.new(0.26, 1.6, 0.22), CFrame.new(s * 3.36, 3.75, z), DARK, METAL, FLAT)
		end
	end
	k:block("PredniCelo", Vector3.new(6.8, 2.2, 0.16), CFrame.new(0, 4.1, -4.5), ALU, METAL, SOLID)
	k:block("ZadniCelo", Vector3.new(6.8, 1.5, 0.16), CFrame.new(0, 2.1, 10.0) * CFrame.Angles(math.rad(12), 0, 0), ALU, METAL)

	-- Skříňka akumulátoru na rámu, přístupná zleva
	local battery = k:block("Battery", Vector3.new(0.9, 1.1, 2), CFrame.new(-2.2, 1.9, -3.4), Color3.fromRGB(58, 61, 67), METAL, SOLID)
	k:block("BatteryLabel", Vector3.new(0.06, 0.5, 0.5), CFrame.new(-2.67, 2, -3.4), Color3.fromRGB(240, 205, 30), nil, FLAT)
	addPrompt(battery, "Odpojit akumulátor", "Akumulátor vozidla", 1.0)

	-- Místa pro zakládací klíny u všech 4 kol (BŘ ML D.1 / L.1)
	for i, offset in ipairs({
		Vector3.new(-3.5, 0.5, -7.4),
		Vector3.new(3.5, 0.5, -7.4),
		Vector3.new(-3.5, 0.5, 5.6),
		Vector3.new(3.5, 0.5, 5.6),
	}) do
		local chock = k:block("VehicleChockSpot_" .. i, Vector3.new(1.2, 1.0, 2.2), CFrame.new(offset), Color3.fromRGB(240, 195, 25), nil, { Trans = 1, Shadow = false })
		chock:AddTag("VehicleChockSpot")
		local cp = Instance.new("ProximityPrompt")
		cp.ActionText = "Založit zakládací klíny"
		cp.ObjectText = "Zajištění vozidla (ML D.1)"
		cp.KeyboardKeyCode = Enum.KeyCode.U
		cp.HoldDuration = 0.6
		cp.MaxActivationDistance = 7
		cp.RequiresLineOfSight = false
		cp.Parent = chock
	end

	-- Řidič leží asi 4 m před vozem
	local site = base.Position
	local victim = addVictim(CFrame.new(site.X - 9.5, 0.7, site.Z - 21) * CFrame.Angles(0, math.rad(35), 0), model, "Man")
	victim:SetAttribute("DangerCenter", site)
	victim:SetAttribute("DangerRadius", Config.Incident.ZONE_RADIUS * Config.STUDS_PER_METER)

	buildSpill(model, base, site)
	buildDrain(model, CFrame.new(12.9, 0, site.Z + 14))
	buildHome(model, CFrame.lookAt(Vector3.new(46, 0, site.Z - 55), Vector3.new(60, 0, site.Z - 55)))
	buildWindsock(model, CFrame.new(-18, 0, site.Z + 62))

	model.Parent = container
	return model
end

return IncidentBuilder
