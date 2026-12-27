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

local function collectNozzles(): ({ [string]: WaterNetworkGraph.NozzleInput }, { [string]: Instance })
	local inputs: { [string]: WaterNetworkGraph.NozzleInput } = {}
	local toolsBySocket: { [string]: Instance } = {}

	local function add(sid: string, nozzle: Instance)
		inputs[sid] = {
			SocketId = sid,
			Open = nozzle:GetAttribute("NozzleOpen") == true,
			FlowSetting = (nozzle:GetAttribute("FlowSetting") or Config.Water.DEFAULT_FLOW) :: number,
			Pattern = (nozzle:GetAttribute("Pattern") or Config.NozzlePatterns.COMPACT) :: any,
		}
		toolsBySocket[sid] = nozzle
	end
	for sid, model in pairs(HoseService.GetLaidNozzles()) do
		add(sid, model)
	end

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
					add(sid, nozzle)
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

-- Vypínače na šedém poli jsou elektrické; výtlaky (vřetenové ventily) a ruční plyn fungují i bez proudu
local ELECTRIC: { [string]: boolean } = {
	PtoActive = true,
	TankValveOpen = true,
	FillValveOpen = true,
	VacuumAuto = true,
	TargetBar = true,
}

local function handleControl(player: Player, control: string, value: any)
	local pump = graph.Pump
	if ELECTRIC[control] and not pump.MainPower then
		InstructorService.Notify(player, "Čerpadlo", "Panel je bez proudu. Nejdřív zapněte hlavní vypínač.")
		return
	end

	if control == "MainPower" and typeof(value) == "boolean" then
		pump.MainPower = value
		if not value then
			pump.PtoActive = false
			pump.TankValveOpen = false
			pump.FillValveOpen = false
			pump.VacuumAuto = false
			pump.TargetBar = 0
			pump.Rpm = Config.Water.RPM.MIN
		end
	elseif control == "PtoActive" and typeof(value) == "boolean" then
		if value then
			local cas = Workspace:FindFirstChild("CAS") :: Model?
			if cas and not (cas:GetAttribute("ChocksPlaced") == true or cas:GetAttribute("HandbrakeSet") == true) then
				InstructorService.TriggerRule("CAS_UNSECURED", player)
				return
			end
			if pump.Rpm > Config.Water.PUMP.PTO_MAX_RPM then
				InstructorService.Notify(player, "Čerpadlo", "Pomocný pohon se zapíná při volnoběhu. Stáhněte ruční plyn dolů.")
				return
			end
		else
			pump.TargetBar = 0
			pump.Rpm = Config.Water.RPM.MIN
		end
		pump.PtoActive = value
	elseif control == "TankValveOpen" and typeof(value) == "boolean" then
		pump.TankValveOpen = value
	elseif control == "FillValveOpen" and typeof(value) == "boolean" then
		pump.FillValveOpen = value
	elseif control == "VacuumAuto" and typeof(value) == "boolean" then
		pump.VacuumAuto = value
	elseif control == "DischargeB1Open" and typeof(value) == "boolean" then
		pump.DischargeB1Open = value
	elseif control == "DischargeB2Open" and typeof(value) == "boolean" then
		pump.DischargeB2Open = value
	elseif control == "TargetBar" and typeof(value) == "number" then
		if value == 0 or table.find(Config.Water.PUMP.PRESETS, value) then
			pump.TargetBar = value
		end
	elseif control == "Rpm" and typeof(value) == "number" and value == value then
		pump.TargetBar = 0 -- ruční plyn vyřadí automatiku
		pump.Rpm = math.clamp(value, Config.Water.RPM.MIN, Config.Water.RPM.MAX)
	end
end

-- Automatická regulace: otáčky se plynule upravují, dokud tlak neodpovídá předvolbě
local function regulatePressure(pressure: number, dt: number)
	local pump = graph.Pump
	if pump.TargetBar <= 0 or not pump.PtoActive or pressure <= 0 then
		return
	end
	local err = pump.TargetBar - pressure
	if math.abs(err) > 0.05 then
		pump.Rpm = math.clamp(pump.Rpm + math.clamp(err * 320, -600, 600) * dt, Config.Water.RPM.MIN, Config.Water.RPM.MAX)
	end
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

		handleControl(player, control, value)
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

		regulatePressure(res.PumpPressureBar, stepDt)
		if res.DrySeconds > Config.Water.PUMP.DRY_LIMIT_SEC then
			InstructorService.TriggerRule("PUMP_DRY_RUN")
		end

		-- Replikace stavu čerpadla
		branchesFolder:SetAttribute("MainPower", graph.Pump.MainPower)
		branchesFolder:SetAttribute("VacuumAuto", graph.Pump.VacuumAuto)
		branchesFolder:SetAttribute("TargetBar", graph.Pump.TargetBar)
		branchesFolder:SetAttribute("SuctionBar", res.SuctionBar)
		branchesFolder:SetAttribute("Primed", res.Primed)
		branchesFolder:SetAttribute("DrySeconds", res.DrySeconds)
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

		-- Tlak a průtok na výstupech rozdělovačů pro ovládací okno hráče
		for id, socket in pairs(sockets) do
			local free = res.BySocket[id]
			HoseService.SetSpill(id, if free and free.FreeDischarge then free.FlowLpm else 0)
			if string.sub(socket.ParentEquipmentId, 1, 11) == "Distributor" then
				local state: any = if socket.ConnectedHoseId ~= "" then res.ByHose[socket.ConnectedHoseId] else res.BySocket[id]
				local live = state ~= nil and (socket.SocketKind == "B_In" or socket.ValveOpen)
				HoseService.SetReading(id, if live then state.PressureBar else 0, if live then state.FlowLpm else 0)
			elseif socket.SocketKind == "C_In" then
				local state: any = if socket.ConnectedHoseId ~= "" then res.ByHose[socket.ConnectedHoseId] else res.BySocket[id]
				local p = if state then state.PressureBar else 0
				local f = if state then state.FlowLpm else 0
				HoseService.SetReading(id, p, f)
			end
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
		HoseService.UpdateCarriedSpills()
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
