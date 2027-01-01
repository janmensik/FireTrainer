--!strict
-- Úvodní menu: nahoře kompaktní výběr družstva 1+5 (1 řada bez popisů), uprostřed jednotná mřížka scénářů (2 sloupce bez skrolování),
-- pod ní detail vybraného scénáře a dole tlačítko zahájení.
-- Stav drží server (RoleAssignments, SimulationState), všichni hráči proto vidí totéž.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RoleCatalog = require(Shared:WaitForChild("RoleCatalog"))
local ScenarioCatalog = require(Shared:WaitForChild("ScenarioCatalog"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local StartMenuController = {}

local WIDTH, HEIGHT = 1140, 596
local CARD_BG = Color3.fromRGB(30, 34, 42)
local CARD_BG_SEL = Color3.fromRGB(32, 50, 42)
local CARD_BORDER = Color3.fromRGB(58, 64, 76)
local PILL_BG = Color3.fromRGB(46, 51, 62)

local ROLE_LABELS: { [string]: string } = {
	VZ = "Velitel družstva",
	Strojnik = "Strojník",
	H1 = "Hasič 1",
	H2 = "Hasič 2",
	H3 = "Hasič 3",
	H4 = "Hasič 4",
}

local player = Players.LocalPlayer
local gui: ScreenGui
local refresh: () -> ()

local function setWalking(enabled: boolean)
	-- Pod otevřeným menu postava nemá chodit
	task.spawn(function()
		local scripts = player:WaitForChild("PlayerScripts", 10)
		local module = scripts and scripts:WaitForChild("PlayerModule", 10)
		if module and module:IsA("ModuleScript") then
			pcall(function()
				local controls = (require(module) :: any):GetControls()
				if gui.Enabled == enabled then
					return -- menu se mezitím znovu přepnulo
				end
				if enabled then
					controls:Enable()
				else
					controls:Disable()
				end
			end)
		end
	end)
end

local function text(parent: Instance, content: string, size: number, color: Color3, pos: UDim2, area: UDim2, bold: boolean?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = if bold then Enum.Font.SourceSansBold else Enum.Font.SourceSans
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextWrapped = true
	l.Position = pos
	l.Size = area
	l.Text = content
	l.Parent = parent
	return l
end

local function button(parent: Instance, pos: UDim2, area: UDim2, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Position = pos
	b.Size = area
	b.Text = ""
	b.Parent = parent
	Theme.Corner(b, 8)
	return b
end

function StartMenuController.Open()
	gui.Enabled = true
	setWalking(false)
	refresh()
end

function StartMenuController.IsOpen(): boolean
	return gui ~= nil and gui.Enabled
end

function StartMenuController.Close()
	gui.Enabled = false
	setWalking(true)
end

local function displayName(name: string): string
	local p = Players:FindFirstChild(name)
	return if p and p:IsA("Player") then p.DisplayName else name
end

function StartMenuController.Init()
	local roles = ReplicatedStorage:WaitForChild("RoleAssignments")
	local simState = ReplicatedStorage:WaitForChild("SimulationState")
	local action = Remotes.Get("LobbyAction")

	gui = Instance.new("ScreenGui")
	gui.Name = "StartMenuGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Modal uvolní kurzor i při pohledu z první osoby a pozadí nepropustí kliknutí do hry
	local shade = Instance.new("TextButton")
	shade.Text = ""
	shade.AutoButtonColor = false
	shade.Modal = true
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
	shade.BackgroundTransparency = 0.25
	shade.Parent = gui

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	panel.BackgroundColor3 = Theme.Colors.BgDark
	panel.BackgroundTransparency = 0.04
	panel.ClipsDescendants = true
	panel.Parent = gui
	Theme.Corner(panel, 12)
	Theme.Stroke(panel, Theme.Colors.AccentRed, 2)
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function fit()
		local cam = Workspace.CurrentCamera
		if cam then
			local v = cam.ViewportSize
			scale.Scale = math.clamp(math.min(v.X / (WIDTH + 40), v.Y / (HEIGHT + 40)), 0.35, 1.4)
		end
	end
	fit()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local cam = Workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end

	-- Horní lišta
	local header = Instance.new("Frame")
	header.Size = UDim2.fromOffset(WIDTH, 54)
	header.BackgroundColor3 = Color3.fromRGB(20, 23, 28)
	header.BorderSizePixel = 0
	header.Parent = panel
	text(header, "FIRETRAINER", 26, Theme.Colors.TextMain, UDim2.fromOffset(27, 11), UDim2.fromOffset(220, 32), true)
	local sub = text(header, "Výcvik hasičského družstva 1+5 · Bojový řád JPO ČR", 15, Theme.Colors.TextMuted, UDim2.fromOffset(260, 16), UDim2.fromOffset(853, 22))
	sub.TextXAlignment = Enum.TextXAlignment.Right

	-- 1. Družstvo 1+5 (1 kompaktní řada bez popisů)
	text(panel, "1. DRUŽSTVO 1+5", 15, Theme.Colors.AccentAmber, UDim2.fromOffset(27, 64), UDim2.fromOffset(260, 20), true)
	local reserve = text(panel, "", 13, Theme.Colors.TextMuted, UDim2.fromOffset(300, 64), UDim2.fromOffset(813, 20))
	reserve.TextXAlignment = Enum.TextXAlignment.Right

	local slots: { [string]: { Button: TextButton, Name: TextLabel, Stroke: UIStroke } } = {}
	for i, roleId in ipairs(RoleCatalog.Order) do
		local info = RoleCatalog.Roles[roleId]
		local b = button(panel, UDim2.fromOffset(27 + (i - 1) * 182, 88), UDim2.fromOffset(172, 46), CARD_BG)
		b.Name = "Role_" .. roleId

		local roleTitle = text(b, ROLE_LABELS[roleId] or info.Title, 14, Theme.Colors.TextMain, UDim2.fromOffset(8, 6), UDim2.new(1, -16, 0, 18), true)
		roleTitle.TextXAlignment = Enum.TextXAlignment.Center
		local name = text(b, "", 13, Theme.Colors.TextMuted, UDim2.fromOffset(8, 24), UDim2.new(1, -16, 0, 18))
		name.TextXAlignment = Enum.TextXAlignment.Center
		name.TextTruncate = Enum.TextTruncate.AtEnd

		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Thickness = 1
		stroke.Color = CARD_BORDER
		stroke.Parent = b
		slots[roleId] = { Button = b, Name = name, Stroke = stroke }
		b.MouseButton1Click:Connect(function()
			if roles:GetAttribute(roleId) == player.Name then
				action:FireServer("LeaveRole")
			elseif (roles:GetAttribute(roleId) or "") == "" then
				Remotes.Get("SelectRole"):FireServer(roleId)
			end
		end)
	end

	-- 2. Výběr scénáře (jednotná mřížka 2×4 bez skrolování a bez ořezávání rámečků)
	text(panel, "2. VÝBĚR SCÉNÁŘE", 15, Theme.Colors.AccentAmber, UDim2.fromOffset(27, 148), UDim2.fromOffset(300, 20), true)
	type CardEntry = {
		Group: ScenarioCatalog.ScenarioGroup,
		Button: TextButton,
		Stroke: UIStroke,
		Badge: Frame,
		Pills: { [string]: TextButton },
	}
	local cards: { CardEntry } = {}
	local groups = ScenarioCatalog.Groups()
	local grid = Instance.new("Frame")
	grid.Name = "ScenarioList"
	grid.Position = UDim2.fromOffset(23, 172)
	grid.Size = UDim2.fromOffset(1094, 336)
	grid.BackgroundTransparency = 1
	grid.Parent = panel

	for i, group in ipairs(groups) do
		local hasVariants = #group.Variants > 1
		local col = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		local b = button(grid, UDim2.fromOffset(4 + col * 550, 4 + row * 82), UDim2.fromOffset(536, 74), CARD_BG)
		if not hasVariants then
			local single = group.Variants[1]
			b.Name = "Scenario_" .. single.Id .. "_" .. single.Variant
		else
			b.Name = "Group_" .. group.Id
		end

		local strip = Instance.new("Frame")
		strip.Size = UDim2.new(0, 5, 1, -16)
		strip.Position = UDim2.fromOffset(8, 8)
		strip.BackgroundColor3 = group.Color
		strip.BorderSizePixel = 0
		strip.Parent = b

		text(b, group.Title, 17, Theme.Colors.TextMain, UDim2.fromOffset(22, 8), UDim2.fromOffset(390, 24), true)

		local badge = Instance.new("Frame")
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.Position = UDim2.new(1, -12, 0, 10)
		badge.Size = UDim2.fromOffset(80, 22)
		badge.BackgroundColor3 = Theme.Colors.AccentGreen
		badge.BorderSizePixel = 0
		badge.Visible = false
		badge.Parent = b
		Theme.Corner(badge, 5)
		local badgeText = text(badge, "VYBRÁNO", 12, Color3.new(1, 1, 1), UDim2.fromOffset(0, 0), UDim2.fromScale(1, 1), true)
		badgeText.TextXAlignment = Enum.TextXAlignment.Center

		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Thickness = 1
		stroke.Color = CARD_BORDER
		stroke.Parent = b

		local pills: { [string]: TextButton } = {}
		if hasVariants then
			local x = 22
			for _, info in ipairs(group.Variants) do
				local label = info.VariantLabel or info.Variant
				local w = math.max(84, #label * 9 + 24)
				local pill = button(b, UDim2.fromOffset(x, 38), UDim2.fromOffset(w, 26), PILL_BG)
				pill.Name = "Scenario_" .. info.Id .. "_" .. info.Variant
				pill.Font = Enum.Font.SourceSansBold
				pill.TextSize = 13
				pill.TextColor3 = Theme.Colors.TextMain
				pill.Text = label
				pills[info.Variant] = pill
				pill.MouseButton1Click:Connect(function()
					action:FireServer("Pick", info.Id, info.Variant)
				end)
				x += w + 8
			end
		else
			local single = text(b, group.Variants[1].Desc, 13, Theme.Colors.TextMuted, UDim2.fromOffset(22, 40), UDim2.fromOffset(500, 22))
			single.TextWrapped = false
			single.TextTruncate = Enum.TextTruncate.AtEnd
		end

		table.insert(cards, { Group = group, Button = b, Stroke = stroke, Badge = badge, Pills = pills })
		b.MouseButton1Click:Connect(function()
			local pickedId = simState:GetAttribute("PickedId")
			local pickedVar = simState:GetAttribute("PickedVariant")
			local target = group.Variants[1]
			if pickedId == group.Id then
				for _, info in ipairs(group.Variants) do
					if info.Variant == pickedVar then
						target = info
						break
					end
				end
			end
			action:FireServer("Pick", target.Id, target.Variant)
		end)
	end

	-- Oddělovač a spodní lišta
	local divider = Instance.new("Frame")
	divider.Position = UDim2.fromOffset(27, 518)
	divider.Size = UDim2.fromOffset(WIDTH - 54, 1)
	divider.BackgroundColor3 = CARD_BORDER
	divider.BorderSizePixel = 0
	divider.Parent = panel

	local hint = text(panel, "", 14, Theme.Colors.TextMuted, UDim2.fromOffset(27, 526), UDim2.fromOffset(620, 48))
	local backBtn = button(panel, UDim2.fromOffset(668, 528), UDim2.fromOffset(174, 46), Theme.Colors.BgButton)
	backBtn.Name = "Back"
	backBtn.Font = Enum.Font.SourceSansBold
	backBtn.TextSize = 16
	backBtn.TextColor3 = Theme.Colors.TextMain
	local startBtn = button(panel, UDim2.fromOffset(854, 528), UDim2.fromOffset(259, 46), Theme.Colors.AccentRed)
	startBtn.Name = "Start"
	startBtn.Font = Enum.Font.SourceSansBold
	startBtn.TextSize = 19
	startBtn.TextColor3 = Theme.Colors.TextMain

	refresh = function()
		if not gui.Enabled then
			return
		end
		local running = simState:GetAttribute("Phase") == "Running"
		local mine = player:GetAttribute("Role")
		local commander = (roles:GetAttribute("VZ") or "") :: string
		local canCommand = commander == "" or commander == player.Name

		for _, roleId in ipairs(RoleCatalog.Order) do
			local slot = slots[roleId]
			local holder = (roles:GetAttribute(roleId) or "") :: string
			local isMe = holder == player.Name
			slot.Button.BackgroundColor3 = if isMe then Color3.fromRGB(32, 54, 42) else CARD_BG
			slot.Stroke.Thickness = if isMe then 2 else 1
			slot.Stroke.Color = if isMe then Theme.Colors.AccentGreen else CARD_BORDER
			slot.Button.AutoButtonColor = holder == "" or isMe
			slot.Name.Text = if holder == "" then "volné" elseif isMe then "VY" else displayName(holder)
			slot.Name.TextColor3 = if isMe then Theme.Colors.AccentGreen elseif holder == "" then Theme.Colors.TextMuted else Theme.Colors.TextMain
			slot.Name.Font = if isMe then Enum.Font.SourceSansBold else Enum.Font.SourceSans
		end
		local free = {}
		for _, p in ipairs(Players:GetPlayers()) do
			if not p:GetAttribute("Role") then
				table.insert(free, p.DisplayName)
			end
		end
		reserve.Text = if #free > 0 then "Bez funkce: " .. table.concat(free, ", ") else ""

		local pickedId = simState:GetAttribute("PickedId")
		local pickedVar = simState:GetAttribute("PickedVariant")

		for _, card in ipairs(cards) do
			local groupPicked = card.Group.Id == pickedId
			card.Button.BackgroundColor3 = if groupPicked then CARD_BG_SEL else CARD_BG
			card.Stroke.Thickness = if groupPicked then 2 else 1
			card.Stroke.Color = if groupPicked then Theme.Colors.AccentGreen else CARD_BORDER
			card.Badge.Visible = groupPicked
			card.Button.AutoButtonColor = canCommand
			for variantId, pill in pairs(card.Pills) do
				local sel = groupPicked and variantId == pickedVar
				pill.BackgroundColor3 = if sel then Theme.Colors.AccentGreen else PILL_BG
				pill.TextColor3 = if sel then Color3.new(1, 1, 1) else Theme.Colors.TextMuted
				pill.AutoButtonColor = canCommand
			end
		end

		startBtn.Active = canCommand
		startBtn.AutoButtonColor = canCommand
		startBtn.BackgroundColor3 = if canCommand then Theme.Colors.AccentRed else Theme.Colors.BgButton
		startBtn.Text = if not canCommand then "ČEKÁ SE NA VELITELE" elseif running then "SPUSTIT ZNOVU" else "ZAHÁJIT ZÁSAH"
		backBtn.Visible = running
		backBtn.Text = if mine then "Zpět do zásahu" else "Připojit se"
		hint.Text = if not canCommand
			then string.format("Scénář volí a zásah zahajuje velitel: %s. Klikněte na svou funkci v družstvu.", displayName(commander))
			elseif running then "Zásah běží. Spuštěním znovu se scéna obnoví a celé družstvo nastoupí od začátku."
			else "Klikněte na svou funkci. Kdo si žádnou nevybere, dostane při zahájení první volnou."
	end

	startBtn.MouseButton1Click:Connect(function()
		action:FireServer("Start")
	end)
	backBtn.MouseButton1Click:Connect(function()
		action:FireServer("Join")
		StartMenuController.Close()
	end)

	roles.AttributeChanged:Connect(refresh)
	simState.AttributeChanged:Connect(function(name)
		if name == "RunId" then
			StartMenuController.Close()
		elseif name == "Phase" and simState:GetAttribute("Phase") == "Lobby" then
			StartMenuController.Open()
		else
			refresh()
		end
	end)
	local function watch(p: Player)
		p:GetAttributeChangedSignal("Role"):Connect(refresh)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		watch(p)
	end
	Players.PlayerAdded:Connect(function(p)
		watch(p)
		refresh()
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh)
	end)

	StartMenuController.Open()
end

return StartMenuController
