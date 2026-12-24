--!strict
-- Orchestrátor scénářů (Požár auta ICE/LPG/EV, Požár garáže), větru a resetu scény

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local ProceduralBuilder = require(Core:WaitForChild("ProceduralBuilder"))
local InstructorService = require(Core:WaitForChild("InstructorService"))

local StagingService = require(script.Parent:WaitForChild("StagingService"))
local HoseService = require(script.Parent:WaitForChild("HoseService"))
local PumpService = require(script.Parent:WaitForChild("PumpService"))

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

	local title = if scenarioId == "Garage"
		then "požár v garáži"
		elseif variant == "LPG" then "požár auta na LPG"
		elseif variant == "EV" then "požár elektromobilu"
		else "požár benzinového auta"
	InstructorService.LogEvent(string.format("Spuštěn scénář: %s.", title))
end

function ScenarioService.Init()
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	if not simState then
		simState = Instance.new("Folder")
		simState.Name = "SimulationState"
		simState.Parent = ReplicatedStorage
	end

	Remotes.Get("SelectScenario").OnServerEvent:Connect(function(_, scenarioId, variant)
		if scenarioId ~= "Car" and scenarioId ~= "Garage" then
			return
		end
		ScenarioService.LoadScenario(scenarioId :: Types.ScenarioId, if typeof(variant) == "string" then variant else nil)
	end)

	-- Výchozí startovací scénář, aby hra byla ihned hratelná po připojení
	ScenarioService.LoadScenario("Car", "ICE")
end

return ScenarioService
