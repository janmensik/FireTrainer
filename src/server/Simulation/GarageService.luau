--!strict
-- Uzavřená garáž: riziko a průběh backdraftu (BŘ ML P.14). Ve všech scénářích také vynesení
-- zachraňované osoby a její předání na nosítka záchranné služby.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local RadioCatalog = require(Shared:WaitForChild("RadioCatalog"))
local Ground = require(Shared:WaitForChild("Ground"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))
local EquipmentService = require(Core:WaitForChild("EquipmentService"))
local VictimBuilder = require(Core:WaitForChild("VictimBuilder"))

local NozzleServerService = require(script.Parent:WaitForChild("NozzleServerService"))

local GarageService = {}

export type CarryMode = "Arms" | "Drag"

local CARRY_SPEED: { [CarryMode]: number } = { Arms = 6.5, Drag = 9.0 }
local LAY_AHEAD = 2.6 -- studs před hasičem, kam se osoba pokládá

-- Nosítka (StretcherService): komu je hráč právě přinesl, tomu z nich osobu sundá a vrátí ji
GarageService.PatientFromStretcher = nil :: ((player: Player, bed: BasePart) -> BasePart?)?

type Carrier = { Player: Player, Char: Model, Speed: number, LastFrame: CFrame, NoTools: RBXScriptConnection }
local carriers: { [BasePart]: Carrier } = {}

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
	-- Nejdřív se z vrat valí hustý černý dým jako varování před backdraftem
	local pre = Instance.new("Attachment")
	pre.Name = "BackdraftPreSmoke"
	pre.WorldPosition = doorFrame.Position
	pre.Parent = Workspace.Terrain
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(16, 16, 18), Color3.fromRGB(36, 34, 34))
	smoke.Size = NumberSequence.new(3.0, 8.5)
	smoke.Transparency = NumberSequence.new(0.15, 0.95)
	smoke.EmissionDirection = Enum.NormalId.Back
	smoke.SpreadAngle = Vector2.new(40, 22)
	smoke.Speed = NumberRange.new(9, 15)
	smoke.Lifetime = NumberRange.new(2.0, 3.2)
	smoke.Rate = 75
	smoke.Parent = pre
	pre.WorldCFrame = doorFrame

	task.delay(Config.Backdraft.DELAY_SEC, function()
		smoke.Enabled = false
		task.delay(3, function()
			pre:Destroy()
		end)
		if door:IsDescendantOf(Workspace) then
			flash(door, doorFrame, zone, risk)
		end
	end)
end

function GarageService.SetVictimPrompts(victim: BasePart, enabled: boolean)
	for _, prompt in ipairs(victim:GetChildren()) do
		if prompt:IsA("ProximityPrompt") then
			prompt.Enabled = enabled
		end
	end
end

-- Poloha osoby vůči hasiči: napříč v náruči před hrudníkem, nebo tažená po zemi hlavou k němu
local function carryOffset(mode: CarryMode, hum: Humanoid, root: BasePart): CFrame
	if mode == "Drag" then
		local floor = -(hum.HipHeight + root.Size.Y / 2)
		return CFrame.new(0, floor + 0.55, 3.15)
	end
	return CFrame.new(0, 0.62, -1.3) * CFrame.Angles(0, math.rad(-90), 0)
end

-- Obě ruce drží osobu nebo nosítka, nářadí si hasič do té doby nevezme
function GarageService.LockHands(player: Player, char: Model, hum: Humanoid, title: string, text: string): RBXScriptConnection
	hum:UnequipTools()
	return char.ChildAdded:Connect(function(child)
		if child:IsA("Tool") then
			task.defer(function()
				hum:UnequipTools()
			end)
			InstructorService.Notify(player, title, text)
		end
	end)
end

