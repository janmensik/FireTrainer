--!strict
-- Orchestrátor scénářů (požár auta ICE/LPG/EV, garáže a rodinného domu), větru a resetu scény

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local ScenarioCatalog = require(Shared:WaitForChild("ScenarioCatalog"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local ProceduralBuilder = require(Core:WaitForChild("ProceduralBuilder"))
local InstructorService = require(Core:WaitForChild("InstructorService"))
local RoleService = require(Core:WaitForChild("RoleService"))

local StagingService = require(script.Parent:WaitForChild("StagingService"))
local HoseService = require(script.Parent:WaitForChild("HoseService"))
local PumpService = require(script.Parent:WaitForChild("PumpService"))
local HouseService = require(script.Parent:WaitForChild("HouseService"))

local ScenarioService = {}

function ScenarioService.LoadScenario(scenarioId: Types.ScenarioId, variant: string?)
	local old = Workspace:FindFirstChild("ActiveScenario")
	if old then
		old:Destroy()
	end

	local container = Instance.new("Folder")
	container.Name = "ActiveScenario"
	local windAngle = math.rad(math.random(20, 70))
	local windDir = Vector3.new(math.cos(windAngle), 0, math.sin(windAngle)).Unit
	container:SetAttribute("WindDirection", windDir)
	container:SetAttribute("WindSpeed", 4.5)
	container.Parent = Workspace

	if scenarioId == "Garage" then
		ProceduralBuilder.BuildGarageScenario(container)
	elseif scenarioId == "House" then
		HouseService.Bind(ProceduralBuilder.BuildHouseScenario(container))
	else
		local driveType: Types.CarDriveType = "ICE"
		if variant == "LPG" or variant == "EV" then
			driveType = variant :: Types.CarDriveType
		end
		ProceduralBuilder.BuildCarScenario(container, driveType)
	end

	-- Výchozí počáteční ustavení CAS (přepíše se po potvrzení v StagingControlleru)
	StagingService.PlaceCAS(CFrame.new(-4, 0, 10))
	HoseService.Reset()
	PumpService.Reset()
	InstructorService.ResetLog()

	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	if simState then
		simState:SetAttribute("ScenarioId", scenarioId)
		simState:SetAttribute("Variant", variant or "ICE")
		simState:SetAttribute("CasStaged", false)
		simState:SetAttribute("WindDirection", windDir)
	end

	local info = ScenarioCatalog.Find(scenarioId, variant)
	InstructorService.LogEvent(string.format("Spuštěn scénář: %s.", if info then info.LogTitle else scenarioId))
end

-- Zahájí zásah pro celé družstvo; klienti podle RunId zavřou úvodní menu
function ScenarioService.Begin(info: ScenarioCatalog.ScenarioInfo)
	ScenarioService.LoadScenario(info.Id, info.Variant)
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	if simState then
		simState:SetAttribute("PickedId", info.Id)
		simState:SetAttribute("PickedVariant", info.Variant)
		simState:SetAttribute("Phase", "Running")
		simState:SetAttribute("RunId", ((simState:GetAttribute("RunId") or 0) :: number) + 1)
	end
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

	Remotes.Get("SelectScenario").OnServerEvent:Connect(function(player, scenarioId, variant)
		local info = ScenarioCatalog.Find(scenarioId, variant)
		if info and RoleService.CanCommand(player) then
			ScenarioService.Begin(info)
		end
	end)

	-- Kulisa za úvodním menu; skutečný zásah spustí až velitel
	ScenarioService.LoadScenario("Car", "ICE")
end

return ScenarioService
