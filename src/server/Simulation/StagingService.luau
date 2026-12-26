--!strict
-- Taktické ustavení CAS na scéně z náhledu (jízdu řeší DriveService) a zajištění vozidla dle BŘ ML O.5

local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local RoleService = require(Core:WaitForChild("RoleService"))
local InstructorService = require(Core:WaitForChild("InstructorService"))
local ProceduralBuilder = require(Core:WaitForChild("ProceduralBuilder"))
local EquipmentService = require(Core:WaitForChild("EquipmentService"))

local HoseService = require(script.Parent:WaitForChild("HoseService"))
local IncidentService = require(script.Parent:WaitForChild("IncidentService"))

local StagingService = {}

-- Napojuje DriveService (ta tento modul sama potřebuje, nejde ji sem proto načíst)
StagingService.Placing = nil :: (() -> ())? -- těsně před odstraněním dosavadní CAS
StagingService.Placed = nil :: ((Model) -> ())? -- nová CAS stojí
StagingService.Depart = nil :: (() -> ())? -- CAS je připravená k jízdě

local function getScenarioOrigin(): Vector3
	local active = Workspace:FindFirstChild("ActiveScenario")
	if active then
		local car = active:FindFirstChild("ScenarioCar") :: Model?
		if car and car.PrimaryPart then
			return car.PrimaryPart.Position
		end
		local house = active:FindFirstChild("ScenarioHouse")
		local front = house and house:FindFirstChild("FireFront")
		if front and front:IsA("BasePart") then
			return front.Position
		end
		local incident = active:FindFirstChild("ScenarioIncident")
		if incident and incident:IsA("Model") and incident.PrimaryPart then
			return incident.PrimaryPart.Position
		end
		local garage = active:FindFirstChild("ScenarioGarage") :: Model?
		if garage then
			local floor = garage:FindFirstChild("GarageFloor") :: BasePart?
			if floor then
				return floor.Position
			end
		end
	end
	return Vector3.new(0, 0, -24)
end

local ALLEY_MODES = { Off = true, Left = true, Both = true, Right = true }

-- Sváděcí rampa na zádi: směr, kterým mají auta vůz objet (při pohledu zezadu). Vrací false u neznámého režimu
function StagingService.SetAlleyMode(cas: Model, mode: any): boolean
	if typeof(mode) ~= "string" or not ALLEY_MODES[mode] then
		return false
	end
	cas:SetAttribute("AlleyMode", mode)
	return true
end

function StagingService.ApplyCasFeatures(cas: Model, handbrake: boolean?, chocks: boolean?, beacons: boolean?)
	if handbrake ~= nil then
		cas:SetAttribute("HandbrakeSet", handbrake)
	end
	if chocks ~= nil then
		cas:SetAttribute("ChocksPlaced", chocks)
		for _, part in ipairs(cas:GetChildren()) do
			if not part:IsA("BasePart") then
				continue
			end
			-- Klíny jsou buď u kola, nebo v držácích na boku
			if part.Name == "ZakladaciKlin" then
				part.Transparency = if chocks then 0 else 1
			elseif part.Name == "KlinVDrzaku" then
				part.Transparency = if chocks then 1 else 0
			end
		end
	end
	if beacons ~= nil then
		cas:SetAttribute("BeaconsOn", beacons)
		local beaconBar = cas:FindFirstChild("BeaconBar")
		if beaconBar then
			local light = beaconBar:FindFirstChild("BeaconLight")
			if light and light:IsA("PointLight") then
				light.Enabled = beacons
			end
		end
	end
end

function StagingService.CheckCasTactics(cas: Model)
	if not cas.PrimaryPart then
		return
	end
	local active = Workspace:FindFirstChild("ActiveScenario")
	if active and active:FindFirstChild("ScenarioIncident") then
		return -- odstup a směr větru u úniku látky hlídá IncidentService
	end
	local casPos = cas.PrimaryPart.Position
	local targetPos = getScenarioOrigin()
	local dist = (casPos - targetPos).Magnitude

	if dist < Config.Tactics.CAS_MIN_SAFE_DISTANCE * Config.STUDS_PER_METER then
		InstructorService.TriggerRule("CAS_TOO_CLOSE")
	end

	if active then
		local windDir = active:GetAttribute("WindDirection")
		if typeof(windDir) == "Vector3" and windDir.Magnitude > 0.01 then
			local toCas = (casPos - targetPos)
			local flatToCas = Vector3.new(toCas.X, 0, toCas.Z)
			if flatToCas.Magnitude > 0.1 then
				local dot = flatToCas.Unit:Dot(windDir.Unit)
				if dot > 0.55 and dist < 25 then
					InstructorService.TriggerRule("CAS_DOWNWIND")
				end
			end
		end
	end
