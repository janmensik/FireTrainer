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
	bottle.Transparency = 1
	local exp = Instance.new("Explosion")
	exp.Position = bottle.Position
	exp.BlastRadius = 18
	exp.BlastPressure = 0
	exp.DestroyJointRadiusPercent = 0
	exp.ExplosionType = Enum.ExplosionType.NoCraters
	exp.Parent = Workspace
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char.PrimaryPart
		if hum and hrp then
			local d = (hrp.Position - bottle.Position).Magnitude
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
