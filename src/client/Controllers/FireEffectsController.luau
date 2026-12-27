--!strict
-- Co je vidět, když voda dopadá na oheň: sražený a tmavší plamen, oblak bílé páry a hustší kouř.
-- Server dává na zasažený díl průtok v atributu WaterLpm, všechno ostatní se kreslí jen tady.

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local FireLook = require(Shared:WaitForChild("FireLook"))

local FireEffectsController = {}

local WET_SEC = 0.5 -- za jak dlouho se zásah vodou naplno projeví
local DRY_SEC = 1.6 -- za jak dlouho po zavření proudnice efekt odezní
local STEAM_FROM = 90.0 -- °C, od této teploty povrchu vzniká pára

local FLAME = Color3.fromRGB(236, 139, 70)
local FLAME_EDGE = Color3.fromRGB(139, 80, 55)
local FLAME_WET = Color3.fromRGB(196, 82, 34)
local FLAME_EDGE_WET = Color3.fromRGB(92, 78, 72)
local SMOKE = Color3.fromRGB(45, 45, 50)
local SMOKE_WET = Color3.fromRGB(150, 150, 154)

type Effect = {
	Steam: ParticleEmitter,
	Smoke: ParticleEmitter?,
	Spray: ParticleEmitter?,
	Pool: ParticleEmitter?, -- plameny po celé hladině hořící louže
	Wet: number,
	WasActive: boolean,
	Seed: number,
}

local effects: { [BasePart]: Effect } = {}

local function num(inst: Instance, name: string): number
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

local function emitter(parent: BasePart, name: string): ParticleEmitter
	local pe = Instance.new("ParticleEmitter")
	pe.Name = name
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Rotation = NumberRange.new(0, 360)
	pe.RotSpeed = NumberRange.new(-35, 35)
	pe.Enabled = false
	pe.Parent = parent
	return pe
end

local function create(part: BasePart): Effect
	local isZone = CollectionService:HasTag(part, "CompartmentZone")
	local isFire = CollectionService:HasTag(part, "FireNode")

	-- Vodní pára: bílá, rychle stoupá a rozpíná se
	local steam = emitter(part, "VodniPara")
	steam.Color = ColorSequence.new(Color3.fromRGB(250, 252, 255), Color3.fromRGB(214, 218, 224))
	steam.LightInfluence = 0.7
	steam.LightEmission = 0.1
	steam.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.2),
		NumberSequenceKeypoint.new(0.35, 4.2),
		NumberSequenceKeypoint.new(1, 8),
	})
	steam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.15, 0.35),
		NumberSequenceKeypoint.new(0.6, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	steam.Speed = NumberRange.new(5, 11)
	steam.SpreadAngle = Vector2.new(38, 38)
	steam.Drag = 1.1
	steam.Acceleration = Vector3.new(0, 3, 0)
	steam.Lifetime = if isZone then NumberRange.new(1.2, 2) else NumberRange.new(1.5, 2.8)

	local fx: Effect = { Steam = steam, Wet = 0, WasActive = part:GetAttribute("Active") == true, Seed = math.random() * 100 }
	if isFire then
		-- Hustý šedý kouř z nedokonalého hoření
		local smoke = emitter(part, "KourHaseni")
		smoke.Color = ColorSequence.new(Color3.fromRGB(58, 56, 56), Color3.fromRGB(126, 124, 124))
		smoke.LightInfluence = 0.9
		smoke.Size = NumberSequence.new(2, 9)
		smoke.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6),
			NumberSequenceKeypoint.new(0.2, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		smoke.Speed = NumberRange.new(6, 10)
		smoke.SpreadAngle = Vector2.new(22, 22)
		smoke.Drag = 0.6
		smoke.Lifetime = NumberRange.new(2.6, 4.2)
		fx.Smoke = smoke

		-- Kapky odražené od hořícího povrchu
		local spray = emitter(part, "OdrazVody")
		spray.Color = ColorSequence.new(Color3.fromRGB(222, 238, 250))
		spray.LightInfluence = 0.6
		spray.Size = NumberSequence.new(0.35, 0.12)
		spray.Transparency = NumberSequence.new(0.25, 0.8)
		spray.Speed = NumberRange.new(8, 15)
		spray.SpreadAngle = Vector2.new(65, 65)
		spray.Acceleration = Vector3.new(0, -40, 0)
		spray.Lifetime = NumberRange.new(0.25, 0.5)
		fx.Spray = spray

		-- Hořící kapalina: nízké plameny z celé plochy louže, ne z jednoho místa
		if part:GetAttribute("FuelClass") == "Liquid" then
			local pool = emitter(part, "PlamenLouze")
			pool.Texture = "rbxasset://textures/particles/fire_main.dds"
			pool.Color = ColorSequence.new(Color3.fromRGB(255, 205, 120), Color3.fromRGB(255, 90, 25))
			pool.LightEmission = 0.9
			pool.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1.3),
				NumberSequenceKeypoint.new(0.3, 2),
				NumberSequenceKeypoint.new(1, 0.4),
			})
			pool.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.5),
				NumberSequenceKeypoint.new(0.2, 0.15),
				NumberSequenceKeypoint.new(1, 1),
			})
			pool.Speed = NumberRange.new(2.5, 5)
			pool.SpreadAngle = Vector2.new(12, 12)
			pool.Lifetime = NumberRange.new(0.5, 0.95)
			fx.Pool = pool
		end
	end
	return fx
