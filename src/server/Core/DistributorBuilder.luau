--!strict
-- Rozdělovač B-CBC podle skutečného hliníkového odlitku (ČSN EN 17407): jeden vstup B, výstupy C, B, C
-- a na každém výstupu kulový uzávěr s plochou ocelovou pákou. Stejný tvar má položený kus i nástroj v ruce.
-- Místní souřadnice: vstup +Z, výstupy -Z, y = 0 v ose spojek.

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))

local DistributorBuilder = {}

local CAST = Color3.fromRGB(171, 174, 177)
local MACHINED = Color3.fromRGB(205, 208, 212)
local STEEL = Color3.fromRGB(188, 192, 197)
local RUBBER = Color3.fromRGB(20, 20, 22)
local RED = Color3.fromRGB(196, 32, 30)
local BRASS = Color3.fromRGB(196, 158, 74)
local METAL = Enum.Material.Metal
local SMOOTH = Enum.Material.SmoothPlastic
local FLAT: ModelKit.Opts = { Shadow = false }

export type Outlet = { Key: string, Offset: CFrame, Dia: number, Lever: CFrame }

-- Výstup: střed ústí a osa (-Z místní), pod úhlem od osy tělesa
local function outlet(key: string, x: number, deg: number, dia: number): Outlet
	local axis = CFrame.new(x, 0, -0.42) * CFrame.Angles(0, math.rad(deg), 0)
	return { Key = key, Offset = axis, Dia = dia, Lever = axis * CFrame.new(0, dia / 2 + 0.2, -0.2) }
end

DistributorBuilder.Outlets = {
	outlet("L", -0.62, 13, 0.4),
	outlet("M", 0, 0, 0.54),
	outlet("R", 0.62, -13, 0.4),
} :: { Outlet }
DistributorBuilder.HEIGHT = 0.44 -- výška osy spojek nad zemí
DistributorBuilder.INLET_Z = 1.28
DistributorBuilder.OUTLET_LEN = 0.86

-- Válec s osou podél místní Z
local function axial(k: ModelKit.Kit, name: string, len: number, dia: number, at: CFrame, color: Color3, material: Enum.Material?)
	return k:cyl(name, len, dia, at * CFrame.Angles(0, math.rad(90), 0), color, material or METAL)
end

-- Spojka Storz: příruba, dva ozuby, černé těsnění a tmavé ústí. Ústí míří k místní -Z
local function storz(k: ModelKit.Kit, at: CFrame, dia: number, ring: Color3)
	axial(k, "Storz", 0.13, dia * 1.42, at * CFrame.new(0, 0, 0.1), ring, if ring == RED then SMOOTH else METAL)
	axial(k, "StorzKrk", 0.12, dia * 1.2, at, MACHINED)
	axial(k, "Tesneni", 0.03, dia * 1.02, at * CFrame.new(0, 0, -0.06), RUBBER, Enum.Material.Rubber)
	axial(k, "Usti", 0.03, dia * 0.76, at * CFrame.new(0, 0, -0.068), Color3.fromRGB(8, 8, 9), SMOOTH)
	for _, a in ipairs({ 35, 215 }) do
		local lug = at * CFrame.Angles(0, 0, math.rad(a))
		k:block("Ozub", Vector3.new(dia * 0.42, 0.09, 0.17), lug * CFrame.new(0, dia * 0.6, -0.1), MACHINED, METAL, FLAT)
		k:block("OzubHak", Vector3.new(dia * 0.15, 0.13, 0.07), lug * CFrame.new(dia * 0.18, dia * 0.58, -0.17), MACHINED, METAL, FLAT)
	end
	-- Žebra pro klíč na spojky
	for i = 0, 5 do
		k:block("Zebro", Vector3.new(0.07, 0.06, 0.13), at * CFrame.Angles(0, 0, math.rad(i * 60)) * CFrame.new(0, dia * 0.72, 0.1), ring, if ring == RED then SMOOTH else METAL, FLAT)
	end
end

DistributorBuilder.Storz = storz -- stejnou spojku má i proudnice

local function trapezoid(rear: number, front: number, z0: number, z1: number): { Vector2 }
	return { Vector2.new(-rear, z0), Vector2.new(rear, z0), Vector2.new(front, z1), Vector2.new(-front, z1) }
end

-- Páka uzávěru: podél výstupu = otevřeno, napříč = zavřeno
local function leverParts(k: ModelKit.Kit, at: CFrame)
	k:block("Paka", Vector3.new(0.15, 0.035, 0.34), at * CFrame.new(0, 0.05, 0.08), STEEL, METAL, FLAT)
	k:block("Paka", Vector3.new(0.15, 0.035, 0.3), at * CFrame.new(0, 0.125, 0.365) * CFrame.Angles(math.rad(-32), 0, 0), STEEL, METAL, FLAT)
	k:block("Paka", Vector3.new(0.17, 0.035, 0.42), at * CFrame.new(0, 0.2, 0.7), STEEL, METAL, FLAT)
	k:post("PakaKonec", 0.035, 0.17, at * CFrame.new(0, 0.2, 0.91), STEEL, METAL, FLAT)
