--!strict
-- Ruční nářadí podle skutečných předloh: páčidlo Halligan, kombinovaná proudnice C52 s pistolovou rukojetí,
-- smotaná hadice, práškový a CO2 hasicí přístroj.
-- Osa nástroje je Z dílu Handle, pracovní konec míří k -Z.

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))
local DistributorBuilder = require(script.Parent:WaitForChild("DistributorBuilder"))

local HandToolBuilder = {}

local FORGED = Color3.fromRGB(128, 132, 138)
local EDGE = Color3.fromRGB(205, 209, 214)
local BLACK = Color3.fromRGB(24, 25, 28)
local RUBBER = Color3.fromRGB(32, 33, 36)
local ANODISED = Color3.fromRGB(58, 62, 69)
local ALU = Color3.fromRGB(196, 200, 205)
local RED = Color3.fromRGB(200, 34, 30)
local YELLOW = Color3.fromRGB(212, 236, 50)
local METAL = Enum.Material.Metal
local SMOOTH = Enum.Material.SmoothPlastic
local FLAT: ModelKit.Opts = { Shadow = false }

-- Hasicí přístroje se kreslí v rozměrech 6kg předlohy a celé zvětší, protože postava má mohutnější
-- ruce a trup než člověk a přístroj ve skutečné velikosti vedle ní vypadá malý
local BOTTLE_SCALE = 1.3

-- Kde nástroj drží ruka
HandToolBuilder.Grips = {
	Halligan = CFrame.new(0, 0, 0.3) * CFrame.Angles(math.rad(-38), 0, 0),
	Proudnice = CFrame.new(0, -0.48, 0.42),
	-- Kotouč visí z ruky za horní okraj
	HadiceB = CFrame.new(0, 0.62, 0),
	HadiceC = CFrame.new(0, 0.53, 0),
	-- Hasicí přístroj visí z ruky za madlo na ventilu
	HasiciPrasek = CFrame.new(0, 0.68 * BOTTLE_SCALE, 0.2 * BOTTLE_SCALE),
	HasiciCO2 = CFrame.new(0, 0.8 * BOTTLE_SCALE, 0.2 * BOTTLE_SCALE),
	Klin = CFrame.new(0, 0.24, 0.25) * CFrame.Angles(0, math.rad(15), 0),
	TesniciKlin = CFrame.new(0, 0.1, 0.15) * CFrame.Angles(0, math.rad(90), 0),
	Termokamera = CFrame.new(0, -0.32, 0.12),
	DetektorPlynu = CFrame.new(0, -0.08, 0.08),
	Dalekohled = CFrame.new(0, 0.0, 0.18),
	Sorbent = CFrame.new(0, 0.2, 0.25),
	Smetak = CFrame.new(0, 0.35, 0.1) * CFrame.Angles(math.rad(-15), 0, 0),
} :: { [string]: CFrame }

local function axial(k: ModelKit.Kit, name: string, z0: number, z1: number, dia: number, color: Color3, material: Enum.Material?, opts: ModelKit.Opts?)
	return k:cyl(name, z1 - z0, dia, CFrame.new(0, 0, (z0 + z1) / 2) * CFrame.Angles(0, math.rad(90), 0), color, material or METAL, opts)
end

local v2 = Vector2.new

