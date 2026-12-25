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

local HoseService = {}

local sockets: { [string]: BasePart } = {}
local hoses: { [string]: Types.HoseRecord } = {}
local carryingByPlayer: { [Player]: string } = {} -- HoseId nesené hasičem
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
	local hose = hoses[(socket:GetAttribute("ConnectedHoseId") or "") :: string]
	if not hose or hose.EndSocketId ~= sid then
		return false
	end

	local held = hrp ~= nil and nozzle.Parent == char
	setPromptEnabled(socket, not held)
	if not held or not hrp then
		return false
	end

	local target = hrp.Position - Vector3.new(0, 2.5, 0)
	local gap = (target - socket.Position).Magnitude
	if gap > 8 then
		-- Proudnice byla odložena u konce hadice nebo je hadice napnutá na doraz
		nozzle:SetAttribute("AttachedSocketId", "")
		nozzle:SetAttribute("NozzleOpen", false)
		nozzle:SetAttribute("EffectivePressure", 0)
		nozzle:SetAttribute("EffectiveFlow", 0)
		nozzle:SetAttribute("RecoilForce", 0)
		socket:SetAttribute("HasNozzle", false)
		setPromptEnabled(socket, true)
		InstructorService.Notify(player, "Hadice", "Proudnice se odpojila. Vraťte se ke konci hadice a znovu ji připojte (E).")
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

-- Položení rozdělovače nebo PPV na zem (kužely a pásku řeší PerimeterService)
local function handlePlaceEquipment(player: Player, equipKind: string, targetCFrame: CFrame)
	local char = player.Character
	if not char or not char.PrimaryPart then
		return
	end
	if (char.PrimaryPart.Position - targetCFrame.Position).Magnitude > 18 then
		return
	end

	local active = Workspace:FindFirstChild("ActiveScenario") or Workspace

	if equipKind == "Rozdelovac" then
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

		createSocketPart("InletB", baseCF * CFrame.new(0, 0, DistributorBuilder.INLET_Z), model, distId .. "_IN", "B_In", distId, true)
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
			socket:GetAttributeChangedSignal("ValveOpen"):Connect(function()
				DistributorBuilder.SetLever(levers[o.Key], baseCF, o, socket:GetAttribute("ValveOpen") == true)
			end)
		end

		model.Parent = active
		local tool = char:FindFirstChild("Rozdelovac")
		if tool then
			tool:Destroy()
		end
		InstructorService.LogEvent("Rozdělovač položen na místě zásahu.")
	elseif equipKind == "PPV" then
		local existingPpv = active:FindFirstChild("PlacedPPV")
		if existingPpv then
			existingPpv:Destroy()
		end
		local ppv = Instance.new("Model")
		ppv.Name = "PlacedPPV"
		ppv:SetAttribute("FanRunning", false)

		local fanCF = CFrame.new(targetCFrame.Position.X, 1.25, targetCFrame.Position.Z)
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

		ppv.Parent = active
		local tool = char:FindFirstChild("PPV")
		if tool then
			tool:Destroy()
		end
	end
end

-- Odpojí proudnici, která je na daném konci (nil = všechny, při změně scénáře)
local function detachNozzleFrom(socketId: string?)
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

