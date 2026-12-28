--!strict
-- Úvodní menu: vlevo družstvo 1+5, vpravo volba scénáře, dole společné zahájení zásahu.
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

local WIDTH, HEIGHT = 980, 600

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
	-- Velikost okna kamera zjistí až po spuštění, někdy později než gui
	local cam = Workspace.CurrentCamera
	if cam then
		cam:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end

	text(panel, "FIRETRAINER", 30, Theme.Colors.TextMain, UDim2.fromOffset(24, 14), UDim2.fromOffset(400, 34), true)
	text(panel, "Výcvik hasičského družstva 1+5", 16, Theme.Colors.TextMuted, UDim2.fromOffset(24, 46), UDim2.fromOffset(400, 20))

	-- Družstvo
	text(panel, "1. Sestavte družstvo", 18, Theme.Colors.AccentAmber, UDim2.fromOffset(24, 80), UDim2.fromOffset(440, 22), true)
	local slots: { [string]: { Button: TextButton, Name: TextLabel, Stroke: UIStroke } } = {}
	for i, roleId in ipairs(RoleCatalog.Order) do
		local info = RoleCatalog.Roles[roleId]
		local b = button(panel, UDim2.fromOffset(24, 108 + (i - 1) * 62), UDim2.fromOffset(450, 56), Theme.Colors.BgPanel)
		b.Name = "Role_" .. roleId
		local strip = Instance.new("Frame")
		strip.Size = UDim2.new(0, 5, 1, -12)
		strip.Position = UDim2.fromOffset(6, 6)
		strip.BackgroundColor3 = info.Color
		strip.BorderSizePixel = 0
		strip.Parent = b
		text(b, info.Title, 16, Theme.Colors.TextMain, UDim2.fromOffset(20, 5), UDim2.fromOffset(270, 20), true)
		text(b, info.ShortDesc, 13, Theme.Colors.TextMuted, UDim2.fromOffset(20, 24), UDim2.fromOffset(280, 30))
		local name = text(b, "", 15, Theme.Colors.TextMain, UDim2.fromOffset(305, 0), UDim2.new(0, 135, 1, 0), true)
		name.TextXAlignment = Enum.TextXAlignment.Right
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Thickness = 2
		stroke.Color = info.Color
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
	local reserve = text(panel, "", 14, Theme.Colors.TextMuted, UDim2.fromOffset(24, 484), UDim2.fromOffset(450, 34))

	-- Scénáře (seskupené karty s přepínadlem variant)
	text(panel, "2. Zvolte scénář", 18, Theme.Colors.AccentAmber, UDim2.fromOffset(506, 80), UDim2.fromOffset(440, 22), true)
	type CardEntry = {
		Group: ScenarioCatalog.ScenarioGroup,
		Button: TextButton,
		Stroke: UIStroke,
		Mark: TextLabel,
		Desc: TextLabel,
		Pills: { [string]: { Button: TextButton, Stroke: UIStroke } },
	}
	local cards: { CardEntry } = {}
	local groups = ScenarioCatalog.Groups()
	local pitch = 82
	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "ScenarioList"
	scroller.Position = UDim2.fromOffset(506, 108)
	scroller.Size = UDim2.fromOffset(456, 412)
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.CanvasSize = UDim2.new(0, 0, 0, #groups * pitch)
	scroller.ScrollBarThickness = 6
	scroller.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroller.ScrollingDirection = Enum.ScrollingDirection.Y
	scroller.Parent = panel
	for i, group in ipairs(groups) do
		local hasVariants = #group.Variants > 1
		local b = button(scroller, UDim2.fromOffset(0, (i - 1) * pitch), UDim2.fromOffset(444, pitch - 8), Theme.Colors.BgPanel)
		if not hasVariants then
			local single = group.Variants[1]
			b.Name = "Scenario_" .. single.Id .. "_" .. single.Variant
		else
			b.Name = "Group_" .. group.Id
		end
		local strip = Instance.new("Frame")
		strip.Size = UDim2.new(0, 5, 1, -12)
		strip.Position = UDim2.fromOffset(6, 6)
		strip.BackgroundColor3 = group.Color
		strip.BorderSizePixel = 0
		strip.Parent = b
		text(b, group.Title, 17, Theme.Colors.TextMain, UDim2.fromOffset(20, 4), UDim2.fromOffset(330, 22), true)
		local desc = text(b, group.Variants[1].Desc, 13, Theme.Colors.TextMuted, UDim2.fromOffset(20, 24), UDim2.fromOffset(365, if hasVariants then 20 else 36))
		local mark = text(b, "VYBRÁNO", 12, Theme.Colors.AccentGreen, UDim2.fromOffset(370, 4), UDim2.fromOffset(70, 18), true)
		mark.TextXAlignment = Enum.TextXAlignment.Right
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Thickness = 2
		stroke.Color = Theme.Colors.AccentGreen
		stroke.Parent = b

		local pills: { [string]: { Button: TextButton, Stroke: UIStroke } } = {}
		if hasVariants then
			local x = 20
			for _, info in ipairs(group.Variants) do
				local label = info.VariantLabel or info.Variant
				local w = math.max(76, #label * 9 + 22)
				local pill = button(b, UDim2.fromOffset(x, pitch - 34), UDim2.fromOffset(w, 22), Theme.Colors.BgButton)
				pill.Name = "Scenario_" .. info.Id .. "_" .. info.Variant
				pill.Font = Enum.Font.SourceSansBold
				pill.TextSize = 13
				pill.TextColor3 = Theme.Colors.TextMain
				pill.Text = label
				local pStroke = Instance.new("UIStroke")
				pStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
				pStroke.Thickness = 1.5
				pStroke.Color = Theme.Colors.AccentGreen
				pStroke.Enabled = false
				pStroke.Parent = pill
				pills[info.Variant] = { Button = pill, Stroke = pStroke }
				pill.MouseButton1Click:Connect(function()
					action:FireServer("Pick", info.Id, info.Variant)
				end)
				x += w + 8
			end
		end

		table.insert(cards, { Group = group, Button = b, Stroke = stroke, Mark = mark, Desc = desc, Pills = pills })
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

	-- Zahájení
	local hint = text(panel, "", 15, Theme.Colors.TextMuted, UDim2.fromOffset(24, 528), UDim2.fromOffset(450, 52))
	local backBtn = button(panel, UDim2.fromOffset(506, 530), UDim2.fromOffset(170, 48), Theme.Colors.BgButton)
	backBtn.Name = "Back"
	backBtn.Font = Enum.Font.SourceSansBold
	backBtn.TextSize = 16
	backBtn.TextColor3 = Theme.Colors.TextMain
	local startBtn = button(panel, UDim2.fromOffset(690, 530), UDim2.fromOffset(266, 48), Theme.Colors.AccentRed)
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
			slot.Stroke.Enabled = holder == player.Name
			slot.Button.AutoButtonColor = holder == "" or holder == player.Name
			slot.Name.Text = if holder == "" then "volné" elseif holder == player.Name then "VY" else displayName(holder)
			slot.Name.TextColor3 = if holder == "" then Theme.Colors.TextMuted else Theme.Colors.TextMain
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
			card.Stroke.Enabled = groupPicked
			card.Mark.Visible = groupPicked
			card.Button.AutoButtonColor = canCommand
			local activeInfo = card.Group.Variants[1]
			if groupPicked then
				for _, info in ipairs(card.Group.Variants) do
					if info.Variant == pickedVar then
						activeInfo = info
						break
					end
				end
			end
			card.Desc.Text = activeInfo.Desc
			for variantId, pill in pairs(card.Pills) do
				local sel = groupPicked and variantId == pickedVar
				pill.Stroke.Enabled = sel
				pill.Button.BackgroundColor3 = if sel then Color3.fromRGB(36, 98, 56) else Theme.Colors.BgButton
				pill.Button.AutoButtonColor = canCommand
			end
		end

		startBtn.Active = canCommand
		startBtn.AutoButtonColor = canCommand
		startBtn.BackgroundColor3 = if canCommand then Theme.Colors.AccentRed else Theme.Colors.BgButton
		startBtn.Text = if not canCommand then "ČEKÁ SE NA VELITELE" elseif running then "SPUSTIT ZNOVU" else "ZAHÁJIT ZÁSAH"
		backBtn.Visible = running
		backBtn.Text = if mine then "Zpět do zásahu" else "Připojit se"
		hint.Text = if not canCommand
			then string.format("Scénář volí a zásah zahajuje velitel: %s. Klikněte na funkci, kterou chcete v družstvu mít.", displayName(commander))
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
