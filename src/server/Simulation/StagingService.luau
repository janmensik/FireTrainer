--!strict
-- Postavení CAS na scénu, hodnocení jejího místa po dojezdu (jízdu řeší DriveService) a zajištění vozidla dle BŘ ML O.5

local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arrival = require(Shared:WaitForChild("Arrival"))
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))
local ProceduralBuilder = require(Core:WaitForChild("ProceduralBuilder"))
local EquipmentService = require(Core:WaitForChild("EquipmentService"))

local StagingService = {}

-- Napojuje DriveService (ta tento modul sama potřebuje, nejde ji sem proto načíst)
StagingService.Placing = nil :: (() -> ())? -- těsně před odstraněním dosavadní CAS
StagingService.Placed = nil :: ((Model) -> ())? -- nová CAS stojí
StagingService.Depart = nil :: (() -> ())? -- CAS je připravená k jízdě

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
	if active and (active:FindFirstChild("ScenarioIncident") or active:FindFirstChild("ScenarioTrafo")) then
		return -- odstup hlídá IncidentService a TransformerService
	end
	local casPos = cas.PrimaryPart.Position
	local targetPos = Arrival.Target()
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

-- CAS po dojezdu stojí na místě zásahu (volá DriveService po zařazení P)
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
				prompt.Triggered:Connect(function(player)
					local secured = cas:GetAttribute("ChocksPlaced") == true
					if not secured and (not player.Character or not player.Character:FindFirstChild("Klin")) then
						InstructorService.Notify(player, "Zakládací klíny", "K založení klínů vezměte zakládací klíny z pravé rolety CAS.")
						return
					end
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
