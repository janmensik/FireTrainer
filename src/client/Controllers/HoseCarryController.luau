--!strict
-- Obsluha spojek a ventilů: výzva u spojky vždy říká, co klávesa E právě udělá,
-- a u nesené hadice je vidět, kolik metrů už je natažených.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local HoseCarryController = {}

local ROLL_PROMPT = "SmotatHadici" -- místní výzva H u obou konců položené hadice

local ADAPTER_PROMPT = "SundatPrechod" -- místní výzva F u nasazeného přechodu B-C

local DETACH_PROMPT = "OdpojitProudnici" -- místní výzva X u ležící proudnice; v ruce ji odpojuje NozzleController

HoseCarryController.CONNECT_PROMPT = "Pripojit" -- výzva E nabídky připojení (ConnectController)

local ATTACHED_NOZZLE = "PripojenaProudnice"

local JOIN_DISTANCE = 11 -- odkud se ke vstupu připojí i konec hadice ležící na zemi (server dovolí 12)

local player = Players.LocalPlayer
local hoses: { Types.HoseRecord } = {}
local shown: { [ProximityPrompt]: boolean } = {}

local function heldToolName(): string?
	local backpack = player:FindFirstChildOfClass("Backpack")
	local tool = (player.Character and player.Character:FindFirstChildOfClass("Tool")) or (backpack and backpack:FindFirstChildOfClass("Tool"))
	if tool and tool.Name == "Proudnice" and ((tool:GetAttribute("AttachedSocketId") or "") :: string) ~= "" then
		return ATTACHED_NOZZLE -- už je na hadici, jinam se nepřipojuje
	end
	return if tool then tool.Name else nil
end

local function carriedHose(): Types.HoseRecord?
	for _, h in ipairs(hoses) do
		if h.CarrierUserId == player.UserId then
			return h
		end
	end
	return nil
end

-- Táhne hráč právě konec hadice? (klávesa G pak pokládá ten, ne nástroj v ruce)
function HoseCarryController.IsCarrying(): boolean
	return carriedHose() ~= nil
end

-- Výzva ke smotání se ukazuje jen u hadice, která leží a není pod tlakem
local function refreshRollPrompts()
	local byId: { [string]: Types.HoseRecord } = {}
	for _, h in ipairs(hoses) do
		byId[h.Id] = h
	end
	for _, socket in ipairs(CollectionService:GetTagged("WaterSocket")) do
		local connectedId = (socket:GetAttribute("ConnectedHoseId") or "") :: string
		local nextId = (socket:GetAttribute("NextHoseId") or "") :: string
		local hose = byId[if nextId ~= "" then nextId else connectedId]
		local isEnd = string.sub((socket:GetAttribute("SocketId") or "") :: string, 1, 8) == "HOSE_END"
		local removable = socket:GetAttribute("Adapter") == true and nextId == "" and (isEnd or connectedId == "")
			and (socket:GetAttribute("HasNozzle") ~= true or socket:GetAttribute("NozzleLaid") == true)
		local adapter = socket:FindFirstChild(ADAPTER_PROMPT) :: ProximityPrompt?
		if removable and not adapter then
			local p = Instance.new("ProximityPrompt")
			p.Name = ADAPTER_PROMPT
			p.ActionText = "Sundat přechod"
			p.ObjectText = "Přechod B-C"
			p.KeyboardKeyCode = Enum.KeyCode.F
			p.HoldDuration = 0.5
			p.MaxActivationDistance = 6
			p.RequiresLineOfSight = false
			p.UIOffset = Vector2.new(0, 160)
			p.Parent = socket
		elseif adapter then
			adapter.Enabled = removable
		end
		local laid = socket:GetAttribute("NozzleLaid") == true
		local detach = socket:FindFirstChild(DETACH_PROMPT) :: ProximityPrompt?
		if laid and not detach then
			local p = Instance.new("ProximityPrompt")
			p.Name = DETACH_PROMPT
			p.ActionText = "Odpojit proudnici"
			p.ObjectText = "Proudnice"
			p.KeyboardKeyCode = Enum.KeyCode.X
			p.HoldDuration = 0.3
			p.MaxActivationDistance = 6
			p.RequiresLineOfSight = false
			p.UIOffset = Vector2.new(0, 80)
			p.Parent = socket
		elseif detach then
			detach.Enabled = laid
		end
		local show = hose ~= nil and hose.CarrierUserId == nil and hose.Pressure <= 1 and socket:GetAttribute("HasNozzle") ~= true
		local prompt = socket:FindFirstChild(ROLL_PROMPT) :: ProximityPrompt?
		if show and not prompt then
			local p = Instance.new("ProximityPrompt")
			p.Name = ROLL_PROMPT
			p.ActionText = "Smotat hadici"
			p.KeyboardKeyCode = Enum.KeyCode.H
			p.HoldDuration = 0.8
			p.MaxActivationDistance = 6
			p.RequiresLineOfSight = false
			p.UIOffset = Vector2.new(0, 80)
			p.Parent = socket
			prompt = p
		end
		if prompt then
			prompt.Enabled = show
			if hose then
				prompt.ObjectText = string.format("Hadice %s%s", hose.HoseType, if hose.Sections > 1 then string.format(", %d ks", hose.Sections) else "")
			end
		end
	end
