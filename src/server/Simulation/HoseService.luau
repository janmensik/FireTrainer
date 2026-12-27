--!strict
-- Správa vodních portů (WaterSocket), rozdělovačů a Walk-and-Lay hadic

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))
local Ground = require(Shared:WaitForChild("Ground"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))
local DistributorBuilder = require(Core:WaitForChild("DistributorBuilder"))
local EquipmentService = require(Core:WaitForChild("EquipmentService"))
local HandToolBuilder = require(Core:WaitForChild("HandToolBuilder"))

local HoseService = {}

local sockets: { [string]: BasePart } = {}
local hoses: { [string]: Types.HoseRecord } = {}
local carryingByPlayer: { [Player]: string } = {} -- HoseId nesené hasičem
local laidNozzles: { [string]: Model } = {} -- proudnice položené na zemi i s hadicí, podle SocketId jejího konce
local nextId = 0

local SECTION = Config.Water.HOSE.SECTION_LENGTH

local function allocId(prefix: string): string
	nextId += 1
	return string.format("%s_%d", prefix, nextId)
end

local function refreshSockets()
	table.clear(sockets)
	for _, inst in ipairs(CollectionService:GetTagged("WaterSocket")) do
		if inst:IsA("BasePart") then
			local id = inst:GetAttribute("SocketId")
			if typeof(id) == "string" and id ~= "" then
				sockets[id] = inst
			end
		end
	end
end

function HoseService.RefreshSockets()
	refreshSockets()
end

function HoseService.GetSocketSnapshots(): { [string]: Types.SocketState }
	local out: { [string]: Types.SocketState } = {}
	for id, part in pairs(sockets) do
		if part.Parent then
			out[id] = {
				SocketId = id,
				SocketKind = (part:GetAttribute("SocketKind") or "C_Out") :: Types.SocketKind,
				ParentEquipmentId = (part:GetAttribute("ParentEquipmentId") or "") :: string,
				ValveOpen = part:GetAttribute("ValveOpen") == true,
				ConnectedHoseId = (part:GetAttribute("ConnectedHoseId") or "") :: string,
				NextHoseId = (part:GetAttribute("NextHoseId") or "") :: string,
				HasNozzle = part:GetAttribute("HasNozzle") == true,
				WorldPosition = part.Position,
			}
		end
	end
	return out
end

-- Údaje, které klient ukazuje u výstupů rozdělovače (zaokrouhlené, ať se zbytečně neposílají)
function HoseService.SetReading(socketId: string, pressure: number, flow: number)
	local part = sockets[socketId]
	if part then
		part:SetAttribute("PressureBar", math.round(pressure * 10) / 10)
		part:SetAttribute("FlowLpm", math.round(flow / 5) * 5)
	end
end

-- Voda volně tekoucí z hrdla na zem; kreslí ji WaterSpillController
function HoseService.SetSpill(socketId: string, flow: number)
	local part = sockets[socketId]
	if part then
		part:SetAttribute("SpillLpm", math.round(flow / 5) * 5)
	end
end

-- Voda z konce hadice, který hasič právě nese
function HoseService.UpdateCarriedSpills()
	for _, player in ipairs(Players:GetPlayers()) do
		local root = player.Character and player.Character.PrimaryPart
		if not root then
			continue
		end
		local hose = hoses[carryingByPlayer[player] or ""]
		local flow = if hose and not hose.Burst then math.round(hose.Flow / 5) * 5 else 0
		if (root:GetAttribute("SpillLpm") or 0) ~= flow then
			root:SetAttribute("SpillFrom", Vector3.new(1.2, -0.9, -0.4))
			root:SetAttribute("SpillAxis", -Vector3.zAxis)
			root:SetAttribute("SpillLpm", flow)
		end
	end
end

function HoseService.GetLaidNozzles(): { [string]: Model }
	return laidNozzles
end

function HoseService.GetHoses(): { [string]: Types.HoseRecord }
	return hoses
end

function HoseService.BroadcastHoses()
	local list = {}
	for _, h in pairs(hoses) do
		table.insert(list, h)
	end
	Remotes.Get("HoseSync"):FireAllClients(list)
end

