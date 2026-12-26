--!strict
-- Čistě funkční vícevětvový řešič vodní sítě (WaterNetworkGraph)
-- Podporuje: Hydrant -> CAS Nádrž -> Čerpadlo -> Vedení B -> Rozdělovač -> [C1, B-střed, C2]

local Config = require(script.Parent:WaitForChild("Config"))
local Types = require(script.Parent:WaitForChild("Types"))

local WaterNetworkGraph = {}
WaterNetworkGraph.__index = WaterNetworkGraph

export type NozzleInput = {
	SocketId: string,
	Open: boolean,
	FlowSetting: number,
	Pattern: Types.NozzlePattern,
}

export type PumpInput = {
	MainPower: boolean, -- hlavní vypínač panelu
	VacuumAuto: boolean, -- vývěva v poloze AUT
	TargetBar: number, -- automatická regulace tlaku, 0 = ruční plyn
	PtoActive: boolean,
	Rpm: number,
	TankValveOpen: boolean,
	FillValveOpen: boolean,
	DischargeB1Open: boolean,
	DischargeB2Open: boolean,
}

export type SolvedBranch = {
	PressureBar: number,
	FlowLpm: number,
	FreeDischarge: boolean,
}

export type GraphResult = {
	SuctionBar: number,
	Primed: number,
	DrySeconds: number,
	PumpPressureBar: number,
	TankLevelLiters: number,
	TotalOutflowLpm: number,
	HydrantInflowLpm: number,
	BySocket: { [string]: SolvedBranch },
	ByHose: { [string]: { PressureBar: number, FlowLpm: number } },
}

export type WaterNetworkInstance = typeof(setmetatable({}, WaterNetworkGraph))

function WaterNetworkGraph.new(initialTankLevel: number?)
	local self = setmetatable({}, WaterNetworkGraph)
	self.TankLevel = initialTankLevel or Config.Water.TANK_CAPACITY
	self.Primed = 0.0 -- 0 = čerpadlo plné vzduchu, 1 = zavodněné
	self.DrySeconds = 0.0
	self.Pump = {
		MainPower = false,
		VacuumAuto = false,
		TargetBar = 0,
		PtoActive = false,
		Rpm = Config.Water.RPM.MIN,
		TankValveOpen = false,
		FillValveOpen = false,
		DischargeB1Open = false,
		DischargeB2Open = false,
	} :: PumpInput
	return self
end

-- Pomocná funkce: výpočet třecí ztráty (voda teče celou délkou hadic, i když nejsou napnuté)
local function calcFrictionLoss(hoseType: Types.HoseType, lengthMeters: number, flowLpm: number): number
	if flowLpm <= 0 or lengthMeters <= 0 then
		return 0.0
	end
	if hoseType == "B" then
		local ratio = flowLpm / 400.0
		return Config.Water.HOSE.FRICTION_B_PER_20M * (lengthMeters / 20.0) * (ratio * ratio)
	else
		local ratio = flowLpm / 250.0
		return Config.Water.HOSE.FRICTION_C_PER_20M * (lengthMeters / 20.0) * (ratio * ratio)
	end
end

-- Průtok proudnicí; zavřená drží statický tlak
local function solveNozzle(noz: NozzleInput, pressure: number, loss: number): SolvedBranch
	if not noz.Open then
		return { PressureBar = pressure, FlowLpm = 0, FreeDischarge = false }
	end
	local working = math.max(0.0, pressure - loss)
	local scale = if working < Config.Water.PRESSURE.MIN_WORKING
		then (working / Config.Water.PRESSURE.MIN_WORKING) * 0.35
		else math.sqrt(working / 6.0)
	return { PressureBar = working, FlowLpm = math.min(noz.FlowSetting * scale, noz.FlowSetting * 1.45), FreeDischarge = false }
end