end

local FIXED_NAMES: { [string]: string } = {
	CAS_B1 = "Výtlak B1 (CAS)",
	CAS_B2 = "Výtlak B2 (CAS)",
	CAS_FILL = "Plnění nádrže CAS",
	HYDRANT_1 = "Hydrant",
}
local DIST_NAMES: { [string]: string } = {
	_IN = "Rozdělovač: vstup B",
	_L = "Rozdělovač: levý výstup C",
	_R = "Rozdělovač: pravý výstup C",
	_M = "Rozdělovač: střední výstup B",
}

local function socketTitle(id: string, kind: string, adapter: boolean): string
	if adapter then
		return "Přechod B-C"
	end
	if FIXED_NAMES[id] then
		return FIXED_NAMES[id]
	end
	if string.sub(id, 1, 8) == "HOSE_END" then
		return if string.sub(kind, 1, 1) == "B" then "Konec hadice B" else "Konec hadice C"
	end
	return DIST_NAMES[string.match(id, "_%a+$") or ""] or "Spojka"
end

local function isFree(socket: Instance): boolean
	return ((socket:GetAttribute("ConnectedHoseId") or "") :: string) == ""
end

local function startSocket(hose: Types.HoseRecord): Instance?
	for _, s in ipairs(CollectionService:GetTagged("WaterSocket")) do
		if s:GetAttribute("SocketId") == hose.StartSocketId then
			return s
		end
	end
	return nil
end

-- Smí konec hadice B do tohoto vstupu? (stejné pravidlo jako canFeed na serveru)
local function canFeed(hose: Types.HoseRecord, inlet: Instance): boolean
	if hose.HoseType ~= "B" or hose.Adapter or hose.Reversed or not isFree(inlet) then
		return false
	end
	local start = startSocket(hose)
	return not (start and start:GetAttribute("ParentEquipmentId") == inlet:GetAttribute("ParentEquipmentId"))
end

