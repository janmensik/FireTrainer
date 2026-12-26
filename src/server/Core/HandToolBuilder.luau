--!strict
-- Ruční nářadí podle skutečných předloh: páčidlo Halligan a kombinovaná proudnice C52 s pistolovou rukojetí.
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

-- Kde nástroj drží ruka
HandToolBuilder.Grips = {
	Halligan = CFrame.new(0, 0, 0.3) * CFrame.Angles(math.rad(-38), 0, 0),
	Proudnice = CFrame.new(0, -0.48, 0.42),
	-- Kotouč visí z ruky za horní okraj
	HadiceB = CFrame.new(0, 0.62, 0),
	HadiceC = CFrame.new(0, 0.53, 0),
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

return HandToolBuilder
