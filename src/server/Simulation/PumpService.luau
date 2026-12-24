--!strict
-- Serverová smyčka hydrauliky (WaterNetworkGraph), kontrola PTO/brzdy a prasknutí hadic

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local WaterNetworkGraph = require(Shared:WaitForChild("WaterNetworkGraph"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local RoleService = require(Core:WaitForChild("RoleService"))
local InstructorService = require(Core:WaitForChild("InstructorService"))

local HoseService = require(script.Parent:WaitForChild("HoseService"))

local PumpService = {}

local graph = WaterNetworkGraph.new()
local overpressureTimers: { [string]: number } = {}
local branchesFolder: Folder

local function ensureBranchesFolder(): Folder
	local f = ReplicatedStorage:FindFirstChild("WaterBranches")
	if f and f:IsA("Folder") then
		return f
	end
	local created = Instance.new("Folder")
	created.Name = "WaterBranches"
	created.Parent = ReplicatedStorage
	return created
end

local function collectNozzles(): ({ [string]: WaterNetworkGraph.NozzleInput }, { [string]: Tool })
	local inputs: { [string]: WaterNetworkGraph.NozzleInput } = {}
	local toolsBySocket: { [string]: Tool } = {}

	for _, player in ipairs(Players:GetPlayers()) do
		local containers: { Instance } = { player.Backpack }
		if player.Character then
			table.insert(containers, player.Character)
		end
		for _, cont in ipairs(containers) do
			local nozzle = cont:FindFirstChild("Proudnice")
			if nozzle and nozzle:IsA("Tool") then
				local sid = nozzle:GetAttribute("AttachedSocketId")
				if typeof(sid) == "string" and sid ~= "" then
					inputs[sid] = {
						SocketId = sid,
						Open = nozzle:GetAttribute("NozzleOpen") == true,
						FlowSetting = (nozzle:GetAttribute("FlowSetting") or Config.Water.DEFAULT_FLOW) :: number,
						Pattern = (nozzle:GetAttribute("Pattern") or Config.NozzlePatterns.COMPACT) :: any,
					}
					toolsBySocket[sid] = nozzle
				end
			end
		end
	end

	return inputs, toolsBySocket
end

function PumpService.Reset()
	graph = WaterNetworkGraph.new(Config.Water.TANK_CAPACITY)
	table.clear(overpressureTimers)
end

function PumpService.Init()
	branchesFolder = ensureBranchesFolder()

	Remotes.Get("UpdatePumpControl").OnServerEvent:Connect(function(player, control, value)
		if typeof(control) ~= "string" then
			return
		end
		if not RoleService.CanPerform(player, "PumpPanel") then
			return
		end

		local cas = Workspace:FindFirstChild("CAS") :: Model?
		if control == "PtoActive" and value == true then
			if cas and not (cas:GetAttribute("ChocksPlaced") == true or cas:GetAttribute("HandbrakeSet") == true) then
				InstructorService.TriggerRule("CAS_UNSECURED", player)
				return
			end
		end

		if control == "PtoActive" and typeof(value) == "boolean" then
			graph.Pump.PtoActive = value
		elseif control == "TankValveOpen" and typeof(value) == "boolean" then
			graph.Pump.TankValveOpen = value
		elseif control == "FillValveOpen" and typeof(value) == "boolean" then
			graph.Pump.FillValveOpen = value
		elseif control == "DischargeB1Open" and typeof(value) == "boolean" then
			graph.Pump.DischargeB1Open = value
		elseif control == "DischargeB2Open" and typeof(value) == "boolean" then
			graph.Pump.DischargeB2Open = value
		elseif control == "Rpm" and typeof(value) == "number" and value == value then
			graph.Pump.Rpm = math.clamp(value, Config.Water.RPM.MIN, Config.Water.RPM.MAX)
		end
	end)

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.1 then
			return
		end
		local stepDt = accum
		accum = 0.0

		local sockets = HoseService.GetSocketSnapshots()
		local hoses = HoseService.GetHoses()
		local nozzleInputs, toolsBySocket = collectNozzles()

		local res = graph:Step(stepDt, sockets, hoses, nozzleInputs)

		-- Replikace stavu čerpadla
		branchesFolder:SetAttribute("PumpPressureBar", res.PumpPressureBar)
		branchesFolder:SetAttribute("TankLevelLiters", res.TankLevelLiters)
		branchesFolder:SetAttribute("TotalOutflowLpm", res.TotalOutflowLpm)
		branchesFolder:SetAttribute("HydrantInflowLpm", res.HydrantInflowLpm)
		branchesFolder:SetAttribute("PtoActive", graph.Pump.PtoActive)
		branchesFolder:SetAttribute("Rpm", graph.Pump.Rpm)
		branchesFolder:SetAttribute("TankValveOpen", graph.Pump.TankValveOpen)
		branchesFolder:SetAttribute("FillValveOpen", graph.Pump.FillValveOpen)
		branchesFolder:SetAttribute("DischargeB1Open", graph.Pump.DischargeB1Open)
		branchesFolder:SetAttribute("DischargeB2Open", graph.Pump.DischargeB2Open)

		-- Aktualizace atributů na každé proudnici
		for sid, tool in pairs(toolsBySocket) do
			local branch = res.BySocket[sid]
			local pressure = if branch then branch.PressureBar else 0.0
			local flow = if branch then branch.FlowLpm else 0.0
			local recoil = if flow > 0 and pressure > 0 then 0.015 * flow * math.sqrt(pressure) else 0.0

			tool:SetAttribute("EffectivePressure", pressure)
			tool:SetAttribute("EffectiveFlow", flow)
			tool:SetAttribute("RecoilForce", recoil)
		end

		-- Kontrola přetlaku (> 10 bar varování, > 12 bar prasknutí hadice)
		if res.PumpPressureBar > Config.Water.PRESSURE.DANGER_KNOCKDOWN then
			InstructorService.TriggerRule("PUMP_OVERPRESSURE")
		end

		local hosesChanged = false
		-- Naplnění nebo vyprázdnění hadice změní její tloušťku
		for hoseId, hose in pairs(hoses) do
			local state = res.ByHose[hoseId]
			local pressure = if state then state.PressureBar else 0
			if (pressure > 1) ~= (hose.Pressure > 1) then
				hosesChanged = true
			end
			hose.Pressure = pressure
			hose.Flow = if state then state.FlowLpm else 0
		end
		for hoseId, hState in pairs(res.ByHose) do
			local hose = hoses[hoseId]
			if hose then
				if not hose.Burst and hState.PressureBar > Config.Water.PRESSURE.BURST_THRESHOLD then
					overpressureTimers[hoseId] = (overpressureTimers[hoseId] or 0) + stepDt
					if overpressureTimers[hoseId] >= Config.Water.PRESSURE.BURST_TIME_SEC then
						hose.Burst = true
						hosesChanged = true
						InstructorService.TriggerRule("HOSE_BURST")
					end
				else
					overpressureTimers[hoseId] = 0
				end
			end
		end

		if hosesChanged then
			HoseService.BroadcastHoses()
		end
	end)
end

return PumpService