-- Leží u vstupu volný konec hadice B?
local function laidEndNear(inlet: Instance): boolean
	if not inlet:IsA("BasePart") then
		return false
	end
	for _, h in ipairs(hoses) do
		if h.EndSocketId and string.sub(h.EndSocketId, 1, 8) == "HOSE_END" and canFeed(h, inlet)
			and (h.ControlPoints[#h.ControlPoints] - inlet.Position).Magnitude < JOIN_DISTANCE then
			return true
		end
	end
	return false
end

local function freeInletNear(pos: Vector3): Instance?
	for _, s in ipairs(CollectionService:GetTagged("WaterSocket")) do
		if s.Name == "InletB" and s:IsA("BasePart") and isFree(s) and (s.Position - pos).Magnitude < JOIN_DISTANCE then
			return s
		end
	end
	return nil
end

local HANDS_FULL = "Máte plné ruce, odložte věc klávesou G"

-- Co se stane po stisku E u této spojky: text výzvy a akce pro server (nil = jen nápověda)
local function describe(socket: Instance): (string, string?)
	local id = (socket:GetAttribute("SocketId") or "") :: string
	local kind = (socket:GetAttribute("SocketKind") or "") :: string
	local adapter = socket:GetAttribute("Adapter") == true
	local onward = ((socket:GetAttribute("NextHoseId") or "") :: string) ~= "" -- z přechodu už vede hadice C
	local connected = ((socket:GetAttribute("ConnectedHoseId") or "") :: string) ~= ""
	local tool = heldToolName()
	local isEnd = string.sub(id, 1, 8) == "HOSE_END"
	local kindLetter = string.sub(kind, 1, 1)
	local hasValve = not isEnd and (kind == "B_Out" or kind == "C_Out") and string.sub(id, 1, 4) ~= "CAS_"
	local valveText = if socket:GetAttribute("ValveOpen") == true then "Zavřít ventil" else "Otevřít ventil"

	-- Na konci leží proudnice, takže není volný. Nic dalšího se sem nenabízí, dokud ji někdo neodpojí
	if socket:GetAttribute("NozzleLaid") == true then
		if tool == "Proudnice" then
			return "Na hadici už proudnice je", nil
		elseif tool == "HadiceB" or tool == "HadiceC" then
			return "Konec není volný, nejdřív odpojte proudnici (X)", nil
		elseif tool or carriedHose() then
			return HANDS_FULL, nil
		end
		return "Zvednout proudnici", "PickUpNozzle"
	end

	if onward then
		return "Hadice je připojená", nil
	end

	local carried = carriedHose()
	if carried and isEnd and kind == "B_Out" and carried.HoseType == "B" and not carried.Adapter then
		for _, h in ipairs(hoses) do
			if h.EndSocketId == id and h.Reversed ~= carried.Reversed then
				return "Spojit hadice B", "AttachHose"
			end
		end
	end
	if carried and not connected then
		if carried.Reversed then
			local start = startSocket(carried)
			if kind == "B_Out" and socket:GetAttribute("HasNozzle") ~= true
				and not (start and start:GetAttribute("ParentEquipmentId") == socket:GetAttribute("ParentEquipmentId")) then
				return "Připojit konec hadice B", "AttachHose"
			end
			return "Druhý konec patří na výtlak CAS nebo hydrant", nil
		end
		if carried.Adapter then
			return "Konec s přechodem sem nepatří. Položte ho (G) a přechod sundejte (F)", nil
		end
		if kind == "B_In" and carried.HoseType == "B" and not canFeed(carried, socket) then
			return "Hadice odsud vychází, sem ji vrátit nejde", nil
		end
		if carried.HoseType == kindLetter and (kind == "B_In" or kind == "C_In") then
			return "Připojit konec hadice " .. kindLetter, "AttachHose"
		end
		return if carried.HoseType == kindLetter then "Tady hadice začíná, konec sem nepatří" else "Sem patří hadice " .. kindLetter, nil
	end

	if tool == "HadiceB" or tool == "HadiceC" then
		local letter = string.sub(tool, 7, 7)
		if isEnd then
			if adapter then
				return if letter == "C" then "Připojit hadici C (20 m)" else "Další hadice B jde připojit až bez přechodu", if letter == "C" then "AttachHose" else nil
			elseif letter == kindLetter then
				return "Připojit další hadici " .. letter .. " (+20 m)", "AttachHose"
			end
			return "K prodloužení vezměte hadici " .. kindLetter, nil
		elseif not connected then
			if letter ~= kindLetter then
				return "Sem patří hadice " .. kindLetter, nil
			elseif kind == "B_In" then
				if laidEndNear(socket) then
					return "Připojit hadici B, která leží vedle", "JoinLaidEnd"
				end
				return "Připojit hadici B a rozvinout ji k CAS", "AttachHose"
			end
			return "Připojit hadici " .. letter .. " (20 m)", "AttachHose"
		end
	elseif tool == "Proudnice" and kindLetter == "C" and (isEnd or not connected) then
		return "Nasadit proudnici", "AttachNozzle"
	elseif tool == "Proudnice" and isEnd then
		return "Proudnice patří na spojku C, nejdřív nasaďte přechod B-C", nil
	elseif tool == "Prechod" and (isEnd or not connected) then
		if kind == "B_Out" then
			return "Nasadit přechod B-C", "AttachAdapter"
		end
		return if adapter then "Přechod už tu je" else "Přechod patří na výstup nebo konec hadice B", nil
	elseif tool == "Rozdelovac" and isEnd then
		if kind ~= "B_Out" then
			return "Rozdělovač patří na konec hadice B", nil
		end
		for _, h in ipairs(hoses) do
			if h.EndSocketId == id and h.Reversed then
				return "Druhý konec už na rozdělovači je", nil
			end
		end
		return "Připojit rozdělovač", "AttachDistributor"
	end

	if not carried and kind == "B_In" and not connected and laidEndNear(socket) then
		return "Připojit hadici B, která leží vedle", "JoinLaidEnd"
	end

	if hasValve then
		return valveText, "ToggleValve"
	elseif isEnd then
		if tool or carried then
			return HANDS_FULL, nil
		end
		return "Zvednout konec hadice " .. (if adapter then "B" else kindLetter), "PickUpEnd"
	elseif connected and id ~= "CAS_FILL" and string.sub(id, 1, 4) == "CAS_" then
		return "Výtlak se otevírá na panelu čerpadla", nil
	elseif connected then
		return "Hadice je připojená", nil
	end
	return "Vezměte do ruky hadici " .. kindLetter, nil
end

export type Offer = { Id: string, Action: string, Title: string, Text: string, Part: BasePart, Distance: number }

local CONNECT: { [string]: boolean } = {
	AttachHose = true, AttachNozzle = true, AttachAdapter = true, AttachDistributor = true, JoinLaidEnd = true,
}

-- Kus ležící na zemi, který pasuje na nesený konec hadice
local function looseOffer(hose: Types.HoseRecord, item: string): string?
	if item == "Hadice" .. hose.HoseType and not hose.Adapter then
		return "Připojit další hadici " .. hose.HoseType .. " (+20 m)"
	elseif item == "Prechod" and hose.HoseType == "B" and not hose.Adapter and not hose.Reversed then
		return "Nasadit přechod B-C"
	elseif item == "Proudnice" and (hose.HoseType == "C" or hose.Adapter) then
		return "Nasadit proudnici"
	end
	return nil
end

local LOOSE_TITLES: { [string]: string } = {
	HadiceB = "Ležící hadice B", HadiceC = "Ležící hadice C", Prechod = "Ležící přechod B-C", Proudnice = "Ležící proudnice",
}
local ORDER: { [string]: number } = { OutletL = 1, OutletM = 2, OutletR = 3, InletB = 4 }

-- Server vypíná výzvu spojky, na které má někdo v ruce proudnici
local function isUsable(socket: Instance): boolean
	for _, q in ipairs(socket:GetChildren()) do
		if q:IsA("ProximityPrompt") and q.KeyboardKeyCode == Enum.KeyCode.E and q.Name ~= HoseCarryController.CONNECT_PROMPT then
			return q.Enabled
		end
	end
	return false
end

-- Všechna místa v dosahu, kam jde připojit to, co hasič právě drží. Pořadí je stálé, ať se v nabídce nepřehazuje
function HoseCarryController.GetOffers(reach: number): { Offer }
	local list: { Offer } = {}
	local root = player.Character and player.Character.PrimaryPart
	local carried = carriedHose()
	if not root or (not carried and heldToolName() == nil) then
		return list
	end
	for _, socket in ipairs(CollectionService:GetTagged("WaterSocket")) do
		if not socket:IsA("BasePart") or not socket:IsDescendantOf(workspace) or not isUsable(socket) then
			continue
		end
		local dist = (socket.Position - root.Position).Magnitude
		if dist > reach then
			continue
		end
		local text, action = describe(socket)
		local id = (socket:GetAttribute("SocketId") or "") :: string
		if action and CONNECT[action] and id ~= "" then
			local title = socketTitle(id, (socket:GetAttribute("SocketKind") or "") :: string, socket:GetAttribute("Adapter") == true)
			table.insert(list, { Id = id, Action = action, Title = title, Text = text, Part = socket, Distance = dist })
		end
	end
	local active = workspace:FindFirstChild("ActiveScenario")
	if carried and active then
		local seen: { [string]: Offer } = {}
		for _, m in ipairs(active:GetChildren()) do
			local item = m:GetAttribute("Item")
			if m.Name ~= "DroppedEquipment" or typeof(item) ~= "string" or not m:IsA("Model") or not m.PrimaryPart then
				continue
			end
			local text = looseOffer(carried, item)
			local dist = (m.PrimaryPart.Position - root.Position).Magnitude
			-- Server vezme nejbližší kus daného druhu
			if text and dist <= reach and (not seen[item] or dist < seen[item].Distance) then
				seen[item] = { Id = item, Action = "AttachLoose", Title = LOOSE_TITLES[item], Text = text, Part = m.PrimaryPart, Distance = dist }
			end
		end
		for _, offer in pairs(seen) do
			table.insert(list, offer)
		end
	end
	table.sort(list, function(a, b)
		local pa, pb = ORDER[a.Part.Name] or 9, ORDER[b.Part.Name] or 9
		return if pa ~= pb then pa < pb else a.Id < b.Id
	end)
	return list
end

local function buildLengthHud(): (Frame, TextLabel, Frame)
	local gui = Instance.new("ScreenGui")
	gui.Name = "HoseLengthHud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromOffset(330, 58)
	frame.Position = UDim2.new(0.5, -165, 1, -150)
	frame.BackgroundColor3 = Theme.Colors.BgDark
	frame.BackgroundTransparency = 0.15
	frame.Visible = false
	frame.Parent = gui
	Theme.Corner(frame, 8)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -16, 0, 38)
	label.Position = UDim2.fromOffset(8, 4)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.SourceSansSemibold
	label.TextSize = 15
	label.TextWrapped = true
	label.TextColor3 = Theme.Colors.TextMain
	label.Parent = frame
	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, -16, 0, 6)
	track.Position = UDim2.new(0, 8, 1, -12)
	track.BackgroundColor3 = Theme.Colors.BgButton
	track.BorderSizePixel = 0
	track.Parent = frame
	local bar = Instance.new("Frame")
	bar.BorderSizePixel = 0
	bar.Parent = track
	return frame, label, bar
