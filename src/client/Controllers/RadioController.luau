--!strict
-- Vysílačka velitele (klávesa 1 nebo tlačítko vedle horní lišty): displej s provozem, hlášení a přivolání složek.
-- Okno jen posílá volbu na server, platnost hlášení posuzuje RadioService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RadioCatalog = require(Shared:WaitForChild("RadioCatalog"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local RadioController = {}

local KEY = Enum.KeyCode.One
local WIDTH, HEIGHT = 620, 500
local LINES = 6 -- kolik posledních zpráv ukazuje displej
local ROW = 32
local LCD = Color3.fromRGB(176, 196, 150)
local LCD_TEXT = Color3.fromRGB(24, 34, 20)
local CASE = Color3.fromRGB(30, 32, 36)

local player = Players.LocalPlayer

type Row = { Button: TextButton, Update: () -> () }

local function label(parent: Instance, text: string, size: number, x: number, y: number, w: number, h: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.SourceSansBold
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(w, h)
	l.Text = text
	l.Parent = parent
	return l
end

local function button(parent: Instance, name: string, x: number, y: number, w: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Font = Enum.Font.SourceSansBold
	b.TextSize = 15
	b.TextColor3 = Theme.Colors.TextMain
	b.TextXAlignment = Enum.TextXAlignment.Left
	b.BackgroundColor3 = Theme.Colors.BgButton
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, ROW - 5)
	b.Parent = parent
	Theme.Corner(b, 5)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 9)
	pad.Parent = b
	b.MouseButton1Click:Connect(onClick)
	return b
end

local function send(action: string, a: any, b: any)
	Remotes.Get("RadioAction"):FireServer(action, a, b)
end

local function running(): boolean
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	return simState ~= nil and simState:GetAttribute("Phase") == "Running" and simState:GetAttribute("GameOver") ~= true
end

function RadioController.Init()
	local folder = ReplicatedStorage:WaitForChild("Radio")

	local gui = Instance.new("ScreenGui")
	gui.Name = "RadioGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 6
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Tlačítko vedle horní lišty připomíná další hlášení
	local open = Instance.new("TextButton")
	open.Name = "Otevrit"
	open.Position = UDim2.fromOffset(390, 14)
	open.Size = UDim2.fromOffset(250, 40)
	open.BackgroundColor3 = Theme.Colors.BgDark
	open.BackgroundTransparency = 0.12
	open.Font = Enum.Font.SourceSansBold
	open.TextSize = 14
	open.TextColor3 = Theme.Colors.TextMain
	open.Visible = false
	open.Parent = gui
	Theme.Corner(open, 8)
	Theme.Stroke(open)

	local case = Instance.new("Frame")
	case.Name = "Vysilacka"
	case.AnchorPoint = Vector2.new(0.5, 0.5)
	case.Position = UDim2.fromScale(0.5, 0.53)
	case.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	case.BackgroundColor3 = CASE
	case.Visible = false
	case.Parent = gui
	Theme.Corner(case, 18)
	Theme.Stroke(case, Color3.fromRGB(78, 82, 90), 2)
	local scale = Instance.new("UIScale")
	scale.Parent = case

	-- Anténa a otočné knoflíky nad přístrojem
	for _, part in ipairs({ { 44, 22, 46 }, { 110, 34, 14 }, { 160, 34, 14 } }) do
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0, 1)
		f.Position = UDim2.fromOffset(part[1], 2)
		f.Size = UDim2.fromOffset(part[2], part[3])
		f.BackgroundColor3 = Color3.fromRGB(18, 19, 22)
		f.ZIndex = 0
		f.Parent = case
		Theme.Corner(f, 5)
	end

	label(case, "VYSÍLAČKA VELITELE", 16, 22, 10, 300, 24, Theme.Colors.AccentAmber)
	local close = button(case, "Zavrit", WIDTH - 104, 10, 84, function()
		case.Visible = false
	end)
	close.Text = "Zavřít (1)"
	close.Modal = true -- v pohledu z očí uvolní kurzor

	local lcd = Instance.new("ScrollingFrame")
	lcd.Name = "Displej"
	lcd.Position = UDim2.fromOffset(20, 42)
	lcd.Size = UDim2.fromOffset(WIDTH - 40, LINES * 21 + 12)
	lcd.BackgroundColor3 = LCD
	lcd.BorderSizePixel = 0
	lcd.ClipsDescendants = true
	lcd.CanvasSize = UDim2.new(0, 0, 0, 0)
	lcd.AutomaticCanvasSize = Enum.AutomaticSize.Y
	lcd.ScrollBarThickness = 6
	lcd.ScrollBarImageColor3 = LCD_TEXT
	lcd.ScrollingDirection = Enum.ScrollingDirection.Y
	lcd.Parent = case
	Theme.Corner(lcd, 6)
	local lcdPad = Instance.new("UIPadding")
	lcdPad.PaddingTop = UDim.new(0, 4)
	lcdPad.PaddingBottom = UDim.new(0, 6)
	lcdPad.PaddingLeft = UDim.new(0, 10)
	lcdPad.PaddingRight = UDim.new(0, 12)
	lcdPad.Parent = lcd
	local list = Instance.new("UIListLayout")
	list.VerticalAlignment = Enum.VerticalAlignment.Top
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 2)
	list.Parent = lcd
	local lastLineCount = -1
	local lastLineName = ""

	local top = 42 + LINES * 21 + 12 + 10
	local function page(name: string): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.BackgroundTransparency = 1
		f.Position = UDim2.fromOffset(20, top)
		f.Size = UDim2.fromOffset(WIDTH - 40, HEIGHT - top - 10)
		f.Parent = case
		return f
	end
	local main, survey = page("Hlavni"), page("Pruzkum")
	survey.Visible = false

	local rows: { Row } = {}
	local half = (WIDTH - 50) / 2
	local usable = false -- vysílačku smí hráč právě použít a kanál je volný

	local function paint(b: TextButton, done: boolean, nextUp: boolean)
		b.AutoButtonColor = usable and not done
		b.TextTransparency = if usable or done then 0 else 0.5
		b.BackgroundColor3 = if done then Theme.Colors.AccentGreen elseif nextUp and usable then Theme.Colors.AccentBlue else Theme.Colors.BgButton
	end

	-- Levý sloupec: hlášení v pořadí, v jakém po sobě následují
	label(main, "HLÁŠENÍ", 14, 0, 0, half, 22, Theme.Colors.TextMuted)
	local order: { { Key: string, Code: string? } } = {
		{ Key = "02", Code = "02" },
		{ Key = "Survey" },
		{ Key = "03", Code = "03" },
		{ Key = "04", Code = "04" },
		{ Key = "Handover", Code = "57" },
		{ Key = "Handover", Code = "58" },
		{ Key = "Handover", Code = "59" },
		{ Key = "05", Code = "05" },
	}
	for i, item in ipairs(order) do
		local status = RadioCatalog.FindStatus(item.Code)
		local b = button(main, item.Code or item.Key, 0, 24 + (i - 1) * ROW, half, function()
			if status then
				send("Status", status.Code)
			elseif not RadioCatalog.Reported("Survey") then
				main.Visible = false
				survey.Visible = true
			end
		end)
		table.insert(rows, {
			Button = b,
			Update = function()
				local profile = RadioCatalog.Current()
				local done = RadioCatalog.Reported(item.Code or item.Key)
				local step = RadioCatalog.NextStep(profile)
				b.Text = (if done then "✓ " else "") .. (if status then status.Code .. "  " .. status.Button else "Výsledek průzkumu…")
				-- U úniku látky přebírá místo předurčená jednotka
				local unused = profile ~= nil and profile.HandedToUnit == true and item.Code ~= nil and item.Code ~= "02" and item.Code ~= "05"
				paint(b, done, step ~= nil and step.Key == item.Key)
				if unused then
					b.TextTransparency = 0.7
				end
			end,
		})
	end

	-- Pravý sloupec: složky; po příjezdu se stejným tlačítkem ohlásí jejich kód
	local right = half + 10
	label(main, "PŘIVOLAT NA MÍSTO", 14, right, 0, half, 22, Theme.Colors.TextMuted)
	for i, service in ipairs(RadioCatalog.Services) do
		local b = button(main, service.Id, right, 24 + (i - 1) * ROW, half, function()
			send(if RadioCatalog.IsHere(service.Id) then "Arrived" else "Call", service.Id)
		end)
		table.insert(rows, {
			Button = b,
			Update = function()
				local here, called = RadioCatalog.IsHere(service.Id), RadioCatalog.Called(service.Id)
				local done = RadioCatalog.Reported(service.Code)
				b.Text = service.Title
					.. (if done then ": na místě ✓" elseif here then ": ohlásit příjezd " .. service.Code elseif called then ": na cestě" else "")
				paint(b, done, here)
			end,
		})
	end
	local clearTrafficBtn = button(main, "VykliditProvoz", right, 24 + #RadioCatalog.Services * ROW + 2, half, function()
		send("ClearTraffic")
	end)
	table.insert(rows, {
		Button = clearTrafficBtn,
		Update = function()
			local policeHere = RadioCatalog.IsHere("Police")
			local traffic = ReplicatedStorage:FindFirstChild("Traffic")
			local cleared = traffic ~= nil and traffic:GetAttribute("PoliceCleared") == true
			clearTrafficBtn.Visible = policeHere
			clearTrafficBtn.Text = if cleared then "PČR: provoz vyklizen ✓" else "PČR: vykázat civilní auta"
			paint(clearTrafficBtn, cleared, policeHere and not cleared)
		end,
	})
	local hint = label(main, "", 14, right, 32 + (#RadioCatalog.Services + 1) * ROW, half, 72, Theme.Colors.TextMuted)
	hint.TextWrapped = true
	hint.TextYAlignment = Enum.TextYAlignment.Top
	hint.Font = Enum.Font.SourceSans

	-- Druhá stránka: co se stalo a zda jsou ohrožené osoby
	local picked: string? = nil
	local persons: boolean? = nil
	label(survey, "CO SE STALO", 14, 0, 0, half, 22, Theme.Colors.TextMuted)
	local sitScroll = Instance.new("ScrollingFrame")
	sitScroll.Name = "SituaceSeznam"
	sitScroll.Position = UDim2.fromOffset(0, 24)
	sitScroll.Size = UDim2.fromOffset(half + 6, HEIGHT - top - 36)
	sitScroll.BackgroundTransparency = 1
	sitScroll.BorderSizePixel = 0
	sitScroll.CanvasSize = UDim2.new(0, 0, 0, #RadioCatalog.Situations * ROW + 6)
	sitScroll.ScrollBarThickness = 6
	sitScroll.Parent = survey
	for i, situation in ipairs(RadioCatalog.Situations) do
		local b = button(sitScroll, situation.Id, 0, (i - 1) * ROW, half - 4, function()
			picked = situation.Id
		end)
		b.Text = situation.Text
		table.insert(rows, {
			Button = b,
			Update = function()
				paint(b, false, picked == situation.Id)
			end,
		})
	end
	label(survey, "OHROŽENÉ OSOBY", 14, right, 0, half, 22, Theme.Colors.TextMuted)
	for i, choice in ipairs({ { Name = "OsobyAno", Text = "Ano, na místě je ohrožená osoba", Value = true }, { Name = "OsobyNe", Text = "Ne", Value = false } }) do
		local b = button(survey, choice.Name, right, 24 + (i - 1) * ROW, half, function()
			persons = choice.Value
		end)
		b.Text = choice.Text
		table.insert(rows, {
			Button = b,
			Update = function()
				paint(b, false, persons == choice.Value)
			end,
		})
	end
	local function toMain()
		survey.Visible = false
		main.Visible = true
	end
	local report = button(survey, "Odeslat", right, 24 + 6 * ROW, half, function()
		if picked and persons ~= nil and usable then
			send("Survey", picked, persons)
			toMain()
		end
	end)
	report.Text = "Odeslat hlášení na KOPIS"
	table.insert(rows, {
		Button = report,
		Update = function()
			paint(report, false, picked ~= nil and persons ~= nil)
		end,
	})
	button(survey, "Zpet", right, 24 + 7 * ROW, half, toMain).Text = "Zpět"

	local function refreshLines()
		local items = folder:GetChildren()
		table.sort(items, function(a: Instance, b: Instance)
			return a.Name < b.Name
		end)
		local newest = if #items > 0 then items[#items].Name else ""
		if #items == lastLineCount and newest == lastLineName then
			return
		end
		local addedNew = newest ~= lastLineName
		lastLineCount = #items
		lastLineName = newest
		for _, child in ipairs(lcd:GetChildren()) do
			if child:IsA("TextLabel") then
				child:Destroy()
			end
		end
		if #items == 0 then
			local l = label(lcd, "Kanál je volný.", 15, 0, 0, WIDTH - 64, 20, LCD_TEXT)
			l.LayoutOrder = 1
			l.TextWrapped = true
			return
		end
		for i, item in ipairs(items) do
			if item:IsA("StringValue") then
				local l = label(lcd, string.format("%s: %s", tostring(item:GetAttribute("Speaker")), item.Value), 15, 0, 0, WIDTH - 64, 0, LCD_TEXT)
				l.LayoutOrder = i
				l.TextWrapped = true
				l.AutomaticSize = Enum.AutomaticSize.Y
			end
		end
		if addedNew then
			task.defer(function()
				lcd.CanvasPosition = Vector2.new(0, 99999)
			end)
		end
	end

	local function refresh()
		local visible = running()
		open.Visible = visible
		if not visible then
			case.Visible = false
			return
		end
		local mine = RadioCatalog.CanUse(player)
		local busy = folder:GetAttribute("Busy") == true
		usable = mine and not busy
		local step = RadioCatalog.NextStep(RadioCatalog.Current())
		open.Text = "Vysílačka (1)" .. (if not mine then ": má ji velitel" elseif step then "\nOhlásit: " .. step.Text else "\nVše ohlášeno")
		if not case.Visible then
			return
		end
		local camera = Workspace.CurrentCamera
		if camera then
			scale.Scale = math.clamp((camera.ViewportSize.Y - 90) / (HEIGHT + 50), 0.6, 1)
		end
		hint.Text = if not mine
			then "Vysílá velitel zásahu, provoz můžete sledovat na displeji."
			elseif busy then "Probíhá hovor s KOPIS…"
			else "Zelená je ohlášeno, modrá je další na řadě. Složky volejte, až víte, co na místě potřebujete."
		for _, row in ipairs(rows) do
			row.Update()
		end
		refreshLines()
	end

	local function toggle()
		if running() then
			case.Visible = not case.Visible
			toMain()
			refresh()
		end
	end
	open.MouseButton1Click:Connect(toggle)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == KEY then
			toggle()
		end
	end)

	-- Volba z minulého zásahu neplatí
	task.spawn(function()
		local simState = ReplicatedStorage:WaitForChild("SimulationState")
		simState:GetAttributeChangedSignal("RunId"):Connect(function()
			picked, persons = nil, nil
			case.Visible = false
		end)
	end)

	task.spawn(function()
		while true do
			refresh()
			task.wait(0.2)
		end
	end)
end

return RadioController
