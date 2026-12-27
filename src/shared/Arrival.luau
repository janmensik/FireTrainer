--!strict
-- Družstvo je ještě na cestě: od zahájení zásahu do prvního zastavení CAS (P) a kam dojíždí

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(script.Parent:WaitForChild("Config"))
local TrafoLine = require(script.Parent:WaitForChild("TrafoLine"))

local Arrival = {}

function Arrival.EnRoute(): boolean
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	return simState ~= nil and simState:GetAttribute("CasStaged") == false
end

-- Místo zásahu, od kterého se měří odstup CAS
function Arrival.Target(): Vector3
	local active = Workspace:FindFirstChild("ActiveScenario")
	local trafo = TrafoLine.Scenario()
	if trafo then
		-- Odstup se měří od nejbližšího místa spadlého vodiče
		local cas = Workspace:FindFirstChild("CAS")
		return (TrafoLine.Nearest(trafo, if cas and cas:IsA("Model") then cas:GetPivot().Position else Config.Drive.START))
	end
	if active then
		for _, name in ipairs({ "ScenarioCar", "ScenarioIncident" }) do
			local model = active:FindFirstChild(name)
			if model and model:IsA("Model") and model.PrimaryPart then
				return model.PrimaryPart.Position
			end
		end
		for name, spot in pairs({ ScenarioHouse = "FireFront", ScenarioGarage = "GarageFloor" }) do
			local building = active:FindFirstChild(name)
			local part = building and building:FindFirstChild(spot)
			if part and part:IsA("BasePart") then
				return part.Position
			end
		end
	end
	return Vector3.new(0, 0, -24)
end

-- Nejmenší odstup CAS od místa zásahu (m)
function Arrival.MinDistance(): number
	local active = Workspace:FindFirstChild("ActiveScenario")
	if TrafoLine.Scenario() then
		return Config.Trafo.ZONE_RADIUS
	end
	local isIncident = active ~= nil and active:FindFirstChild("ScenarioIncident") ~= nil
	return if isIncident then Config.Incident.CAS_DISTANCE else Config.Tactics.CAS_MIN_SAFE_DISTANCE
end

return Arrival