-- Univerzální akce na WaterSocket (připojení hadice, přepnutí ventilu, napojení proudnice)
local function handleSocketAction(player: Player, socketId: string, action: string)
	local socket = sockets[socketId]
	local char = player.Character
	if not socket or not char or not char.PrimaryPart then
		return
	end
	if (char.PrimaryPart.Position - socket.Position).Magnitude > 11 then
		return
	end

	local kind = socket:GetAttribute("SocketKind") :: string
	local connectedHoseId = (socket:GetAttribute("ConnectedHoseId") or "") :: string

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

	if action == "PickUpEnd" then
		local laid = hoses[connectedHoseId]
		if laid and laid.EndSocketId == socketId and string.sub(socketId, 1, 8) == "HOSE_END" and not carryingByPlayer[player] then
			takeEnd(player, laid, socket)
		end
		return
	end

	if action == "AttachHose" then
		local carriedId = carryingByPlayer[player]
		if carriedId and hoses[carriedId] then
			-- Dokončujeme tažení hadice do cílového portu
			local hose = hoses[carriedId]
			local valid = (hose.HoseType == "B" and kind == "B_In")
				or (hose.HoseType == "C" and (kind == "C_In" or kind == "C_Out"))
			if not valid or connectedHoseId ~= "" then
				return
			end
			if not inReach(hose, socket.Position) then
				notifyTooShort(player, hose.Sections)
				return
			end

			table.insert(hose.ControlPoints, socket.Position)
			tightenHose(hose)
			hose.EndSocketId = socketId
			hose.CarrierUserId = nil
			carryingByPlayer[player] = nil
			socket:SetAttribute("ConnectedHoseId", hose.Id)
			HoseService.BroadcastHoses()
			return
		end

		-- Prodloužení: další hadice na volný konec položeného vedení
		local laid = hoses[connectedHoseId]
		if laid and laid.EndSocketId == socketId and string.sub(socketId, 1, 8) == "HOSE_END" then
			if not char:FindFirstChild(if laid.HoseType == "B" then "HadiceB" else "HadiceC") then
				return
			end
			if laid.Sections >= Config.Water.HOSE.MAX_SECTIONS then
				InstructorService.Notify(player, "Hadice", "Vedení už má nejvyšší počet hadic. Přesuňte rozdělovač blíž k požáru.")
				return
			end
			laid.Sections += 1
			laid.MaxLength = laid.Sections * SECTION
			table.insert(laid.Joints, laid.CurrentLength)
			takeEnd(player, laid, socket)
			InstructorService.LogEvent(string.format("Vedení %s prodlouženo na %.0f m.", laid.HoseType, laid.Sections * Config.Water.HOSE.SECTION_METERS))
			return
		end

		-- Začínáme tahat novou hadici z výtoku
		if connectedHoseId ~= "" then
			return
		end
		local hoseType: Types.HoseType? = if kind == "B_Out" and char:FindFirstChild("HadiceB")
			then "B"
			elseif kind == "C_Out" and char:FindFirstChild("HadiceC") then "C"
			else nil
		if hoseType then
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
			}
			socket:SetAttribute("ConnectedHoseId", hid)
			carryingByPlayer[player] = hid
			HoseService.BroadcastHoses()
		end
	end
end

-- Vytvoří na zemi volný konec hadice, ke kterému lze připojit proudnici nebo další hadici
local function layEnd(hose: Types.HoseRecord, dropPos: Vector3)
	local active = Workspace:FindFirstChild("ActiveScenario") or Workspace
	local endSocketId = allocId("HOSE_END")
	local endKind: Types.SocketKind = if hose.HoseType == "B" then "B_Out" else "C_Out"
	createSocketPart(endSocketId, CFrame.new(dropPos), active, endSocketId, endKind, hose.Id, true)
	table.insert(hose.ControlPoints, dropPos)
	tightenHose(hose)
	hose.EndSocketId = endSocketId
	hose.CarrierUserId = nil
	sockets[endSocketId]:SetAttribute("ConnectedHoseId", hose.Id)
	HoseService.BroadcastHoses()
end

-- Místo na zemi (nebo na podlaze domu), kde bude ležet konec hadice; Y bodu určuje podlaží
local function restPoint(pos: Vector3): Vector3
	return Vector3.new(pos.X, math.max(0.35, Ground.Snap(pos).Y + 0.15), pos.Z)
end

-- Položení volné koncovky nesené hadice na zem (vytvoří WaterSocket pro proudnici)
local function handleDropHoseEnd(player: Player, worldPos: Vector3)
	local carriedId = carryingByPlayer[player]
	if not carriedId or not hoses[carriedId] then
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

function HoseService.Reset()
	table.clear(hoses)
	table.clear(carryingByPlayer)
	detachNozzleFrom(nil)
	refreshSockets()
	HoseService.BroadcastHoses()
end

function HoseService.Init()
	refreshSockets()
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