end

-- Hadice, kterou hráč táhne: volný konec, nebo vedení s jeho proudnicí
local function draggedHose(): (Types.HoseRecord?, boolean)
	local carried = carriedHose()
	if carried then
		return carried, true
	end
	local nozzle = player.Character and player.Character:FindFirstChild("Proudnice")
	local sid = nozzle and nozzle:GetAttribute("AttachedSocketId")
	if sid and sid ~= "" then
		for _, h in ipairs(hoses) do
			if h.EndSocketId == sid then
				return h, false
			end
		end
	end
	return nil, false
end

function HoseCarryController.Init()
	local socketAction = Remotes.Get("SocketAction")
	local dropEvent = Remotes.Get("DropHoseEnd")
	local frame, label, bar = buildLengthHud()

	Remotes.Get("HoseSync").OnClientEvent:Connect(function(list)
		if typeof(list) == "table" then
			hoses = list
		end
	end)

	-- Spojka, které se výzva právě týká. U konce hadice B vedle volného vstupu nabízí E rovnou připojení
	local function target(prompt: ProximityPrompt): Instance?
		local socket = prompt.Parent
		if not socket then
			return nil
		end
		if heldToolName() == nil and not carriedHose() and socket:IsA("BasePart") and socket:GetAttribute("SocketKind") == "B_Out"
			and string.sub((socket:GetAttribute("SocketId") or "") :: string, 1, 8) == "HOSE_END" then
			local inlet = freeInletNear(socket.Position)
			if inlet and laidEndNear(inlet) then
				return inlet
			end
		end
		return socket
	end

	local function refresh(prompt: ProximityPrompt)
		local socket = target(prompt)
		if not socket then
			return
		end
		prompt.ActionText = (describe(socket))
		prompt.ObjectText = socketTitle((socket:GetAttribute("SocketId") or "") :: string, (socket:GetAttribute("SocketKind") or "") :: string, socket:GetAttribute("Adapter") == true)
	end
	ProximityPromptService.PromptShown:Connect(function(prompt)
		if prompt.Name ~= HoseCarryController.CONNECT_PROMPT and prompt.Name ~= ROLL_PROMPT and prompt.Name ~= ADAPTER_PROMPT and prompt.Name ~= DETACH_PROMPT and prompt.Parent and CollectionService:HasTag(prompt.Parent, "WaterSocket") then
			shown[prompt] = true
			refresh(prompt)
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		shown[prompt] = nil
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt, triggerPlayer)
		local socket = prompt.Parent
		if triggerPlayer ~= player or prompt.Name == HoseCarryController.CONNECT_PROMPT or not socket or not CollectionService:HasTag(socket, "WaterSocket") then
			return
		end
		local socketId = socket:GetAttribute("SocketId")
		if prompt.Name == ROLL_PROMPT then
			socketAction:FireServer(socketId, "RollUp")
			return
		elseif prompt.Name == ADAPTER_PROMPT then
			socketAction:FireServer(socketId, "DetachAdapter")
			return
		elseif prompt.Name == DETACH_PROMPT then
			socketAction:FireServer(socketId, "DetachNozzle")
			return
		end
		local aimed = target(prompt) or socket
		local aimedId = aimed:GetAttribute("SocketId")
		local _, action = describe(aimed)
		if typeof(aimedId) == "string" and action then
			socketAction:FireServer(aimedId, action)
		end
	end)

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.15 then
			return
		end
		accum = 0.0
		for prompt in pairs(shown) do
			refresh(prompt)
		end
		refreshRollPrompts()

		local hose, carrying = draggedHose()
		frame.Visible = hose ~= nil
		if hose then
			local meters = hose.CurrentLength / Config.STUDS_PER_METER
			local total = hose.Sections * Config.Water.HOSE.SECTION_METERS
			local share = math.clamp(meters / total, 0, 1)
			local tight = share > 0.93
			label.Text = string.format("Hadice %s: nataženo %.0f m z %.0f m%s\n%s", hose.HoseType, meters, total,
				if hose.Sections > 1 then string.format(" (%d hadice)", hose.Sections) else "",
				if tight and carrying then "Konec: položte ho (G), přineste další hadici a připojte ji (E)"
					elseif tight then "Hadice je napnutá, dál proudnice nedosáhne"
					elseif carrying and hose.Reversed then "Druhý konec připojte na výtlak CAS (E), G ho položí na zem"
					elseif carrying then "E připojit ke spojce, G položit konec na zem"
					else "Proudnice táhne hadici s sebou, G ji položí, X odpojí")
			label.TextColor3 = if tight then Theme.Colors.AccentAmber else Theme.Colors.TextMain
			bar.Size = UDim2.fromScale(share, 1)
			bar.BackgroundColor3 = if tight then Theme.Colors.AccentAmber else Theme.Colors.AccentGreen
		end
	end)

	-- Klávesa G položí volný konec právě nesené hadice na zem
	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then
			return
		end
		if input.KeyCode == Enum.KeyCode.G then
			local char = player.Character
			if char and char.PrimaryPart then
				dropEvent:FireServer(char.PrimaryPart.Position)
			end
		end
	end)
end

return HoseCarryController
