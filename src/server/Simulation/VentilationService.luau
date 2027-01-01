--!strict
-- Přetlaková ventilace (PPV) dle BŘ ML P.9 a odvod kouře z uzavřeného prostoru

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Zones = require(Shared:WaitForChild("Zones"))

local Core = script.Parent.Parent:WaitForChild("Core")
local RoleService = require(Core:WaitForChild("RoleService"))
local InstructorService = require(Core:WaitForChild("InstructorService"))
local ModelKit = require(Core:WaitForChild("ModelKit"))

local VentilationService = {}

-- Vrtule, mřížka a proud vzduchu; vrtulí otáčí klient (FanController)
local function dress(ppv: Model, body: BasePart)
	local k = ModelKit.new(ppv, body.CFrame * CFrame.Angles(0, math.rad(-90), 0)) -- vzduch fouká k -Z
	local dark, steel = Color3.fromRGB(24, 26, 30), Color3.fromRGB(150, 155, 163)
	local flat: ModelKit.Opts = { Shadow = false }
	local axis = CFrame.Angles(0, math.rad(90), 0)
	for _, side in ipairs({ -1, 1 }) do
		k:cyl("Tunel", 0.02, 2.06, CFrame.new(0, 0, side * 0.61) * axis, dark, nil, flat)
		for i = 0, 4 do
			local blade = k:block("Vrtule", Vector3.new(0.26, 0.86, 0.03), CFrame.new(0, 0, side * 0.64) * CFrame.Angles(0, 0, i * math.rad(72)) * CFrame.new(0, 0.55, 0), steel, Enum.Material.Metal, flat)
			CollectionService:AddTag(blade, "PPV_Vrtule")
		end
		for i = 0, 2 do
			k:block("Mrizka", Vector3.new(2.2, 0.03, 0.03), CFrame.new(0, 0, side * 0.7) * CFrame.Angles(0, 0, i * math.rad(60)), dark, Enum.Material.Metal, flat)
		end
	end
	local lamp = k:block("Kontrolka", Vector3.new(0.16, 0.12, 0.16), CFrame.new(0.9, 0.95, 0), Color3.fromRGB(120, 20, 20), Enum.Material.Neon, flat)
	local mouth = k:block("Vyfuk", Vector3.new(1.6, 1.6, 0.1), CFrame.new(0, 0, -0.75), dark, nil, { Trans = 1, Shadow = false })
	local air = Instance.new("ParticleEmitter")
	air.EmissionDirection = Enum.NormalId.Front
	air.Color = ColorSequence.new(Color3.fromRGB(225, 232, 240))
	air.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.86), NumberSequenceKeypoint.new(1, 1) })
	air.Size = NumberSequence.new(0.5, 1.8)
	air.Speed = NumberRange.new(14, 18)
	air.Lifetime = NumberRange.new(0.5, 0.8)
	air.SpreadAngle = Vector2.new(9, 9)
	air.Rate = 26
	air.Enabled = false
	air.Parent = mouth
	return lamp, air
end

-- Vypínač ventilátoru, který někdo právě postavil na zem
local function bindFan(ppv: Model)
	local body = ppv.PrimaryPart
	if not body or ppv:GetAttribute("Bound") then
		return
	end
	local prompt: ProximityPrompt? = nil
	for _, child in ipairs(body:GetChildren()) do
		if child:IsA("ProximityPrompt") and child.KeyboardKeyCode == Enum.KeyCode.E then
			prompt = child
		end
	end
	if not prompt then
		return
	end
	local switch = prompt
	ppv:SetAttribute("Bound", true)
	local lamp, air = dress(ppv, body)
	switch.ObjectText = "Přetlakový ventilátor"
	local function show()
		local on = ppv:GetAttribute("FanRunning") == true
		switch.ActionText = if on then "Vypnout ventilátor" else "Zapnout ventilátor"
		lamp.Color = if on then Color3.fromRGB(60, 255, 110) else Color3.fromRGB(120, 20, 20)
		air.Enabled = on
	end
	show()
	ppv:GetAttributeChangedSignal("FanRunning"):Connect(show)
	switch.Triggered:Connect(function(player)
		if not RoleService.CanPerform(player, "Ventilation") then
			return
		end
		local on = ppv:GetAttribute("FanRunning") ~= true
		ppv:SetAttribute("FanRunning", on)
		InstructorService.LogEvent(if on then "PPV ventilátor spuštěn." else "PPV ventilátor zastaven.")
	end)
end

function VentilationService.Init()
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.5 then
			return
		end
		local stepDt = accum
		accum = 0.0

		local active = Workspace:FindFirstChild("ActiveScenario")
		if not active then
			return
		end
		local ppv = active:FindFirstChild("PlacedPPV")
		if ppv and ppv:IsA("Model") then
			bindFan(ppv)
		end
		local fanRunning = ppv and ppv:GetAttribute("FanRunning") == true

		-- BŘ ML P.34 odst. 7f: nasazení PPV při požáru hořlavých prachů rozvíří prach a způsobí výbuch
		local factory = active:FindFirstChild("ScenarioFactory")
		if fanRunning and ppv and ppv.PrimaryPart and factory and factory:IsA("Model") and factory.PrimaryPart and factory:GetAttribute("Variant") == "Prach" and factory:GetAttribute("FiresDone") ~= true then
			if (ppv.PrimaryPart.Position - factory.PrimaryPart.Position).Magnitude < 45 then
				InstructorService.TriggerRule("DUST_EXPLOSION_PPV")
				local exp = Instance.new("Explosion")
				exp.Position = factory.PrimaryPart.Position + Vector3.new(0, 2, 0)
				exp.BlastRadius = 14
				exp.BlastPressure = 0
				exp.DestroyJointRadiusPercent = 0
				exp.ExplosionType = Enum.ExplosionType.NoCraters
				exp.Parent = Workspace
				ppv:SetAttribute("FanRunning", false)
				fanRunning = false
			end
		end

		for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
			if not zone:IsA("BasePart") then
				continue
			end
			local hasIntake, hasExhaust = Zones.Openings(zone.Parent)
			local smoke = (zone:GetAttribute("SmokeDensity") or 0) :: number
			local gasTemp = (zone:GetAttribute("CeilingGasTemp") or Config.Fire.TEMP_AMBIENT) :: number

			if fanRunning and ppv and ppv.PrimaryPart then
				local nearDoor = (ppv.PrimaryPart.Position - zone.Position).Magnitude < 26
				if nearDoor then
					if not hasExhaust then
						InstructorService.TriggerRule("PPV_NO_EXHAUST")
					elseif hasIntake and hasExhaust then
						-- Účinné odvětrání (BŘ ML P.9)
						zone:SetAttribute("SmokeDensity", math.max(0.0, smoke - 0.14 * stepDt))
						zone:SetAttribute("CeilingGasTemp", math.max(Config.Fire.TEMP_AMBIENT, gasTemp - 32.0 * stepDt))
						zone:SetAttribute("IsVentilated", true)
					end
				end
			elseif hasExhaust and not hasIntake then
				-- Otevřené okno vypouští horké zplodiny, snižuje riziko backdraftu
				zone:SetAttribute("SmokeDensity", math.max(0.0, smoke - 0.012 * stepDt))
				zone:SetAttribute("CeilingGasTemp", math.max(Config.Fire.TEMP_AMBIENT, gasTemp - 5.0 * stepDt))
			elseif hasIntake and hasExhaust then
				-- Pomalé přirozené větrání
				zone:SetAttribute("SmokeDensity", math.max(0.0, smoke - 0.02 * stepDt))
			end
		end
	end)
end

return VentilationService
