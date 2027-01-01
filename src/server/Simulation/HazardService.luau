--!strict
-- Správa nebezpečí na místě zásahu: IDP/SCBA, sálavé teplo, LPG/EV a backdraft v garáži

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Zones = require(Shared:WaitForChild("Zones"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))
local CasBuilder = require(Core:WaitForChild("CasBuilder"))

local FireService = require(script.Parent:WaitForChild("FireService"))
local GarageService = require(script.Parent:WaitForChild("GarageService"))
local NozzleServerService = require(script.Parent:WaitForChild("NozzleServerService"))

local HazardService = {}

local function anyShieldNear(pos: Vector3): boolean
	for _, p in ipairs(Players:GetPlayers()) do
		if NozzleServerService.IsPlayerProvidingShield(p) then
			local hrp = p.Character and p.Character.PrimaryPart
			if hrp and (hrp.Position - pos).Magnitude <= 5.0 then
				return true
			end
		end
	end
	return false
end

-- Sálání neprochází zdmi garáže ani domu
local function behindWall(pos: Vector3, node: BasePart): boolean
	local house = node:FindFirstAncestor("ScenarioHouse")
	if house then
		-- Kolizní díly domu jsou zdi, stropy, zavřené dveře a nerozbitá okna
		local solid = RaycastParams.new()
		solid.FilterType = Enum.RaycastFilterType.Include
		solid.FilterDescendantsInstances = { house }
		solid.RespectCanCollide = true
		return Workspace:Raycast(pos, node.Position - pos, solid) ~= nil
	end
	local garage = node:FindFirstAncestor("ScenarioGarage")
	if not garage then
		return false
	end
	local walls = {}
	for _, part in ipairs(garage:GetChildren()) do
		if string.sub(part.Name, 1, 4) == "Wall" or part:HasTag("GarageDoor") then
			table.insert(walls, part)
		end
	end
	local rc = RaycastParams.new()
	rc.FilterType = Enum.RaycastFilterType.Include
	rc.FilterDescendantsInstances = walls
	return Workspace:Raycast(pos, node.Position - pos, rc) ~= nil
end

-- Zplodiny u hořícího auta; vrací pravidlo, které hráč bez masky porušuje (BŘ ML N.3, D.7)
local function carSmokeRule(car: Instance?, pos: Vector3): string?
	local found: string? = nil
	for _, node in ipairs(if car then car:GetChildren() else {}) do
		if node:IsA("BasePart") and node:HasTag("FireNode") and node:GetAttribute("Active") == true then
			if (pos - node.Position).Magnitude < Config.FireSmoke.CAR_DIST then
				if node.Name == "EvBatteryFire" then
					return "EV_TOXIC_SMOKE"
				end
				found = "FIRE_NO_SCBA"
			end
		end
	end
	return found
end

-- Elektromobil: nebezpečná osa vozidla a sledování ochlazené baterie (BŘ ML D.7)
local function stepEv(car: Model, dt: number)
	local battery = car:FindFirstChild("EvBatteryFire")
	if not battery or not battery:IsA("BasePart") then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and char.PrimaryPart
		if not hum or not hrp or hum.Health <= 0 then
			continue
		end
		local rel = battery.CFrame:PointToObjectSpace(hrp.Position)
		if car:GetAttribute("EvHvDisabled") ~= true and math.abs(rel.X) < 2.6 and math.abs(rel.Z) > 6 and math.abs(rel.Z) < 13 then
			InstructorService.TriggerRule("EV_AXIS", player)
		end
	end

	local heat = (battery:GetAttribute("Heat") or 0) :: number
	local watch = (car:GetAttribute("BatteryWatchSec") or 0) :: number
	if heat > Config.Fire.TEMP_EV_SAFE then
		car:SetAttribute("BatteryWatchSec", 0)
		car:SetAttribute("BatteryStable", false)
	elseif watch < Config.Ev.STABLE_WATCH_SEC then
		car:SetAttribute("BatteryWatchSec", watch + dt)
		if watch == 0 then
			InstructorService.LogEvent("Baterie ochlazena pod 60 °C. Sledujte ji termokamerou (30 s, ve skutečnosti nejméně 45 minut).")
		end
		if watch + dt >= Config.Ev.STABLE_WATCH_SEC then
			car:SetAttribute("BatteryStable", true)
			InstructorService.LogEvent("Teplota baterie se nezvyšuje, vozidlo lze předat.")
		end
	end
