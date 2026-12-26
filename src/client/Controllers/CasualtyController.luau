--!strict
-- Obrazovka padlého hasiče: v družstvu čeká a sleduje kolegy, po pádu všech se zobrazí Game Over.
-- Stav drží server (atribut Down na hráči, SimulationState.GameOver).

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local StagingController = require(script.Parent:WaitForChild("StagingController"))

local CasualtyController = {}

local SHOW_DELAY = 2.0 -- s, aby bylo pád vidět

local player = Players.LocalPlayer

local function text(parent: Instance, name: string, size: number, color: Color3, y: number, height: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.SourceSansBold
	l.TextSize = size
	l.TextColor3 = color
	l.TextWrapped = true
	l.Position = UDim2.fromOffset(20, y)
	l.Size = UDim2.new(1, -40, 0, height)
	l.Parent = parent
	return l
end

local function button(parent: Instance, name: string, label: string, color: Color3, pos: UDim2, area: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Font = Enum.Font.SourceSansBold
	b.TextSize = 18
	b.TextColor3 = Theme.Colors.TextMain
	b.Text = label
	b.Position = pos
	b.Size = area
	b.Parent = parent
	Theme.Corner(b, 8)
	return b
end

local function humanoidOf(p: Player): Humanoid?
	return if p.Character then p.Character:FindFirstChildOfClass("Humanoid") else nil
end

local function standing(): { Player }
	local list: { Player } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player and p:GetAttribute("Down") ~= true and humanoidOf(p) then
			table.insert(list, p)
		end
	end
	return list
end

local function lookAt(p: Player)
	local cam, hum = Workspace.CurrentCamera, humanoidOf(p)
	if cam and hum then
		cam.CameraSubject = hum
	end
end

function CasualtyController.Init()
	local simState = ReplicatedStorage:WaitForChild("SimulationState")
	local roles = ReplicatedStorage:WaitForChild("RoleAssignments")
	local action = Remotes.Get("LobbyAction")

	local gui = Instance.new("ScreenGui")
	gui.Name = "CasualtyGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 40 -- pod úvodním menu
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Padlý člen družstva, které ještě zasahuje
	local waiting = Instance.new("Frame")
	waiting.Name = "Padly"
	waiting.AnchorPoint = Vector2.new(0.5, 1)
	waiting.Position = UDim2.new(0.5, 0, 1, -30)
	waiting.Size = UDim2.fromOffset(460, 118)
	waiting.BackgroundColor3 = Theme.Colors.BgDark
	waiting.BackgroundTransparency = 0.1
	waiting.Visible = false
	waiting.Parent = gui
	Theme.Corner(waiting, 10)
	Theme.Stroke(waiting, Theme.Colors.AccentRed, 2)
	text(waiting, "Nadpis", 20, Theme.Colors.TextMain, 10, 24).Text = "Padli jste a zůstáváte ležet na místě"
	local watching = text(waiting, "Sleduje", 15, Theme.Colors.TextMuted, 36, 22)
	local nextBtn = button(waiting, "Dalsi", "Sledovat dalšího kolegu", Theme.Colors.BgButton, UDim2.new(0.5, -120, 0, 68), UDim2.fromOffset(240, 38))

	-- Game Over; Modal uvolní kurzor i při pohledu z první osoby
	local over = Instance.new("TextButton")
	over.Name = "GameOver"
	over.Text = ""
	over.AutoButtonColor = false
	over.Modal = true
	over.Size = UDim2.fromScale(1, 1)
	over.BackgroundColor3 = Color3.fromRGB(10, 6, 8)
	over.BackgroundTransparency = 0.3
	over.Visible = false
	over.Parent = gui
	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.5)
	box.Size = UDim2.fromOffset(600, 310)
	box.BackgroundColor3 = Theme.Colors.BgDark
	box.Parent = over
	Theme.Corner(box, 12)
	Theme.Stroke(box, Theme.Colors.AccentRed, 2)
	local scale = Instance.new("UIScale")
	scale.Parent = box
	local function fit()
		scale.Scale = math.clamp(math.min(gui.AbsoluteSize.X / 640, gui.AbsoluteSize.Y / 350), 0.4, 1.3)
	end
	fit()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	text(box, "Nadpis", 64, Theme.Colors.AccentRed, 22, 70).Text = "GAME OVER"
	local reason = text(box, "Duvod", 19, Theme.Colors.TextMain, 98, 26)
	local info = text(box, "Popis", 16, Theme.Colors.TextMuted, 130, 66)
	local goOn = button(box, "Pokracovat", "Pokračovat v zásahu", Theme.Colors.AccentGreen, UDim2.fromOffset(24, 226), UDim2.fromOffset(268, 56))
	local toMenu = button(box, "DoMenu", "Zpět na výběr scénáře", Theme.Colors.AccentRed, UDim2.fromOffset(308, 226), UDim2.fromOffset(268, 56))
	goOn.MouseButton1Click:Connect(function()
		action:FireServer("Continue")
	end)
	toMenu.MouseButton1Click:Connect(function()
		action:FireServer("ToLobby")
	end)

	local target: Player? = nil
	local function follow(step: number)
		local list = standing()
		if #list == 0 then
			target = nil
			lookAt(player)
			return
		end
		local at = if target then table.find(list, target) else nil
		target = list[((at or 0) + step - 1) % #list + 1]
		lookAt(target :: Player)
	end
	nextBtn.MouseButton1Click:Connect(function()
		follow(1)
	end)

	local wasDown = false
	local overSince: number? = nil
	task.spawn(function()
		while true do
			local down = player:GetAttribute("Down") == true
			if down ~= wasDown then
				wasDown = down
				target = nil
				-- Padlý nic neobsluhuje
				ProximityPromptService.Enabled = not down
				if down then
					StagingController.ExitStagingMode()
				else
					lookAt(player)
				end
			end

			local isOver = simState:GetAttribute("GameOver") == true
			overSince = if isOver then overSince or os.clock() else nil
			over.Visible = overSince ~= nil and os.clock() - overSince >= SHOW_DELAY
			waiting.Visible = down and not isOver and simState:GetAttribute("Phase") == "Running"

			-- Sledovaný kolega mezitím padl nebo odešel
			if target and (target.Parent ~= Players or target:GetAttribute("Down") == true) then
				follow(1)
			end
			watching.Text = if target then "Sledujete: " .. target.DisplayName else "Zásah dokončují kolegové."

			if over.Visible then
				local commander = (roles:GetAttribute("VZ") or "") :: string
				local canCommand = commander == "" or commander == player.Name
				reason.Text = if #Players:GetPlayers() > 1 then "Celé družstvo padlo." else "Váš hasič padl."
				info.Text = if canCommand
					then "Pokračování vás postaví zpět k CAS bez vybavení. Požár i hotové úkoly zůstanou tak, jak jsou."
					else "O dalším postupu rozhodne velitel zásahu: " .. commander .. "."
				goOn.Visible = canCommand
				toMenu.Visible = canCommand
			end
			task.wait(0.15)
		end
	end)
end

return CasualtyController