local function createSocketPart(
	name: string,
	cframe: CFrame,
	parent: Instance,
	socketId: string,
	socketKind: Types.SocketKind,
	parentEquipId: string,
	valveOpen: boolean
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(0.75, 0.75, 0.75)
	p.CFrame = cframe
	p.Transparency = 1 -- spojku kreslí DistributorBuilder nebo klient na konci hadice
	p.CanQuery = false
	p.Anchored = true
	p.CanCollide = false
	p.Parent = parent

	CollectionService:AddTag(p, "WaterSocket")
	p:SetAttribute("SocketId", socketId)
	p:SetAttribute("SocketKind", socketKind)
	p:SetAttribute("ParentEquipmentId", parentEquipId)
	p:SetAttribute("ValveOpen", valveOpen)
	p:SetAttribute("ConnectedHoseId", "")
	p:SetAttribute("HasNozzle", false)

	local att = Instance.new("Attachment")
	att.Name = "SocketAttach"
	att.Parent = p

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Připojit / Ventil"
	prompt.ObjectText = "Spojka"
	prompt.HoldDuration = 0.2
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = p

	sockets[socketId] = p
	return p
end

local function pathLength(pts: { Vector3 }): number
	local len = 0.0
	for i = 2, #pts do
		len += (pts[i] - pts[i - 1]).Magnitude
	end
	return len
end

-- Je cíl v dosahu hadice (napnuté přímo od začátku)?
local function inReach(hose: Types.HoseRecord, pos: Vector3): boolean
	return (pos - hose.ControlPoints[1]).Magnitude <= hose.MaxLength
end

-- Hadice delší než MaxLength se napne: vypustí nejstarší ohyby trasy
local function tightenHose(hose: Types.HoseRecord)
	local pts = hose.ControlPoints
	while #pts > 2 and pathLength(pts) > hose.MaxLength do
		table.remove(pts, 2)
	end
	hose.CurrentLength = pathLength(pts)
	-- Za spojkou nesmí být víc než zbývající hadice, před ní také ne
	for i, at in ipairs(hose.Joints) do
		local behind = (hose.Sections - i) * SECTION
		hose.Joints[i] = math.min(i * SECTION, math.max(at, hose.CurrentLength - behind))
	end
end

local function notifyTooShort(player: Player, sections: number)
	InstructorService.Notify(player, "Hadice", string.format(
		"Vedení je napnuté na celých %.0f m. Konec položte (G), vezměte do ruky další hadici a připojte ji na konec (E).",
		sections * Config.Water.HOSE.SECTION_METERS
	))
end

local function setPromptEnabled(socket: BasePart, enabled: boolean)
	local prompt = socket:FindFirstChildOfClass("ProximityPrompt")
	if prompt and prompt.Enabled ~= enabled then
		prompt.Enabled = enabled
	end
end

-- Konec hadice C sleduje hasiče s připojenou proudnicí; vrací true při změně trasy
local function followNozzle(player: Player): boolean
	local char = player.Character
	local hrp = char and char.PrimaryPart
	local nozzle = (char and char:FindFirstChild("Proudnice")) or player.Backpack:FindFirstChild("Proudnice")
	if not nozzle then
		return false
	end
	local sid = nozzle:GetAttribute("AttachedSocketId")
	local socket = if typeof(sid) == "string" then sockets[sid] else nil
	if not socket then
		return false
	end
	local hose: Types.HoseRecord? = hoses[(socket:GetAttribute("ConnectedHoseId") or "") :: string]
	if hose and hose.EndSocketId ~= sid then
		return false
	end

	local held = hrp ~= nil and nozzle.Parent == char
	setPromptEnabled(socket, not held)
	if not held or not hrp then
		return false
	end

	local target = hrp.Position - Vector3.new(0, 2.5, 0)
	local gap = (target - socket.Position).Magnitude
	-- Bez hadice (přímo na výstupu) se s proudnicí nedá odejít
	if gap > 8 then
		-- Proudnice byla odložena u konce hadice nebo je hadice napnutá na doraz
		nozzle:SetAttribute("AttachedSocketId", "")
		nozzle:SetAttribute("NozzleOpen", false)
		nozzle:SetAttribute("EffectivePressure", 0)
		nozzle:SetAttribute("EffectiveFlow", 0)
		nozzle:SetAttribute("RecoilForce", 0)
		socket:SetAttribute("HasNozzle", false)
		setPromptEnabled(socket, true)
		InstructorService.Notify(player, "Hadice", "Proudnice se odpojila. Vraťte se ke spojce a znovu ji připojte (E).")
		return false
	end
	if not hose then
		return false
	end
	if gap < 0.4 then
		return false
	end
	if not inReach(hose, target) then
		notifyTooShort(player, hose.Sections)
		return false
	end

	local pts = hose.ControlPoints
	pts[#pts] = target
	-- Při návratu po vlastní trase se hadice nezdvojuje
	for i = 2, #pts - 2 do
		if (pts[i] - target).Magnitude < Config.Water.HOSE.SAMPLE_INTERVAL then
			for _ = i + 1, #pts - 1 do
				table.remove(pts, i + 1)
			end
			break
		end
	end
	if #pts < 2 or (target - pts[#pts - 1]).Magnitude >= Config.Water.HOSE.SAMPLE_INTERVAL then
		table.insert(pts, target)
	end
	tightenHose(hose)
	socket.CFrame = CFrame.new(target)
	return true
end

-- Odpojí proudnici, která je na daném konci (nil = všechny, při změně scénáře)
local function detachNozzleFrom(socketId: string?)
	for id, model in pairs(laidNozzles) do
		if socketId == nil or id == socketId then
			laidNozzles[id] = nil
			local socket = sockets[id]
			if socket then
				socket:SetAttribute("NozzleLaid", false)
				socket:SetAttribute("HasNozzle", false)
			end
			if socketId ~= nil and model.Parent then
				local at = model:GetPivot()
				local aside = Vector3.new(-at.LookVector.Z, 0, at.LookVector.X) * 0.9
				EquipmentService.LayOnGround("Proudnice", at.Position + aside, math.atan2(-at.LookVector.X, -at.LookVector.Z))
			end
			model:Destroy()
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		for _, nozzle in ipairs({ (p.Character :: any) or false, (p:FindFirstChildOfClass("Backpack") :: any) or false }) do
			nozzle = nozzle and nozzle:FindFirstChild("Proudnice")
			if nozzle and (socketId == nil or nozzle:GetAttribute("AttachedSocketId") == socketId) then
				nozzle:SetAttribute("AttachedSocketId", "")
				nozzle:SetAttribute("NozzleOpen", false)
				nozzle:SetAttribute("EffectivePressure", 0)
				nozzle:SetAttribute("EffectiveFlow", 0)
				nozzle:SetAttribute("RecoilForce", 0)
			end
		end
	end
end

-- Přechod B-C nasazený přímo na pevném výstupu (výtlak CAS, hydrant, střed rozdělovače); na konci hadice ho kreslí klient
local ADAPTER_MODEL = "NasazenyPrechod"

-- Směr ven z hrdla, na který se nasazuje proudnice nebo přechod
local function outward(socket: BasePart): CFrame
	local axis = (socket:GetAttribute("SpillAxis") or -Vector3.zAxis) :: Vector3
	local dir = socket.CFrame:VectorToWorldSpace(axis)
	local up = if math.abs(dir.Y) > 0.95 then Vector3.zAxis else Vector3.yAxis
	return CFrame.lookAt(socket.Position, socket.Position + dir, up)
end

local function anchorModel(model: Model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
		elseif d:IsA("WeldConstraint") then
			d:Destroy()
		end
	end
end

local function isHoseEnd(socketId: string): boolean
	return string.sub(socketId, 1, 8) == "HOSE_END"
end

-- Přechod patří hasiči zpátky; co neunese, zůstane ležet
local function giveAdapter(player: Player, pos: Vector3)
	if not EquipmentService.GiveTool(player, "Prechod") then
		EquipmentService.LayOnGround("Prechod", pos + Vector3.new(0.9, 0, 0.9), 0)
	end
end

local function attachAdapter(player: Player, tool: Instance, socketId: string, socket: BasePart)
	local hose = hoses[(socket:GetAttribute("ConnectedHoseId") or "") :: string]
	if socket:GetAttribute("SocketKind") ~= "B_Out" or (hose and (hose.EndSocketId ~= socketId or hose.Reversed)) then
		return
	end
	tool:Destroy()
	socket:SetAttribute("SocketKind", "C_Out")
	socket:SetAttribute("Adapter", true)
	if hose then
		hose.Adapter = true
		HoseService.BroadcastHoses()
	else
		local model = EquipmentService.BuildModel("Prechod")
		model.Name = ADAPTER_MODEL
		anchorModel(model)
		model:PivotTo(outward(socket) * CFrame.new(0, 0, -0.5))
		model.Parent = socket
	end
	InstructorService.LogEvent(string.format("%s nasadil přechod B-C.", player.Name))
end

local function detachAdapter(player: Player, socketId: string, socket: BasePart)
	if socket:GetAttribute("Adapter") ~= true then
		return
	end
	local hose = hoses[(socket:GetAttribute("ConnectedHoseId") or "") :: string]
	if ((socket:GetAttribute("NextHoseId") or "") :: string) ~= "" or (hose and hose.EndSocketId ~= socketId) then
		InstructorService.Notify(player, "Přechod B-C", "Nejdřív smotejte hadici C, která z něj vede (H).")
		return
	end
	detachNozzleFrom(socketId)
	socket:SetAttribute("HasNozzle", false)
	setPromptEnabled(socket, true)
	socket:SetAttribute("SocketKind", "B_Out")
	socket:SetAttribute("Adapter", false)
	local model = socket:FindFirstChild(ADAPTER_MODEL)
	if model then
		model:Destroy()
	end
	if hose then
		hose.Adapter = false
		HoseService.BroadcastHoses()
	end
	giveAdapter(player, socket.Position)
end

-- Výzva F, kterou jde položené vybavení zase zvednout a odnést do CAS
local function addPickup(part: BasePart, model: Model, toolName: string, title: string, refuse: (player: Player) -> string?)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Zvednout"
	prompt.ActionText = "Zvednout"
	prompt.ObjectText = title
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 6
	prompt.RequiresLineOfSight = false
	prompt.UIOffset = Vector2.new(0, 80)
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		if not model.Parent then
			return
		end
		local reason = refuse(player)
		if reason then
			InstructorService.Notify(player, title, reason)
		elseif EquipmentService.GiveTool(player, toolName) then
			model:Destroy()
		else
			InstructorService.Notify(player, title, "Další už neunesete.")
		end
	end)
end

-- Připojí volný konec položené nebo nesené hadice ke spojce
local function connectEnd(hose: Types.HoseRecord, socketId: string, socket: BasePart)
	local pts = hose.ControlPoints
	if hose.EndSocketId then
		local old = sockets[hose.EndSocketId]
		sockets[hose.EndSocketId] = nil
		if old then
			old:Destroy()
		end
		pts[#pts] = socket.Position
	else
		table.insert(pts, socket.Position)
	end
	tightenHose(hose)
	hose.EndSocketId = socketId
	hose.CarrierUserId = nil
	socket:SetAttribute("ConnectedHoseId", hose.Id)
	HoseService.BroadcastHoses()
end

-- Konec hadice B a volný vstup rozdělovače položené těsně u sebe se spojí samy.
-- Jinak by to vypadalo, že teče ze zavřeného rozdělovače, a voda by přitom tekla z hadice vedle.
local SNAP_DISTANCE = 6
local JOIN_DISTANCE = 12 -- na výzvu u vstupu se připojí i konec ležící dál

-- Smí volný konec hadice B do tohoto vstupu? Hadice z výstupu téhož rozdělovače by vodu vedla dokola
local function canFeed(hose: Types.HoseRecord, inlet: BasePart): boolean
	local start = sockets[hose.StartSocketId]
	return hose.HoseType == "B" and not hose.Adapter and not hose.Reversed
		and inlet:GetAttribute("SocketKind") == "B_In" and inlet:GetAttribute("ConnectedHoseId") == ""
		and not (start and start:GetAttribute("ParentEquipmentId") == inlet:GetAttribute("ParentEquipmentId"))
end

-- Připojí ke vstupu B nejbližší konec hadice, který leží na zemi vedle něj
local function joinLaidEnd(player: Player, socketId: string, inlet: BasePart)
	local best: Types.HoseRecord? = nil
	local bestDist = JOIN_DISTANCE
	for _, hose in pairs(hoses) do
		local finish = if hose.EndSocketId and isHoseEnd(hose.EndSocketId) then sockets[hose.EndSocketId] else nil
		if finish and canFeed(hose, inlet) then
			local dist = (finish.Position - inlet.Position).Magnitude
			if dist < bestDist then
				best, bestDist = hose, dist
			end
		end
	end
	if not best then
		return
	elseif not inReach(best, inlet.Position) then
		notifyTooShort(player, best.Sections)
		return
	end
	connectEnd(best, socketId, inlet)
end

-- Otočí hadici rozvinutou od vstupu tak, aby vedla po směru vody
local function flipHose(hose: Types.HoseRecord)
	local points, joints = {}, {}
	for i = #hose.ControlPoints, 1, -1 do
		table.insert(points, hose.ControlPoints[i])
	end
	for i = #hose.Joints, 1, -1 do
		table.insert(joints, hose.CurrentLength - hose.Joints[i])
	end
	hose.ControlPoints, hose.Joints = points, joints
	hose.Reversed = false
end

-- Druhý konec hadice rozvinuté od vstupu B se připojil na výtlak, hydrant nebo střed rozdělovače
local function connectReversed(hose: Types.HoseRecord, socketId: string, socket: BasePart)
	table.insert(hose.ControlPoints, socket.Position)
	tightenHose(hose)
	flipHose(hose)
	hose.EndSocketId = hose.StartSocketId
	hose.StartSocketId = socketId
	hose.CarrierUserId = nil
	socket:SetAttribute("ConnectedHoseId", hose.Id)
	HoseService.BroadcastHoses()
end

-- Spojí hadici od zdroje s hadicí rozvinutou od vstupu; jedna z nich leží koncem na zemi, druhou hasič nese
local function mergeHoses(player: Player, up: Types.HoseRecord, down: Types.HoseRecord, endId: string, finish: BasePart): boolean
	if up.Sections + down.Sections > Config.Water.HOSE.MAX_SECTIONS then
		InstructorService.Notify(player, "Hadice", "Vedení by mělo příliš mnoho hadic. Přesuňte rozdělovač blíž.")
		return false
	end
	local carried = if up.CarrierUserId then up else down
	table.insert(carried.ControlPoints, finish.Position)
	tightenHose(carried)
	flipHose(down)
	table.insert(up.Joints, up.CurrentLength)
	for _, at in ipairs(down.Joints) do
		table.insert(up.Joints, up.CurrentLength + at)
	end
	for i = 2, #down.ControlPoints do
		table.insert(up.ControlPoints, down.ControlPoints[i])
	end
	up.Sections += down.Sections
	up.MaxLength = up.Sections * SECTION
	up.EndSocketId = down.StartSocketId
	up.CarrierUserId = nil
	tightenHose(up)
	hoses[down.Id] = nil
	sockets[endId] = nil
	finish:Destroy()
	local inlet = sockets[up.EndSocketId :: string]
	if inlet then
		inlet:SetAttribute("ConnectedHoseId", up.Id)
	end
	HoseService.BroadcastHoses()
	return true
end

local function freeInletNear(hose: Types.HoseRecord, pos: Vector3): (string?, BasePart?)
	for id, socket in pairs(sockets) do
		if socket.Name == "InletB" and canFeed(hose, socket)
			and (socket.Position - pos).Magnitude <= SNAP_DISTANCE and inReach(hose, socket.Position) then
			return id, socket
		end
	end
	return nil, nil
end

-- Funkční rozdělovač na zemi; vstup B míří dozadu (+Z). Vrací i SocketId vstupu a jeho hrdlo
local function placeDistributor(targetCFrame: CFrame): (string, BasePart)
	local active = Workspace:FindFirstChild("ActiveScenario") or Workspace
	local distId = allocId("Distributor")
	local model = Instance.new("Model")
	model.Name = "PlacedDistributor"
	model:SetAttribute("EquipmentId", distId)

	local baseCF = CFrame.new(Ground.Snap(targetCFrame.Position) + Vector3.new(0, DistributorBuilder.HEIGHT, 0))
		* (targetCFrame - targetCFrame.Position)
	local base = Instance.new("Part") -- neviditelná obálka odlitku
	base.Name = "Base"
	base.Size = Vector3.new(1.6, 0.6, 1.5)
	base.CFrame = baseCF
	base.Transparency = 1
	base.Anchored = true
	base.Parent = model
	model.PrimaryPart = base
	local levers = DistributorBuilder.Build(model, baseCF)

	local inletId = distId .. "_IN"
	local inletSocket = createSocketPart("InletB", baseCF * CFrame.new(0, 0, DistributorBuilder.INLET_Z), model, inletId, "B_In", distId, true)
	for _, o in ipairs(DistributorBuilder.Outlets) do
		local socket = createSocketPart(
			"Outlet" .. o.Key,
			baseCF * o.Offset * CFrame.new(0, 0, -DistributorBuilder.OUTLET_LEN),
			model,
			distId .. "_" .. o.Key,
			if o.Key == "M" then "B_Out" else "C_Out",
			distId,
			false
		)
		socket:SetAttribute("SpillAxis", -Vector3.zAxis)
		socket:GetAttributeChangedSignal("ValveOpen"):Connect(function()
			DistributorBuilder.SetLever(levers[o.Key], baseCF, o, socket:GetAttribute("ValveOpen") == true)
		end)
	end

	addPickup(base, model, "Rozdelovac", "Rozdělovač", function(player)
		for _, part in ipairs(model:GetChildren()) do
			if ((part:GetAttribute("ConnectedHoseId") or "") :: string) ~= "" then
				return "Nejdřív smotejte hadice, které jsou k němu připojené (H)."
			end
		end
		-- Proudnice nasazená přímo na výstupu
		for _, part in ipairs(model:GetChildren()) do
			local id = part:GetAttribute("SocketId")
			if typeof(id) == "string" then
				detachNozzleFrom(id)
				if part:IsA("BasePart") then
					detachAdapter(player, id, part)
				end
			end
		end
		return nil
	end)

	model.Parent = active
	for _, hose in pairs(hoses) do
		local finish = if hose.HoseType == "B" and not hose.Adapter and hose.EndSocketId then sockets[hose.EndSocketId] else nil
		if finish and string.sub(hose.EndSocketId :: string, 1, 8) == "HOSE_END" then
			local id, inlet = freeInletNear(hose, finish.Position)
			if id and inlet and inlet.Parent == model then
				connectEnd(hose, id, inlet)
				break
			end
		end
	end
	InstructorService.LogEvent("Rozdělovač položen na místě zásahu.")
	return inletId, inletSocket
end

-- Funkční přetlakový ventilátor na zemi
local function placePpv(targetCFrame: CFrame)
	local active = Workspace:FindFirstChild("ActiveScenario") or Workspace
	local existingPpv = active:FindFirstChild("PlacedPPV")
	if existingPpv then
		existingPpv:Destroy()
	end
	local ppv = Instance.new("Model")
	ppv.Name = "PlacedPPV"
	ppv:SetAttribute("FanRunning", false)

	local fanCF = CFrame.new(Ground.Snap(targetCFrame.Position) + Vector3.new(0, 1.25, 0))
		* (targetCFrame - targetCFrame.Position)

	local fanBody = Instance.new("Part")
	fanBody.Name = "FanBody"
	fanBody.Shape = Enum.PartType.Cylinder
	fanBody.Size = Vector3.new(1.2, 2.3, 2.3)
	fanBody.CFrame = fanCF * CFrame.Angles(0, math.rad(90), 0)
	fanBody.Color = Color3.fromRGB(235, 180, 25)
	fanBody.Material = Enum.Material.Metal
	fanBody.Anchored = true
	fanBody.Parent = ppv
	ppv.PrimaryPart = fanBody

	-- Ochranný rám + střed rotoru
	local frameBase = Instance.new("Part")
	frameBase.Name = "RollCageBase"
	frameBase.Size = Vector3.new(2.5, 0.18, 1.7)
	frameBase.CFrame = fanCF * CFrame.new(0, -1.16, 0)
	frameBase.Color = Color3.fromRGB(32, 34, 38)
	frameBase.Material = Enum.Material.Metal
	frameBase.Anchored = true
	frameBase.Parent = ppv

	local hub = Instance.new("Part")
	hub.Name = "FanHub"
	hub.Shape = Enum.PartType.Cylinder
	hub.Size = Vector3.new(1.26, 0.7, 0.7)
	hub.CFrame = fanCF * CFrame.Angles(0, math.rad(90), 0)
	hub.Color = Color3.fromRGB(35, 38, 44)
	hub.Material = Enum.Material.Metal
	hub.Anchored = true
	hub.CanCollide = false
	hub.Parent = ppv

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Zapnout / vypnout PPV ventilátor"
	prompt.ObjectText = "Přetlaková ventilace"
	prompt.HoldDuration = 0.2
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false -- střed ventilátoru zakrývá náboj rotoru
	prompt.Parent = fanBody

	addPickup(fanBody, ppv, "PPV", "Přetlakový ventilátor", function()
		return if ppv:GetAttribute("FanRunning") == true then "Nejdřív ventilátor vypněte (E)." else nil
	end)

	ppv.Parent = active
end

-- Kus, který má hasič u sebe; za běžného chodu je vždy v pravé ruce
local function findTool(player: Player, name: string): Instance?
	local char = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	return (char and char:FindFirstChild(name)) or (backpack and backpack:FindFirstChild(name)) or nil
end

-- Položení rozdělovače nebo PPV kliknutím na zem (kužely a pásku řeší PerimeterService)
local function handlePlaceEquipment(player: Player, equipKind: string, targetCFrame: CFrame)
	local char = player.Character
	if not char or not char.PrimaryPart or (equipKind ~= "Rozdelovac" and equipKind ~= "PPV") then
		return
	end
	if (char.PrimaryPart.Position - targetCFrame.Position).Magnitude > 18 then
		return
	end
	local tool = findTool(player, equipKind)
	if not tool then
		return
	end
	tool:Destroy()
	if equipKind == "Rozdelovac" then
		placeDistributor(targetCFrame)
	else
		placePpv(targetCFrame)
	end
end

-- Hasič vezme volný konec položené hadice do ruky
local function takeEnd(player: Player, hose: Types.HoseRecord, socket: BasePart)
	local socketId = hose.EndSocketId :: string
	detachNozzleFrom(socketId)
	hose.EndSocketId = nil
	hose.CarrierUserId = player.UserId
	carryingByPlayer[player] = hose.Id
	sockets[socketId] = nil
	socket:Destroy()
	HoseService.BroadcastHoses()
end

-- Rozdělovač z ruky se vstupem B nasadí na konec ležící hadice
local function attachDistributor(player: Player, hose: Types.HoseRecord, socketId: string, socket: BasePart)
	local tool = findTool(player, "Rozdelovac")
	if not tool or hose.EndSocketId ~= socketId or hose.HoseType ~= "B" or hose.Adapter or hose.Reversed then
		return
	end
	local pts = hose.ControlPoints
	local dir = if #pts > 1 then (socket.Position - pts[#pts - 1]) * Vector3.new(1, 0, 1) else Vector3.zero
	dir = if dir.Magnitude > 0.05 then dir.Unit else -Vector3.zAxis
	-- Pokračuje ve směru hadice; když tam překáží zeď, otočí se jinam
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { player.Character :: Instance }
	params.RespectCanCollide = true
	local from = socket.Position + Vector3.new(0, 0.5, 0)
	for _, turn in ipairs({ 0, 90, -90, 180 }) do
		local try = CFrame.Angles(0, math.rad(turn), 0):VectorToWorldSpace(dir)
		if not Workspace:Raycast(from, try * 3.2, params) then
			dir = try
			break
		end
	end
	tool:Destroy()
	local center = socket.Position + dir * DistributorBuilder.INLET_Z
	local inletId, inlet = placeDistributor(CFrame.lookAt(center, center + dir))
	if hose.EndSocketId == socketId and inlet:GetAttribute("ConnectedHoseId") == "" then -- jinak se už spojil sám při položení
		connectEnd(hose, inletId, inlet)
	end
end

-- Přidá k vedení další hadici; volný konec má hasič v ruce
local function addSection(player: Player, hose: Types.HoseRecord): boolean
	if hose.Sections >= Config.Water.HOSE.MAX_SECTIONS then
		InstructorService.Notify(player, "Hadice", "Vedení už má nejvyšší počet hadic. Přesuňte rozdělovač blíž k požáru.")
		return false
	end
	hose.Sections += 1
	hose.MaxLength = hose.Sections * SECTION
	table.insert(hose.Joints, hose.CurrentLength)
	InstructorService.LogEvent(string.format("Vedení %s prodlouženo na %.0f m.", hose.HoseType, hose.Sections * Config.Water.HOSE.SECTION_METERS))
	return true
end

local function looseItemNear(name: string, pos: Vector3): Model?
	local best: Model? = nil
	local bestDist = 12
	local active = Workspace:FindFirstChild("ActiveScenario") or Workspace
	for _, m in ipairs(active:GetChildren()) do
		if m.Name == "DroppedEquipment" and m:IsA("Model") and m:GetAttribute("Item") == name then
			local dist = (m:GetPivot().Position - pos).Magnitude
			if dist < bestDist then
				best, bestDist = m, dist
			end
		end
	end
	return best
end

-- Smotá položenou hadici od kteréhokoli konce. Každá smotaná hadice je zase samostatný kus:
-- co hasič neunese, zůstane ležet vedle něj
local function rollUp(player: Player, hose: Types.HoseRecord, pos: Vector3)
	if hose.CarrierUserId ~= nil then
		return
	end
	local last = if hose.EndSocketId then sockets[hose.EndSocketId] else nil
	if last and ((last:GetAttribute("NextHoseId") or "") :: string) ~= "" then
		InstructorService.Notify(player, "Hadice", "Nejdřív smotejte hadici C, která vede dál z přechodu.")
		return
	end
	if hose.Pressure > 1 then
		InstructorService.Notify(player, "Hadice", "Hadice je pod tlakem. Nejdřív zavřete výtlak nebo ventil, ze kterého do ní teče voda.")
		return
	end
	local start = sockets[hose.StartSocketId]
	if start then
		-- Hadice C za přechodem začíná na konci hadice B, která tam zůstává připojená
		start:SetAttribute(if start:GetAttribute("NextHoseId") == hose.Id then "NextHoseId" else "ConnectedHoseId", "")
	end
	local endId = hose.EndSocketId
	local finish = if endId then sockets[endId] else nil
	if endId and finish then
		if string.sub(endId, 1, 8) == "HOSE_END" then
			detachNozzleFrom(endId)
			sockets[endId] = nil
			finish:Destroy()
		else
			finish:SetAttribute("ConnectedHoseId", "")
		end
	end
	hoses[hose.Id] = nil
	if hose.Adapter then
		giveAdapter(player, pos)
	end
	local toolName = if hose.HoseType == "B" then "HadiceB" else "HadiceC"
	for i = 1, hose.Sections do
		if not EquipmentService.GiveTool(player, toolName) then
			EquipmentService.LayOnGround(toolName, pos + Vector3.new(math.cos(i * 1.3), 0, math.sin(i * 1.3)) * 1.8, i)
		end
	end
	InstructorService.LogEvent(string.format("%s smotal hadici %s (%d ks).", player.Name, hose.HoseType, hose.Sections))
	HoseService.BroadcastHoses()
end

-- Místo na zemi (nebo na podlaze domu), kde bude ležet konec hadice; Y bodu určuje podlaží
local function restPoint(pos: Vector3): Vector3
	return Vector3.new(pos.X, math.max(0.35, Ground.Snap(pos).Y + 0.15), pos.Z)
end

local NOZZLE_STATE = { "NozzleOpen", "FlowSetting", "Pattern", "EffectivePressure", "EffectiveFlow" }

-- Položí proudnici i s koncem hadice; zůstane připojená a otevřená či zavřená, jak ji hasič nechal
local function layNozzle(player: Player)
	local char = player.Character
	local root = char and char.PrimaryPart
	local tool = char and char:FindFirstChild("Proudnice")
	local socketId = tool and tool:GetAttribute("AttachedSocketId")
	local socket = if typeof(socketId) == "string" then sockets[socketId] else nil
	if not char or not root or not tool or not socket or typeof(socketId) ~= "string" then
		return
	end

	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.05 then look.Unit else -Vector3.zAxis
	local hose = hoses[(socket:GetAttribute("ConnectedHoseId") or "") :: string]
	local pivot: CFrame
	if hose and hose.EndSocketId == socketId then
		local feet = root.Position - Vector3.new(0, 2.5, 0)
		local ahead = feet + look * 1.2
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { char }
		params.RespectCanCollide = true
		-- Proudnice nesmí skončit ve zdi ani za dosahem hadice
		local pos = restPoint(if inReach(hose, ahead) and not Workspace:Raycast(root.Position, look * 3.4, params) then ahead else feet)
		if inReach(hose, pos) then
			hose.ControlPoints[#hose.ControlPoints] = pos
			tightenHose(hose)
			socket.CFrame = CFrame.new(pos)
		end
		-- Leží na boku, rukojetí do strany
		local at = socket.Position
		pivot = CFrame.lookAt(at, at + look) * CFrame.new(0, 0.17, -0.95) * CFrame.Angles(0, 0, math.rad(90))
	else
		-- Přímo na výstupu, případně až za přechodem
		pivot = outward(socket) * CFrame.new(0, 0, if socket:GetAttribute("Adapter") == true then -1.6 else -0.95)
	end

	local model = EquipmentService.BuildModel("Proudnice")
	model.Name = "LaidNozzle"
	for _, name in ipairs(NOZZLE_STATE) do
		model:SetAttribute(name, tool:GetAttribute(name))
	end
	model:SetAttribute("AttachedSocketId", socketId)
	model:SetAttribute("LaidByUserId", player.UserId)
	local handle = model.PrimaryPart :: BasePart
	HandToolBuilder.SetBail(handle, model:GetAttribute("NozzleOpen") == true)
	anchorModel(model)
	model:PivotTo(pivot)
	tool:Destroy()
	CollectionService:AddTag(model, "LaidNozzle")
	model.Parent = Workspace:FindFirstChild("ActiveScenario") or Workspace
	laidNozzles[socketId] = model
	socket:SetAttribute("HasNozzle", true)
	socket:SetAttribute("NozzleLaid", true)
	setPromptEnabled(socket, true)
	HoseService.BroadcastHoses()
end

-- Zvedne položenou proudnici; je pořád připojená a ve stejném stavu
local function pickUpNozzle(player: Player, socketId: string, socket: BasePart)
	local model = laidNozzles[socketId]
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not model or not hum then
		return
	end
	if not EquipmentService.GiveTool(player, "Proudnice") then
		InstructorService.Notify(player, "Proudnice", "Jednu proudnici už máte u sebe.")
		return
	end
	local tool = player.Backpack:FindFirstChild("Proudnice")
	if not tool or not tool:IsA("Tool") then
		return
	end
	for _, name in ipairs(NOZZLE_STATE) do
		tool:SetAttribute(name, model:GetAttribute(name))
	end
	tool:SetAttribute("AttachedSocketId", socketId)
	laidNozzles[socketId] = nil
	model:Destroy()
	socket:SetAttribute("NozzleLaid", false)
	hum:EquipTool(tool)
end

-- Vytvoří na zemi volný konec hadice, ke kterému lze připojit proudnici nebo další hadici
local function layEnd(hose: Types.HoseRecord, dropPos: Vector3)
	if hose.HoseType == "B" then
		local id, inlet = freeInletNear(hose, dropPos)
		if id and inlet then
			connectEnd(hose, id, inlet)
			return
		end
	end
	local active = Workspace:FindFirstChild("ActiveScenario") or Workspace
	local endSocketId = allocId("HOSE_END")
	local endKind: Types.SocketKind = if hose.HoseType == "B" and not hose.Adapter then "B_Out" else "C_Out"
	createSocketPart(endSocketId, CFrame.new(dropPos), active, endSocketId, endKind, hose.Id, true)
	table.insert(hose.ControlPoints, dropPos)
	tightenHose(hose)
	hose.EndSocketId = endSocketId
	hose.CarrierUserId = nil
	sockets[endSocketId]:SetAttribute("ConnectedHoseId", hose.Id)
	sockets[endSocketId]:SetAttribute("Adapter", hose.Adapter)
	HoseService.BroadcastHoses()
end

-- K nesenému konci hadice připojí kus, který leží na zemi: proudnici, přechod nebo další hadici
local function attachLoose(player: Player, itemName: string)
	local hose = hoses[carryingByPlayer[player] or ""]
	local char = player.Character
	local root = char and char.PrimaryPart
	local model = if root then looseItemNear(itemName, root.Position) else nil
	if not hose or not root or not model then
		return
	end
	if itemName == "Hadice" .. hose.HoseType and not hose.Adapter then
		if addSection(player, hose) then
			model:Destroy()
			HoseService.BroadcastHoses()
		end
	elseif itemName == "Prechod" and hose.HoseType == "B" and not hose.Adapter and not hose.Reversed then
		model:Destroy()
		hose.Adapter = true
		HoseService.BroadcastHoses()
	elseif itemName == "Proudnice" and (hose.HoseType == "C" or hose.Adapter) then
		local feet = restPoint(root.Position - Vector3.new(0, 2.5, 0))
		carryingByPlayer[player] = nil
		layEnd(hose, if inReach(hose, feet) then feet else restPoint(hose.ControlPoints[#hose.ControlPoints]))
		local socketId = hose.EndSocketId :: string
		if EquipmentService.GiveTool(player, "Proudnice") then
			model:Destroy()
			local tool = findTool(player, "Proudnice")
			local socket = sockets[socketId]
			if tool and socket then
				tool:SetAttribute("AttachedSocketId", socketId)
				socket:SetAttribute("HasNozzle", true)
				if tool.Parent ~= char then
					tool.Parent = char
				end
			end
		end
	end
end

-- Univerzální akce na WaterSocket (připojení hadice, přepnutí ventilu, napojení proudnice)
local function handleSocketAction(player: Player, socketId: string, action: string)
	if action == "AttachLoose" then
		attachLoose(player, socketId) -- místo hrdla se posílá druh ležícího kusu
		return
	end
	local socket = sockets[socketId]
	local char = player.Character
	if not socket or not char or not char.PrimaryPart then
		return
	end
	if (char.PrimaryPart.Position - socket.Position).Magnitude > 12 then
		return
	end

	local kind = socket:GetAttribute("SocketKind") :: string
	local connectedHoseId = (socket:GetAttribute("ConnectedHoseId") or "") :: string
	local nextHoseId = (socket:GetAttribute("NextHoseId") or "") :: string

	if action == "ToggleValve" then
		local cur = socket:GetAttribute("ValveOpen") == true
		socket:SetAttribute("ValveOpen", not cur)
		return
	end

	if action == "AttachNozzle" then
		-- Připojení proudnice k volné koncovce C (na zemi nebo na rozdělovači)
		local nozzle = char:FindFirstChild("Proudnice") or player.Backpack:FindFirstChild("Proudnice")
		local attachedHose = hoses[connectedHoseId]
		if attachedHose and attachedHose.EndSocketId ~= socketId then
			return -- z tohoto výtoku vede hadice, proudnice patří na její konec
		end
		if laidNozzles[socketId] or ((socket:GetAttribute("NextHoseId") or "") :: string) ~= "" then
			return
		end
		if nozzle and nozzle:IsA("Tool") and (kind == "C_Out" or kind == "C_In") then
			local oldSocket = sockets[(nozzle:GetAttribute("AttachedSocketId") or "") :: string]
			if oldSocket and oldSocket ~= socket then
				oldSocket:SetAttribute("HasNozzle", false)
				setPromptEnabled(oldSocket, true)
			end
			detachNozzleFrom(socketId) -- předání proudu: předchozí proudnice se odpojí
			nozzle:SetAttribute("AttachedSocketId", socketId)
			socket:SetAttribute("HasNozzle", true)
			if nozzle.Parent ~= char then
				nozzle.Parent = char
			end
			InstructorService.LogEvent("Proudnice C připojena k vedení.")
		end
		return
	end

	if action == "AttachAdapter" then
		local tool = findTool(player, "Prechod")
		if tool then
			attachAdapter(player, tool, socketId, socket)
		end
		return
	end

	if action == "AttachDistributor" then
		local laid = hoses[connectedHoseId]
		if laid and isHoseEnd(socketId) then
			attachDistributor(player, laid, socketId, socket)
		end
		return
	end

	if action == "DetachAdapter" then
		detachAdapter(player, socketId, socket)
		return
	end

	if action == "DetachNozzle" then
		-- Proudnice v ruce zůstane hasiči, ležící zůstane vedle hadice; z volného konce pod tlakem teče voda
		if socket:GetAttribute("HasNozzle") ~= true then
			return
		end
		local held = char:FindFirstChild("Proudnice")
		if not laidNozzles[socketId] and not (held and held:GetAttribute("AttachedSocketId") == socketId) then
			return -- na konci má proudnici v ruce někdo jiný
		end
		detachNozzleFrom(socketId)
		socket:SetAttribute("HasNozzle", false)
		setPromptEnabled(socket, true)
		local hose = hoses[connectedHoseId]
		if hose and hose.EndSocketId == socketId then
			local pos = restPoint(socket.Position)
			hose.ControlPoints[#hose.ControlPoints] = pos
			socket.CFrame = CFrame.new(pos)
		end
		HoseService.BroadcastHoses()
		return
	end

	if action == "JoinLaidEnd" then
		joinLaidEnd(player, socketId, socket)
		return
	end

	if action == "PickUpNozzle" then
		pickUpNozzle(player, socketId, socket)
		return
	end

	if action == "RollUp" then
		-- U přechodu se smotává nejdřív hadice, která z něj vede dál
		local laid = hoses[if nextHoseId ~= "" then nextHoseId else connectedHoseId]
		if laid then
			rollUp(player, laid, char.PrimaryPart.Position)
		end
		return
	end

	if action == "PickUpEnd" then
		local laid = hoses[connectedHoseId]
		if EquipmentService.HandsFull(player) then
			InstructorService.Notify(player, "Hadice", "Máte plné ruce. Nejdřív odložte, co držíte (G).")
			return
		end
		if laid and laid.EndSocketId == socketId and isHoseEnd(socketId) and nextHoseId == "" and not carryingByPlayer[player] then
			takeEnd(player, laid, socket)
		end
		return
	end

	if action == "AttachHose" then
		if socket:GetAttribute("HasNozzle") == true then
			InstructorService.Notify(player, "Hadice", "Na tomto konci je proudnice. Nejdřív ji odpojte (X).")
			return
		end
		local carriedId = carryingByPlayer[player]
		if carriedId and hoses[carriedId] then
			-- Dokončujeme tažení hadice do cílového portu
			local hose = hoses[carriedId]
			-- Výstup rozdělovače je začátek vedení, konec hadice do něj nepatří
			local onEnd = if isHoseEnd(socketId) then hoses[connectedHoseId] else nil
			local start = sockets[hose.StartSocketId]
			local merge = kind == "B_Out" and onEnd ~= nil and onEnd.HoseType == "B" and hose.HoseType == "B"
				and onEnd.EndSocketId == socketId and onEnd.Reversed ~= hose.Reversed and not hose.Adapter and nextHoseId == ""
			local toSource = hose.Reversed and kind == "B_Out" and connectedHoseId == "" and socket:GetAttribute("HasNozzle") ~= true
				and not (start and start:GetAttribute("ParentEquipmentId") == socket:GetAttribute("ParentEquipmentId"))
			local valid = canFeed(hose, socket) or (hose.HoseType == "C" and kind == "C_In" and connectedHoseId == "")
			if not valid and not merge and not toSource then
				if hose.HoseType == "B" and kind == "C_Out" then
					InstructorService.Notify(player, "Hadice", "Levý a pravý výstup rozdělovače jsou pro hadici C. Hadice B patří na vstup nebo střední výstup.")
				end
				return
			end
			if not inReach(hose, socket.Position) then
				notifyTooShort(player, hose.Sections)
				return
			end

			if merge and onEnd then
				local up, down = hose, onEnd
				if hose.Reversed then
					up, down = onEnd, hose
				end
				-- Celé vedení nesmí tvořit smyčku přes jeden rozdělovač
				local first, last = sockets[up.StartSocketId], sockets[down.StartSocketId]
				if first and last and first:GetAttribute("ParentEquipmentId") == last:GetAttribute("ParentEquipmentId") then
					return
				end
				if mergeHoses(player, up, down, socketId, socket) then
					carryingByPlayer[player] = nil
				end
				return
			end
			carryingByPlayer[player] = nil
			if toSource then
				connectReversed(hose, socketId, socket)
			else
				connectEnd(hose, socketId, socket)
			end
			return
		end

		-- Prodloužení: další hadice na volný konec položeného vedení
		local laid = hoses[connectedHoseId]
		local throughAdapter = laid ~= nil and laid.EndSocketId == socketId and laid.Adapter
		if laid and laid.EndSocketId == socketId and isHoseEnd(socketId) and not throughAdapter then
			local roll = findTool(player, if laid.HoseType == "B" then "HadiceB" else "HadiceC")
			if not roll then
				return
			end
			if addSection(player, laid) then
				roll:Destroy() -- smotaná hadice je teď součástí vedení
				takeEnd(player, laid, socket)
			end
			return
		end

		-- Začínáme tahat novou hadici z výtoku
		if nextHoseId ~= "" or (connectedHoseId ~= "" and not throughAdapter) then
			return
		end
		local hoseType: Types.HoseType? = if (kind == "B_Out" or kind == "B_In") and findTool(player, "HadiceB")
			then "B"
			elseif kind == "C_Out" and findTool(player, "HadiceC") then "C"
			else nil
		local roll = if hoseType then findTool(player, "Hadice" .. hoseType) else nil
		if hoseType and roll then
			roll:Destroy() -- smotaná hadice se rozvine do vedení
			local hid = allocId("Hose" .. hoseType)
			hoses[hid] = {
				Id = hid,
				HoseType = hoseType,
				StartSocketId = socketId,
				EndSocketId = nil,
				CarrierUserId = player.UserId,
				ControlPoints = { socket.Position },
				Sections = 1,
				Joints = {},
				MaxLength = SECTION,
				CurrentLength = 0.0,
				Pressure = 0.0,
				Flow = 0.0,
				Burst = false,
				Adapter = false,
				Reversed = kind == "B_In",
			}
			socket:SetAttribute(if throughAdapter then "NextHoseId" else "ConnectedHoseId", hid)
			carryingByPlayer[player] = hid
			HoseService.BroadcastHoses()
		end
	end
end

-- Položení volné koncovky nesené hadice na zem (vytvoří WaterSocket pro proudnici)
local function handleDropHoseEnd(player: Player, worldPos: Vector3)
	local carriedId = carryingByPlayer[player]
	if not carriedId or not hoses[carriedId] then
		layNozzle(player) -- netáhne konec hadice, může ale držet připojenou proudnici
		return
	end
	local hose = hoses[carriedId]
	local char = player.Character
	if not char or not char.PrimaryPart then
		return
	end

	local feet = char.PrimaryPart.Position - Vector3.new(0, 2.5, 0)
	local dropPos = restPoint(feet)
	if (worldPos - dropPos).Magnitude < 6 then
		dropPos = restPoint(Vector3.new(worldPos.X, feet.Y, worldPos.Z))
	end
	if not inReach(hose, dropPos) then
		-- Konec zůstane tam, kam hadice skutečně dosáhla
		local reached = hose.ControlPoints[#hose.ControlPoints]
		dropPos = restPoint(reached)
	end

	carryingByPlayer[player] = nil
	layEnd(hose, dropPos)
end

-- Hasič odešel ze hry, padl nebo si vzal novou postavu: hadice ani proudnice nesmí zůstat zablokované
local function releaseAbandoned()
	for player, hoseId in pairs(carryingByPlayer) do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if player.Parent == Players and char and char.PrimaryPart and hum and hum.Health > 0 then
			continue
		end
		carryingByPlayer[player] = nil
		local hose = hoses[hoseId]
		if hose then
			local last = hose.ControlPoints[#hose.ControlPoints]
			layEnd(hose, restPoint(last))
		end
	end

	local used: { [string]: boolean } = {}
	for id in pairs(laidNozzles) do
		used[id] = true
	end
	for _, p in ipairs(Players:GetPlayers()) do
		for _, holder in ipairs({ (p.Character :: any) or false, (p:FindFirstChildOfClass("Backpack") :: any) or false }) do
			local nozzle = holder and holder:FindFirstChild("Proudnice")
			if nozzle then
				used[(nozzle:GetAttribute("AttachedSocketId") or "") :: string] = true
			end
		end
	end
	for id, socket in pairs(sockets) do
		if socket:GetAttribute("HasNozzle") == true and not used[id] then
			socket:SetAttribute("HasNozzle", false)
			setPromptEnabled(socket, true)
		end
	end
end

-- Vede z CAS nebo do ní nějaká hadice? Vůz se pak nesmí přestavit, hadice by zůstala viset ve vzduchu
function HoseService.IsCarrying(player: Player): boolean
	return carryingByPlayer[player] ~= nil
end

function HoseService.IsCasConnected(): boolean
	for _, hose in pairs(hoses) do
		if string.sub(hose.StartSocketId, 1, 4) == "CAS_" or string.sub(hose.EndSocketId or "", 1, 4) == "CAS_" then
			return true
		end
	end
	for id, socket in pairs(sockets) do
		if string.sub(id, 1, 4) == "CAS_" and socket:GetAttribute("HasNozzle") == true then
			return true
		end
	end
	return false
end

function HoseService.Reset()
	table.clear(hoses)
	table.clear(carryingByPlayer)
	detachNozzleFrom(nil)
	refreshSockets()
	HoseService.BroadcastHoses()
end

function HoseService.Init()
	refreshSockets()
	EquipmentService.CarriesHose = HoseService.IsCarrying
	-- Rozdělovač i ventilátor jsou funkční vždy, i když je hasič jen odloží na zem
	EquipmentService.Placers.Rozdelovac = function(cf)
		placeDistributor(cf)
	end
	EquipmentService.Placers.PPV = placePpv
	CollectionService:GetInstanceAddedSignal("WaterSocket"):Connect(refreshSockets)
	CollectionService:GetInstanceRemovedSignal("WaterSocket"):Connect(refreshSockets)

	-- Kdo se připojí později, dostane už položené hadice
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Once(function()
			task.wait(1)
			HoseService.BroadcastHoses()
		end)
	end)

	Remotes.Get("PlaceEquipment").OnServerEvent:Connect(function(player, kind, cf)
		if typeof(kind) ~= "string" or typeof(cf) ~= "CFrame" then
			return
		end
		handlePlaceEquipment(player, kind, cf)
	end)

	Remotes.Get("SocketAction").OnServerEvent:Connect(function(player, socketId, action)
		if typeof(socketId) ~= "string" or typeof(action) ~= "string" then
			return
		end
		handleSocketAction(player, socketId, action)
	end)

	Remotes.Get("DropHoseEnd").OnServerEvent:Connect(function(player, pos)
		if typeof(pos) ~= "Vector3" then
			return
		end
		handleDropHoseEnd(player, pos)
	end)

	-- Vzorkování trasy tažené hadice (Walk-and-Lay)
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.15 then
			return
		end
		accum = 0.0

		local dirty = false
		for player, hoseId in pairs(carryingByPlayer) do
			local hose = hoses[hoseId]
			local char = player.Character
			if not hose or not char or not char.PrimaryPart then
				continue -- uklidí releaseAbandoned
			end

			local pos = char.PrimaryPart.Position - Vector3.new(0, 2.5, 0)
			local pts = hose.ControlPoints
			local last = pts[#pts]
			local stepDist = (pos - last).Magnitude

			if stepDist >= Config.Water.HOSE.SAMPLE_INTERVAL then
				if inReach(hose, pos) then
					table.insert(pts, pos)
					tightenHose(hose)
					dirty = true
				else
					-- Konec zůstane přesně tam, kam hadice dosáhne
					local reach = pts[1] + (pos - pts[1]).Unit * hose.MaxLength * 0.999
					if (reach - last).Magnitude > 0.3 then
						table.insert(pts, reach)
						tightenHose(hose)
						dirty = true
					end
					notifyTooShort(player, hose.Sections)
				end
			end
		end

		for _, player in ipairs(Players:GetPlayers()) do
			if followNozzle(player) then
				dirty = true
			end
		end

		releaseAbandoned()
		if dirty then
			HoseService.BroadcastHoses()
		end
	end)
end

return HoseService
