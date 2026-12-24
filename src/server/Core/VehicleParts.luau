--!strict
-- Společné díly vozidel: kola, registrační značky, světla

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))

local VehicleParts = {}

local TYRE = Color3.fromRGB(25, 25, 27)
local DARK = Color3.fromRGB(16, 17, 19)
local FLAT: ModelKit.Opts = { Shadow = false }

-- Osobní kolo s pětipaprskovým litým diskem (side: -1 vlevo, 1 vpravo)
function VehicleParts.CarWheel(k: ModelKit.Kit, name: string, dia: number, width: number, offset: CFrame, side: number, rim: Color3)
	local c = offset * CFrame.Angles(0, if side < 0 then math.pi else 0, 0) -- +X míří ven z vozu
	k:cyl(name, width * 0.8, dia, c, TYRE, Enum.Material.Rubber, { Collide = true })
	k:cyl(name .. "_Bok", width, dia * 0.94, c, TYRE, Enum.Material.Rubber)
	local face = width / 2
	k:cyl(name .. "_Obruc", 0.05, dia * 0.72, c * CFrame.new(face, 0, 0), rim, Enum.Material.Metal, FLAT)
	k:cyl(name .. "_Hloubka", 0.05, dia * 0.64, c * CFrame.new(face + 0.012, 0, 0), DARK, nil, FLAT)
	for i = 0, 4 do
		local a = CFrame.Angles(i * math.pi * 2 / 5, 0, 0)
		for _, s in ipairs({ -1, 1 }) do
			k:block(name .. "_Paprsek", Vector3.new(0.06, dia * 0.33, dia * 0.055), c * CFrame.new(face + 0.03, 0, 0) * a * CFrame.Angles(s * 0.13, 0, 0) * CFrame.new(0, dia * 0.17, 0), rim, Enum.Material.Metal, FLAT)
		end
	end
	k:cyl(name .. "_Stred", 0.09, dia * 0.15, c * CFrame.new(face + 0.03, 0, 0), rim, Enum.Material.Metal, FLAT)
end

-- Nákladní kolo: přední má vypouklý střed, zadní (dvoumontáž) zapuštěný
function VehicleParts.TruckWheel(k: ModelKit.Kit, name: string, dia: number, width: number, offset: CFrame, side: number, dual: boolean)
	local c = offset * CFrame.Angles(0, if side < 0 then math.pi else 0, 0)
	local steel = Color3.fromRGB(188, 192, 198)
	if dual then
		for _, s in ipairs({ -1, 1 }) do
			k:cyl(name, width * 0.44, dia, c * CFrame.new(s * width * 0.27, 0, 0), TYRE, Enum.Material.Rubber, { Collide = true })
		end
		k:cyl(name .. "_Bok", width * 0.98, dia * 0.93, c, TYRE, Enum.Material.Rubber)
	else
		k:cyl(name, width * 0.84, dia, c, TYRE, Enum.Material.Rubber, { Collide = true })
		k:cyl(name .. "_Bok", width, dia * 0.94, c, TYRE, Enum.Material.Rubber)
	end
	-- Dezén na bočnici běhounu
	for i = 0, 15 do
		k:block(name .. "_Dezen", Vector3.new(width * 0.86, 0.05, 0.16), c * CFrame.Angles(i * math.pi / 8, 0, 0) * CFrame.new(0, dia / 2, 0), DARK, Enum.Material.Rubber, FLAT)
	end
	local f = width / 2
	k:cyl(name .. "_Obruc", 0.06, dia * 0.62, c * CFrame.new(f, 0, 0), steel, Enum.Material.Metal, FLAT)
	k:cyl(name .. "_Hloubka", 0.06, dia * 0.54, c * CFrame.new(f + 0.012, 0, 0), if dual then DARK else Color3.fromRGB(120, 124, 130), nil, FLAT)
	k:cyl(name .. "_Disk", 0.08, dia * 0.42, c * CFrame.new(f + 0.03, 0, 0), steel, Enum.Material.Metal, FLAT)
	for i = 0, 9 do
		k:cyl(name .. "_Matice", 0.14, 0.1, c * CFrame.Angles(i * math.pi / 5, 0, 0) * CFrame.new(f + 0.03, dia * 0.165, 0), Color3.fromRGB(90, 94, 100), Enum.Material.Metal, FLAT)
	end
	k:cyl(name .. "_Naboj", if dual then 0.2 else 0.42, dia * 0.2, c * CFrame.new(f, 0, 0), if dual then DARK else Color3.fromRGB(60, 62, 67), Enum.Material.Metal, FLAT)
end

-- Česká registrační značka; back = true na zádi
function VehicleParts.Plate(k: ModelKit.Kit, offset: CFrame, text: string, back: boolean)
	local z = if back then 1 else -1
	k:block("RZ_Ram", Vector3.new(1.52, 0.38, 0.05), offset, DARK, nil, FLAT)
	local p = k:block("RZ", Vector3.new(1.46, 0.32, 0.05), offset * CFrame.new(0, 0, z * 0.02), Color3.fromRGB(244, 245, 246), nil, FLAT)
	ModelKit.label(p, if back then Enum.NormalId.Back else Enum.NormalId.Front, " " .. text, Color3.fromRGB(15, 15, 18))
	-- Modrý pruh EU je při pohledu na značku vlevo
	local x = if back then -0.67 else 0.67
	k:block("RZ_EU", Vector3.new(0.13, 0.32, 0.05), offset * CFrame.new(x, 0, z * 0.025), Color3.fromRGB(20, 60, 160), nil, FLAT)
end

return VehicleParts
