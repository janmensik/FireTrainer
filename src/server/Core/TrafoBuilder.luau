--!strict
-- Venkovní vedení vn 22 kV podél silnice, stožárová trafostanice a přetržený vodič ležící na zemi.
-- PrimaryPart "AccidentPoint" je zhruba uprostřed ležícího vodiče, zónu z něj počítá TransformerService.

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))

local TrafoBuilder = {}

local LINE_X = 24.0 -- osa vedení vpravo od silnice
local SPAN = 80.0 -- studs mezi stožáry
local STATION_Z = -20.0
local FIRST_Z, LAST_Z = -260.0, 460.0
local ARM_Y = 30.0 -- výška konzoly
local WIRE_Y = 31.35 -- vodič leží na hlavě izolátoru
local OFFSETS = { -2.2, 0, 2.2 }

local CONCRETE = Color3.fromRGB(158, 156, 150)
local STEEL = Color3.fromRGB(122, 127, 133)
local WIRE = Color3.fromRGB(92, 95, 100)
local PORCELAIN = Color3.fromRGB(112, 58, 38)
local TANK = Color3.fromRGB(96, 108, 104)
local DARK = Color3.fromRGB(28, 29, 32)
local SOOT = Color3.fromRGB(34, 31, 29)
local OIL = Color3.fromRGB(26, 21, 16)
local METAL = Enum.Material.Metal
local FLAT: ModelKit.Opts = { Shadow = false }
local SOLID: ModelKit.Opts = { Collide = true }

type AddFire = (string, Vector3, CFrame, any, number, number, string?, Instance) -> Part

local function insulator(k: ModelKit.Kit, x: number, y: number, z: number)
	k:post("Izolator", 1.1, 0.3, CFrame.new(x, y + 0.55, z), PORCELAIN, nil, FLAT)
	for i = 0, 2 do
		k:post("IzolatorTalir", 0.1, 0.62, CFrame.new(x, y + 0.3 + i * 0.32, z), PORCELAIN, nil, FLAT)
	end
end

-- Výstražná tabulka s červeným bleskem na straně k silnici
local function warningSign(k: ModelKit.Kit, x: number, y: number, z: number)
	k:block("Tabulka", Vector3.new(0.06, 1.3, 1.0), CFrame.new(x, y, z), Color3.fromRGB(246, 246, 242), nil, FLAT)
	k:block("Blesk", Vector3.new(0.04, 0.62, 0.16), CFrame.new(x - 0.04, y + 0.24, z + 0.05) * CFrame.Angles(math.rad(24), 0, 0), Color3.fromRGB(205, 24, 24), nil, FLAT)
	k:block("Blesk", Vector3.new(0.04, 0.62, 0.16), CFrame.new(x - 0.04, y - 0.24, z - 0.05) * CFrame.Angles(math.rad(24), 0, 0), Color3.fromRGB(205, 24, 24), nil, FLAT)
end

local function pole(k: ModelKit.Kit, z: number)
	k:post("Stozar", ARM_Y + 0.6, 1.0, CFrame.new(LINE_X, (ARM_Y + 0.6) / 2, z), CONCRETE, Enum.Material.Concrete, SOLID)
	k:block("Konzola", Vector3.new(5.6, 0.35, 0.4), CFrame.new(LINE_X, ARM_Y, z), STEEL, METAL)
	for _, x in ipairs(OFFSETS) do
		insulator(k, LINE_X + x, ARM_Y + 0.17, z)
	end
	warningSign(k, LINE_X - 0.54, 6.2, z)
end

-- Vodič prověšený mezi dvěma stožáry
local function wire(k: ModelKit.Kit, x: number, z0: number, z1: number)
	local parts = 5
	local function at(i: number): Vector3
		local t = i / parts
		return Vector3.new(x, WIRE_Y - 4 * 2.4 * t * (1 - t), z0 + (z1 - z0) * t)
	end
	for i = 1, parts do
		k:tube("Vodic", at(i - 1), at(i), 0.12, WIRE, METAL, FLAT)
	end
end

