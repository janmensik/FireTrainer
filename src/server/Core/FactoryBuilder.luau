--!strict
-- Průmyslový komplex (továrna / chladírna):
-- Varianta Amoniak (BŘ ML L.15) a varianta FalesnyPoplach (vadné čidlo EPS).
-- Obsahuje tlačítka TOTAL STOP (PBZ běží) a CENTRAL STOP (vypne vše) dle vyhl. č. 246/2001 Sb. od 1. 1. 2026.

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

function FactoryBuilder.Build(container: Instance, origin: CFrame, variant: string?): Model
	local mode = if variant == "FalesnyPoplach" then "FalesnyPoplach" else "Amoniak"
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
	-- Nápis na fasádě
	local sign = k:block("FactorySign", Vector3.new(0.15, 2.2, 14), CFrame.new(-14.1, 12.2, 0), BLUE, nil, FLAT)
	ModelKit.label(sign, Enum.NormalId.Left, "CHLADÍRNY & POTRAVINY a.s.", Color3.new(1, 1, 1))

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

	-- Zásobník, chladicí agregát a potrubí čpavku uvnitř haly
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
	local valve = k:block("AmmoniaValve", Vector3.new(1.15, 1.45, 1.15), CFrame.new(-4, 3.0, -7), VALVE_BLUE, METAL, SOLID)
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

	if mode == "Amoniak" then
		prompt(valve, "Uzavřít ventil čpavku (s IDP)", "Přívod amoniaku (NH3)", 1.2)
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