-- Hlavní výpočetní krok vodní sítě
function WaterNetworkGraph:Step(
	dt: number,
	sockets: { [string]: Types.SocketState },
	hoses: { [string]: Types.HoseRecord },
	nozzlesBySocket: { [string]: NozzleInput }
): GraphResult
	local pump = self.Pump
	local bySocket: { [string]: SolvedBranch } = {}
	local byHose: { [string]: { PressureBar: number, FlowLpm: number } } = {}

	-- 1. Doplňování z hydrantu přes CAS_FILL
	local hydrantInflow = 0.0
	local fillSocket = sockets["CAS_FILL"]
	if pump.FillValveOpen and fillSocket and fillSocket.ConnectedHoseId ~= "" then
		local fillHose = hoses[fillSocket.ConnectedHoseId]
		if fillHose and not fillHose.Burst and fillHose.StartSocketId ~= "" then
			local srcSocket = sockets[fillHose.StartSocketId]
			if srcSocket and srcSocket.SocketKind == "B_Out" and srcSocket.ValveOpen then
				hydrantInflow = Config.Water.HYDRANT_REFILL_RATE
				byHose[fillHose.Id] = { PressureBar = 4.5, FlowLpm = hydrantInflow }
			end
		end
	end

	-- 2. Zavodnění čerpadla: samospádem z nádrže, s vývěvou rychleji
	local limits = Config.Water.PUMP
	local hasSupply = pump.TankValveOpen and self.TankLevel > 0
	local vacuumRunning = pump.PtoActive and pump.VacuumAuto and self.Primed < 1
	if hasSupply then
		self.Primed = math.min(1, self.Primed + dt / (if vacuumRunning then limits.PRIME_VACUUM_SEC else limits.PRIME_SEC))
	elseif pump.PtoActive then
		self.Primed = math.max(0, self.Primed - dt / limits.DRAIN_SEC)
	end
	if pump.PtoActive and self.Primed <= 0 then
		self.DrySeconds += dt
	else
		self.DrySeconds = math.max(0, self.DrySeconds - dt * 3)
	end

	-- Základní tlak čerpadla
	local basePumpPressure = 0.0
	if pump.PtoActive and hasSupply and self.Primed >= 1 then
		local rpmNorm = math.clamp(
			(pump.Rpm - Config.Water.RPM.MIN) / (Config.Water.RPM.MAX - Config.Water.RPM.MIN),
			0.0,
			1.0
		)
		basePumpPressure = 1.5 + (rpmNorm * 12.5) -- 1.5 až 14.0 bar
	end

	-- Kudy voda pokračuje za koncem hadice: výstupy rozdělovače, nebo hadice C za přechodem B-C; nil, když nikam
	local function outletsBehind(finish: Types.SocketState): { Types.SocketState }?
		local nextHose = finish.NextHoseId
		if nextHose and nextHose ~= "" then
			local through = table.clone(finish)
			through.ConnectedHoseId = nextHose
			through.NextHoseId = nil
			through.HasNozzle = false
			through.ValveOpen = true
			return { through }
		end
		if finish.SocketKind ~= "B_In" or finish.SocketId == "CAS_FILL" then
			return nil
		end
		local list: { Types.SocketState } = {}
		for _, s in pairs(sockets) do
			if s.ParentEquipmentId == finish.ParentEquipmentId and s.SocketKind ~= "B_In" then
				table.insert(list, s)
			end
		end
		return list
	end

	-- Odhad odběru za výstupem, ze kterého se počítá tlaková ztráta v hadici
	local function estimateFlow(outlet: Types.SocketState, visited: { [string]: boolean }): number
		if not outlet.ValveOpen then
			return 0
		end
		local hose = hoses[outlet.ConnectedHoseId]
		local finish = if hose and hose.EndSocketId then sockets[hose.EndSocketId] else nil
		local at = if outlet.ConnectedHoseId == "" then outlet else finish
		local noz = if at and at.HasNozzle then nozzlesBySocket[at.SocketId] else nil
		if noz then
			return if noz.Open then noz.FlowSetting else 0
		elseif outlet.ConnectedHoseId == "" then
			return 380
		elseif not hose or visited[hose.Id] then
			return 0
		elseif hose.Burst or not hose.EndSocketId then
			return 320
		elseif not finish then
			return 0
		elseif string.sub(finish.SocketId, 1, 8) == "HOSE_END" and (finish.NextHoseId or "") == "" then
			return 280
		end
		visited[hose.Id] = true
		local total = 0.0
		for _, child in ipairs(outletsBehind(finish) or {}) do
			total += estimateFlow(child, visited)
		end
		return total
	end

	-- Voda za jedním výstupem (výtlak CAS, hydrant, výstup rozdělovače). Ven teče jen z otevřeného hrdla bez hadice,
	-- z volného konce hadice, z prasklé hadice a z otevřené proudnice; zavřený konec jen drží tlak
	local visitedHoses: { [string]: boolean } = {}
	local function solveOutlet(outlet: Types.SocketState, valveOpen: boolean, pressure: number, freeRate: number): number
		local id = outlet.SocketId
		if not valveOpen or pressure <= 0 then
			bySocket[id] = { PressureBar = 0, FlowLpm = 0, FreeDischarge = false }
			return 0.0
		end
		local push = math.sqrt(pressure / 6.0)

		if outlet.ConnectedHoseId == "" then
			local direct = if outlet.HasNozzle then nozzlesBySocket[id] else nil
			if direct then
				bySocket[id] = solveNozzle(direct, pressure, 0) -- proudnice nasazená přímo na výstupu
			else
				bySocket[id] = { PressureBar = pressure, FlowLpm = freeRate * push, FreeDischarge = true }
			end
			return bySocket[id].FlowLpm
		end

		local hose = hoses[outlet.ConnectedHoseId]
		if not hose or visitedHoses[hose.Id] then
			return 0.0
		end
		visitedHoses[hose.Id] = true
		local isB = hose.HoseType == "B"

		-- Prasklá hadice, nebo hadice, jejíž konec hasič nese
		if hose.Burst or not hose.EndSocketId then
			local leak = (if isB then 480.0 else 320.0) * push
			byHose[hose.Id] = { PressureBar = pressure * (if isB then 0.4 else 0.5), FlowLpm = leak }
			return leak
		end
		local finish = sockets[hose.EndSocketId]
		if not finish then
			return 0.0
		end

		if string.sub(finish.SocketId, 1, 8) == "HOSE_END" and (finish.NextHoseId or "") == "" then
			local noz = if finish.HasNozzle then nozzlesBySocket[finish.SocketId] else nil
			local branch: SolvedBranch
			if noz then
				branch = solveNozzle(noz, pressure, calcFrictionLoss(hose.HoseType, hose.Sections * Config.Water.HOSE.SECTION_METERS, noz.FlowSetting))
			else
				branch = {
					PressureBar = pressure * (if isB then 0.5 else 0.6),
					FlowLpm = (if isB then 480.0 else 280.0) * push,
					FreeDischarge = true,
				}
			end
			byHose[hose.Id] = { PressureBar = branch.PressureBar, FlowLpm = branch.FlowLpm }
			bySocket[finish.SocketId] = branch
			return branch.FlowLpm
		end

		local children = outletsBehind(finish) or {}
		local estimate = 0.0
		for _, child in ipairs(children) do
			estimate += estimateFlow(child, { [hose.Id] = true })
		end
		local inside = math.max(0.0, pressure - calcFrictionLoss(hose.HoseType, hose.Sections * Config.Water.HOSE.SECTION_METERS, estimate))
		local total = 0.0
		for _, child in ipairs(children) do
			total += solveOutlet(child, child.ValveOpen, inside, 360.0)
		end
		byHose[hose.Id] = { PressureBar = inside, FlowLpm = estimate }
		bySocket[finish.SocketId] = { PressureBar = inside, FlowLpm = estimate, FreeDischarge = false }
		return total
	end

	local function solveDischargeOutlet(socketId: string, valveOpen: boolean, sourcePressure: number): number
		local outlet = sockets[socketId]
		return if outlet then solveOutlet(outlet, valveOpen, sourcePressure, 550.0) else 0.0
	end

	local tankOutflow = solveDischargeOutlet("CAS_B1", pump.DischargeB1Open, basePumpPressure)
		+ solveDischargeOutlet("CAS_B2", pump.DischargeB2Open, basePumpPressure)

	-- Přímé zásobování rozdělovače z hydrantu (pokud hydrant není připojen do CAS_FILL)
	local hydrantDirectOutflow = 0.0
	local hydSocket = sockets["HYDRANT_1"]
	if hydSocket and hydSocket.ValveOpen and hydSocket.ConnectedHoseId == "" and not hydSocket.HasNozzle then
		bySocket["HYDRANT_1"] = { PressureBar = 4.5, FlowLpm = Config.Water.HYDRANT_REFILL_RATE, FreeDischarge = true }
	elseif hydSocket and hydSocket.ValveOpen then
		local hydHose = hoses[hydSocket.ConnectedHoseId]
		if hydSocket.HasNozzle or (hydHose and hydHose.EndSocketId ~= "CAS_FILL") then
			hydrantDirectOutflow = solveDischargeOutlet("HYDRANT_1", true, 4.5)
		end
	end

	local totalOutflow = tankOutflow + hydrantDirectOutflow

	-- 3. Bilance nádrže CAS
	local netLitersPerSec = (hydrantInflow - tankOutflow) / 60.0
	self.TankLevel = math.clamp(self.TankLevel + netLitersPerSec * dt, 0.0, Config.Water.TANK_CAPACITY)

	-- Pokles tlaku čerpadla při extrémním odběru (např. volně otevřené B hrdlo)
	local effectivePumpPressure = basePumpPressure
	if tankOutflow > 500 then
		effectivePumpPressure = math.max(1.0, basePumpPressure * math.clamp(1.0 - (tankOutflow - 500) / 1400, 0.35, 1.0))
	end

	-- Manovakuometr: podtlak vývěvy, za provozu mírný podtlak rostoucí s odběrem
	local suction = 0.0
	if vacuumRunning then
		suction = -0.7
	elseif basePumpPressure > 0 then
		suction = -0.05 - math.min(0.35, tankOutflow / 6000)
	end

	return {
		SuctionBar = suction,
		Primed = self.Primed,
		DrySeconds = self.DrySeconds,
		PumpPressureBar = effectivePumpPressure,
		TankLevelLiters = self.TankLevel,
		TotalOutflowLpm = totalOutflow,
		HydrantInflowLpm = hydrantInflow,
		BySocket = bySocket,
		ByHose = byHose,
	}
end

return WaterNetworkGraph
