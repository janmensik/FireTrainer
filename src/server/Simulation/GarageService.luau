--!strict
-- Uzavřená garáž: riziko a průběh backdraftu (BŘ ML P.14) a vynesení zachraňované osoby

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ground = require(Shared:WaitForChild("Ground"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))
local VictimBuilder = require(Core:WaitForChild("VictimBuilder"))

local NozzleServerService = require(script.Parent:WaitForChild("NozzleServerService"))

local GarageService = {}

local CARRY_SPEED = 9
local carriers: { [BasePart]: { Player: Player, Char: Model, Speed: number, LastPos: Vector3 } } = {}

local function zoneOf(inst: Instance): BasePart?
	local garage = inst:FindFirstAncestor("ScenarioGarage")
	local house = inst:FindFirstAncestor("ScenarioHouse")
	local zone = if garage
		then garage:FindFirstChild("CompartmentZone")
		elseif house then house:FindFirstChild("ZoneGround")
		else nil
	return if zone and zone:IsA("BasePart") then zone else nil
end

function GarageService.IsInside(pos: Vector3, zone: BasePart, margin: number): boolean
	local p = zone.CFrame:PointToObjectSpace(pos)
	return math.abs(p.X) < zone.Size.X / 2 + margin and math.abs(p.Z) < zone.Size.Z / 2 + margin
end

local function currentRisk(zone: BasePart): number
	local cfg = Config.Backdraft
	local temp = (zone:GetAttribute("CeilingGasTemp") or 0) :: number
	local smoke = (zone:GetAttribute("SmokeDensity") or 0) :: number
	return math.clamp((temp - cfg.MIN_GAS_TEMP) / (cfg.FULL_GAS_TEMP - cfg.MIN_GAS_TEMP), 0, 1) * smoke
end

local function flash(door: BasePart, doorFrame: CFrame, zone: BasePart, risk: number)
	local cfg = Config.Backdraft
	-- Plamen míří ven z garáže (osa +Z vrat)
	local out = doorFrame.ZVector
	for i = 0, 2 do
		local exp = Instance.new("Explosion")
		exp.Position = doorFrame.Position + out * (2 + i * 4.5)
		exp.BlastRadius = 9
		exp.BlastPressure = 0
		exp.DestroyJointRadiusPercent = 0
		exp.ExplosionType = Enum.ExplosionType.NoCraters
		exp.Parent = Workspace
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char.PrimaryPart
		if hum and hrp then
			local rel = doorFrame:PointToObjectSpace(hrp.Position)
			local inFront = math.abs(rel.X) < cfg.HALF_WIDTH and rel.Z > 0 and rel.Z < cfg.LENGTH
			if inFront or GarageService.IsInside(hrp.Position, zone, 0) then
				local dmg = cfg.DAMAGE * risk
				if inFront then
					dmg *= 1 - 0.6 * rel.Z / cfg.LENGTH
				end
				if NozzleServerService.IsPlayerProvidingShield(p) then
					dmg *= Config.Fire.RADIANT_SHIELD_FACTOR
				end
				hum:TakeDamage(dmg)
			end
		end
	end
	-- Část nahromaděných zplodin vyhoří, požár uvnitř se naplno rozhoří
	zone:SetAttribute("SmokeDensity", 0.6)
	zone:SetAttribute("CeilingGasTemp", 520)
	zone:SetAttribute("BackdraftHappened", true)
	InstructorService.TriggerRule("BACKDRAFT")
end

-- Volá se při otevření vrat; doorFrame je poloha vrat před otevřením
function GarageService.OnDoorOpened(door: BasePart, doorFrame: CFrame)
	local zone = zoneOf(door)
	if not zone then
		return
	end
	local risk = currentRisk(zone)
	if risk < Config.Backdraft.TRIGGER_RISK then
		InstructorService.LogEvent("Garáž otevřena po snížení teploty a kouře, k backdraftu nedošlo.")
		return
	end
	task.delay(Config.Backdraft.DELAY_SEC, function()
		if door:IsDescendantOf(Workspace) then
			flash(door, doorFrame, zone, risk)
		end
	end)
end

-- Hasič si osobu naloží na záda a nese ji ven
function GarageService.PickUpVictim(player: Player, victim: BasePart): boolean
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char.PrimaryPart
	if not char or not hum or not hrp or carriers[victim] then
		return false
	end
	carriers[victim] = { Player = player, Char = char, Speed = hum.WalkSpeed, LastPos = hrp.Position }
	victim.CanCollide = false
	victim.Massless = true
	VictimBuilder.SetPose(victim, "Carried")
	victim.CFrame = hrp.CFrame * CFrame.new(0, 1.3, 1.1) * CFrame.Angles(0, math.rad(90), 0)
	local weld = Instance.new("WeldConstraint")
	weld.Name = "CarryWeld"
	weld.Part0 = hrp
	weld.Part1 = victim
	weld.Parent = victim
	victim.Anchored = false
	hum.WalkSpeed = CARRY_SPEED
	InstructorService.LogEvent(string.format("%s našel osobu a vynáší ji ven.", player.Name))
	return true
end

local function putDown(victim: BasePart, pos: Vector3)
	local weld = victim:FindFirstChild("CarryWeld")
	if weld then
		weld:Destroy()
	end
	victim.Anchored = true
	victim.CFrame = CFrame.new(pos.X, Ground.Snap(pos).Y + 0.5, pos.Z)
	VictimBuilder.SetPose(victim, "Lying")
	local info = carriers[victim]
	carriers[victim] = nil
	local hum = info and info.Char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = info.Speed
	end
end

local function updateCarry()
	for victim, info in pairs(carriers) do
		if not victim:IsDescendantOf(Workspace) then
			-- Změna scénáře během nesení
			local hum = info.Char:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.WalkSpeed = info.Speed
			end
			carriers[victim] = nil
			continue
		end
		local hrp = info.Char.PrimaryPart
		local hum = info.Char:FindFirstChildOfClass("Humanoid")
		local zone = zoneOf(victim)
		if not hrp or not hum or hum.Health <= 0 or not info.Char:IsDescendantOf(Workspace) then
			putDown(victim, info.LastPos)
			local prompt = victim:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt.Enabled = true
			end
			continue
		end
		info.LastPos = hrp.Position
		if zone and hrp.Position.Y < Ground.UPSTAIRS and not GarageService.IsInside(hrp.Position, zone, 5) then
			putDown(victim, hrp.Position + hrp.CFrame.LookVector * 3)
			victim:SetAttribute("Rescued", true)
			InstructorService.LogEvent(string.format("%s vynesl osobu do bezpečí. Předat zdravotníkům.", info.Player.Name))
		end
	end
end

function GarageService.Init()
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.25 then
			return
		end
		accum = 0.0
		updateCarry()
		for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
			if zone:IsA("BasePart") then
				local smoke = (zone:GetAttribute("SmokeDensity") or 0) :: number
				local risk = currentRisk(zone)
				zone.Transparency = 1 - 0.3 * smoke
				zone:SetAttribute("BackdraftRisk", risk)
				-- Varovný příznak před otevřením: kouř tlačený spárami vrat
				local garage = zone.Parent
				local door = garage and garage:FindFirstChild("MainDoor")
				local seep = door and door:FindFirstChild("SparaKour", true)
				if door and seep and seep:IsA("ParticleEmitter") then
					seep.Enabled = door:GetAttribute("IsOpen") ~= true and risk >= Config.Backdraft.TRIGGER_RISK
				end
			end
		end
	end)
end

return GarageService