end

-- CAS definitivně stojí na místě zásahu: po dojezdu (DriveService) i po ustavení z náhledu
function StagingService.FinishStaging(cas: Model)
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	if simState then
		simState:SetAttribute("CasStaged", true)
	end
	StagingService.CheckCasTactics(cas)
	InstructorService.LogEvent("CAS takticky ustavena na místě zásahu.")
end

-- Postaví CAS na danou polohu
function StagingService.PlaceCAS(pivotCFrame: CFrame): Model
	if StagingService.Placing then
		StagingService.Placing()
	end
	local cas = ProceduralBuilder.EnsureCAS(pivotCFrame)
	EquipmentService.BindCasShutters(cas)
	if StagingService.Placed then
		StagingService.Placed(cas)
	end

	-- Propojení klínů a výstražných světel na CAS
	for _, desc in ipairs(cas:GetDescendants()) do
		if CollectionService:HasTag(desc, "CAS_ChockSpot") then
			local prompt = desc:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt.Triggered:Connect(function()
					local secured = cas:GetAttribute("ChocksPlaced") == true
					StagingService.ApplyCasFeatures(cas, not secured, not secured, not secured)
					-- Směr zvolený na panelu nebo v kabině zůstane
					if secured then
						StagingService.SetAlleyMode(cas, "Off")
					elseif cas:GetAttribute("AlleyMode") == "Off" then
						StagingService.SetAlleyMode(cas, "Both")
					end
					InstructorService.LogEvent(
						if not secured
							then "CAS zajištěna klíny, brzdou a výstražným osvětlením."
							else "Zajištění CAS uvolněno."
					)
				end)
			end
		end
	end

	return cas
end

function StagingService.Init()
	Remotes.Get("ConfirmCasStaging").OnServerEvent:Connect(function(player, pivotCFrame)
		if typeof(pivotCFrame) ~= "CFrame" then
			return
		end
		if not RoleService.CanPerform(player, "StagingCAS") then
			return
		end
		if HoseService.IsCasConnected() then
			InstructorService.Notify(player, "Ustavení CAS", "K vozu je připojená hadice. Nejdřív ji smotejte (H), pak CAS přestavte.")
			return
		end
		-- Sanitace výšky na rovinu vozovky
		local pos = pivotCFrame.Position
		local active = Workspace:FindFirstChild("ActiveScenario")
		local isIncident = active ~= nil and active:FindFirstChild("ScenarioIncident") ~= nil
		local limitZ = if isIncident then Config.Incident.STAGING_LIMIT_Z else 85
		local clamped = CFrame.new(math.clamp(pos.X, -80, 80), 0, math.clamp(pos.Z, -limitZ, limitZ))
			* (pivotCFrame - pivotCFrame.Position)
		StagingService.FinishStaging(StagingService.PlaceCAS(clamped))
		if isIncident then
			IncidentService.CheckCas()
		end
	end)

	Remotes.Get("ToggleCasFeature").OnServerEvent:Connect(function(_player, feature, value)
		if typeof(feature) ~= "string" then
			return
		end
		local cas = Workspace:FindFirstChild("CAS") :: Model?
		if not cas then
			return
		end
		if feature == "Handbrake" then
			StagingService.ApplyCasFeatures(cas, not (cas:GetAttribute("HandbrakeSet") == true), nil, nil)
		elseif feature == "Chocks" then
			StagingService.ApplyCasFeatures(cas, nil, not (cas:GetAttribute("ChocksPlaced") == true), nil)
		elseif feature == "Beacons" then
			StagingService.ApplyCasFeatures(cas, nil, nil, not (cas:GetAttribute("BeaconsOn") == true))
		elseif feature == "Alley" then
			StagingService.SetAlleyMode(cas, value)
		end
	end)
end

return StagingService