-- Hasič vezme osobu do náruče před sebe, nebo ji táhne po zemi, až k vozu záchranné služby
function GarageService.PickUpVictim(player: Player, victim: BasePart, mode: CarryMode): boolean
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char.PrimaryPart
	if not char or not hum or not hrp or hum.Health <= 0 or carriers[victim] or char:GetAttribute("CarryMode") then
		return false
	end
	local full = EquipmentService.HandsFull(player)
	if full then
		InstructorService.Notify(player, "Záchrana osoby", full .. ": na osobu potřebujete obě ruce. Nejdřív to odložte na zem (G).")
		return false
	end
	local noTools = GarageService.LockHands(player, char, hum, "Záchrana osoby", "Máte plné ruce. Osobu nejdřív položte (G).")
	carriers[victim] = { Player = player, Char = char, Speed = hum.WalkSpeed, LastFrame = hrp.CFrame, NoTools = noTools }
	GarageService.SetVictimPrompts(victim, false)
	victim.CanCollide = false
	victim.Massless = true
	VictimBuilder.SetPose(victim, if mode == "Drag" then "Dragged" else "Carried")
	victim.CFrame = hrp.CFrame * carryOffset(mode, hum, hrp)
	local weld = Instance.new("WeldConstraint")
	weld.Name = "CarryWeld"
	weld.Part0 = hrp
	weld.Part1 = victim
	weld.Parent = victim
	victim.Anchored = false
	hum.WalkSpeed = CARRY_SPEED[mode]
	hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	char:SetAttribute("CarryMode", mode) -- polohu paží podle toho kreslí CarryController
	if mode == "Drag" and victim:GetAttribute("IsFirefighter") ~= true then
		victim:SetAttribute("DragInjured", true)
		InstructorService.TriggerRule("VICTIM_DRAG_INJURY", player)
	end
	InstructorService.LogEvent(string.format(if mode == "Drag" then "%s táhne osobu do bezpečí." else "%s vzal osobu do náruče a vynáší ji.", player.Name))
	return true
end

local function endCarry(victim: BasePart, info: Carrier)
	carriers[victim] = nil
	info.NoTools:Disconnect()
	info.Char:SetAttribute("CarryMode", nil)
	local hum = info.Char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = info.Speed
		hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, true)
	end
end

-- Uvolní osobu z náruče nebo z nosítek a uloží ji na dané místo
function GarageService.LayAt(victim: BasePart, place: CFrame)
	local weld = victim:FindFirstChild("CarryWeld")
	if weld then
		weld:Destroy()
	end
	victim.Anchored = true
	victim.CFrame = place
	VictimBuilder.SetPose(victim, "Lying")
end

local function release(victim: BasePart, info: Carrier, place: CFrame)
	GarageService.LayAt(victim, place)
	endCarry(victim, info)
end

-- Osobu, kterou hráč právě nese nebo táhne, mu vezme z rukou (přendání na nosítka)
function GarageService.TakeFromHands(player: Player): BasePart?
	for victim, info in pairs(carriers) do
		if info.Player == player and victim:IsDescendantOf(Workspace) then
			release(victim, info, victim.CFrame)
			return victim
		end
	end
	return nil
end

-- Položí osobu na zem před hasiče; těsně u zdi zůstane u jeho nohou
local function layOnGround(victim: BasePart, info: Carrier)
	local at = info.LastFrame
	local look = at.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.01 then look.Unit else -Vector3.zAxis
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { info.Char :: Instance, victim }
	params.RespectCanCollide = true
	local pos = at.Position
	if not Workspace:Raycast(pos, look * (LAY_AHEAD + 1), params) then
		pos += look * LAY_AHEAD
	end
	local ground = Vector3.new(pos.X, Ground.Snap(pos).Y + 0.5, pos.Z)
	release(victim, info, CFrame.lookAt(ground, ground + look:Cross(Vector3.yAxis)))
	GarageService.SetVictimPrompts(victim, true)
end

