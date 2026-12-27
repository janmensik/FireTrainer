--!strict
-- Nabídka připojení: kdo drží hadici, proudnici, přechod nebo rozdělovač a přijde k odpovídající spojce,
-- dostane výzvu E. Když je v dosahu víc míst (rozdělovač), vybere si z nabídky klávesou V nebo myší.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local HoseCarryController = require(script.Parent:WaitForChild("HoseCarryController"))

local CasPromptController = require(script.Parent:WaitForChild("CasPromptController"))

type Offer = HoseCarryController.Offer

local ConnectController = {}

local player = Players.LocalPlayer
local PROMPT = HoseCarryController.CONNECT_PROMPT
local REACH = 9 -- studs; server dovolí 12
local RELEASE = 10 -- vybrané místo zůstává vybrané o něco dál, ať nabídka neproblikává
local ROW = 30
local WIDTH = 330

local offers: { Offer } = {}
local selected: Offer? = nil
local picked = false -- místo vybral hráč sám, nepřepíná se podle vzdálenosti
local prompt: ProximityPrompt? = nil
local silenced: { [ProximityPrompt]: number } = {}

local function same(a: Offer?, b: Offer?): boolean
	return a ~= nil and b ~= nil and a.Id == b.Id and a.Action == b.Action and a.Part == b.Part
end

local function connect(offer: Offer)
	Remotes.Get("SocketAction"):FireServer(offer.Id, offer.Action)
	picked = false
end

-- Běžné výzvy E u spojek ustoupí nabídce připojení; ventily rozdělovače má hráč i v okně (J, K, L).
-- U klínů ustoupí jen volná hrdla CAS (freeCas), která tam nabízejí pouhou radu
local function silenceSockets(all: boolean, freeCas: boolean)
	for q in pairs(silenced) do
		if not q.Parent then
			silenced[q] = nil
		end
	end
	for _, socket in ipairs(CollectionService:GetTagged("WaterSocket")) do
		local quiet = all
			or (freeCas and socket:GetAttribute("ParentEquipmentId") == "CAS" and (socket:GetAttribute("ConnectedHoseId") or "") == "")
		for _, q in ipairs(socket:GetChildren()) do
			if q:IsA("ProximityPrompt") and q.Name ~= PROMPT and q.KeyboardKeyCode == Enum.KeyCode.E then
				local distance = silenced[q]
				if quiet and not distance then
					silenced[q] = q.MaxActivationDistance
					q.MaxActivationDistance = 0
				elseif not quiet and distance then
					q.MaxActivationDistance = distance
					silenced[q] = nil
				end
			end
		end
	end
end

local function showPrompt(offer: Offer?)
	local current = prompt
	if not offer then
		if current then
			current:Destroy()
		end
		prompt = nil
		return
	end
	if not current or current.Parent ~= offer.Part then
		if current then
			current:Destroy()
		end
		current = Instance.new("ProximityPrompt")
		current.Name = PROMPT
		current.KeyboardKeyCode = Enum.KeyCode.E
		current.HoldDuration = 0.2
		current.MaxActivationDistance = RELEASE
		current.RequiresLineOfSight = false
		current.Parent = offer.Part
		prompt = current
	end
	current.ActionText = offer.Text
	current.ObjectText = offer.Title
end

local function buildMenu(): (Frame, TextLabel, { TextButton })
	local gui = Instance.new("ScreenGui")
	gui.Name = "ConnectGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4
	gui.Parent = player:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.Name = "Nabidka"
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -160)
	frame.BackgroundColor3 = Theme.Colors.BgDark
	frame.BackgroundTransparency = 0.1
	frame.Visible = false
	frame.Parent = gui
	Theme.Corner(frame, 8)
	Theme.Stroke(frame, Theme.Colors.AccentBlue, 2)
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -16, 0, 24)
	title.Position = UDim2.fromOffset(8, 4)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.SourceSansBold
	title.TextSize = 15
	title.TextColor3 = Theme.Colors.TextMain
	title.Text = "Kam připojit?  V další místo, E připojit"
	title.Parent = frame
	local rows: { TextButton } = {}
	for i = 1, 6 do
		local b = Instance.new("TextButton")
		b.Name = "Misto" .. i
		b.Size = UDim2.new(1, -16, 0, ROW - 4)
		b.Position = UDim2.fromOffset(8, 30 + (i - 1) * ROW)
		b.BorderSizePixel = 0
		b.Font = Enum.Font.SourceSansSemibold
		b.TextSize = 15
		b.TextColor3 = Theme.Colors.TextMain
		b.Parent = frame
		Theme.Corner(b, 5)
		b.MouseButton1Click:Connect(function()
			local offer = offers[i]
			if offer then
				connect(offer)
			end
		end)
		rows[i] = b
	end
	return frame, title, rows
