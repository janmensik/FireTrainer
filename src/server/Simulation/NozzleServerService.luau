--!strict
-- Serverová autorita proudnice: okluzní raycast + kužel, zásah ohně, zpětný ráz a jištění (H2)

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))
local WaterJet = require(Shared:WaitForChild("WaterJet"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))

local FireService = require(script.Parent:WaitForChild("FireService"))

local NozzleServerService = {}

local latestAim: { [Player]: { Origin: Vector3, Dir: Vector3, Time: number } } = {}
local unbracedTimers: { [Player]: number } = {}

local function getEquippedNozzle(player: Player): Tool?
	local char = player.Character
	if not char then
		return nil
	end
	local t = char:FindFirstChild("Proudnice")
	if t and t:IsA("Tool") then
		return t
	end
	return nil
end

local function isPartBlocked(part: BasePart): boolean
	local blockerName = part:GetAttribute("BlockedBy")
	if typeof(blockerName) == "string" and blockerName ~= "" then
		local parent = part.Parent
		if parent then
			local foundAny = false
			for _, name in ipairs(string.split(blockerName, "|")) do
				local blocker = parent:FindFirstChild(name)
				if blocker then
					foundAny = true
					if blocker:GetAttribute("IsOpen") == true then
						return false
					end
				end
			end
			return foundAny
		end
	end
	return false
end

-- Objemové (neviditelné) díly, kterými voda volně prochází
local function getVolumeParts(): { Instance }
	local list: { Instance } = {}
	for _, tag in ipairs({ "FireNode", "CompartmentZone", "LpgValve", "LadderTruss" }) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			table.insert(list, inst)
		end
	end
	return list
end

-- Vzdálenost od středu ohniska, na kterou ještě karoserie téhož auta vodu nezastaví
-- (střed motoru je cca 3 studs za bokem auta; zavřenou kapotu řeší BlockedBy)
local CAR_SHELL_DEPTH = 5.0

local function isPathClear(origin: Vector3, node: BasePart, rcParams: RaycastParams): boolean
	local res = Workspace:Raycast(origin, node.Position - origin, rcParams)
	if not res then
		return true
	end
	local car = node:FindFirstAncestor("ScenarioCar")
	if car ~= nil and res.Instance:IsDescendantOf(car) and (res.Position - node.Position).Magnitude <= CAR_SHELL_DEPTH then
		return true
	end
	if node:GetAttribute("IsFve") == true and (res.Instance.Name == "FvePanel" or res.Instance.Name == "FveFrame" or res.Instance.Name == "Roof") and (res.Position - node.Position).Magnitude <= 5.0 then
		return true
	end
	if res.Instance == node or (node:HasTag("AcetyleneBottle") and res.Instance:HasTag("AcetylenePart")) then
		return true
	end
	return false
end

local function streamParams(holder: Model?): RaycastParams
	local rcParams = RaycastParams.new()
	rcParams.FilterType = Enum.RaycastFilterType.Exclude
	local ignored = getVolumeParts()
	if holder then
		table.insert(ignored, holder)
	end
	rcParams.FilterDescendantsInstances = ignored
	return rcParams
end

-- Volně dostupná ohniska v kuželu proudu. toEdge: dosah se měří k okraji ohniska, ne ke středu
local function nodesInCone(origin: Vector3, dir: Vector3, maxDist: number, halfAngleRad: number, rcParams: RaycastParams, toEdge: boolean?): { { Node: BasePart, Dist: number } }
	local list = {}
	for _, node in ipairs(CollectionService:GetTagged("FireNode")) do
		if node:IsA("BasePart") and not isPartBlocked(node) then
			local toNode = node.Position - origin
			local dist = toNode.Magnitude
			local nodeRadius = (node.Size.X + node.Size.Y + node.Size.Z) / 6
			if dist <= maxDist + (if toEdge then nodeRadius else 0) and dist > 0.2 then
				local ang = math.acos(math.clamp(toNode.Unit:Dot(dir), -1, 1))
				-- Ohnisko má objem: stačí zasáhnout jeho okraj, ne přesný střed
				if ang <= halfAngleRad + math.atan(nodeRadius / dist) and isPathClear(origin, node, rcParams) then
					table.insert(list, { Node = node, Dist = dist })
				end
			end
		end
	end
	return list