-- Osoba je mimo nebezpečí, ale hasič ji nese dál až k záchrance
local function reachedSafety(victim: BasePart, player: Player)
	if victim:GetAttribute("OutOfDanger") ~= true then
		victim:SetAttribute("OutOfDanger", true)
		InstructorService.LogEvent(string.format("%s vynesl osobu z nebezpečí.", player.Name))
		InstructorService.Notify(player, "Záchrana osoby", if RadioCatalog.Called("Ambulance")
			then "Osoba je z nejhoršího venku. Odneste ji na nosítka k vozu záchranné služby."
			else "Osoba je z nejhoršího venku. Velitel ať přivolá záchrannou službu vysílačkou (klávesa 1).")
	end
end

-- Pozná, že je osoba na místě pos už mimo nebezpečí
function GarageService.CheckSafety(victim: BasePart, pos: Vector3, player: Player)
	-- Venkovní nebezpečná zóna: osoba je z nebezpečí venku za jejím poloměrem
	local center, radius = victim:GetAttribute("DangerCenter"), victim:GetAttribute("DangerRadius")
	if typeof(center) == "Vector3" and typeof(radius) == "number" then
		if ((pos - center) * Vector3.new(1, 0, 1)).Magnitude > radius then
			reachedSafety(victim, player)
		end
		return
	end
	local zone = zoneOf(victim)
	if zone and pos.Y < Ground.UPSTAIRS and not GarageService.IsInside(pos, zone, 5) then
		reachedSafety(victim, player)
	end
end

local function delivered(victim: BasePart, player: Player)
	victim:SetAttribute("OutOfDanger", true)
	victim:SetAttribute("Rescued", true)
	InstructorService.LogEvent(string.format("%s předal osobu zdravotnické záchranné službě.", player.Name))
end

-- Uloží nesenou osobu na nosítka; vrací false, když hráč nikoho nenese
local function handOver(player: Player, bed: BasePart): boolean
	local place = bed.CFrame * CFrame.new(0, bed.Size.Y / 2 + 0.5, 0)
	local patient = if GarageService.PatientFromStretcher then GarageService.PatientFromStretcher(player, bed) else nil
	if patient then
		GarageService.LayAt(patient, place)
		delivered(patient, player)
		return true
	end
	for victim, info in pairs(carriers) do
		if info.Player == player and victim:IsDescendantOf(Workspace) then
			release(victim, info, place)
			delivered(victim, player)
			return true
		end
	end
	InstructorService.Notify(player, "Záchranná služba", "Zdravotníci čekají u nosítek. Přineste jim zachráněnou osobu.")
	return false
end

local function bindBeds()
	for _, bed in ipairs(CollectionService:GetTagged("AmbulanceBed")) do
		local prompt = bed:FindFirstChildOfClass("ProximityPrompt")
		if prompt and bed:IsA("BasePart") and prompt:GetAttribute("Bound") ~= true then
			prompt:SetAttribute("Bound", true)
			prompt.Triggered:Connect(function(player)
				if handOver(player, bed) then
					prompt.Enabled = false
				end
			end)
		end
	end
end

local function updateCarry()
	for victim, info in pairs(carriers) do
		if not victim:IsDescendantOf(Workspace) then
			-- Změna scénáře během nesení
			endCarry(victim, info)
			continue
		end
		local hrp = info.Char.PrimaryPart
		local hum = info.Char:FindFirstChildOfClass("Humanoid")
		if not hrp or not hum or hum.Health <= 0 or not info.Char:IsDescendantOf(Workspace) then
			layOnGround(victim, info)
			continue
		end
		info.LastFrame = hrp.CFrame
		GarageService.CheckSafety(victim, hrp.Position, info.Player)
	end
end

function GarageService.Init()
	-- Klávesa G: hasič položí osobu, kterou nese nebo táhne
	Remotes.Get("LayVictim").OnServerEvent:Connect(function(player)
		for victim, info in pairs(carriers) do
			if info.Player == player and info.Char.PrimaryPart then
				info.LastFrame = info.Char.PrimaryPart.CFrame
				layOnGround(victim, info)
				InstructorService.LogEvent(string.format("%s položil osobu na zem.", player.Name))
				break
			end
		end
	end)

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.25 then
			return
		end
		accum = 0.0
		bindBeds()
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