local function sparks(part: BasePart, at: Vector3)
	local spot = Instance.new("Attachment")
	spot.Name = "Jiskreni"
	spot.Parent = part
	spot.WorldPosition = at
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Jiskry"
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(190, 225, 255), Color3.fromRGB(255, 210, 120))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new(0.45, 0.05)
	pe.Speed = NumberRange.new(4, 11)
	pe.SpreadAngle = Vector2.new(70, 70)
	pe.Acceleration = Vector3.new(0, -26, 0)
	pe.Lifetime = NumberRange.new(0.2, 0.6)
	pe.Rate = 26
	pe.Parent = spot
	local light = Instance.new("PointLight")
	light.Name = "Oblouk"
	light.Color = Color3.fromRGB(170, 210, 255)
	light.Range = 14
	light.Brightness = 1.6
	light.Parent = spot
end

-- Krajní vodič u silnice se utrhl od trafostanice, visí z vedlejšího stožáru a leží přes krajnici až na vozovce
local function brokenWire(model: Model, k: ModelKit.Kit)
	local hang = Vector3.new(LINE_X + OFFSETS[1], WIRE_Y, STATION_Z - SPAN)
	local down = Vector3.new(18.5, 0.12, -82)
	local last = hang
	for i = 1, 6 do
		-- Visící část je dole mírně vyklenutá
		local t = i / 6
		local p = hang:Lerp(down, t) - Vector3.new(0, 4 * 3.2 * t * (1 - t), 0)
		k:tube("VodicVisi", last, p, 0.13, WIRE, METAL, FLAT)
		last = p
	end
	local ground = {
		down,
		Vector3.new(15.6, 0.12, -74.5),
		Vector3.new(14.9, 0.52, -72.6),
		Vector3.new(13.9, 0.52, -70.2),
		Vector3.new(13.2, 0.28, -68.6),
		Vector3.new(10.4, 0.28, -62),
		Vector3.new(8.8, 0.28, -55.5),
		Vector3.new(4.4, 0.28, -50),
	}
	for i = 2, #ground do
		k:tube("VodicNaZemi", ground[i - 1], ground[i], 0.14, WIRE, METAL, FLAT)
	end
	local tip = k:ell("KonecVodice", Vector3.one * 0.24, CFrame.new(ground[#ground]), DARK, METAL, FLAT)
	sparks(tip, ground[#ground])
	sparks(k:ell("DotykZeme", Vector3.one * 0.2, CFrame.new(down), DARK, METAL, FLAT), down)

	local point = Instance.new("Part")
	point.Name = "AccidentPoint"
	point.Size = Vector3.one
	point.CFrame = CFrame.new(11, 0.5, -65)
	point.Transparency = 1
	point.Anchored = true
	point.CanCollide = false
	point.CanQuery = false
	point.CanTouch = false
	point.Parent = model
	model.PrimaryPart = point
end

-- Transformátor na plošině stožáru, na straně k silnici, a rozváděč nn dole na stožáru
local function station(model: Model, k: ModelKit.Kit, addFire: AddFire)
	local x, z = LINE_X, STATION_Z
	local tx = x - 2.7
	for _, s in ipairs({ -1, 1 }) do
		k:block("Plosina", Vector3.new(5.4, 0.3, 0.3), CFrame.new(x - 2.2, 14.4, z + s * 1.2), STEEL, METAL)
		k:tube("PlosinaVzpera", Vector3.new(x - 0.4, 11.6, z + s * 1.2), Vector3.new(x - 4.4, 14.3, z + s * 1.2), 0.22, STEEL, METAL)
	end
	k:block("Transformator", Vector3.new(3.4, 3.4, 2.8), CFrame.new(tx, 16.3, z), TANK, METAL)
	k:block("TransformatorViko", Vector3.new(3.7, 0.22, 3.1), CFrame.new(tx, 18.1, z), SOOT, METAL)
	for _, s in ipairs({ -1, 1 }) do
		for i = -3, 3 do
			k:block("Zebro", Vector3.new(0.12, 2.7, 0.55), CFrame.new(tx + i * 0.46, 16.2, z + s * 1.65), TANK, METAL, FLAT)
		end
	end
	k:cyl("Konzervator", 2.6, 1.0, CFrame.new(tx, 19.1, z + 1.3), TANK, METAL)
	for i, dx in ipairs({ -1.1, 0, 1.1 }) do
		insulator(k, tx + dx, 18.2, z - 0.5)
		-- Propojky z vedení k průchodkám; krajní visí utržená
		local top = Vector3.new(LINE_X + OFFSETS[i], WIRE_Y, z)
		local bushing = Vector3.new(tx + dx, 19.4, z - 0.5)
		k:tube("Propojka", if i == 1 then bushing + Vector3.new(-1.6, 1.2, -1.4) else top, bushing, 0.09, WIRE, METAL, FLAT)
	end
	k:block("Saze", Vector3.new(0.06, 3.1, 2.4), CFrame.new(tx - 1.73, 16.4, z), SOOT, nil, { Trans = 0.15, Shadow = false })

	k:block("RozvadecNN", Vector3.new(1.0, 2.6, 1.8), CFrame.new(x - 0.95, 5.0, z), Color3.fromRGB(176, 180, 182), METAL, SOLID)
	k:post("KabelNN", 8.4, 0.24, CFrame.new(x - 0.62, 10.4, z + 0.4), DARK, nil, FLAT)
	warningSign(k, x - 1.5, 5.2, z)
	local label = k:block("CisloStanice", Vector3.new(0.06, 0.9, 2.6), CFrame.new(x - 0.56, 8.4, z), Color3.fromRGB(250, 214, 40), nil, FLAT)
	ModelKit.label(label, Enum.NormalId.Left, "TS 2214", Color3.fromRGB(20, 20, 22))

	-- Olej stéká po stožáru do hořící louže pod stanicí
	k:block("OlejStopa", Vector3.new(0.05, 13.6, 0.45), CFrame.new(x - 0.53, 7.4, z - 0.25), OIL, nil, { Refl = 0.2, Shadow = false })
	for i, spot in ipairs({ { 0, 0, 5.4 }, { -1.9, 0.9, 3.4 }, { 1.4, -1.5, 3.2 }, { -0.9, -1.9, 2.6 } }) do
		k:post("OlejLouze", 0.04, spot[3], CFrame.new(x - 3.6 + spot[1], 0.05 + i * 0.006, z + spot[2]), OIL, nil, { Refl = 0.25, Trans = 0.06, Shadow = false })
	end

	-- Transformátor hoří vysoko a mlha ze země ho jen těžko ochladí, uhasne až spotřebováním oleje.
	-- Zásoba je proto malá, asi půl minuty souvislého proudu
	addFire("TrafoFire", Vector3.new(4.0, 3.2, 3.4), CFrame.new(tx, 17.4, z), "Liquid", 640, 34, nil, model).Transparency = 1
	addFire("OlejFire", Vector3.new(6.0, 0.4, 5.4), CFrame.new(x - 3.9, 0.3, z), "Liquid", 520, 80, nil, model).Transparency = 1
	addFire("TravaFire", Vector3.new(5.0, 0.8, 4.6), CFrame.new(x + 4.6, 0.5, z + 3.4), "Solid", 420, 30, nil, model).Transparency = 1
	for _, node in ipairs(model:GetChildren()) do
		if node:GetAttribute("Fuel") then
			node:SetAttribute("StartFuel", node:GetAttribute("Fuel"))
		end
	end
	k:post("SpalenaTrava", 0.04, 6.4, CFrame.new(x + 4.4, 0.04, z + 3.2), Color3.fromRGB(38, 36, 28), Enum.Material.Grass, FLAT)
end

function TrafoBuilder.Build(container: Instance, addFire: AddFire): Model
	local model = Instance.new("Model")
	model.Name = "ScenarioTrafo"
	model:SetAttribute("PowerOn", true)
	for _, name in ipairs({ "CasDistance", "RoadClosed", "ZonePercent", "SurveySeen", "SwitchSec" }) do
		model:SetAttribute(name, 0)
	end
	local k = ModelKit.new(model)
	for z = FIRST_Z, LAST_Z, SPAN do
		pole(k, z)
		if z < LAST_Z then
			for i, x in ipairs(OFFSETS) do
				if not (i == 1 and z == STATION_Z - SPAN) then
					wire(k, LINE_X + x, z, z + SPAN)
				end
			end
		end
	end
	brokenWire(model, k)
	station(model, k, addFire)
	model.Parent = container
	return model
end

return TrafoBuilder
