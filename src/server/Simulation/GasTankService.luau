--!strict
-- Nádrž LPG v hořícím autě (BŘ ML D.5): ohřev, pojistný ventil, výbušný oblak a roztržení nádrže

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

local GasTankService = {}

local STEP = 0.25

local function num(inst: Instance, name: string): number
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

-- Zraní všechny v dosahu, se vzdáleností slábne
local function blast(center: Vector3, radius: number, damage: number)
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char.PrimaryPart
		if hum and hrp then
			local d = (hrp.Position - center).Magnitude
			if d < radius then
				hum:TakeDamage(damage * (1 - 0.8 * d / radius))
			end
		end
	end
end

local function fireball(pos: Vector3, radius: number)
	local exp = Instance.new("Explosion")
	exp.Position = pos
	exp.BlastRadius = radius
	exp.BlastPressure = 0
	exp.DestroyJointRadiusPercent = 0
	exp.ExplosionType = Enum.ExplosionType.NoCraters
	exp.Parent = Workspace
end

local function relight(node: BasePart)
	node:SetAttribute("Heat", 600)
	node:SetAttribute("Active", true)
end

local function announce(title: string, text: string)
	InstructorService.LogEvent(text)
	for _, p in ipairs(Players:GetPlayers()) do
		InstructorService.Notify(p, title, text)
	end
end

local function rupture(car: Model, tank: BasePart, node: BasePart)
	car:SetAttribute("TankRuptured", true)
	tank:SetAttribute("GasLeft", 0)
	tank:SetAttribute("ReliefOpen", false)
	tank:SetAttribute("GasCloud", 0)
	tank.Transparency = 1
	node:SetAttribute("Leaking", false)
	node:SetAttribute("Fuel", 0)
	local prompt = tank:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = false
	end
	fireball(tank.Position, 14)
	fireball(tank.Position + Vector3.new(0, 5, 0), 18)
	blast(tank.Position, Config.Lpg.BLEVE_RADIUS, Config.Lpg.BLEVE_DAMAGE)
	-- Tlaková vlna otevře kufr a ohoří záď
	for _, part in ipairs(car:GetDescendants()) do
		if part:IsA("BasePart") and part.Transparency < 1 and not CollectionService:HasTag(part, "FireNode") then
			if (part.Position - tank.Position).Magnitude < 4 then
				part.Color = part.Color:Lerp(Color3.fromRGB(20, 18, 17), 0.85)
			end
		end
	end
	InstructorService.TriggerRule("LPG_BLEVE")
end

