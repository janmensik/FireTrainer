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

local player = Players.LocalPlayer
local hoses: { Types.HoseRecord } = {}
local shown: { [ProximityPrompt]: boolean } = {}

local function heldToolName(): string?
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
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

local function socketTitle(id: string, kind: string): string
	if FIXED_NAMES[id] then
		return FIXED_NAMES[id]
	end
	if string.sub(id, 1, 8) == "HOSE_END" then
		return if string.sub(kind, 1, 1) == "B" then "Konec hadice B" else "Konec hadice C"
	end
	return DIST_NAMES[string.match(id, "_%a+$") or ""] or "Spojka"
end

-- Co se stane po stisku E u této spojky: text výzvy a akce pro server (nil = jen nápověda)
local function describe(socket: Instance): (string, string?)
	local id = (socket:GetAttribute("SocketId") or "") :: string
	local kind = (socket:GetAttribute("SocketKind") or "") :: string
	local connected = ((socket:GetAttribute("ConnectedHoseId") or "") :: string) ~= ""
	local tool = heldToolName()
	local isEnd = string.sub(id, 1, 8) == "HOSE_END"
	local kindLetter = string.sub(kind, 1, 1)
	local hasValve = not isEnd and (kind == "B_Out" or kind == "C_Out") and string.sub(id, 1, 4) ~= "CAS_"
	local valveText = if socket:GetAttribute("ValveOpen") == true then "Zavřít ventil" else "Otevřít ventil"

	local carried = carriedHose()
	if carried and not connected then
		if carried.HoseType == kindLetter and (kind ~= "B_Out") then
			return "Připojit konec hadice " .. kindLetter, "AttachHose"
		end
		return "Sem patří hadice " .. kindLetter, nil
	end

	if tool == "HadiceB" or tool == "HadiceC" then
		local letter = string.sub(tool, 7, 7)
		if isEnd then
			if letter == kindLetter then
				return "Připojit další hadici " .. letter .. " (+20 m)", "AttachHose"
			end
			return "K prodloužení vezměte hadici " .. kindLetter, nil
		elseif not connected then
			if letter ~= kindLetter then
				return "Sem patří hadice " .. kindLetter, nil
			elseif kind == "B_In" then
				return "Hadici začněte na výtlaku a konec přineste sem", nil
			end
			return "Připojit hadici " .. letter .. " (20 m)", "AttachHose"
		end
	elseif tool == "Proudnice" and kindLetter == "C" and (isEnd or not connected) then
		return "Nasadit proudnici", "AttachNozzle"
	end

	if hasValve then
		return valveText, "ToggleValve"
	elseif isEnd then
		return "Zvednout konec hadice " .. kindLetter, "PickUpEnd"
	elseif connected and id ~= "CAS_FILL" and string.sub(id, 1, 4) == "CAS_" then
		return "Výtlak se otevírá na panelu čerpadla", nil
	elseif connected then
		return "Hadice je připojená", nil
	end
	return "Vezměte do ruky hadici " .. kindLetter, nil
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

	local function refresh(prompt: ProximityPrompt)
		local socket = prompt.Parent
		if not socket then
			return
		end
		prompt.ActionText = (describe(socket))
		prompt.ObjectText = socketTitle((socket:GetAttribute("SocketId") or "") :: string, (socket:GetAttribute("SocketKind") or "") :: string)
	end
	ProximityPromptService.PromptShown:Connect(function(prompt)
		if prompt.Parent and CollectionService:HasTag(prompt.Parent, "WaterSocket") then
			shown[prompt] = true
			refresh(prompt)
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		shown[prompt] = nil
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt, triggerPlayer)
		local socket = prompt.Parent
		if triggerPlayer ~= player or not socket or not CollectionService:HasTag(socket, "WaterSocket") then
			return
		end
		local socketId = socket:GetAttribute("SocketId")
		local _, action = describe(socket)
		if typeof(socketId) == "string" and action then
			socketAction:FireServer(socketId, action)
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

		local hose, carrying = draggedHose()
		frame.Visible = hose ~= nil
		if hose then
			local meters = hose.CurrentLength / Config.STUDS_PER_METER
			local total = hose.Sections * Config.Water.HOSE.SECTION_METERS
			local share = math.clamp(meters / total, 0, 1)
			local tight = share > 0.93
			label.Text = string.format("Hadice %s: nataženo %.0f m z %.0f m%s\n%s", hose.HoseType, meters, total,
				if hose.Sections > 1 then string.format(" (%d hadice)", hose.Sections) else "",
				if tight and carrying then "Konec: G položit, pak s hadicí v ruce E připojit další"
					elseif tight then "Hadice je napnutá, dál proudnice nedosáhne"
					elseif carrying then "E připojit ke spojce, G položit konec na zem"
					else "Proudnice táhne hadici s sebou")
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
