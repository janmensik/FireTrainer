--!strict
-- Správa nebezpečí na místě zásahu: IDP/SCBA, sálavé teplo, LPG/EV, backdraft v garáži a AI provoz

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))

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
						InstructorService.Notify(player, "Vybavení", "K vypáčení vezměte do ruky Halligan (technická roleta CAS).")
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
				InstructorService.LogEvent(string.format("%s otevřel překážku: %s.", player.Name, part.Name))
			end)
		end
	end

	-- Odváděcí otvor garáže (VentOpening)
	for _, vent in ipairs(CollectionService:GetTagged("VentOpening")) do
		local prompt = vent:FindFirstChildOfClass("ProximityPrompt")
		if prompt and not prompt:GetAttribute("Bound") then
			prompt:SetAttribute("Bound", true)
			prompt.Triggered:Connect(function(player)
				if vent:GetAttribute("IsOpen") == true then
					return
				end
				vent:SetAttribute("IsOpen", true)
				if vent:IsA("BasePart") then
					vent.Transparency = 0.88
					vent.CanCollide = false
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
					if math.abs(rel.X) < 3.5 and surfTemp > 140 then
						InstructorService.TriggerRule("GARAGE_DOOR_AXIS", player)
						local hum = player.Character:FindFirstChildOfClass("Humanoid")
						if hum then
							hum:TakeDamage(22)
						end
					end
					door:SetAttribute("IsOpen", true)
					door.CFrame = door.CFrame * CFrame.new(0, 5.8, 0)
					door.CanCollide = false
					prompt.Enabled = false
					InstructorService.LogEvent("Garážová vrata otevřena.")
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
				if temp > 100 and not anyShieldNear(valve.Position) then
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

	-- EV bezpečnostní body
	for _, evPt in ipairs(CollectionService:GetTagged("EvSafetyPoint")) do
		local prompt = evPt:FindFirstChildOfClass("ProximityPrompt")
		if prompt and not prompt:GetAttribute("Bound") then
			prompt:SetAttribute("Bound", true)
			prompt.Triggered:Connect(function()
				local car = evPt:FindFirstAncestor("ScenarioCar")
				if not car then
					return
				end
				local kind = evPt:GetAttribute("PointKind")
				if kind == "ChargingPlug" then
					car:SetAttribute("EvPluggedIn", false)
					local cable = evPt:FindFirstChild("ChargingCable")
					if cable and cable:IsA("Beam") then
						cable.Enabled = false
					end
					InstructorService.LogEvent("Nabíjecí kabel EV odpojen od sítě.")
				elseif kind == "HvDisconnect" then
					car:SetAttribute("EvHvDisabled", true)
					InstructorService.LogEvent("HV okruh EV deaktivován.")
				end
				prompt.Enabled = false
			end)
		end
	end

	-- Záchrana figuríny z garáže
	for _, vic in ipairs(CollectionService:GetTagged("RescueVictim")) do
		local prompt = vic:FindFirstChildOfClass("ProximityPrompt")
		if prompt and not prompt:GetAttribute("Bound") then
			prompt:SetAttribute("Bound", true)
			prompt.Triggered:Connect(function(player)
				vic:SetAttribute("Rescued", true)
				if vic:IsA("BasePart") then
					vic.Transparency = 0.7
				end
				prompt.Enabled = false
				InstructorService.LogEvent(string.format("%s zachránil ohroženou osobu z garáže.", player.Name))
			end)
		end
	end
end

function HazardService.Init()
	local accum = 0.0
	local trafficTimer = 0.0

	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		trafficTimer += dt

		if trafficTimer >= Config.Tactics.TRAFFIC_INTERVAL then
			trafficTimer = 0.0
			-- Zkontrolujeme, zda je silniční scéna a zda jsou postaveny kužely
			local active = Workspace:FindFirstChild("ActiveScenario")
			if active and active:FindFirstChild("RoadSurface") then
				local cones = #CollectionService:GetTagged("SafetyPerimeter")
				if cones < Config.Tactics.CONE_MIN_COUNT then
					-- Pokud některý hráč stojí na vozovce, upozorníme na provoz
					for _, p in ipairs(Players:GetPlayers()) do
						local hrp = p.Character and p.Character.PrimaryPart
						if hrp and math.abs(hrp.Position.X) < 13 then
							InstructorService.TriggerRule("NO_PERIMETER_CONES", p)
						end
					end
				end
			end
		end

		if accum < 0.5 then
			return
		end
		local stepDt = accum
		accum = 0.0

		bindScenarioPrompts()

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

			-- 2. Vystavení kouři v garáži
			for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
				if zone:IsA("BasePart") then
					local smoke = (zone:GetAttribute("SmokeDensity") or 0) :: number
					local inZone = math.abs(hrp.Position.X - zone.Position.X) < zone.Size.X / 2
						and math.abs(hrp.Position.Z - zone.Position.Z) < zone.Size.Z / 2
					if inZone and smoke > 0.35 then
						if not hasScba or airBar <= 0 then
							hum:TakeDamage(Config.SCBA.SMOKE_DAMAGE_PER_SEC * stepDt)
							InstructorService.TriggerRule("SMOKE_NO_SCBA", player)
						end
					end
				end
			end

			-- 3. Sálavé teplo od aktivních ohnisek (s redukcí při vodní cloně 120°)
			local shielded = anyShieldNear(hrp.Position)
			for _, node in ipairs(CollectionService:GetTagged("FireNode")) do
				if node:IsA("BasePart") and node:GetAttribute("Active") == true then
					local d = (hrp.Position - node.Position).Magnitude
					if d < Config.Fire.RADIANT_DANGER_DIST then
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