function HandToolBuilder.Halligan(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	-- Kovaná tyč s pogumovanými úchopy a reflexním pruhem
	axial(k, "Tyc", -1.1, 0.95, 0.13, FORGED)
	for _, g in ipairs({ { -0.62, -0.12 }, { 0.12, 0.62 } }) do
		axial(k, "Uchop", g[1], g[2], 0.165, RUBBER, Enum.Material.Rubber)
		for i = 0, 5 do
			local z = g[1] + 0.05 + i * 0.08
			axial(k, "UchopRyha", z - 0.014, z + 0.014, 0.185, BLACK, Enum.Material.Rubber, FLAT)
		end
	end
	axial(k, "Reflex", -0.06, 0.06, 0.15, YELLOW, SMOOTH, FLAT)

	-- Hlava: kovaný blok, plochá lopatka (adze) nahoru a zahnutý trn (pike) do strany
	k:block("Hlava", Vector3.new(0.23, 0.25, 0.3), CFrame.new(0, 0, -1.2), FORGED, METAL)
	axial(k, "HlavaKrk", -1.08, -0.94, 0.2, FORGED)
	axial(k, "HlavaUder", -1.39, -1.34, 0.2, EDGE, METAL, FLAT)
	local neck = CFrame.new(0, 0.1, -1.2) * CFrame.Angles(math.rad(6), 0, 0)
	k:poly("Lopatka", { v2(-0.11, 0), v2(0.11, 0), v2(0.2, 0.26), v2(-0.2, 0.26) }, 0.13, neck, FORGED, METAL)
	local blade = neck * CFrame.new(0, 0.25, 0) * CFrame.Angles(math.rad(12), 0, 0)
	k:poly("Lopatka", { v2(-0.2, 0), v2(0.2, 0), v2(0.25, 0.26), v2(-0.25, 0.26) }, 0.085, blade, FORGED, METAL)
	k:poly("LopatkaOstri", { v2(-0.25, 0), v2(0.25, 0), v2(0.26, 0.09), v2(-0.26, 0.09) }, 0.045, blade * CFrame.new(0, 0.255, 0) * CFrame.Angles(math.rad(6), 0, 0), EDGE, METAL, FLAT)
	local spike = { Vector3.new(0.08, 0, -1.21), Vector3.new(0.3, 0, -1.22), Vector3.new(0.48, 0, -1.19), Vector3.new(0.64, 0, -1.12), Vector3.new(0.78, 0, -1.01) }
	local dias = { 0.21, 0.17, 0.125, 0.075 }
	for i, dia in ipairs(dias) do
		k:tube("Trn", spike[i], spike[i + 1], dia, if i == 4 then EDGE else FORGED, METAL)
		if i > 1 then
			k:ell("Trn", Vector3.one * (dias[i - 1] + dia) / 2, CFrame.new(spike[i]), FORGED, METAL, FLAT)
		end
	end
	k:ell("TrnSpicka", Vector3.new(0.12, 0.05, 0.05), CFrame.lookAt(spike[5], spike[4]) * CFrame.Angles(0, math.rad(90), 0), EDGE, METAL, FLAT)

	-- Vidlice: dva mírně prohnuté hroty se zářezem ve tvaru V
	local lay = CFrame.Angles(math.rad(90), 0, 0)
	k:poly("VidliceKrk", { v2(-0.08, 0.84), v2(0.08, 0.84), v2(0.17, 1.02), v2(-0.17, 1.02) }, 0.15, lay, FORGED, METAL)
	for _, s in ipairs({ -1, 1 }) do
		k:poly("Vidlice", { v2(s * 0.01, 1.0), v2(s * 0.17, 1.0), v2(s * 0.185, 1.28), v2(s * 0.065, 1.28) }, 0.115, lay, FORGED, METAL)
		local tip = CFrame.new(0, 0, 1.27) * CFrame.Angles(math.rad(10), 0, 0) * lay
		k:poly("Vidlice", { v2(s * 0.063, 0), v2(s * 0.185, 0), v2(s * 0.18, 0.24), v2(s * 0.095, 0.24) }, 0.075, tip, FORGED, METAL)
		k:poly("VidliceOstri", { v2(s * 0.095, 0.235), v2(s * 0.18, 0.235), v2(s * 0.17, 0.33), v2(s * 0.12, 0.33) }, 0.035, tip, EDGE, METAL, FLAT)
	end
end

-- Plochá hadice smotaná dvojitě do kotouče: osa X, obě půlspojky na obvodu vedle sebe, stažená řemínkem.
-- Handle je vnější závit, jeho velikost určuje šířku a průměr kotouče
function HandToolBuilder.HadiceVKotouci(handle: BasePart, coupling: number)
	local k = ModelKit.new(handle, nil, handle)
	local width, dia = handle.Size.X, handle.Size.Y
	local cloth = handle.Color
	local gap = cloth:Lerp(BLACK, 0.68)
	local fabric = Enum.Material.Fabric
	if handle:IsA("Part") then
		handle.Shape = Enum.PartType.Cylinder
	end
	handle.Material = fabric

	-- Závity: světlá hrana hadice a tmavá mezera, směrem ke středu o vlásek silnější, aby se neprekrývaly
	local turns = 6
	local pitch = (dia - 0.22) / 2 / turns
	local thick = width
	for i = 1, turns do
		local outer = dia - 2 * pitch * i
		thick += 0.01
		k:cyl("ZavitMezera", thick, outer + 0.045, CFrame.identity, gap, fabric, FLAT)
		if i < turns then
			thick += 0.01
			k:cyl("Zavit", thick, outer, CFrame.identity, if i % 2 == 0 then cloth else cloth:Lerp(BLACK, 0.1), fabric, FLAT)
		end
	end
	-- Přehyb hadice uprostřed kotouče
	k:block("Prehyb", Vector3.new(thick + 0.01, 0.05, 0.17), CFrame.Angles(math.rad(35), 0, 0), cloth, fabric, FLAT)

	-- Dva volné konce s půlspojkami Storz na přední straně kotouče
	for _, angle in ipairs({ 8, -48 }) do
		local out = CFrame.Angles(math.rad(angle), 0, 0) * CFrame.new(0, 0, -dia / 2)
		k:block("KonecHadice", Vector3.new(width * 0.94, 0.34, 0.07), out * CFrame.new(0, -0.06, -0.02), cloth, fabric)
		local mouth = out * CFrame.new(0, -0.38, -coupling * 0.45) * CFrame.Angles(math.rad(-90), 0, 0)
		-- Vázání hadice na hrdle půlspojky
		k:cyl("Vazani", 0.16, coupling * 1.04, mouth * CFrame.new(0, 0, 0.2) * CFrame.Angles(0, math.rad(90), 0), BLACK, SMOOTH, FLAT)
		DistributorBuilder.Storz(k, mouth, coupling, ALU)
	end

	-- Stahovací řemínek přes kotouč
	local strap = CFrame.Angles(math.rad(120), 0, 0)
	for _, s in ipairs({ -1, 1 }) do
		k:block("Reminek", Vector3.new(0.02, 0.1, dia / 2), strap * CFrame.new(s * (thick / 2 + 0.01), 0, -dia / 4), BLACK, fabric, FLAT)
	end
	k:block("Reminek", Vector3.new(thick + 0.04, 0.1, 0.03), strap * CFrame.new(0, 0, -dia / 2 - 0.005), BLACK, fabric, FLAT)
end

-- Třmen uzávěru: dopředu = zavřeno, dozadu k hasiči = otevřeno
local function bail(k: ModelKit.Kit, open: boolean)
	local pivot = CFrame.new(0, 0, 0.24) * CFrame.Angles(math.rad(if open then 48 else -42), 0, 0)
	for _, s in ipairs({ -1, 1 }) do
		k:block("TrmenRameno", Vector3.new(0.055, 0.5, 0.13), pivot * CFrame.new(s * 0.305, 0.24, 0), BLACK, SMOOTH, FLAT)
		k:cyl("TrmenCep", 0.07, 0.24, pivot * CFrame.new(s * 0.31, 0, 0), BLACK, SMOOTH, FLAT)
		k:cyl("TrmenSroub", 0.08, 0.1, pivot * CFrame.new(s * 0.315, 0, 0), ALU, METAL, FLAT)
		k:ell("TrmenRoh", Vector3.new(0.12, 0.15, 0.15), pivot * CFrame.new(s * 0.29, 0.49, 0), BLACK, SMOOTH, FLAT)
	end
	k:cyl("TrmenMadlo", 0.6, 0.15, pivot * CFrame.new(0, 0.5, 0), BLACK, Enum.Material.Rubber)
	k:cyl("TrmenPruh", 0.2, 0.16, pivot * CFrame.new(0, 0.5, 0), RED, SMOOTH, FLAT)
end

function HandToolBuilder.SetBail(handle: BasePart, open: boolean)
	local model = handle:FindFirstChild("Trmen")
	if not model then
		model = Instance.new("Model")
		model.Name = "Trmen"
		model.Parent = handle
	end
	model:ClearAllChildren()
	bail(ModelKit.new(model, nil, handle), open)
end

function HandToolBuilder.Proudnice(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	-- Otočná spojka Storz C52 a kulový uzávěr
	DistributorBuilder.Storz(k, CFrame.new(0, 0, 0.92) * CFrame.Angles(0, math.pi, 0), 0.38, ALU)
	axial(k, "Otoc", 0.64, 0.84, 0.36, BLACK, SMOOTH)
	for i = 0, 2 do
		axial(k, "OtocZebro", 0.665 + i * 0.06, 0.69 + i * 0.06, 0.4, RUBBER, Enum.Material.Rubber, FLAT)
	end
	axial(k, "Teleso", 0.02, 0.66, 0.42, ANODISED)
	k:ell("Uzaver", Vector3.new(0.56, 0.54, 0.6), CFrame.new(0, 0, 0.24), ANODISED, METAL)
	axial(k, "TelesoKrouzek", 0.52, 0.57, 0.46, ALU, METAL, FLAT)

	-- Volič průtoku s vroubky a stupnicí
	axial(k, "VolicPrutoku", -0.2, 0.04, 0.5, ALU)
	for i = 0, 11 do
		k:block("VolicVroubek", Vector3.new(0.055, 0.035, 0.2), CFrame.Angles(0, 0, math.rad(i * 30 + 15)) * CFrame.new(0, 0.255, -0.08), ANODISED, METAL, FLAT)
	end
	for _, side in ipairs({ -90, 90 }) do
		local plate = k:block("Stupnice", Vector3.new(0.34, 0.02, 0.15), CFrame.Angles(0, 0, math.rad(side)) * CFrame.new(0, 0.27, -0.08) * CFrame.Angles(0, math.rad(90), 0), BLACK, SMOOTH, FLAT)
		plate.Size = Vector3.new(0.2, 0.02, 0.3)
		ModelKit.label(plate, Enum.NormalId.Top, "50·100·150\n200·250", Color3.new(1, 1, 1))
	end
	axial(k, "PruhC", -0.28, -0.2, 0.47, RED, SMOOTH, FLAT)

	-- Hlavice pro změnu tvaru proudu: pryžový nárazník s podélnými žebry a zuby
	axial(k, "Hlavice", -0.5, -0.28, 0.5, RUBBER, Enum.Material.Rubber)
	axial(k, "Hlavice", -0.92, -0.48, 0.58, RUBBER, Enum.Material.Rubber)
	for i = 0, 13 do
		local turn = CFrame.Angles(0, 0, math.rad(i * 360 / 14))
		k:block("HlaviceZebro", Vector3.new(0.065, 0.05, 0.36), turn * CFrame.new(0, 0.295, -0.68), BLACK, SMOOTH, FLAT)
		k:block("HlaviceZub", Vector3.new(0.07, 0.075, 0.09), turn * CFrame.new(0, 0.235, -0.95), BLACK, SMOOTH, FLAT)
	end
	axial(k, "Usti", -0.935, -0.9, 0.42, Color3.fromRGB(10, 10, 11), SMOOTH, FLAT)
	axial(k, "Talirek", -0.975, -0.93, 0.24, ALU, METAL, FLAT)
	axial(k, "TalirekSroub", -0.99, -0.97, 0.08, ANODISED, METAL, FLAT)

	-- Pistolová rukojeť s prolisy pro prsty
	local grip = CFrame.new(0, -0.22, 0.36) * CFrame.Angles(math.rad(-14), 0, 0)
	k:block("Rukojet", Vector3.new(0.2, 0.2, 0.36), CFrame.new(0, -0.22, 0.33), BLACK, SMOOTH)
	k:block("Rukojet", Vector3.new(0.2, 0.56, 0.2), grip * CFrame.new(0, -0.3, 0), BLACK, SMOOTH)
	for _, z in ipairs({ -0.1, 0.1 }) do
		k:post("Rukojet", 0.56, 0.2, grip * CFrame.new(0, -0.3, z), BLACK, SMOOTH)
	end
	for i = 0, 2 do
		k:ell("RukojetPrst", Vector3.new(0.21, 0.17, 0.14), grip * CFrame.new(0, -0.16 - i * 0.15, -0.16), RUBBER, Enum.Material.Rubber, FLAT)
	end
	k:block("RukojetPata", Vector3.new(0.22, 0.06, 0.42), grip * CFrame.new(0, -0.59, 0), RED, SMOOTH, FLAT)

	HandToolBuilder.SetBail(handle, false)
end

-- Přenosný hasicí přístroj na výšku: láhev, ventil s madlem a pákou, hadice s hubicí mířící dopředu (-Z).
-- Práškový 6 kg má manometr, podstavec a tenkou hadici, CO2 5 kg štíhlou láhev a širokou sněhovou hubici.
-- Úchyt Usti je místo, odkud vychází hasivo
function HandToolBuilder.HasiciPristroj(handle: BasePart, co2: boolean)
	local k = ModelKit.new(handle, nil, handle)
	local dia, height = handle.Size.X / BOTTLE_SCALE, handle.Size.Y / BOTTLE_SCALE
	local bottom = -height / 2
	local neck = height / 2 - 0.3 -- horní hrana láhve
	local red = handle.Color
	local white = Color3.fromRGB(240, 240, 236)
	local up = CFrame.new

	-- Láhev s vyklenutým vrchem; práškový přístroj stojí v pryžovém podstavci
	local body = neck - dia * 0.3
	k:post("Lahev", body - bottom - 0.04, dia, up(0, (body + bottom + 0.04) / 2, 0), red, SMOOTH)
	k:ell("LahevKlenba", Vector3.new(dia, dia * 0.8, dia), up(0, body, 0), red, SMOOTH)
	k:post("Podstavec", if co2 then 0.06 else 0.14, dia + 0.035, up(0, bottom + (if co2 then 0.03 else 0.07), 0), BLACK, SMOOTH)
	-- Štítek s návodem na straně od hasiče i z boku
	local labelH = if co2 then 0.62 else 0.6
	local labelY = body - labelH / 2 - 0.12
	k:post("Stitek", labelH, dia + 0.012, up(0, labelY, 0), white, SMOOTH, FLAT)
	k:post("StitekPruh", 0.05, dia + 0.018, up(0, labelY - labelH / 2 + 0.04, 0), red, SMOOTH, FLAT)
	for _, turn in ipairs({ 90, -90, 180 }) do
		local plate = k:block("StitekText", Vector3.new(dia * 0.5, labelH * 0.62, 0.012), CFrame.Angles(0, math.rad(turn), 0) * up(0, labelY + 0.05, -(dia / 2 + 0.008)), white, SMOOTH, FLAT)
		ModelKit.label(plate, Enum.NormalId.Front, if co2 then "SNĚHOVÝ\nCO2\n5 kg" else "PRÁŠKOVÝ\nABC\n6 kg", Color3.fromRGB(170, 18, 18))
	end

	-- Ventil, pevné madlo a spouštěcí páka nad ním, pojistka s kroužkem
	k:post("Hrdlo", 0.14, 0.15, up(0, neck + 0.02, 0), ALU, METAL)
	k:block("Ventil", Vector3.new(0.13, 0.13, 0.24), up(0, neck + 0.12, 0), ALU, METAL)
	k:block("Madlo", Vector3.new(0.1, 0.045, 0.46), up(0, neck + 0.17, 0.2) * CFrame.Angles(math.rad(4), 0, 0), BLACK, METAL)
	k:block("Paka", Vector3.new(0.09, 0.035, 0.48), up(0, neck + 0.29, 0.19) * CFrame.Angles(math.rad(-9), 0, 0), if co2 then BLACK else RED, METAL)
	k:cyl("PakaCep", 0.15, 0.05, up(0, neck + 0.22, -0.04), ANODISED, METAL, FLAT)
	k:cyl("Pojistka", 0.2, 0.025, up(0.02, neck + 0.215, 0.05), YELLOW, SMOOTH, FLAT)
	k:cyl("PojistkaKrouzek", 0.018, 0.12, up(0.13, neck + 0.18, 0.05), YELLOW, SMOOTH, FLAT)
	if not co2 then
		k:cyl("Manometr", 0.05, 0.13, up(0.085, neck + 0.1, -0.04), ALU, METAL, FLAT)
		k:cyl("ManometrCifernik", 0.056, 0.095, up(0.086, neck + 0.1, -0.04), Color3.fromRGB(58, 150, 70), SMOOTH, FLAT)
	end

	-- Hadice z ventilu obloukem dopředu a hubice
	local front = -dia / 2
	local usti: CFrame
	-- Díl hubice ve výšce y s osou dopředu
	local function spout(name: string, y: number, z0: number, z1: number, d: number, color: Color3, opts: ModelKit.Opts?)
		k:cyl(name, z1 - z0, d, up(0, y, (z0 + z1) / 2) * CFrame.Angles(0, math.rad(90), 0), color, SMOOTH, opts)
	end
	if co2 then
		local y = neck - 0.3
		k:hose("HadiceHubice", { Vector3.new(0, neck + 0.12, -0.1), Vector3.new(0, neck + 0.13, front - 0.08), Vector3.new(0, neck + 0.02, front - 0.24), Vector3.new(0, y + 0.04, front - 0.26), Vector3.new(0, y, front - 0.36) }, 0.075, BLACK, Enum.Material.Rubber)
		k:tube("HubiceMadlo", Vector3.new(0, y, front - 0.3), Vector3.new(0, y, front - 0.52), 0.12, RUBBER, Enum.Material.Rubber)
		for i = 0, 4 do
			spout("SnehovaHubice", y, front - 0.6 - i * 0.1, front - 0.5 - i * 0.1, 0.13 + i * 0.035, BLACK)
		end
		spout("HubiceOkraj", y, front - 1.04, front - 1.0, 0.3, RUBBER, FLAT)
		usti = up(0, y, front - 1.05)
	else
		local y = neck - 0.24
		k:hose("HadiceHubice", { Vector3.new(0, neck + 0.12, -0.1), Vector3.new(0, neck + 0.12, front - 0.06), Vector3.new(0, neck + 0.02, front - 0.2), Vector3.new(0, y + 0.03, front - 0.22), Vector3.new(0, y, front - 0.32) }, 0.075, BLACK, Enum.Material.Rubber)
		spout("Hubice", y, front - 0.52, front - 0.3, 0.1, RUBBER)
		spout("HubiceUsti", y, front - 0.6, front - 0.52, 0.075, RED, FLAT)
		usti = up(0, y, front - 0.61)
	end
	for _, part in ipairs(handle:GetDescendants()) do
		local weld = part:IsA("BasePart") and part:FindFirstChildOfClass("Weld")
		if weld and part:IsA("BasePart") then
			part.Size *= BOTTLE_SCALE
			weld.C0 = weld.C0.Rotation + weld.C0.Position * BOTTLE_SCALE
			part.CFrame = handle.CFrame * weld.C0
		end
	end
	local tip = Instance.new("Attachment")
	tip.Name = "Usti"
	tip.CFrame = usti.Rotation + usti.Position * BOTTLE_SCALE
	tip.Parent = handle
end

-- Zakládací klín podle skutečného modelu na CAS (obloukový žlutý klín s gumovou základnou a madlem)
function HandToolBuilder.ZakladaciKlin(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	local chockYellow = Color3.fromRGB(240, 205, 30)
	local face = { -0.42, -0.22, -0.06, 0.08, 0.18 }
	local heights = { 0.04, 0.18, 0.34, 0.50, 0.62 }
	local w = 0.52
	for i = 1, #face - 1 do
		local z0, z1 = face[i], face[i + 1]
		local h0, h1 = heights[i], heights[i + 1]
		k:block("Klin", Vector3.new(w, h0, z1 - z0), CFrame.new(0, -0.26 + h0 / 2, (z0 + z1) / 2), chockYellow, SMOOTH)
		k:wedge("Klin", Vector3.new(w, h1 - h0, z1 - z0), CFrame.new(0, -0.26 + h0 + (h1 - h0) / 2, (z0 + z1) / 2) * CFrame.Angles(0, math.pi, 0), chockYellow, SMOOTH)
		k:block("Zebro", Vector3.new(w * 0.9, 0.03, 0.035), CFrame.new(0, -0.26 + h1 - 0.005, z0 + 0.015), BLACK, Enum.Material.Rubber, FLAT)
	end
	local topZ = face[#face]
	local topH = heights[#heights]
	k:block("KlinZad", Vector3.new(w, topH, 0.12), CFrame.new(0, -0.26 + topH / 2, topZ + 0.06), chockYellow, SMOOTH)
	k:wedge("Vyztuha", Vector3.new(w * 0.78, topH * 0.92, 0.34), CFrame.new(0, -0.26 + topH * 0.46, topZ + 0.29), chockYellow:Lerp(BLACK, 0.22), SMOOTH)
	for _, s in ipairs({ -1, 1 }) do
		k:wedge("Bocnice", Vector3.new(0.065, topH, 0.38), CFrame.new(s * (w / 2 - 0.032), -0.26 + topH / 2, topZ + 0.31), chockYellow, SMOOTH)
		k:cyl("Otvor", 0.015, 0.22, CFrame.new(s * (w / 2 + 0.002), -0.26 + topH * 0.36, topZ + 0.02), BLACK, SMOOTH, FLAT)
	end
	k:block("Pata", Vector3.new(w + 0.02, 0.055, 1.02), CFrame.new(0, -0.285, 0.05), BLACK, Enum.Material.Rubber, FLAT)
	k:cyl("Madlo", w * 0.72, 0.055, CFrame.new(0, -0.26 + topH * 0.72, topZ + 0.34), ALU, METAL, FLAT)
end

-- Těsnicí klín: hladký zkosený gumový klín s upínacím popruhem, ráčnou a kuželovou ucpávkou
function HandToolBuilder.TesniciKlin(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	local rubberYellow = Color3.fromRGB(232, 182, 24)
	-- Hladký klín (bez schodů) s černými těsnicími pásy na šikmé ploše
	k:wedge("KlinTelo", Vector3.new(0.56, 0.38, 0.95), CFrame.new(0, -0.02, -0.02), rubberYellow, Enum.Material.Rubber)
	k:block("Hrot", Vector3.new(0.56, 0.06, 0.14), CFrame.new(0, -0.18, -0.54), BLACK, Enum.Material.Rubber, FLAT)
	k:block("ZadHlava", Vector3.new(0.56, 0.38, 0.12), CFrame.new(0, -0.02, 0.50), BLACK, Enum.Material.Rubber, FLAT)
	k:cyl("Oko", 0.06, 0.18, CFrame.new(0, 0.0, 0.62), ALU, METAL, FLAT)
	for _, z in ipairs({ -0.32, -0.06, 0.20 }) do
		k:block("TesniciZebro", Vector3.new(0.58, 0.028, 0.06), CFrame.new(0, -0.12 + (z + 0.32) * 0.4, z) * CFrame.Angles(math.rad(-22), 0, 0), BLACK, Enum.Material.Rubber, FLAT)
	end
	-- Červený upínací popruh s kovovou ráčnou
	k:block("Popruh", Vector3.new(0.62, 0.28, 0.14), CFrame.new(0, -0.02, 0.14), RED, Enum.Material.Fabric, FLAT)
	k:block("Racna", Vector3.new(0.12, 0.16, 0.22), CFrame.new(0.32, 0.02, 0.14), ALU, METAL, FLAT)
	k:block("RacnaPaka", Vector3.new(0.06, 0.05, 0.18), CFrame.new(0.38, 0.09, 0.14) * CFrame.Angles(0, 0, math.rad(20)), BLACK, METAL, FLAT)
	-- Malý kuželový gumový špunt vedle klínu
	for i = 0, 4 do
		local r = 0.06 + i * 0.028
		k:cyl("Spunt", 0.075, r * 2, CFrame.new(-0.46, -0.12 + i * 0.07, -0.15) * CFrame.Angles(0, 0, math.rad(90)), if i % 2 == 0 then rubberYellow else BLACK, Enum.Material.Rubber, FLAT)
	end
end

-- Ruční termokamera s pogumovanými rohy, zapuštěnou čočkou a barevným displejem
function HandToolBuilder.Termokamera(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	local ticOrange = Color3.fromRGB(235, 118, 22)
	k:block("Telo", Vector3.new(0.56, 0.46, 0.56), CFrame.new(0, 0.18, -0.02), ticOrange, SMOOTH)
	k:block("KrytHor", Vector3.new(0.58, 0.09, 0.58), CFrame.new(0, 0.40, -0.02), RUBBER, Enum.Material.Rubber, FLAT)
	k:block("KrytPredu", Vector3.new(0.50, 0.38, 0.12), CFrame.new(0, 0.18, -0.32), BLACK, Enum.Material.Rubber, FLAT)
	axial(k, "Clona", -0.44, -0.32, 0.34, BLACK, Enum.Material.Rubber)
	axial(k, "Objektiv", -0.45, -0.42, 0.25, Color3.fromRGB(40, 56, 72), Enum.Material.Glass, FLAT)
	-- Zadní displej s náhledem tepelného spektra
	k:block("RamDispleje", Vector3.new(0.50, 0.40, 0.06), CFrame.new(0, 0.19, 0.27), BLACK, SMOOTH, FLAT)
	k:block("Displej", Vector3.new(0.42, 0.30, 0.03), CFrame.new(0, 0.20, 0.30), Color3.fromRGB(28, 36, 52), Enum.Material.Neon, FLAT)
	k:block("TeploStred", Vector3.new(0.16, 0.14, 0.032), CFrame.new(0.02, 0.21, 0.302), Color3.fromRGB(255, 168, 30), Enum.Material.Neon, FLAT)
	k:block("TeploJadro", Vector3.new(0.08, 0.07, 0.034), CFrame.new(0.02, 0.21, 0.304), Color3.fromRGB(255, 240, 120), Enum.Material.Neon, FLAT)
	k:cyl("Tlacitko", 0.04, 0.06, CFrame.new(0, 0.02, 0.30) * CFrame.Angles(0, math.rad(90), 0), RED, SMOOTH, FLAT)
	-- Pistolová rukojeť se spouští
	local grip = CFrame.new(0, -0.26, 0.12) * CFrame.Angles(math.rad(-16), 0, 0)
	k:block("Rukojet", Vector3.new(0.24, 0.56, 0.28), grip, RUBBER, Enum.Material.Rubber)
	k:block("Spoust", Vector3.new(0.1, 0.16, 0.08), CFrame.new(0, -0.1, -0.04) * CFrame.Angles(math.rad(18), 0, 0), ticOrange, SMOOTH, FLAT)
end

-- Detektor plynů (% DMV / LEL / ppm) s podsvíceným displejem
function HandToolBuilder.DetektorPlynu(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	local detYellow = Color3.fromRGB(240, 195, 25)
	k:block("Ram", Vector3.new(0.48, 0.86, 0.24), CFrame.identity, RUBBER, Enum.Material.Rubber)
	k:block("Telo", Vector3.new(0.42, 0.78, 0.26), CFrame.identity, detYellow, SMOOTH)
	k:block("Mrizka", Vector3.new(0.36, 0.16, 0.28), CFrame.new(0, 0.41, 0), ANODISED, METAL, FLAT)
	local screen = k:block("LCD", Vector3.new(0.32, 0.24, 0.03), CFrame.new(0, 0.12, 0.135), Color3.fromRGB(36, 76, 52), Enum.Material.Neon, FLAT)
	ModelKit.label(screen, Enum.NormalId.Back, "0% LEL", Color3.fromRGB(210, 255, 195), Enum.Font.Code, true)
	k:cyl("TlacitkoL", 0.05, 0.09, CFrame.new(-0.09, -0.14, 0.13) * CFrame.Angles(0, math.rad(90), 0), BLACK, SMOOTH, FLAT)
	k:cyl("TlacitkoP", 0.05, 0.09, CFrame.new(0.09, -0.14, 0.13) * CFrame.Angles(0, math.rad(90), 0), RED, SMOOTH, FLAT)
	k:block("Klips", Vector3.new(0.18, 0.42, 0.05), CFrame.new(0, 0.05, -0.15), ALU, METAL, FLAT)
end

-- Dalekohled s pogumovaným tělem a modrými čočkami
function HandToolBuilder.Dalekohled(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	local lens = Color3.fromRGB(58, 128, 172)
	for _, s in ipairs({ -1, 1 }) do
		local x = s * 0.25
		k:cyl("Tubus", 0.56, 0.26, CFrame.new(x, 0, -0.02) * CFrame.Angles(0, math.rad(90), 0), RUBBER, Enum.Material.Rubber)
		k:cyl("ObjektivRam", 0.16, 0.34, CFrame.new(x, 0, -0.32) * CFrame.Angles(0, math.rad(90), 0), BLACK, Enum.Material.Rubber, FLAT)
		k:cyl("Cocka", 0.04, 0.28, CFrame.new(x, 0, -0.40) * CFrame.Angles(0, math.rad(90), 0), lens, Enum.Material.Glass, FLAT)
		k:cyl("Okular", 0.12, 0.20, CFrame.new(x, 0, 0.30) * CFrame.Angles(0, math.rad(90), 0), BLACK, Enum.Material.Rubber, FLAT)
	end
	k:block("Mustek", Vector3.new(0.32, 0.10, 0.18), CFrame.new(0, 0.02, 0.02), BLACK, METAL, FLAT)
	k:cyl("Ostreni", 0.14, 0.16, CFrame.new(0, 0.08, 0.06) * CFrame.Angles(0, math.rad(90), 0), ANODISED, METAL, FLAT)
end

-- Pytel sorbentu
function HandToolBuilder.Sorbent(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	local sack = Color3.fromRGB(234, 230, 220)
	local orange = Color3.fromRGB(232, 118, 28)
	k:ell("Pytel", Vector3.new(1.08, 1.38, 0.56), CFrame.identity, sack, Enum.Material.Fabric)
	k:block("Pruh", Vector3.new(1.04, 0.30, 0.54), CFrame.new(0, 0.08, 0), orange, SMOOTH, FLAT)
	for _, s in ipairs({ -1, 1 }) do
		local lbl = k:block("Stitek", Vector3.new(0.86, 0.24, 0.02), CFrame.new(0, 0.08, s * 0.28), orange, SMOOTH, FLAT)
		ModelKit.label(lbl, if s > 0 then Enum.NormalId.Back else Enum.NormalId.Front, "SORBENT", Color3.new(1, 1, 1))
	end
	k:block("Svazani", Vector3.new(0.76, 0.12, 0.16), CFrame.new(0, 0.68, 0), Color3.fromRGB(185, 180, 170), Enum.Material.Fabric, FLAT)
	k:block("SvyDole", Vector3.new(0.88, 0.08, 0.20), CFrame.new(0, -0.66, 0), Color3.fromRGB(185, 180, 170), Enum.Material.Fabric, FLAT)
end

-- Smeták s dřevěnou násadou a hustými štětinami
function HandToolBuilder.Smetak(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	k:post("Nasada", 3.15, 0.14, CFrame.new(0, 0.22, 0), Color3.fromRGB(178, 134, 80), Enum.Material.Wood)
	k:block("Koncovka", Vector3.new(0.16, 0.16, 0.16), CFrame.new(0, 1.82, 0), RED, SMOOTH, FLAT)
	k:block("Objimka", Vector3.new(0.32, 0.16, 0.22), CFrame.new(0, -1.32, 0), ALU, METAL, FLAT)
	k:block("Hlava", Vector3.new(1.12, 0.20, 0.30), CFrame.new(0, -1.44, 0), Color3.fromRGB(196, 48, 36), Enum.Material.Wood)
	k:block("Stetiny", Vector3.new(1.18, 0.34, 0.26), CFrame.new(0, -1.70, 0), Color3.fromRGB(224, 198, 118), Enum.Material.Fabric)
	for i = -4, 4 do
		k:block("StetinaRada", Vector3.new(0.06, 0.35, 0.28), CFrame.new(i * 0.13, -1.70, 0), Color3.fromRGB(188, 160, 88), Enum.Material.Fabric, FLAT)
	end
end

-- Složená zdravotnická nosítka pro náhled v bedně
function HandToolBuilder.Nositka(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	local orange = Color3.fromRGB(226, 98, 28)
	for _, s in ipairs({ -1, 1 }) do
		axial(k, "Tyce", -1.12, 1.12, 0.12, ALU, METAL)
		k:block("MadloP", Vector3.new(0.15, 0.15, 0.34), CFrame.new(s * 0.26, 0, -0.96), BLACK, Enum.Material.Rubber, FLAT)
		k:block("MadloZ", Vector3.new(0.15, 0.15, 0.34), CFrame.new(s * 0.26, 0, 0.96), BLACK, Enum.Material.Rubber, FLAT)
	end
	k:cyl("Plachta", 1.72, 0.42, CFrame.Angles(0, math.rad(90), 0), orange, Enum.Material.Fabric)
	for _, z in ipairs({ -0.58, 0, 0.58 }) do
		k:cyl("Popruh", 0.08, 0.45, CFrame.new(0, 0, z) * CFrame.Angles(0, math.rad(90), 0), BLACK, Enum.Material.Fabric, FLAT)
		k:block("Spona", Vector3.new(0.14, 0.06, 0.10), CFrame.new(0, 0.23, z), ALU, METAL, FLAT)
	end
end

-- Rychloucpávka kanálové vpusti
function HandToolBuilder.Ucpavka(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	k:block("Deska", Vector3.new(1.8, 0.14, 1.35), CFrame.identity, Color3.fromRGB(198, 42, 34), Enum.Material.Rubber)
	k:block("Lem", Vector3.new(1.86, 0.08, 1.41), CFrame.new(0, -0.04, 0), Color3.fromRGB(240, 200, 30), Enum.Material.Rubber, FLAT)
	k:block("Madlo", Vector3.new(0.75, 0.12, 0.12), CFrame.new(0, 0.16, 0), BLACK, Enum.Material.Rubber, FLAT)
	for _, s in ipairs({ -1, 1 }) do
		k:block("MadloNozka", Vector3.new(0.12, 0.14, 0.12), CFrame.new(s * 0.32, 0.09, 0), BLACK, Enum.Material.Rubber, FLAT)
	end
end

-- Výstražný dopravní kužel se dvěma reflexními pruhy
function HandToolBuilder.Kuzel(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	local coneOrange = Color3.fromRGB(255, 96, 18)
	local white = Color3.fromRGB(246, 248, 252)
	k:block("Podstava", Vector3.new(1.06, 0.12, 1.06), CFrame.new(0, -0.68, 0), BLACK, Enum.Material.Rubber)
	local tiers = {
		{ -0.52, 0.22, 0.80, coneOrange },
		{ -0.32, 0.20, 0.70, coneOrange },
		{ -0.14, 0.18, 0.60, white },
		{ 0.04, 0.20, 0.50, coneOrange },
		{ 0.24, 0.20, 0.42, white },
		{ 0.44, 0.22, 0.32, coneOrange },
		{ 0.60, 0.14, 0.22, coneOrange },
	}
	for _, t in ipairs(tiers) do
		local isWhite = t[4] == white
		k:cyl("KuzelPatro", t[2], t[3], CFrame.new(0, t[1], 0) * CFrame.Angles(0, 0, math.rad(90)), t[4], if isWhite then Enum.Material.Neon else SMOOTH, FLAT)
	end
end

-- Dekontaminační bedna
function HandToolBuilder.Dekontaminace(handle: BasePart)
	local k = ModelKit.new(handle, nil, handle)
	local yellow = Color3.fromRGB(238, 196, 24)
	k:block("Bedna", Vector3.new(2.2, 0.96, 1.44), CFrame.new(0, -0.14, 0), yellow, SMOOTH)
	k:block("Viko", Vector3.new(2.32, 0.26, 1.56), CFrame.new(0, 0.44, 0), RED, SMOOTH)
	for _, x in ipairs({ -0.72, 0.72 }) do
		k:block("Pruh", Vector3.new(0.18, 0.98, 1.48), CFrame.new(x, -0.14, 0), RED, SMOOTH, FLAT)
		k:block("Zamek", Vector3.new(0.14, 0.24, 0.08), CFrame.new(x, 0.32, 0.78), ALU, METAL, FLAT)
	end
	for _, s in ipairs({ -1, 1 }) do
		k:block("Madlo", Vector3.new(0.12, 0.18, 0.56), CFrame.new(s * 1.15, 0.04, 0), BLACK, METAL, FLAT)
	end
	local lbl = k:block("Stitek", Vector3.new(0.86, 0.28, 0.04), CFrame.new(0, -0.06, 0.74), RED, SMOOTH, FLAT)
	ModelKit.label(lbl, Enum.NormalId.Back, "DEKON", Color3.new(1, 1, 1))
end

return HandToolBuilder
