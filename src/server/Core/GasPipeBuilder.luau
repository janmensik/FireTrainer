--!strict
-- Poškozený plynovod ve výkopu u rodinného domu (BŘ ML P.45, N.16).
-- PrimaryPart "LeakPoint" je místo úniku plynu, od kterého se měří odstup CAS, zóna i % DMV.

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))

local GasPipeBuilder = {}

local YELLOW = Color3.fromRGB(236, 196, 38)
local DIRT = Color3.fromRGB(108, 82, 54)
local DARK = Color3.fromRGB(28, 30, 34)
local METAL = Enum.Material.Metal
local CONCRETE = Enum.Material.Concrete
local FLAT: ModelKit.Opts = { Shadow = false }
local SOLID: ModelKit.Opts = { Collide = true }

local function addPrompt(part: BasePart, action: string, object: string, hold: number, dist: number?)
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = hold
	p.MaxActivationDistance = dist or 8
	p.RequiresLineOfSight = false
	p.Parent = part
	return p
end

-- Obydlený dům (stejný styl jako u scénáře Únik nebezpečné látky); průčelí míří na místní +Z
local function buildHome(model: Model, base: CFrame)
	local k = ModelKit.new(model, base)
	local wall, roof = Color3.fromRGB(226, 214, 190), Color3.fromRGB(142, 66, 48)
	k:block("DumZdi", Vector3.new(24, 9, 18), CFrame.new(0, 4.5, 0), wall, nil, SOLID)
	k:block("DumSokl", Vector3.new(24.3, 1, 18.3), CFrame.new(0, 0.5, 0), Color3.fromRGB(120, 116, 110), Enum.Material.Concrete)
	for _, s in ipairs({ -1, 1 }) do
		k:block("DumStrecha", Vector3.new(26, 0.5, 12.6), CFrame.new(0, 12, s * 5.1) * CFrame.Angles(math.rad(s * 32), 0, 0), roof, Enum.Material.Slate)
		k:poly("DumStit", { Vector2.new(-9, 0), Vector2.new(9, 0), Vector2.new(0, 5.8) }, 0.4, CFrame.new(s * 11.8, 9, 0) * CFrame.Angles(0, math.rad(90), 0), wall)
		k:block("DumOknoRam", Vector3.new(4.4, 3.6, 0.2), CFrame.new(s * 7.2, 5, 9.05), Color3.fromRGB(240, 240, 236), nil, FLAT)
		k:block("DumOkno", Vector3.new(3.8, 3, 0.24), CFrame.new(s * 7.2, 5, 9.08), Color3.fromRGB(250, 222, 150), Enum.Material.Glass, FLAT)
	end
	k:block("DumSchod", Vector3.new(5, 0.4, 2.4), CFrame.new(0, 0.2, 10.2), Color3.fromRGB(150, 150, 152), Enum.Material.Concrete, SOLID)
	local door = k:block("HomeDoor", Vector3.new(3, 6.4, 0.3), CFrame.new(0, 3.6, 9.05), Color3.fromRGB(96, 62, 40), Enum.Material.Wood)
	door.Parent = model
	addPrompt(door, "Varovat a evakuovat obyvatele", "Obytný dům", 1.0)
	local pbox = k:block("PowerBox", Vector3.new(1.8, 2.4, 0.6), CFrame.new(-4.0, 3.8, 9.2), Color3.fromRGB(196, 200, 204), METAL, { Collide = true, Query = true })
	pbox.Parent = model
	ModelKit.label(pbox, Enum.NormalId.Front, "⚡ EL. ROZVADĚČ", Color3.fromRGB(200, 30, 30))
	addPrompt(pbox, "Vypnout elektřinu v domě", "Zdroj zapálení", 0.8)
end

