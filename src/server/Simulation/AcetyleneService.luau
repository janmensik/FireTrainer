--!strict
-- Tlaková láhev acetylenu v požáru dílny (BŘ ML P.33, N.16):
-- zahřívání od požáru, samovolný tepelný rozklad nad 75 °C, výbuch nad 180 °C
-- a kontrola stability teploty po uhašení.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Arrival = require(Shared:WaitForChild("Arrival"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))

local AcetyleneService = {}

local STEP = 0.25

local function num(inst: Instance, name: string): number
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

local function explode(garage: Model, bottle: BasePart)
	bottle:SetAttribute("Exploded", true)
	garage:SetAttribute("BottleExploded", true)
	local pos = bottle.Position
	bottle.Transparency = 1
	bottle.CanCollide = false
	-- Odstranit všechny díly láhve, aby nic nelevitovalo ve vzduchu
	for _, p in ipairs(CollectionService:GetTagged("AcetylenePart")) do
		if p:IsDescendantOf(garage) then
			p:Destroy()
		end
	end
	-- Ohořelé torzo roztržené láhve na podlaze dílny
	local scorch = Instance.new("Part")
	scorch.Name = "AcetyleneScorch"
	scorch.Shape = Enum.PartType.Cylinder
	scorch.Size = Vector3.new(0.06, 6.2, 6.2)
	scorch.CFrame = CFrame.new(pos.X, 0.43, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
	scorch.Color = Color3.fromRGB(20, 18, 17)
	scorch.Material = Enum.Material.SmoothPlastic
	scorch.Anchored = true
	scorch.CanCollide = false
	scorch.Parent = garage

	local torso = Instance.new("Part")
	torso.Name = "AcetyleneTorso"
	torso.Shape = Enum.PartType.Cylinder
	torso.Size = Vector3.new(2.8, 1.35, 1.15)
	torso.CFrame = CFrame.new(pos.X + 0.5, 0.9, pos.Z + 0.6) * CFrame.Angles(math.rad(12), math.rad(35), math.rad(8))
	torso.Color = Color3.fromRGB(36, 30, 28)
	torso.Material = Enum.Material.Metal
	torso.Anchored = true
	torso.CanCollide = true
	torso.Parent = garage
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(35, 34, 34), Color3.fromRGB(90, 88, 88))
	smoke.Size = NumberSequence.new(1.2, 4.0)
	smoke.Transparency = NumberSequence.new(0.4, 1)
	smoke.Speed = NumberRange.new(3, 6)
	smoke.Lifetime = NumberRange.new(2, 3.5)
	smoke.Rate = 18
	smoke.Parent = torso

	local shard = Instance.new("Part")
	shard.Name = "AcetyleneShard"
	shard.Size = Vector3.new(1.3, 0.14, 0.8)
	shard.CFrame = CFrame.new(pos.X - 1.6, 0.49, pos.Z + 1.4) * CFrame.Angles(0, math.rad(-28), 0)
	shard.Color = Color3.fromRGB(48, 32, 28)
	shard.Material = Enum.Material.Metal
	shard.Anchored = true
	shard.CanCollide = true
	shard.Parent = garage

	local exp = Instance.new("Explosion")
	exp.Position = pos
	exp.BlastRadius = 18
	exp.BlastPressure = 0
	exp.DestroyJointRadiusPercent = 0
	exp.ExplosionType = Enum.ExplosionType.NoCraters
	exp.Parent = Workspace
	task.delay(0.18, function()
		local exp2 = Instance.new("Explosion")
		exp2.Position = pos + Vector3.new(0, 1.5, 0)
		exp2.BlastRadius = 14
		exp2.BlastPressure = 0
		exp2.DestroyJointRadiusPercent = 0
		exp2.ExplosionType = Enum.ExplosionType.NoCraters
		exp2.Parent = Workspace
	end)
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char.PrimaryPart
		if hum and hrp then
			local d = (hrp.Position - pos).Magnitude
			if d < 28 then
				hum:TakeDamage(95 * (1 - 0.75 * d / 28))
			end
		end
	end
	InstructorService.TriggerRule("ACETYLENE_EXPLOSION")
end

local function stepBottle(garage: Model, bottle: BasePart, dt: number)
	if bottle:GetAttribute("Exploded") == true then
		return
	end
	local cfg = Config.Acetylene
	local temp = num(bottle, "SurfaceTemp")
	local activeFires = 0
	for _, child in ipairs(garage:GetChildren()) do
		if CollectionService:HasTag(child, "FireNode") and child:GetAttribute("Active") == true then
			activeFires += 1
		end
	end

	local door = garage:FindFirstChild("MainDoor")
	local doorOpen = door ~= nil and door:GetAttribute("IsOpen") == true
	local delta = activeFires * cfg.HEAT_PER_FIRE * (if doorOpen then 1 else cfg.CLOSED_FACTOR)
	if temp >= cfg.DECOMP_TEMP then
		delta += cfg.SELF_HEAT_RATE
	elseif activeFires == 0 then
		delta -= cfg.COOLING_RATE
	end
	temp = math.max(Config.Fire.TEMP_AMBIENT, temp + delta * dt)
	-- Dokud jsou vrata zavřená, láhev se rozehřeje (viditelné na termokameře), ale předčasně nevybuchne
	if not doorOpen then
		temp = math.min(temp, cfg.DECOMP_TEMP - 5)
	end
	bottle:SetAttribute("SurfaceTemp", temp)
	garage:SetAttribute("BottleTemp", math.round(temp))

	if temp >= cfg.EXPLODE_TEMP then
		explode(garage, bottle)
		return
	end

	if temp >= cfg.HOT_WARN_TEMP then
		for _, p in ipairs(Players:GetPlayers()) do
			local hrp = p.Character and p.Character.PrimaryPart
			if hrp and (hrp.Position - bottle.Position).Magnitude < 12 then
				InstructorService.TriggerRule("ACETYLENE_HOT_NEAR", p)
			end
		end
	end

	if garage:GetAttribute("FiresDone") == true and temp <= cfg.SAFE_TEMP then
		local watch = num(garage, "AcetyleneWatchSec") + dt
		garage:SetAttribute("AcetyleneWatchSec", watch)
		if watch >= cfg.WATCH_SEC and garage:GetAttribute("BottleDone") ~= true then
			garage:SetAttribute("BottleDone", true)
			InstructorService.LogEvent("Acetylenová láhev je ochlazená a její teplota nestoupá (BŘ ML P.33).")
		end
	else
		garage:SetAttribute("AcetyleneWatchSec", 0)
	end
end

function AcetyleneService.Init()
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < STEP then
			return
		end
		local stepDt = accum
		accum = 0.0
		if Arrival.EnRoute() then
			return
		end
		local active = Workspace:FindFirstChild("ActiveScenario")
		local garage = active and active:FindFirstChild("ScenarioGarage")
		local bottle = garage and garage:FindFirstChild("AcetyleneBottle")
		if garage and garage:IsA("Model") and bottle and bottle:IsA("BasePart") then
			stepBottle(garage, bottle, stepDt)
		end
	end)
end

return AcetyleneService
