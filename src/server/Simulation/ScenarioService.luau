--!strict
-- Orchestrátor scénářů (požár auta ICE/LPG/EV, garáže a rodinného domu), větru a resetu scény

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))
local ScenarioCatalog = require(Shared:WaitForChild("ScenarioCatalog"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local ProceduralBuilder = require(Core:WaitForChild("ProceduralBuilder"))
local InstructorService = require(Core:WaitForChild("InstructorService"))
local EquipmentService = require(Core:WaitForChild("EquipmentService"))
local RoleService = require(Core:WaitForChild("RoleService"))

local StagingService = require(script.Parent:WaitForChild("StagingService"))
local HoseService = require(script.Parent:WaitForChild("HoseService"))
local PumpService = require(script.Parent:WaitForChild("PumpService"))
local RadioService = require(script.Parent:WaitForChild("RadioService"))
local HouseService = require(script.Parent:WaitForChild("HouseService"))
local IncidentService = require(script.Parent:WaitForChild("IncidentService"))
local GasPipeService = require(script.Parent:WaitForChild("GasPipeService"))
local FactoryService = require(script.Parent:WaitForChild("FactoryService"))
local CrashService = require(script.Parent:WaitForChild("CrashService"))
local CasualtyService = require(script.Parent:WaitForChild("CasualtyService"))

local ScenarioService = {}

-- enRoute: družstvo teprve přijíždí, CAS čeká na začátku silnice připravená k jízdě
function ScenarioService.LoadScenario(scenarioId: Types.ScenarioId, variant: string?, enRoute: boolean?)
	local old = Workspace:FindFirstChild("ActiveScenario")
	if old then
		old:Destroy()
	end

	local container = Instance.new("Folder")
	container.Name = "ActiveScenario"
	local windAngle = math.rad(math.random(20, 70))
	-- U úniku látky, plynu, amoniaku a chloru fouká od místa příjezdu (+Z) k nehodě, družstvo tak může přijet s větrem v zádech
	local along = if scenarioId == "Incident" or scenarioId == "GasPipe" or (scenarioId == "Factory" and (variant == "Amoniak" or variant == "Chlor")) then -1 else 1
	local windDir = Vector3.new(math.cos(windAngle), 0, along * math.sin(windAngle)).Unit
	container:SetAttribute("WindDirection", windDir)
	container:SetAttribute("WindSpeed", 4.5)
	container.Parent = Workspace

	if scenarioId == "Garage" then
		ProceduralBuilder.BuildGarageScenario(container, variant)
	elseif scenarioId == "House" then
		HouseService.Bind(ProceduralBuilder.BuildHouseScenario(container, variant))
	elseif scenarioId == "Incident" then
		IncidentService.Bind(ProceduralBuilder.BuildIncidentScenario(container))
	elseif scenarioId == "GasPipe" then
		GasPipeService.Bind(ProceduralBuilder.BuildGasPipeScenario(container))
	elseif scenarioId == "Factory" then
		FactoryService.Bind(ProceduralBuilder.BuildFactoryScenario(container, variant))
	elseif scenarioId == "Crash" then
		CrashService.Bind(ProceduralBuilder.BuildCrashScenario(container, variant))
	elseif scenarioId == "Trafo" then
		ProceduralBuilder.BuildTrafoScenario(container)
	else
		local driveType: Types.CarDriveType = "ICE"
		if variant == "LPG" or variant == "EV" then
			driveType = variant :: Types.CarDriveType
		end
		ProceduralBuilder.BuildCarScenario(container, driveType)
	end

	local cas = StagingService.PlaceCAS(if enRoute then CFrame.new(Config.Drive.START) else CFrame.new(-4, 0, 10))
	if not enRoute then
		StagingService.CheckCasTactics(cas)
	end
	EquipmentService.ResetStock()
	HoseService.Reset()
	PumpService.Reset()
	InstructorService.ResetLog()
	RadioService.Reset()
	for _, p in ipairs(Players:GetPlayers()) do
		p:SetAttribute("GasLel", 0)
		p:SetAttribute("GasUnit", "% DMV")
	end

	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	if simState then
		simState:SetAttribute("ScenarioId", scenarioId)
		simState:SetAttribute("Variant", variant or "ICE")
		simState:SetAttribute("CasStaged", not enRoute)
		simState:SetAttribute("WindDirection", windDir)
	end

	if enRoute then
		StagingService.ApplyCasFeatures(cas, nil, nil, true)
		if StagingService.Depart then
			StagingService.Depart()
		end
	end

	local info = ScenarioCatalog.Find(scenarioId, variant)
	InstructorService.LogEvent(string.format("Spuštěn scénář: %s.", if info then info.LogTitle else scenarioId))
end

-- Zahájí zásah pro celé družstvo; klienti podle RunId zavřou úvodní menu
function ScenarioService.Begin(info: ScenarioCatalog.ScenarioInfo, enRoute: boolean?)
	ScenarioService.LoadScenario(info.Id, info.Variant, enRoute)
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	if simState then
		simState:SetAttribute("PickedId", info.Id)
		simState:SetAttribute("PickedVariant", info.Variant)
		simState:SetAttribute("Phase", "Running")
		simState:SetAttribute("RunId", ((simState:GetAttribute("RunId") or 0) :: number) + 1)
	end
end

-- Ukončí zásah a vrátí celé družstvo do úvodního menu (klienti ho otevřou podle Phase)
function ScenarioService.ReturnToLobby()
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	if simState then
		simState:SetAttribute("Phase", "Lobby")
	end
	ScenarioService.LoadScenario("Car", "ICE")
end

function ScenarioService.Init()
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	if not simState then
		simState = Instance.new("Folder")
		simState.Name = "SimulationState"
		simState:SetAttribute("Phase", "Lobby")
		simState:SetAttribute("RunId", 0)
		simState:SetAttribute("PickedId", "House")
		simState:SetAttribute("PickedVariant", "Standard")
		simState.Parent = ReplicatedStorage
	end

	-- Přímé spuštění bez příjezdu, CAS už stojí na místě (používají ho automatické testy)
	Remotes.Get("SelectScenario").OnServerEvent:Connect(function(player, scenarioId, variant)
		local info = ScenarioCatalog.Find(scenarioId, variant)
		if info and RoleService.CanCommand(player) then
			ScenarioService.Begin(info)
			CasualtyService.ReviveFallen()
		end
	end)

	-- Kulisa za úvodním menu; skutečný zásah spustí až velitel
	ScenarioService.LoadScenario("Car", "ICE")
end

return ScenarioService