function GasPipeBuilder.Build(container: Instance, origin: CFrame): Model
	local model = Instance.new("Model")
	model.Name = "ScenarioGasPipe"
	for _, name in ipairs({ "CasDistance", "RoadClosed", "ZonePercent", "SafetyCount" }) do
		model:SetAttribute(name, 0)
	end
	model:SetAttribute("Leaking", true)
	model:SetAttribute("CasUpwind", false)

	local k = ModelKit.new(model, origin)
	local leak = k:block("LeakPoint", Vector3.new(1.4, 1.4, 1.4), CFrame.new(0, 0.6, 0), YELLOW, nil, { Trans = 1, Shadow = false })
	model.PrimaryPart = leak

	-- Výkop pod úrovní okolního valu s dřevěným pažením a hromadami hlíny
	local WOOD = Color3.fromRGB(134, 98, 56)
	k:block("VykopDno", Vector3.new(10.0, 0.2, 5.6), CFrame.new(0, 0.08, 0), Color3.fromRGB(52, 38, 26), Enum.Material.Ground, FLAT)
	k:block("PazeniZadni", Vector3.new(10.2, 2.2, 0.35), CFrame.new(0, 1.1, -2.95), WOOD, Enum.Material.WoodPlanks, SOLID)
	k:block("PazeniPredni", Vector3.new(10.2, 2.2, 0.35), CFrame.new(0, 1.1, 2.95), WOOD, Enum.Material.WoodPlanks, SOLID)
	k:block("PazeniPrave", Vector3.new(0.35, 2.2, 6.2), CFrame.new(5.1, 1.1, 0), WOOD, Enum.Material.WoodPlanks, SOLID)
	k:block("Hromada", Vector3.new(9.5, 2.6, 3.6), CFrame.new(0, 1.3, -4.9), DIRT, Enum.Material.Ground, SOLID)
	k:block("Hromada", Vector3.new(8.0, 2.2, 3.2), CFrame.new(0, 1.1, 4.7), DIRT, Enum.Material.Ground, SOLID)
	for _, x in ipairs({ -5.3, 5.3 }) do
		k:block("Zabrana", Vector3.new(0.3, 2.3, 6.2), CFrame.new(x, 1.15, 0), Color3.fromRGB(225, 110, 20), nil, FLAT)
	end

	-- Poškozené žluté plynové potrubí uvnitř výkopu s viditelným proudem unikajícího plynu
	k:cyl("GasPipe", 13.0, 0.9, CFrame.new(0, 0.45, 0), YELLOW, METAL)
	local jet = Instance.new("ParticleEmitter")
	jet.Name = "UnikPlynu"
	jet.Texture = "rbxasset://textures/particles/smoke_main.dds"
	jet.Color = ColorSequence.new(Color3.fromRGB(235, 240, 245))
	jet.Transparency = NumberSequence.new(0.55, 1)
	jet.Size = NumberSequence.new(0.6, 3.2)
	jet.Speed = NumberRange.new(10, 16)
	jet.SpreadAngle = Vector2.new(18, 18)
	jet.Lifetime = NumberRange.new(0.8, 1.4)
	jet.Rate = 45
	jet.Parent = leak

	-- Uzávěr plynovodu (mimo výkop, přístupný pro uzavření po příjezdu technika plynáren 24)
	local shutoff = k:post("GasShutoff", 2.8, 0.85, CFrame.new(-6.5, 1.4, 3.8), YELLOW, METAL, SOLID)
	k:block("GasWheel", Vector3.new(1.8, 0.18, 1.8), CFrame.new(-6.5, 2.9, 3.8), Color3.fromRGB(200, 34, 30), METAL, FLAT)
	addPrompt(shutoff, "Uzavřít plynovod (s technikem 24)", "Hlavní uzávěr plynovodu", 0.8, 12)

	-- Blízký obytný dům (zdroj zapálení + evakuace obyvatel), průčelím k silnici
	buildHome(model, origin * CFrame.new(26, 0, 0) * CFrame.Angles(0, math.rad(-90), 0))

	-- Větrný rukáv mimo silnici
	local pole = k:post("WindPole", 10, 0.24, CFrame.new(-9, 5, 16), Color3.fromRGB(238, 238, 240), METAL, SOLID)
	local sock = Instance.new("Model")
	sock.Name = "Rukav"
	local sk = ModelKit.new(sock, origin * CFrame.new(-9, 9.8, 16))
	local hub = sk:block("Osa", Vector3.one * 0.3, CFrame.identity, DARK, METAL, FLAT)
	sock.PrimaryPart = hub
	for i = 0, 3 do
		sk:cyl("Dil", 1.1, 1.4 - i * 0.2, CFrame.new(0, 0, -0.8 - i * 1.1) * CFrame.Angles(0, math.rad(90), 0), if i % 2 == 0 then Color3.fromRGB(200, 30, 30) else Color3.new(1, 1, 1), nil, FLAT)
	end
	sock.Parent = model
	pole.Name = "WindPole"

	model.Parent = container
	container:SetAttribute("Spot_Gas", CFrame.new(-21, 0, 50) * CFrame.Angles(0, math.pi, 0))
	return model
end

return GasPipeBuilder