end

local function setRate(pe: ParticleEmitter?, rate: number)
	if pe then
		pe.Enabled = rate > 0.5
		if pe.Enabled then
			pe.Rate = rate
		end
	end
end

local function surfaceHeat(part: BasePart): number
	if CollectionService:HasTag(part, "CompartmentZone") then
		return num(part, "CeilingGasTemp")
	end
	return math.max(num(part, "Heat"), num(part, "SurfaceTemp"))
end

local function stepFlame(node: BasePart, pool: ParticleEmitter?, wet: number, seed: number, now: number)
	local flicker = 1 + 0.1 * math.noise(now * 3, seed)
	local boil = FireLook.IsBoilover(node)
	-- Vzkypělé palivo vyšlehne, jinak voda plamen srazí a roztrhá
	local scale = if boil then 1 + 0.6 * wet else 1 - 0.5 * wet + 0.22 * wet * math.noise(now * 7, seed + 9)
	local fire = node:FindFirstChildOfClass("Fire")
	if fire and fire.Enabled then
		local cool = if boil then 0 else wet
		-- U louže nese hlavní část ohně plocha plamenů, prostřední plamen je proto menší
		fire.Size = math.clamp(FireLook.FlameSize(node) * (if pool then 0.65 else 1) * scale * flicker, 2, 26)
		fire.Heat = 12 - 6 * cool
		fire.Color = FLAME:Lerp(FLAME_WET, cool)
		fire.SecondaryColor = FLAME_EDGE:Lerp(FLAME_EDGE_WET, cool)
	end
	if pool then
		local area = node.Size.X * node.Size.Z
		local burning = node:GetAttribute("Active") == true
		setRate(pool, if burning then area * 2.4 * math.clamp(FireLook.FlameSize(node) / 9, 0.3, 1.2) * math.max(scale, 0.3) else 0)
	end
	local smoke = node:FindFirstChildOfClass("Smoke")
	if smoke and smoke.Enabled then
		smoke.Color = SMOKE:Lerp(SMOKE_WET, wet)
		smoke.Opacity = 0.45 + 0.25 * wet
		smoke.RiseVelocity = 6 + 4 * wet
		smoke.Size = 4 + 4 * wet
	end
	local light = node:FindFirstChildOfClass("PointLight")
	if light and light.Enabled then
		light.Brightness = 0.9 * scale * (1 + 0.35 * math.noise(now * 6, seed + 3))
	end
	-- Plameny z okna kuchyně patří ke kuchyňskému ohnisku
	if node.Name == "KitchenFire" then
		local jet = node.Parent and node.Parent:FindFirstChild("KitchenWindowJet")
		local flame = jet and jet:FindFirstChild("PlamenOkna")
		if flame and flame:IsA("ParticleEmitter") then
			flame.Rate = 60 * math.clamp(FireLook.FlameSize(node) / 11 * (1 - 0.8 * wet), 0.1, 1.2)
		end
	end
end

local function step(part: BasePart, fx: Effect, dt: number, now: number)
	local target = FireLook.WaterStrength(part)
	if target > fx.Wet then
		fx.Wet = math.min(target, fx.Wet + dt / WET_SEC)
	else
		fx.Wet = math.max(target, fx.Wet - dt / DRY_SEC)
	end
	local heat = surfaceHeat(part)
	local minHeat = if CollectionService:HasTag(part, "LpgValve") or CollectionService:HasTag(part, "AcetyleneBottle") then 38.0 else STEAM_FROM
	local hot = if heat > minHeat then math.clamp(0.35 + (heat - minHeat) / 300, 0, 1) else 0
	local isFire = fx.Smoke ~= nil
	local active = part:GetAttribute("Active") == true

	setRate(fx.Steam, fx.Wet * hot * (if isFire then 42 else 36))
	setRate(fx.Smoke, fx.Wet * hot * (if active then 20 else 10))
	setRate(fx.Spray, if target > 0 then 70 * target else 0)
	if isFire then
		if fx.WasActive and not active and fx.Wet > 0.15 then
			fx.Steam:Emit(28) -- poslední oblak páry ve chvíli, kdy plamen zhasne
		end
		stepFlame(part, fx.Pool, fx.Wet, fx.Seed, now)
	end
	fx.WasActive = active
end

function FireEffectsController.Init()
	RunService.RenderStepped:Connect(function(dt)
		local now = os.clock()
		for _, node in ipairs(CollectionService:GetTagged("FireNode")) do
			if node:IsA("BasePart") and not effects[node] then
				effects[node] = create(node)
			end
		end
		-- Horký plech, nádrž a kouřová vrstva dostanou efekt až při prvním zásahu
		for _, tag in ipairs({ "ThermalTarget", "CompartmentZone" }) do
			for _, part in ipairs(CollectionService:GetTagged(tag)) do
				if part:IsA("BasePart") and not effects[part] and num(part, "WaterLpm") > 0 then
					effects[part] = create(part)
				end
			end
		end
		for part, fx in pairs(effects) do
			if part:IsDescendantOf(Workspace) then
				step(part, fx, dt, now)
			else
				effects[part] = nil
			end
		end
	end)
end

return FireEffectsController