end

function DistributorBuilder.LeverTurn(open: boolean): CFrame
	return CFrame.Angles(0, if open then 0 else math.rad(90), 0)
end

-- weldTo: díl nástroje, ke kterému se tvar přivaří; bez něj je model ukotvený
function DistributorBuilder.Build(parent: Instance, base: CFrame, weldTo: BasePart?): { [string]: Model }
	local k = ModelKit.new(parent, base, weldTo)

	-- Těleso: odlitek rozšiřující se od vstupu ke třem výstupům, shora zaoblený
	local lay = CFrame.Angles(math.rad(90), 0, 0) -- rovina XY desky položená do XZ
	k:poly("Teleso", trapezoid(0.27, 0.84, 0.72, -0.4), 0.34, lay, CAST, METAL)
	k:poly("Teleso", trapezoid(0.21, 0.76, 0.7, -0.38), 0.47, lay, CAST, METAL)
	k:poly("Teleso", trapezoid(0.13, 0.62, 0.66, -0.34), 0.56, lay, CAST, METAL)
	for _, s in ipairs({ -1, 1 }) do
		k:tube("Hrana", Vector3.new(s * 0.25, 0, 0.72), Vector3.new(s * 0.82, 0, -0.38), 0.36, CAST, METAL)
	end

	-- Vstup B s obráběnými prstenci
	axial(k, "VstupHrdlo", 0.5, 0.56, CFrame.new(0, 0, 0.86), CAST)
	axial(k, "Prstenec", 0.07, 0.68, CFrame.new(0, 0, 0.78), MACHINED)
	axial(k, "Prstenec", 0.07, 0.68, CFrame.new(0, 0, 0.94), MACHINED)
	storz(k, CFrame.new(0, 0, DistributorBuilder.INLET_Z) * CFrame.Angles(0, math.pi, 0), 0.54, MACHINED)

	-- Výstupy s uzávěry
	local levers: { [string]: Model } = {}
	for _, o in ipairs(DistributorBuilder.Outlets) do
		axial(k, "VystupHrdlo", 0.74, o.Dia * 1.06, o.Offset * CFrame.new(0, 0, -0.36), CAST)
		k:ell("UzaverKoule", Vector3.new(o.Dia * 1.42, o.Dia * 1.32, 0.56), o.Offset * CFrame.new(0, 0, -0.2), CAST, METAL)
		axial(k, "Prstenec", 0.06, o.Dia * 1.26, o.Offset * CFrame.new(0, 0, -0.52), MACHINED)
		storz(k, o.Offset * CFrame.new(0, 0, -DistributorBuilder.OUTLET_LEN), o.Dia, if o.Key == "M" then RED else MACHINED)
		-- Dřík a šestihranná matice páky
		k:post("Drik", 0.2, 0.24, o.Lever * CFrame.new(0, -0.09, 0), MACHINED, METAL, FLAT)
		for i = 0, 2 do
			k:block("Matice", Vector3.new(0.2, 0.1, 0.115), o.Lever * CFrame.new(0, 0.11, 0) * CFrame.Angles(0, math.rad(60 * i), 0), STEEL, METAL, FLAT)
		end
		k:post("Pojistka", 0.12, 0.06, o.Lever * CFrame.new(0.17, -0.06, 0.12), BRASS, METAL, FLAT)
		local lever = Instance.new("Model")
		lever.Name = "Paka_" .. o.Key
		lever.Parent = parent
		leverParts(ModelKit.new(lever, base, weldTo), o.Lever * DistributorBuilder.LeverTurn(false))
		levers[o.Key] = lever
	end

	-- Odlité nápisy a šipka ve směru proudění
	local plate = k:block("Napisy", Vector3.new(0.72, 0.01, 0.42), CFrame.new(0, 0.285, 0.3) * CFrame.Angles(0, 0, 0), CAST, METAL, { Trans = 1, Shadow = false })
	ModelKit.label(plate, Enum.NormalId.Top, "▲\nPN 16  B-CBC\nČSN EN 17407", Color3.fromRGB(92, 95, 99))

	-- Patky, na kterých stojí na zemi
	for _, p in ipairs({ Vector3.new(-0.55, -0.32, -0.3), Vector3.new(0.55, -0.32, -0.3), Vector3.new(0, -0.33, 0.6) }) do
		k:block("Patka", Vector3.new(0.14, 0.22, 0.2), CFrame.new(p), CAST, METAL, FLAT)
	end
	return levers
end

-- Přestaví páku položeného rozdělovače podle stavu ventilu
function DistributorBuilder.SetLever(lever: Model, base: CFrame, outletInfo: Outlet, open: boolean)
	lever:ClearAllChildren()
	leverParts(ModelKit.new(lever, base), outletInfo.Lever * DistributorBuilder.LeverTurn(open))
end

return DistributorBuilder