end

local function bindScenarioPrompts()
	-- Kapoty / dveře / okna (Halligan)
	for _, part in ipairs(CollectionService:GetTagged("BreachablePart")) do
		local prompt = part:FindFirstChildOfClass("ProximityPrompt")
		if prompt and not prompt:GetAttribute("Bound") then
			prompt:SetAttribute("Bound", true)
			prompt.Triggered:Connect(function(player)
				if part:GetAttribute("IsOpen") == true then
					return
				end
				if part:GetAttribute("RequiresTool") == true then
					local char = player.Character
					if not char or not char:FindFirstChild("Halligan") then
						InstructorService.Notify(player, "Vybavení", "K vypáčení vezměte do ruky Halligan (pravá roleta CAS).")
						return
					end
				end
				part:SetAttribute("IsOpen", true)
				if part:IsA("BasePart") then
					-- Kapota se vyklopí kolem závěsů u čelního skla i s detaily na povrchu
					local hinge = CFrame.new(0, 0, (part:GetAttribute("HingeZ") or part.Size.Z / 2) :: number)
					local before = part.CFrame
					local after = before * hinge * CFrame.Angles(math.rad(52), 0, 0) * hinge:Inverse()
					for _, detail in ipairs(part:GetDescendants()) do
						if detail:IsA("BasePart") then
							detail.CFrame = after * before:ToObjectSpace(detail.CFrame)
						end
					end
					part.CFrame = after
					part.CanCollide = false
				end
				prompt.Enabled = false
				-- Servisní odpojovač elektromobilu a 12 V akumulátor jsou přístupné až po otevření kapoty
				local car = part:FindFirstAncestor("ScenarioCar") or part:FindFirstAncestor("ScenarioCrash")
				local hv = car and car:FindFirstChild("HvDisconnect")
				local hvPrompt = hv and hv:FindFirstChildOfClass("ProximityPrompt")
				if hvPrompt then
					hvPrompt.Enabled = true
				end
				local bat = car and car:FindFirstChild("CarBattery12v")
				local batPrompt = bat and bat:FindFirstChildOfClass("ProximityPrompt")
				if batPrompt then
					batPrompt.Enabled = true
				end
				InstructorService.LogEvent(string.format("%s otevřel kapotu.", player.Name))
			end)
		end
	end

	-- Zakládací klíny pod kola hořícího / havarovaného vozidla (BŘ ML D.1 / D.7)
	for _, spot in ipairs(CollectionService:GetTagged("VehicleChockSpot")) do
		local prompt = spot:FindFirstChildOfClass("ProximityPrompt")
		if prompt and not prompt:GetAttribute("Bound") and spot:IsA("BasePart") then
			prompt:SetAttribute("Bound", true)
			prompt.Triggered:Connect(function(player)
				local model = spot.Parent
				if not model or model:GetAttribute("VehicleChocked") == true then
					return
				end
				if not player.Character or not player.Character:FindFirstChild("Klin") then
					InstructorService.Notify(player, "Zakládací klíny", "K zajištění vozidla vezměte zakládací klíny z pravé rolety CAS.")
					return
				end
				model:SetAttribute("VehicleChocked", true)
				for _, other in ipairs(model:GetChildren()) do
					if other:HasTag("VehicleChockSpot") then
						local op = other:FindFirstChildOfClass("ProximityPrompt")
						if op then
							op.Enabled = false
						end
					end
				end
				CasBuilder.PlaceWheelChocks(model, CFrame.new(spot.Position.X, 0, spot.Position.Z) * (spot.CFrame - spot.Position))
				InstructorService.LogEvent(string.format("%s zajistil vozidlo zakládacími klíny proti pohybu.", player.Name))
			end)
		end
	end

	-- Odváděcí otvory: okna garáže a domu (VentOpening)
	for _, vent in ipairs(CollectionService:GetTagged("VentOpening")) do
		local prompt = vent:FindFirstChildOfClass("ProximityPrompt")
		if prompt and not prompt:GetAttribute("Bound") then
			prompt:SetAttribute("Bound", true)
			prompt.Triggered:Connect(function(player)
				if vent:GetAttribute("IsOpen") == true then
					return
				end
				if not player.Character or not player.Character:FindFirstChild("Halligan") then
					InstructorService.Notify(player, "Vybavení", "K proražení okna vezměte do ruky Halligan (pravá roleta CAS).")
					return
				end
				vent:SetAttribute("IsOpen", true)
				if vent:IsA("BasePart") then
					vent.Transparency = 1
					vent.CanCollide = false
					vent.CanQuery = false
				end
				prompt.Enabled = false
				InstructorService.LogEvent("Vytvořen odváděcí otvor pro PPV (okno/průchod).")
			end)
		end
	end

	-- Garážová vrata (kontrola osy stání + backdraft)
	for _, door in ipairs(CollectionService:GetTagged("GarageDoor")) do
		local prompt = door:FindFirstChildOfClass("ProximityPrompt")
		if prompt and not prompt:GetAttribute("Bound") then
			prompt:SetAttribute("Bound", true)
			prompt.Triggered:Connect(function(player)
				if door:GetAttribute("IsOpen") == true then
					return
				end
				if door:IsA("BasePart") and player.Character and player.Character.PrimaryPart then
					local rel = door.CFrame:PointToObjectSpace(player.Character.PrimaryPart.Position)
					local surfTemp = (door:GetAttribute("SurfaceTemp") or 22) :: number
					if math.abs(rel.X) < Config.Backdraft.HALF_WIDTH and surfTemp > 100 then
						InstructorService.TriggerRule("GARAGE_DOOR_AXIS", player)
						local hum = player.Character:FindFirstChildOfClass("Humanoid")
						if hum then
							hum:TakeDamage(15)
						end
					end
					NozzleServerService.CheckOpening(player, door)
					door:SetAttribute("IsOpen", true)
					local before = door.CFrame
					-- Výklopná vrata se zasunou pod strop
					door.CFrame = before * CFrame.new(0, 3.1, -3.7) * CFrame.Angles(math.rad(90), 0, 0)
					door.CanCollide = false
					prompt.Enabled = false
					InstructorService.LogEvent("Garážová vrata otevřena.")
					GarageService.OnDoorOpened(door, before)
				end
			end)
		end
	end

	-- Multiventil LPG
	for _, valve in ipairs(CollectionService:GetTagged("LpgValve")) do
		local prompt = valve:FindFirstChildOfClass("ProximityPrompt")
		if prompt and not prompt:GetAttribute("Bound") then
			prompt:SetAttribute("Bound", true)
			prompt.Triggered:Connect(function(player)
				local car = valve:FindFirstAncestor("ScenarioCar")
				if not car or not valve:IsA("BasePart") then
					return
				end
				local temp = (valve:GetAttribute("SurfaceTemp") or 22) :: number
				if temp >= Config.Fire.TEMP_LPG_VALVE_MELT then
					InstructorService.TriggerRule("LPG_VALVE_MELTED", player)
					return
				end
				local flame = car:FindFirstChild("LpgTankFire")
				local hrp = player.Character and player.Character.PrimaryPart
				local shielded = anyShieldNear(valve.Position) or (hrp ~= nil and anyShieldNear(hrp.Position))
				-- Hořící plyn se nechává kontrolovaně vyhořet, ventil se zavírá jen u nehořícího úniku
				if flame and flame:GetAttribute("Active") == true then
					InstructorService.TriggerRule("LPG_VALVE_BURNING", player)
					local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
					if hum then
						hum:TakeDamage(if shielded then 25 * Config.Fire.RADIANT_SHIELD_FACTOR else 25)
					end
					return
				end
				if temp > Config.Fire.TEMP_LPG_RELIEF and not shielded then
					InstructorService.TriggerRule("LPG_NO_SHIELD", player)
					local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
					if hum then
						hum:TakeDamage(25)
					end
				end
				car:SetAttribute("GasValveClosed", true)
				prompt.Enabled = false
				InstructorService.LogEvent("Multiventil LPG uzavřen.")
			end)
		end
	end

	-- Odpojení 12 V akumulátoru pod kapotou (všechny varianty vozidel)
	for _, bat in ipairs(CollectionService:GetTagged("CarBattery12v")) do
		local prompt = bat:FindFirstChildOfClass("ProximityPrompt")
		if prompt and not prompt:GetAttribute("Bound") then
			prompt:SetAttribute("Bound", true)
			prompt.Triggered:Connect(function()
				local car = bat:FindFirstAncestor("ScenarioCar") or bat:FindFirstAncestor("ScenarioCrash")
				if car then
					car:SetAttribute("Battery12vOff", true)
				end
				bat:SetAttribute("Disconnected", true)
				prompt.Enabled = false
				InstructorService.LogEvent("Akumulátor 12 V odpojen.")
			end)
		end
	end

	-- EV bezpečnostní body
	for _, evPt in ipairs(CollectionService:GetTagged("EvSafetyPoint")) do
		local prompt = evPt:FindFirstChildOfClass("ProximityPrompt")
		if prompt and not prompt:GetAttribute("Bound") then
			prompt:SetAttribute("Bound", true)
			prompt.Triggered:Connect(function(player)
				local car = evPt:FindFirstAncestor("ScenarioCar")
				if not car then
					return
				end
				local kind = evPt:GetAttribute("PointKind")
				if kind == "ChargerStop" then
					car:SetAttribute("EvChargerOn", false)
					local lamp = car:FindFirstChild("StojanKontrolka")
					if lamp and lamp:IsA("BasePart") then
						lamp.Color = Color3.fromRGB(90, 25, 22)
					end
					InstructorService.LogEvent("Nabíjecí stanice vypnuta tlačítkem nouzového zastavení.")
				elseif kind == "ChargingPlug" then
					if car:GetAttribute("EvChargerOn") == true then
						InstructorService.Notify(player, "Nabíječka", "Konektor je během nabíjení zamčený. Nejdřív vypněte nabíjecí stanici.")
						return
					end
					car:SetAttribute("EvPluggedIn", false)
					local cable = evPt:FindFirstChild("ChargingCable")
					if cable and cable:IsA("Beam") then
						cable.Enabled = false
					end
					evPt.Transparency = 1
					InstructorService.LogEvent("Nabíjecí kabel odpojen od vozidla.")
				elseif kind == "HvDisconnect" then
					if car:GetAttribute("EvPluggedIn") == true then
						InstructorService.Notify(player, "HV část", "Vozidlo je ještě připojené k nabíjecí stanici. Nejdřív ho odpojte.")
						return
					end
					car:SetAttribute("EvHvDisabled", true)
					InstructorService.LogEvent("HV část elektromobilu odpojena servisním odpojovačem.")
				end
				prompt.Enabled = false
			end)
		end
	end

	-- Záchrana figuríny z garáže nebo z domu
	for _, vic in ipairs(CollectionService:GetTagged("RescueVictim")) do
		for _, prompt in ipairs(vic:GetChildren()) do
			if prompt:IsA("ProximityPrompt") and not prompt:GetAttribute("Bound") then
				prompt:SetAttribute("Bound", true)
				prompt.Triggered:Connect(function(player)
					if vic:IsA("BasePart") then
						GarageService.PickUpVictim(player, vic, if prompt.Name == "Tahnout" then "Drag" else "Arms")
					end
				end)
			end
		end
	end
