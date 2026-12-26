--!strict
-- Okno rozdělovače: u položeného rozdělovače má každý výstup vlastní páku, stav, tlak a průtok.
-- Páka se ovládá kliknutím nebo klávesou J, K, L (stejně umístěné i na české klávesnici).

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Parts = require(UI:WaitForChild("PanelParts"))

local DistributorPanelController = {}

local player = Players.LocalPlayer
local RANGE = 8.5 -- studs od středu rozdělovače; server dovolí ovládání do 11 studs od výstupu
local WIDTH, HEIGHT = 300, 236
local OPEN = Color3.fromRGB(46, 170, 84)
local CLOSED = Color3.fromRGB(196, 48, 42)
local ALU = Color3.fromRGB(176, 180, 185)
local WHITE = Color3.new(1, 1, 1)

local OUTLETS = {
	{ Key = "L", Title = "LEVÝ C", Code = Enum.KeyCode.J, Letter = "J", X = 54 },
	{ Key = "M", Title = "STŘEDNÍ B", Code = Enum.KeyCode.K, Letter = "K", X = 150 },
	{ Key = "R", Title = "PRAVÝ C", Code = Enum.KeyCode.L, Letter = "L", X = 246 },
}

local current: Model? = nil

local function nearest(): Model?
	local hrp = player.Character and player.Character.PrimaryPart
	local active = Workspace:FindFirstChild("ActiveScenario")
	if not hrp or not active or player:GetAttribute("Down") == true then
		return nil
	end
	local best: Model? = nil
	local bestDist = RANGE
	for _, m in ipairs(active:GetChildren()) do
		if m.Name == "PlacedDistributor" and m:IsA("Model") and m.PrimaryPart then
			local d = (m.PrimaryPart.Position - hrp.Position).Magnitude
			if d < bestDist then
				best, bestDist = m, d
			end
		end
	end
	return best
end

local function toggle(key: string)
	local socket = current and current:FindFirstChild("Outlet" .. key)
	local id = socket and socket:GetAttribute("SocketId")
	if id then
		Remotes.Get("SocketAction"):FireServer(id, "ToggleValve")
	end
end

type Row = { Key: string, Lever: Frame, Pill: Frame, State: TextLabel, Info: TextLabel, Turn: number }

local function build(): (ScreenGui, Frame, TextLabel, { Row })
	local gui = Instance.new("ScreenGui")
	gui.Name = "DistributorGui"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local panel = Parts.Frame(gui, 0, 0, WIDTH, HEIGHT, Theme.Colors.BgDark, 10)
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(1, 1)
	panel.BackgroundTransparency = 0.08
	Theme.Stroke(panel, Color3.fromRGB(150, 155, 162), 2)
	Parts.Text(panel, 150, 14, 280, 20, "ROZDĚLOVAČ B-CBC", 16, Theme.Colors.TextMain)

	-- Těleso odlitku pod pákami: tři výstupy nahoře, vstup B dole
	Parts.Frame(panel, 26, 122, 248, 26, ALU, 13)
	Parts.Frame(panel, 118, 134, 64, 30, ALU, 8)
	Parts.Frame(panel, 110, 158, 80, 12, Color3.fromRGB(205, 208, 212), 4)

	local rows: { Row } = {}
	for _, o in ipairs(OUTLETS) do
		local wide = if o.Key == "M" then 46 else 36
		Parts.Frame(panel, o.X - wide / 2, 62, wide, 74, ALU, 6)
		Parts.Frame(panel, o.X - wide / 2 - 5, 56, wide + 10, 12, if o.Key == "M" then Color3.fromRGB(200, 34, 30) else Color3.fromRGB(205, 208, 212), 3)
		Parts.Text(panel, o.X, 42, 94, 18, o.Title, 14, Theme.Colors.TextMain)
		-- Páka se otáčí kolem čepu: podél proudu = otevřeno, napříč = zavřeno
		local lever = Parts.Frame(panel, o.X, 104, 16, 72, WHITE)
		lever.BackgroundTransparency = 1
		lever.AnchorPoint = Vector2.new(0.5, 0.5)
		local blade = Parts.Frame(lever, 1, 30, 14, 46, CLOSED, 6)
		blade.Name = "Blade"
		Parts.Chrome(Parts.Disc(panel, o.X, 104, 16, WHITE))
		local pill = Parts.Frame(panel, o.X - 44, 176, 88, 22, CLOSED, 6)
		local state = Parts.Text(pill, 44, 11, 86, 20, "", 13, WHITE)
		local info = Parts.Text(panel, o.X, 212, 94, 28, "", 12, Theme.Colors.TextMuted, Enum.Font.SourceSansSemibold)
		Parts.Hit(panel, "Ventil_" .. o.Key, o.X - 47, 32, 94, 194, function()
			toggle(o.Key)
		end)
		table.insert(rows, { Key = o.Key, Lever = lever, Pill = pill, State = state, Info = info, Turn = -90 })
	end
	local inlet = Parts.Text(panel, 236, 163, 100, 16, "", 12, Theme.Colors.TextMuted, Enum.Font.SourceSansSemibold)
	return gui, panel, inlet, rows
end

function DistributorPanelController.Init()
	local gui, panel, inlet, rows = build()
	local playerGui = player:WaitForChild("PlayerGui")
	local letters: { [string]: string } = {}
	for _, o in ipairs(OUTLETS) do
		letters[o.Key] = o.Letter
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not gui.Enabled then
			return
		end
		for _, o in ipairs(OUTLETS) do
			if input.KeyCode == o.Code then
				toggle(o.Key)
			end
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		current = nearest()
		gui.Enabled = current ~= nil and playerGui:FindFirstChild("PumpPanelGui") == nil
		local model = current
		if not model or not gui.Enabled then
			return
		end
		-- Nad panelem proudnice, pokud ji hráč drží
		panel.Position = UDim2.new(1, -15, 1, if playerGui:FindFirstChild("NozzleHud") then -245 else -15)

		for _, row in ipairs(rows) do
			local socket = model:FindFirstChild("Outlet" .. row.Key)
			if socket then
				local open = socket:GetAttribute("ValveOpen") == true
				row.Turn += math.clamp((if open then 0 else -90) - row.Turn, -400 * dt, 400 * dt)
				row.Lever.Rotation = row.Turn
				local color = if open then OPEN else CLOSED
				row.Pill.BackgroundColor3 = color;
				(row.Lever:FindFirstChild("Blade") :: Frame).BackgroundColor3 = color
				row.State.Text = string.format("[%s] %s", letters[row.Key], if open then "OTEVŘEN" else "ZAVŘEN")
				local hose = ((socket:GetAttribute("ConnectedHoseId") or "") :: string) ~= ""
				local flow = (socket:GetAttribute("FlowLpm") or 0) :: number
				local bar = (socket:GetAttribute("PressureBar") or 0) :: number
				local loose = not hose and open and flow > 0
				row.Info.Text = if loose then string.format("VODA TEČE VEN\n%.0f l/min", flow)
					elseif not hose then "bez hadice"
					elseif open then string.format("%.1f bar\n%.0f l/min", bar, flow)
					else "hadice připojena"
				row.Info.TextColor3 = if loose then Theme.Colors.AccentAmber else Theme.Colors.TextMuted
			end
		end
		local input = model:FindFirstChild("InletB")
		inlet.Text = string.format("vstup B: %.1f bar", ((input and input:GetAttribute("PressureBar")) or 0) :: number)
	end)
end

return DistributorPanelController