end

-- Nad vybraným místem svítí šipka, ať je vidět, o kterou spojku jde
local function buildMarker(): BillboardGui
	local board = Instance.new("BillboardGui")
	board.Name = "ConnectMarker"
	board.Size = UDim2.fromOffset(34, 34)
	board.StudsOffsetWorldSpace = Vector3.new(0, 1.1, 0)
	board.AlwaysOnTop = true
	board.ResetOnSpawn = false
	board.Enabled = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.SourceSansBold
	label.TextScaled = true
	label.TextColor3 = Theme.Colors.AccentAmber
	label.TextStrokeTransparency = 0.2
	label.Text = "▼"
	label.Parent = board
	board.Parent = player:WaitForChild("PlayerGui")
	return board
end

-- Hadice B se u rozdělovače nejdřív nabízí na volný vstup, i když je střední výstup o kousek blíž
local function weight(offer: Offer): number
	return offer.Distance - (if offer.Part.Name == "InletB" then 4 else 0)
end

local function choose()
	local kept: Offer? = nil
	local nearest: Offer? = nil
	for _, offer in ipairs(offers) do
		if same(offer, selected) then
			kept = offer
		end
		if not nearest or weight(offer) < weight(nearest) then
			nearest = offer
		end
	end
	if not kept then
		picked = false
	end
	-- Bez vlastní volby platí nejbližší místo; mezi skoro stejně blízkými se nepřepíná
	if kept and nearest and (picked or weight(kept) < weight(nearest) + 0.7) then
		selected = kept
	else
		selected = nearest
	end
end

function ConnectController.Init()
	local frame, _, rows = buildMenu()
	local marker = buildMarker()

	local function update()
		offers = HoseCarryController.GetOffers(if selected then RELEASE else REACH)
		-- Před roletou platí E pro roletu: vzdálenější výtlak se nabídne, až od ní hasič odejde
		local shutter = CasPromptController.ShutterDistance()
		if shutter then
			for i = #offers, 1, -1 do
				if offers[i].Distance > shutter then
					table.remove(offers, i)
				end
			end
		end
		choose()
		silenceSockets(#offers > 0, CasPromptController.AtChocks())
		showPrompt(selected)
		local many = #offers > 1
		frame.Visible = many
		marker.Enabled = many
		marker.Adornee = if selected then selected.Part else nil
		if not many then
			return
		end
		local n = math.min(#offers, #rows)
		frame.Size = UDim2.fromOffset(WIDTH, 34 + n * ROW)
		for i, row in ipairs(rows) do
			local offer = offers[i]
			row.Visible = offer ~= nil
			if offer then
				local mine = same(offer, selected)
				row.Text = (if mine then "► " else "") .. offer.Title
				row.BackgroundColor3 = if mine then Theme.Colors.AccentGreen else Theme.Colors.BgButton
			end
		end
	end

	ProximityPromptService.PromptTriggered:Connect(function(q, who)
		if who == player and q == prompt and selected then
			connect(selected)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or input.KeyCode ~= Enum.KeyCode.V or #offers < 2 then
			return
		end
		local index = 0
		for i, offer in ipairs(offers) do
			if same(offer, selected) then
				index = i
			end
		end
		selected = offers[index % math.min(#offers, #rows) + 1]
		picked = true
		update()
	end)

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.1 then
			return
		end
		accum = 0.0
		update()
	end)
end

return ConnectController
