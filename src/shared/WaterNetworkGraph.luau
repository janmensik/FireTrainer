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

	-- Pomocná funkce pro sledování jedné výtlačné větve (CAS B1/B2 nebo přímý hydrant)
	local function solveDischargeOutlet(socketId: string, valveOpen: boolean, sourcePressure: number): number
		local branchOutflow = 0.0
		local outlet = sockets[socketId]
		if not outlet or sourcePressure <= 0 or not valveOpen then
			if outlet then
				bySocket[socketId] = { PressureBar = 0, FlowLpm = 0, FreeDischarge = false }
			end
			return 0.0
		end

		-- Případ A: Výtlak otevřen bez připojené hadice -> voda stříká volně z hrdla
		if outlet.ConnectedHoseId == "" then
			local freeFlow = 550.0 * math.sqrt(sourcePressure / 6.0)
			branchOutflow += freeFlow
			bySocket[socketId] = { PressureBar = sourcePressure, FlowLpm = freeFlow, FreeDischarge = true }
			return branchOutflow
		end

		local hoseB = hoses[outlet.ConnectedHoseId]
		if not hoseB then
			return 0.0
		end

		-- Případ B: Hadice B je prasklá nebo nemá připojený druhý konec
		if hoseB.Burst or not hoseB.EndSocketId then
			local leakFlow = 480.0 * math.sqrt(sourcePressure / 6.0)
			branchOutflow += leakFlow
			byHose[hoseB.Id] = { PressureBar = sourcePressure * 0.4, FlowLpm = leakFlow }
			return branchOutflow
		end

		local endSocket = sockets[hoseB.EndSocketId]
		if not endSocket then
			return 0.0
		end

		-- Najdeme rozdělovač připojený k tomuto konci (pokud jde o DIST_IN)
		local distId = endSocket.ParentEquipmentId
		local childOutlets: { Types.SocketState } = {}
		for _, s in pairs(sockets) do
			if s.ParentEquipmentId == distId and (s.SocketKind == "C_Out" or s.SocketKind == "B_Out") then
				table.insert(childOutlets, s)
			end
		end

		-- Odhadneme celkový průtok do rozdělovače pro výpočet tlakové ztráty v hadici B
		local distFlowEstimate = 0.0
		for _, child in ipairs(childOutlets) do
			if child.ValveOpen then
				if child.ConnectedHoseId == "" then
					distFlowEstimate += 380.0
				else
					local hc = hoses[child.ConnectedHoseId]
					if hc then
						if hc.Burst or not hc.EndSocketId then
							distFlowEstimate += 320.0
						else
							local noz = nozzlesBySocket[hc.EndSocketId]
							if noz and noz.Open then
								distFlowEstimate += noz.FlowSetting
							elseif not child.HasNozzle and not hc.EndSocketId then
								distFlowEstimate += 300.0
							end
						end
					end
				end
			end
		end

		local bLoss = calcFrictionLoss("B", hoseB.Sections * Config.Water.HOSE.SECTION_METERS, distFlowEstimate)
		local distPressure = math.max(0.0, sourcePressure - bLoss)
		byHose[hoseB.Id] = { PressureBar = distPressure, FlowLpm = distFlowEstimate }
		bySocket[endSocket.SocketId] = { PressureBar = distPressure, FlowLpm = distFlowEstimate, FreeDischarge = false }

		-- Vyřešíme každý výtok rozdělovače
		for _, child in ipairs(childOutlets) do
			if not child.ValveOpen or distPressure <= 0 then
				bySocket[child.SocketId] = { PressureBar = 0, FlowLpm = 0, FreeDischarge = false }
				continue
			end

			if child.ConnectedHoseId == "" then
				-- Otevřený ventil na rozdělovači bez hadice
				local freeFlow = 360.0 * math.sqrt(distPressure / 6.0)
				branchOutflow += freeFlow
				bySocket[child.SocketId] = { PressureBar = distPressure, FlowLpm = freeFlow, FreeDischarge = true }
				continue
			end

			local hc = hoses[child.ConnectedHoseId]
			if not hc then
				continue
			end

			if hc.Burst or not hc.EndSocketId then
				local leakFlow = 320.0 * math.sqrt(distPressure / 6.0)
				branchOutflow += leakFlow
				byHose[hc.Id] = { PressureBar = distPressure * 0.5, FlowLpm = leakFlow }
				continue
			end

			local endC = sockets[hc.EndSocketId]
			local noz = nozzlesBySocket[hc.EndSocketId]

			-- Pokud na konci není proudnice (jen položená otevřená koncovka na zemi)
			if not endC or not endC.HasNozzle or not noz then
				local openEndFlow = 280.0 * math.sqrt(distPressure / 6.0)
				branchOutflow += openEndFlow
				byHose[hc.Id] = { PressureBar = distPressure * 0.6, FlowLpm = openEndFlow }
				bySocket[hc.EndSocketId] = { PressureBar = distPressure * 0.6, FlowLpm = openEndFlow, FreeDischarge = true }
				continue
			end

			if not noz.Open then
				-- Proudnice je zavřená: statický tlak v hadici
				byHose[hc.Id] = { PressureBar = distPressure, FlowLpm = 0 }
				bySocket[hc.EndSocketId] = { PressureBar = distPressure, FlowLpm = 0, FreeDischarge = false }
			else
				local cLoss = calcFrictionLoss(hc.HoseType, hc.Sections * Config.Water.HOSE.SECTION_METERS, noz.FlowSetting)
				local nozzlePressure = math.max(0.0, distPressure - cLoss)
				local pressureScale = if nozzlePressure < Config.Water.PRESSURE.MIN_WORKING
					then (nozzlePressure / Config.Water.PRESSURE.MIN_WORKING) * 0.35
					else math.sqrt(nozzlePressure / 6.0)
				local actualFlow = math.min(noz.FlowSetting * pressureScale, noz.FlowSetting * 1.45)

				branchOutflow += actualFlow
				byHose[hc.Id] = { PressureBar = nozzlePressure, FlowLpm = actualFlow }
				bySocket[hc.EndSocketId] = { PressureBar = nozzlePressure, FlowLpm = actualFlow, FreeDischarge = false }
			end
		end

		return branchOutflow
	end

	local tankOutflow = solveDischargeOutlet("CAS_B1", pump.DischargeB1Open, basePumpPressure)
		+ solveDischargeOutlet("CAS_B2", pump.DischargeB2Open, basePumpPressure)

	-- Přímé zásobování rozdělovače z hydrantu (pokud hydrant není připojen do CAS_FILL)
	local hydrantDirectOutflow = 0.0
	local hydSocket = sockets["HYDRANT_1"]
	if hydSocket and hydSocket.ValveOpen and hydSocket.ConnectedHoseId ~= "" then
		local hydHose = hoses[hydSocket.ConnectedHoseId]
		if hydHose and hydHose.EndSocketId and hydHose.EndSocketId ~= "CAS_FILL" then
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