end

function HazardService.Init()
	local accum = 0.0

	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.5 then
			return
		end
		local stepDt = accum
		accum = 0.0

		bindScenarioPrompts()
		local scenario = Workspace:FindFirstChild("ActiveScenario")
		local scenarioCar = scenario and scenario:FindFirstChild("ScenarioCar")
		if scenarioCar and scenarioCar:IsA("Model") and scenarioCar:GetAttribute("DriveType") == "EV" then
			stepEv(scenarioCar, stepDt)
		end

		-- Kontrola hráčů: IDP/kouř a sálavé teplo
		for _, player in ipairs(Players:GetPlayers()) do
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and char.PrimaryPart
			if not hum or not hrp or hum.Health <= 0 then
				continue
			end

			-- Vzduch se spotřebovává a chrání jen s nasazenou maskou, ne s IDP pouze na zádech
			local hasScba = player:GetAttribute("HasSCBA") == true and player:GetAttribute("ScbaMaskOn") == true
			local airBar = (player:GetAttribute("ScbaAirBar") or 0) :: number

			-- 1. Spotřeba vzduchu v IDP
			if hasScba and airBar > 0 then
				local drain = if hum.MoveDirection.Magnitude > 0.1
					then Config.SCBA.WORK_DRAIN_PER_SEC
					else Config.SCBA.BASE_DRAIN_PER_SEC
				airBar = math.max(0, airBar - drain * stepDt)
				player:SetAttribute("ScbaAirBar", airBar)
				if airBar <= Config.SCBA.WARN_PRESSURE_BAR then
					InstructorService.TriggerRule("SCBA_LOW_AIR", player)
				end
			end

			-- 2. Vystavení kouři v garáži a v domě
			local breathing = hasScba and airBar > 0
			-- Maska těsní: s prázdnou lahví se hasič dusí i na čerstvém vzduchu
			local suffocating = hasScba and airBar <= 0
			if suffocating then
				hum:TakeDamage(Config.SCBA.SUFFOCATION_DAMAGE_PER_SEC * stepDt)
				InstructorService.TriggerRule("SCBA_EMPTY", player)
			end
			local inSmoke = false
			for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
				if zone:IsA("BasePart") then
					local smoke = (zone:GetAttribute("SmokeDensity") or 0) :: number
					if smoke > 0.35 and Zones.Contains(zone, hrp.Position) then
						inSmoke = true
						if not breathing and not suffocating then
							hum:TakeDamage(Config.SCBA.SMOKE_DAMAGE_PER_SEC * stepDt)
							InstructorService.TriggerRule("SMOKE_NO_SCBA", player)
						end
					end
				end
			end

			-- Venku u hořícího auta a při každém hašení
			if not breathing and not suffocating and not inSmoke then
				local rule = carSmokeRule(scenarioCar, hrp.Position) or (if FireService.IsFighting(player) then "FIRE_NO_SCBA" else nil)
				if rule then
					hum:TakeDamage(Config.FireSmoke.DAMAGE_PER_SEC * stepDt)
					InstructorService.TriggerRule(rule, player)
				end
			end

			-- 3. Sálavé teplo od aktivních ohnisek (s redukcí při vodní cloně 120°)
			local shielded = anyShieldNear(hrp.Position)
			for _, node in ipairs(CollectionService:GetTagged("FireNode")) do
				if node:IsA("BasePart") and node:GetAttribute("Active") == true then
					local d = (hrp.Position - node.Position).Magnitude
					if d < Config.Fire.RADIANT_DANGER_DIST and not behindWall(hrp.Position, node) then
						local dmg = (Config.Fire.RADIANT_DANGER_DIST - d) * 2.2 * stepDt
						if shielded then
							dmg = dmg * Config.Fire.RADIANT_SHIELD_FACTOR
						end
						if dmg > 0.4 then
							hum:TakeDamage(dmg)
						end
					end
				end
			end
		end
	end)
end

return HazardService