local function stepTank(car: Model, tank: BasePart, node: BasePart, dt: number)
	local cfg = Config.Lpg
	local temp = num(tank, "SurfaceTemp")
	local gas = num(tank, "GasLeft")
	local closed = car:GetAttribute("GasValveClosed") == true
	local otherFire = false

	-- 1. Ohřev od hořících ohnisek auta
	local heating = 0.0
	for _, f in ipairs(car:GetChildren()) do
		if CollectionService:HasTag(f, "FireNode") and f:GetAttribute("Active") == true then
			heating += (cfg.HEAT_BY_FIRE[f.Name] or 0) :: number
			if f ~= node then
				otherFire = true
			end
		end
	end
	temp += (if heating > 0 then heating else -cfg.NATURAL_COOLING) * dt
	temp = math.max(Config.Fire.TEMP_AMBIENT, temp)
	tank:SetAttribute("SurfaceTemp", temp)

	-- 2. Pojistný ventil: otevře při přehřátí, zavře až po ochlazení
	local relief = tank:GetAttribute("ReliefOpen") == true
	if gas <= 0 then
		relief = false
	elseif not relief and temp >= Config.Fire.TEMP_LPG_RELIEF then
		relief = true
		InstructorService.TriggerRule("LPG_BLEVE_RISK")
	elseif relief and temp <= Config.Fire.TEMP_LPG_RESEAT then
		relief = false
		InstructorService.LogEvent("Nádrž LPG ochlazena, pojistný ventil se zavřel.")
	end
	tank:SetAttribute("ReliefOpen", relief)

	-- 3. Úbytek plynu; po uzavření multiventilu uniká jen přes pojistný ventil
	local leaking = gas > 0 and (not closed or relief)
	if leaking then
		local before = gas
		local burningNow = node:GetAttribute("Active") == true
		gas -= ((if closed then 0 else cfg.LEAK_PER_SEC) + (if relief then cfg.RELIEF_PER_SEC else 0)) * dt
		if gas <= 0 then
			gas = 0
			leaking = false
			local prompt = tank:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt.Enabled = false
			end
			if burningNow then
				car:SetAttribute("GasBurnedOut", true)
				announce("Nádrž LPG", "Plyn z nádrže LPG kontrolovaně vyhořel, nádrž je prázdná.")
			else
				InstructorService.LogEvent("Plyn z nádrže LPG unikl, únik skončil.")
			end
		elseif burningNow then
			for _, mark in ipairs({ 75, 50, 25 }) do
				if before > mark and gas <= mark then
					announce("Nádrž LPG", string.format("Plyn kontrolovaně vyhořívá, v nádrži zbývá asi %d %%. Nádrž dál chlaďte.", mark))
				end
			end
		end
		tank:SetAttribute("GasLeft", gas)
	end
	node:SetAttribute("Leaking", leaking)
	if leaking then
		node:SetAttribute("Fuel", 100)
	else
		-- Zbytek plynu v potrubí dohoří
		node:SetAttribute("Fuel", math.max(0, num(node, "Fuel") - 20 * dt))
	end

	-- 4. Únik bez plamene tvoří výbušný oblak
	local burning = node:GetAttribute("Active") == true
	local cloud = num(tank, "GasCloud")
	if leaking and not burning then
		cloud = math.min(1, cloud + dt / cfg.CLOUD_FILL_SEC)
		InstructorService.TriggerRule("LPG_FLAME_OUT")
		if cloud >= 1 and otherFire then
			cloud = 0
			fireball(tank.Position, 9)
			blast(tank.Position, cfg.CLOUD_RADIUS, cfg.CLOUD_DAMAGE)
			relight(node)
			InstructorService.TriggerRule("LPG_CLOUD_EXPLOSION")
		end
	else
		cloud = math.max(0, cloud - dt / cfg.CLOUD_CLEAR_SEC)
	end
	tank:SetAttribute("GasCloud", cloud)

	-- 5. Výšleh z pojistného ventilu míří šikmo dozadu od auta
	local jet = tank:FindFirstChild("ReliefJet")
	local jetOn = relief and burning
	if jet then
		for _, fx in ipairs(jet:GetChildren()) do
			if fx:IsA("ParticleEmitter") or fx:IsA("PointLight") then
				fx.Enabled = jetOn
			end
		end
	end
	local vapour = tank:FindFirstChild("GasVapour", true)
	if vapour and vapour:IsA("ParticleEmitter") then
		vapour.Enabled = leaking and not burning
	end
	if jetOn and jet and jet:IsA("Attachment") then
		local origin, dir = jet.WorldPosition, jet.WorldCFrame.LookVector
		for _, p in ipairs(Players:GetPlayers()) do
			local char = p.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and char.PrimaryPart
			if hum and hrp then
				local rel = hrp.Position - origin
				local along = rel:Dot(dir)
				if along > 0 and along < cfg.JET_LENGTH and (rel - dir * along).Magnitude < cfg.JET_RADIUS then
					hum:TakeDamage(cfg.JET_DAMAGE * dt)
					InstructorService.TriggerRule("LPG_RELIEF_JET", p)
				end
			end
		end
	end

	-- 6. Bez chlazení se nádrž roztrhne
	if gas > 0 and temp >= Config.Fire.TEMP_LPG_BLEVE then
		rupture(car, tank, node)
	end
end

function GasTankService.Init()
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
		for _, tank in ipairs(CollectionService:GetTagged("LpgValve")) do
			local car = tank:FindFirstAncestor("ScenarioCar")
			local node = car and car:FindFirstChild("LpgTankFire")
			if
				tank:IsA("BasePart")
				and car
				and car:IsA("Model")
				and car:IsDescendantOf(Workspace)
				and node
				and node:IsA("BasePart")
				and car:GetAttribute("TankRuptured") ~= true
			then
				stepTank(car, tank, node, stepDt)
			end
		end
	end)
end

return GasTankService