end

-- Ohniska, na která dosáhne hasicí přístroj; stejné překážky jako u vody (zavřená kapota, zeď)
function NozzleServerService.NodesInReach(origin: Vector3, dir: Vector3, maxDist: number, halfAngleDeg: number, holder: Model?): { BasePart }
	local nodes: { BasePart } = {}
	for _, hit in ipairs(nodesInCone(origin, dir, maxDist, math.rad(halfAngleDeg), streamParams(holder), true)) do
		table.insert(nodes, hit.Node)
	end
	return nodes
end

local function rayEntersPart(origin: Vector3, dir: Vector3, length: number, part: BasePart): boolean
	local half = part.Size / 2
	for d = 0, length, 1 do
		local p = part.CFrame:PointToObjectSpace(origin + dir * d)
		if math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z then
			return true
		end
	end
	return false
end

-- Jistící hasič musí zůstat hned za proudařem
local function isBraceClose(char: Model?, userId: number): boolean
	local helper = Players:GetPlayerByUserId(userId)
	local a = char and char.PrimaryPart
	local b = helper and helper.Character and helper.Character.PrimaryPart
	return a ~= nil and b ~= nil and (a.Position - b.Position).Magnitude <= 7.0
end

-- Zásah plným proudem po balistické dráze. Vrací délku dráhy, kterou voda uletí k překážce
local function applyJet(
	origin: Vector3,
	dir: Vector3,
	flow: number,
	bar: number,
	stepDt: number,
	player: Player?,
	rcParams: RaycastParams
): number
	local pattern = Config.NozzlePatterns.COMPACT :: Types.NozzlePattern
	local trace = WaterJet.Trace(WaterJet.Launch(origin, dir, bar, flow))
	local hitDist = trace.Lengths[#trace.Lengths]
	local stop = trace.Points[#trace.Points]
	for i = 2, #trace.Points do
		local a, b = trace.Points[i - 1], trace.Points[i]
		local res = Workspace:Raycast(a, b - a, rcParams)
		if res then
			hitDist = trace.Lengths[i - 1] + (res.Position - a).Magnitude
			stop = res.Position - (b - a).Unit * 0.3 -- těsně před překážkou
			if res.Instance:IsA("BasePart") then
				FireService.ApplyWaterToPart(res.Instance, pattern, flow, stepDt, player)
			end
			break
		end
	end

	-- Ohnisko má objem a proud se s délkou tříští: stačí projít kolem jeho okraje.
	-- Za překážkou se dráha prodlužuje jen o tloušťku karoserie, průchod ověří isPathClear
	local spread = math.tan(math.rad(Config.Fire.COOLING.Compact.HalfAngleDeg))
	local function touches(part: BasePart, radius: number): boolean
		if part:GetAttribute("FuelClass") == "Liquid" then
			return WaterJet.HitsPool(trace, part, hitDist)
		end
		local miss, length, point = WaterJet.Closest(trace, part.Position, hitDist + CAR_SHELL_DEPTH)
		if miss > radius + 0.4 + length * spread then
			return false
		end
		return isPathClear(if length < hitDist - 0.3 then point else stop, part, rcParams)
	end
	for _, node in ipairs(CollectionService:GetTagged("FireNode")) do
		if node:IsA("BasePart") and not isPartBlocked(node) and touches(node, (node.Size.X + node.Size.Y + node.Size.Z) / 6) then
			FireService.ApplyWaterToPart(node, pattern, flow, stepDt, player)
		end
	end
	for _, tank in ipairs(CollectionService:GetTagged("LpgValve")) do
		if tank:IsA("BasePart") and touches(tank, 1.2) then
			FireService.ApplyWaterToPart(tank, pattern, flow, stepDt, player)
		end
	end
	for _, bottle in ipairs(CollectionService:GetTagged("AcetyleneBottle")) do
		if bottle:IsA("BasePart") and touches(bottle, 1.4) then
			FireService.ApplyWaterToPart(bottle, pattern, flow, stepDt, player)
		end
	end
	for _, pool in ipairs(CollectionService:GetTagged("ChlorinePool")) do
		if pool:IsA("BasePart") and WaterJet.HitsPool(trace, pool, hitDist) then
			FireService.ApplyWaterToPart(pool, pattern, flow, stepDt, player)
		end
	end
	for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
		if zone:IsA("BasePart") then
			for i = 2, #trace.Points do
				local a, b = trace.Points[i - 1], trace.Points[i]
				local len = math.min(trace.Lengths[i], hitDist) - trace.Lengths[i - 1]
				if len <= 0 then
					break
				end
				if rayEntersPart(a, (b - a).Unit, len, zone) then
					FireService.ApplyWaterToPart(zone, pattern, flow, stepDt, player)
					break
				end
			end
		end
	end
	return hitDist
end

-- Vzdálenost od ústí k nejbližšímu místu prostoru (uvnitř 0)
local function zoneDistance(zone: BasePart, pos: Vector3): number
	local p, h = zone.CFrame:PointToObjectSpace(pos), zone.Size / 2
	return Vector3.new(math.max(math.abs(p.X) - h.X, 0), math.max(math.abs(p.Y) - h.Y, 0), math.max(math.abs(p.Z) - h.Z, 0)).Magnitude
end

-- Roztříštěný proud se vzdáleností slábne, ostatní tvary ne
local function flowAt(pattern: Types.NozzlePattern, flow: number, dist: number): number
	if pattern ~= Config.NozzlePatterns.FOG then
		return flow
	end
	local fog = Config.Fire.COOLING.Fog
	local far = math.clamp((dist - fog.FullDistance) / (fog.Distance - fog.FullDistance), 0, 1)
	return flow * (1 - (1 - fog.FarEffect) * far)
end

-- Zásah jedním proudem: plný proud po dráze, ostatní okluzním raycastem a objemovým kuželem.
-- Vrací, kam až voda dostříkne. player je nil u proudnice ležící na zemi
function NozzleServerService.ApplyStream(
	origin: Vector3,
	dir: Vector3,
	pattern: Types.NozzlePattern,
	flow: number,
	bar: number,
	stepDt: number,
	player: Player?,
	holder: Model?
): number
	local coolCfg = Config.Fire.COOLING[pattern]
	local maxDist = coolCfg.Distance
	local halfAngleRad = math.rad(coolCfg.HalfAngleDeg)

	local rcParams = streamParams(holder)
	if pattern == Config.NozzlePatterns.COMPACT then
		return applyJet(origin, dir, flow, bar, stepDt, player, rcParams)
	end

	local result = Workspace:Raycast(origin, dir * maxDist, rcParams)
	local hitDist = if result then (result.Position - origin).Magnitude else maxDist

	if result and result.Instance and result.Instance:IsA("BasePart") then
		FireService.ApplyWaterToPart(result.Instance, pattern, flowAt(pattern, flow, hitDist), stepDt, player)
	end

	-- Kuželový zásah neblokovaných FireNode a CompartmentZone uvnitř dosahu
	for _, hit in ipairs(nodesInCone(origin, dir, maxDist, halfAngleRad, rcParams)) do
		FireService.ApplyWaterToPart(hit.Node, pattern, flowAt(pattern, flow, hit.Dist), stepDt, player)
	end

	-- Nádrž LPG se chladí i přes karoserii (voda stéká po podlaze kufru)
	for _, tank in ipairs(CollectionService:GetTagged("LpgValve")) do
		if tank:IsA("BasePart") then
			local toTank = tank.Position - origin
			local dist = toTank.Magnitude
			if dist <= maxDist and dist > 0.2 then
				local ang = math.acos(math.clamp(toTank.Unit:Dot(dir), -1, 1))
				if ang <= halfAngleRad + math.atan(1.2 / dist) and isPathClear(origin, tank, rcParams) then
					FireService.ApplyWaterToPart(tank, pattern, flowAt(pattern, flow, dist), stepDt, player)
				end
			end
		end
	end

	-- Acetylenová láhev se dá chladit i proudem vody skrz rozbité zadní okno bez otevírání vrat
	for _, bottle in ipairs(CollectionService:GetTagged("AcetyleneBottle")) do
		if bottle:IsA("BasePart") then
			local toBottle = bottle.Position - origin
			local dist = toBottle.Magnitude
			if dist <= maxDist and dist > 0.2 then
				local ang = math.acos(math.clamp(toBottle.Unit:Dot(dir), -1, 1))
				if ang <= halfAngleRad + math.atan(1.4 / dist) and isPathClear(origin, bottle, rcParams) then
					FireService.ApplyWaterToPart(bottle, pattern, flowAt(pattern, flow, dist), stepDt, player)
				end
			end
		end
	end

	-- Kouřovou vrstvu chladí jen voda, která se do prostoru opravdu dostane (ne přes zeď)
	for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
		if zone:IsA("BasePart") and rayEntersPart(origin, dir, hitDist, zone) then
			FireService.ApplyWaterToPart(zone, pattern, flowAt(pattern, flow, zoneDistance(zone, origin)), stepDt, player)
		end
	end

	-- Mrak amoniaku sráží roztříštěný proud / mlha a vodní clona
	for _, cloud in ipairs(CollectionService:GetTagged("AmmoniaCloud")) do
		if cloud:IsA("BasePart") then
			local dist = zoneDistance(cloud, origin)
			local toCloud = cloud.Position - origin
			local aimed = dist <= 1.0
				or rayEntersPart(origin, dir, maxDist, cloud)
				or (toCloud.Magnitude > 0.1 and toCloud.Unit:Dot(dir) >= math.cos(halfAngleRad + 0.35))
			if dist <= maxDist and aimed then
				FireService.ApplyWaterToPart(cloud, pattern, flowAt(pattern, flow, dist), stepDt, player)
			end
		end
	end

	-- Mrak plynného chloru lze ředit mlhou / clonou; louže zkapalněného chloru ale reaguje s vodou!
	for _, cloud in ipairs(CollectionService:GetTagged("ChlorineCloud")) do
		if cloud:IsA("BasePart") then
			local dist = zoneDistance(cloud, origin)
			local toCloud = cloud.Position - origin
			local aimed = dist <= 1.0
				or rayEntersPart(origin, dir, maxDist, cloud)
				or (toCloud.Magnitude > 0.1 and toCloud.Unit:Dot(dir) >= math.cos(halfAngleRad + 0.35))
			if dist <= maxDist and aimed then
				FireService.ApplyWaterToPart(cloud, pattern, flowAt(pattern, flow, dist), stepDt, player)
			end
		end
	end
	for _, pool in ipairs(CollectionService:GetTagged("ChlorinePool")) do
		if pool:IsA("BasePart") then
			local dist = zoneDistance(pool, origin)
			local toPool = pool.Position - origin
			local aimed = dist <= 1.0
				or rayEntersPart(origin, dir, maxDist, pool)
				or (toPool.Magnitude > 0.1 and toPool.Unit:Dot(dir) >= math.cos(halfAngleRad + 0.15))
			if dist <= maxDist and aimed then
				FireService.ApplyWaterToPart(pool, pattern, flowAt(pattern, flow, dist), stepDt, player)
			end
		end
	end
	return hitDist
end

function NozzleServerService.IsPlayerProvidingShield(player: Player): boolean
	local nozzle = getEquippedNozzle(player)
	if not nozzle then
		return false
	end
	return nozzle:GetAttribute("NozzleOpen") == true
		and nozzle:GetAttribute("Pattern") == Config.NozzlePatterns.SHIELD
		and ((nozzle:GetAttribute("EffectiveFlow") or 0) :: number) > 0
end

-- Leží nebo drží u místa někdo připojenou proudnici pod tlakem? Hasič s Halliganem ji má odloženou v batohu.
function NozzleServerService.IsChargedLineNear(pos: Vector3, reach: number?): boolean
	local charged: { [string]: boolean } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		for _, holder in ipairs({ (player.Character :: any) or false, (player:FindFirstChildOfClass("Backpack") :: any) or false }) do
			local nozzle = holder and holder:FindFirstChild("Proudnice")
			if nozzle and ((nozzle:GetAttribute("EffectivePressure") or 0) :: number) >= Config.Water.PRESSURE.MIN_WORKING then
				charged[(nozzle:GetAttribute("AttachedSocketId") or "") :: string] = true
			end
		end
	end
	for _, nozzle in ipairs(CollectionService:GetTagged("LaidNozzle")) do
		if ((nozzle:GetAttribute("EffectivePressure") or 0) :: number) >= Config.Water.PRESSURE.MIN_WORKING then
			charged[(nozzle:GetAttribute("AttachedSocketId") or "") :: string] = true
		end
	end
	for _, socket in ipairs(CollectionService:GetTagged("WaterSocket")) do
		local id = socket:GetAttribute("SocketId")
		if socket:IsA("BasePart") and typeof(id) == "string" and id ~= "" and charged[id] then
			if ((socket.Position - pos) * Vector3.new(1, 0, 1)).Magnitude <= (reach or Config.Entry.CHARGED_LINE_DIST) then
				return true
			end
		end
	end
	return false
end

-- Otevření dveří nebo vrat do hořícího prostoru bez připraveného proudu je chyba, otevřít ale jdou
function NozzleServerService.CheckOpening(player: Player, door: BasePart)
	local building = door:FindFirstAncestorOfClass("Model")
	if not building or NozzleServerService.IsChargedLineNear(door.Position) then
		return
	end
	for _, node in ipairs(CollectionService:GetTagged("FireNode")) do
		if node:IsDescendantOf(building) and node:GetAttribute("Active") == true then
			InstructorService.TriggerRule("OPEN_NO_WATER", player)
			return
		end
	end
end

function NozzleServerService.Init()
	Remotes.Get("UpdateNozzleControl").OnServerEvent:Connect(function(player, control, value)
		local nozzle = getEquippedNozzle(player)
		if not nozzle then
			-- Zkusíme i batoh, pokud hráč kliká rychle
			nozzle = player.Backpack:FindFirstChild("Proudnice") :: Tool?
		end
		if not nozzle then
			return
		end

		if control == "Open" and typeof(value) == "boolean" then
			nozzle:SetAttribute("NozzleOpen", value)
		elseif control == "Flow" and typeof(value) == "number" then
			for _, allowed in ipairs(Config.Water.FLOW_RATES) do
				if allowed == value then
					nozzle:SetAttribute("FlowSetting", value)
					break
				end
			end
		elseif control == "Pattern" and typeof(value) == "string" then
			if value == "Compact" or value == "Fog" or value == "Shield" then
				nozzle:SetAttribute("Pattern", value)
			end
		end
	end)

	Remotes.Get("AimNozzle").OnServerEvent:Connect(function(player, origin, dirUnit)
		if typeof(origin) ~= "Vector3" or typeof(dirUnit) ~= "Vector3" then
			return
		end
		if dirUnit.Magnitude < 0.01 then
			return
		end
		latestAim[player] = {
			Origin = origin,
			Dir = dirUnit.Unit,
			Time = os.clock(),
		}
	end)

	Remotes.Get("SetBraceTarget").OnServerEvent:Connect(function(player, targetUserId)
		-- Hasič H2/spoluhráč jistí střelce zezadu
		for _, p in ipairs(Players:GetPlayers()) do
			local n = getEquippedNozzle(p)
			if n then
				if typeof(targetUserId) == "number" and p.UserId == targetUserId then
					local c1 = player.Character and player.Character.PrimaryPart
					local c2 = p.Character and p.Character.PrimaryPart
					if c1 and c2 and (c1.Position - c2.Position).Magnitude <= 6.0 then
						n:SetAttribute("BracedByUserId", player.UserId)
					end
				elseif n:GetAttribute("BracedByUserId") == player.UserId then
					n:SetAttribute("BracedByUserId", 0)
				end
			end
		end
	end)

	-- Hlavní smyčka zásahu vodou a zpětného rázu (10 Hz)
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.1 then
			return
		end
		local stepDt = accum
		accum = 0.0

		for _, nozzle in ipairs(CollectionService:GetTagged("LaidNozzle")) do
			local handle = nozzle:FindFirstChild("Handle")
			local flow = (nozzle:GetAttribute("EffectiveFlow") or 0) :: number
			if handle and handle:IsA("BasePart") and nozzle:GetAttribute("NozzleOpen") == true and flow > 0 then
				local pattern = (nozzle:GetAttribute("Pattern") or Config.NozzlePatterns.COMPACT) :: Types.NozzlePattern
				local bar = (nozzle:GetAttribute("EffectivePressure") or 0) :: number
				local dist = NozzleServerService.ApplyStream(handle.Position, handle.CFrame.LookVector, pattern, flow, bar, stepDt, nil, nil)
				nozzle:SetAttribute("HitDist", math.round(dist * 2) / 2)
			end
		end

		local playerCount = #Players:GetPlayers()

		for _, player in ipairs(Players:GetPlayers()) do
			local nozzle = getEquippedNozzle(player)
			if not nozzle then
				unbracedTimers[player] = 0
				continue
			end

			local helperId = (nozzle:GetAttribute("BracedByUserId") or 0) :: number
			if helperId ~= 0 and not isBraceClose(player.Character, helperId) then
				nozzle:SetAttribute("BracedByUserId", 0)
			end

			local isOpen = nozzle:GetAttribute("NozzleOpen") == true
			local flow = (nozzle:GetAttribute("EffectiveFlow") or 0) :: number
			local pressure = (nozzle:GetAttribute("EffectivePressure") or 0) :: number
			local pattern = (nozzle:GetAttribute("Pattern") or Config.NozzlePatterns.COMPACT) :: Types.NozzlePattern

			if not isOpen or flow <= 0 then
				unbracedTimers[player] = 0
				continue
			end

			-- 1. Okluzní raycast + objemový kužel na ohniska
			local aim = latestAim[player]
			local char = player.Character
			if aim and char and (os.clock() - aim.Time) < 1.0 then
				local hitDist = NozzleServerService.ApplyStream(aim.Origin, aim.Dir, pattern, flow, pressure, stepDt, player, char)
				Remotes.Get("WaterBeamFeedback"):FireAllClients(player.UserId, hitDist, aim.Dir)
			end

			-- 2. Zpětný ráz na serveru a pád bez jištění (v multiplayeru)
			local bracedBy = (nozzle:GetAttribute("BracedByUserId") or 0) :: number
			if flow >= Config.Water.RECOIL.DANGER_FLOW and pressure >= Config.Water.RECOIL.DANGER_PRESSURE then
				if bracedBy == 0 then
					InstructorService.TriggerRule("NOZZLE_UNBRACED", player)
					if playerCount > 1 and pressure >= Config.Water.PRESSURE.DANGER_KNOCKDOWN then
						unbracedTimers[player] = (unbracedTimers[player] or 0) + stepDt
						if unbracedTimers[player] >= Config.Water.RECOIL.KNOCKDOWN_DELAY then
							local hum = char and char:FindFirstChildOfClass("Humanoid")
							if hum then
								hum.PlatformStand = true
								nozzle:SetAttribute("NozzleOpen", false)
								task.delay(2.5, function()
									if hum and hum.Parent then
										hum.PlatformStand = false
									end
								end)
							end
							unbracedTimers[player] = 0
						end
					end
				else
					unbracedTimers[player] = 0
				end
			else
				unbracedTimers[player] = 0
			end
		end
	end)
end

return NozzleServerService
