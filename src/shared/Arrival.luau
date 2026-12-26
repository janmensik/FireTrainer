--!strict
-- Družstvo je ještě na cestě: od zahájení zásahu do prvního zastavení CAS (P) nebo jejího ustavení z náhledu

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arrival = {}

function Arrival.EnRoute(): boolean
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	return simState ~= nil and simState:GetAttribute("CasStaged") == false
end

return Arrival
