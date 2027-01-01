--!strict
-- Roleta CAS s přehledem vybavení a odkládání nástroje na zem (G).
-- Každý kus má v roletě své místo; po vzatém kusu zůstane prázdné, dokud ho někdo nevrátí.

local Workspace = game:GetService("Workspace")
local StarterGui = game:GetService("StarterGui")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EquipmentCatalog = require(Shared:WaitForChild("EquipmentCatalog"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Parts = require(UI:WaitForChild("PanelParts"))
local HoseCarryController = require(script.Parent:WaitForChild("HoseCarryController"))

local EquipmentController = {}

local player = Players.LocalPlayer

local WIDTH = 640
local HEADER = 50
local PAD = 12
local TILE_H = 146
local CELL_W, CELL_H = 74, 64
local GAP = 8
local CLOSE_DISTANCE = 13 -- studs; server dovolí brát vybavení do 14

local ALU = Color3.fromRGB(184, 189, 196)
local HOLE = Color3.fromRGB(12, 13, 16)
local FULL = Color3.fromRGB(70, 76, 90)
local WHITE = Color3.new(1, 1, 1)

local TITLES: { [string]: string } = {
	Left = "CAS, LEVÁ STRANA: hadice, armatury, hasicí přístroje",
	Right = "CAS, PRAVÁ STRANA: technické vybavení",
	RoofBox = "CAS, STŘEŠNÍ BEDNA: sorbent, smeták, nosítka",
}

type Tile = {
	Item: EquipmentCatalog.Item,
	Cells: { { Frame: Frame, View: ViewportFrame, Empty: TextLabel } },
	State: TextLabel,
	Take: TextButton,
	Return: TextButton,
}

local gui: ScreenGui? = nil
local openShutter: BasePart? = nil
local tiles: { Tile } = {}
local carriedBefore = 0 -- kolik kusů měl hráč u sebe při poslední kontrole

local function stockOf(item: EquipmentCatalog.Item): number
	local stock = ReplicatedStorage:FindFirstChild("CasStock")
	return ((stock and stock:GetAttribute(item.Id)) or 0) :: number
end

local function carriedCount(id: string): number
	if id == "Nositka" then
		local mode = player.Character and player.Character:GetAttribute("CarryMode")
		return if mode == "StretcherSide" then 1 else 0
	end
	local n = 0
	for _, holder in ipairs({ (player.Character :: any) or false, (player:FindFirstChildOfClass("Backpack") :: any) or false }) do
		if holder then
			for _, child in ipairs((holder :: Instance):GetChildren()) do
				if child:IsA("Tool") and child.Name == id then
					n += 1
				end
			end
		end
	end
	return n
end

local function carriedTotal(): number
	local n = 0
	for _, item in ipairs(EquipmentCatalog.Items) do
		n += carriedCount(item.Id)
	end
	return n
end

local function send(action: string, id: string)
	Remotes.Get("CasLocker"):FireServer(action, id)
end

local function close()
	if gui then
		gui:Destroy()
	end
	gui = nil
	openShutter = nil
	table.clear(tiles)
end

-- Náhled skutečného modelu vybavení
local function modelView(parent: Instance, id: string): ViewportFrame
	local view = Instance.new("ViewportFrame")
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(170, 172, 178)
	view.LightColor = WHITE
	view.LightDirection = Vector3.new(-1, -1.4, -0.8)
	view.Parent = parent
	local models = ReplicatedStorage:FindFirstChild("EquipmentModels")
	local source = models and models:FindFirstChild(id)
	if source and source:IsA("Model") then
		local model = source:Clone()
		model.Parent = view
		local box, size = model:GetBoundingBox()
		local cam = Instance.new("Camera")
		cam.FieldOfView = 30
		local VIEW_DIRS: { [string]: Vector3 } = {
			Klin = Vector3.new(1.0, 0.5, -0.7),
			TesniciKlin = Vector3.new(0.95, 0.55, 0.8),
			Termokamera = Vector3.new(0.8, 0.35, 0.9),
			DetektorPlynu = Vector3.new(0.35, 0.2, 1.0),
			Dalekohled = Vector3.new(0.65, 0.4, -0.85),
			Sorbent = Vector3.new(0.45, 0.25, 1.0),
			Smetak = Vector3.new(0.5, 0.2, 1.0),
			Nositka = Vector3.new(0.9, 0.6, 0.7),
			Ucpavka = Vector3.new(0.6, 0.9, 0.7),
			Dekontaminace = Vector3.new(0.75, 0.45, 0.9),
			Kuzel = Vector3.new(0.8, 0.45, 0.8),
		}
		local dir = (VIEW_DIRS[id] or (if string.sub(id, 1, 6) == "Hadice" then Vector3.new(1, 0.3, -0.65) elseif string.sub(id, 1, 6) == "Hasici" then Vector3.new(1, 0.3, -0.5) else Vector3.new(0.85, 0.55, 0.75))).Unit
		cam.CFrame = CFrame.lookAt(box.Position + dir * (size.Magnitude * 1.75 + 0.4), box.Position)
		cam.Parent = view
		view.CurrentCamera = cam
	end
	return view
end

local function button(parent: Instance, name: string, text: string, color: Color3, x: number, w: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Position = UDim2.fromOffset(x, TILE_H - 36)
	b.Size = UDim2.fromOffset(w, 28)
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Font = Enum.Font.SourceSansBold
	b.TextSize = 15
	b.TextColor3 = WHITE
	b.Text = text
	b.Parent = parent
	Theme.Corner(b, 6)
	b.MouseButton1Click:Connect(onClick)
	return b
end

local function buildTile(parent: Instance, item: EquipmentCatalog.Item, x: number, y: number, w: number): Tile
	local frame = Parts.Frame(parent, x, y, w, TILE_H, Theme.Colors.BgPanel, 8)
	frame.Name = "Polozka_" .. item.Id
	Theme.Stroke(frame)
	local stateW = if item.Count then 38 else 68
	local titleW = w - 22 - stateW
	local title = Parts.Text(frame, 10 + titleW / 2, 16, titleW, 20, item.Title, if w < WIDTH / 2 then 14 else 15, Theme.Colors.TextMain)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.TextWrapped = false
	local state = Parts.Text(frame, w - 8 - stateW / 2, 16, stateW, 20, "", 14, Theme.Colors.TextMuted)
	state.TextXAlignment = Enum.TextXAlignment.Right

	local cells = {}
	local n = item.Count or 1
	for i = 1, n do
		local cell = Parts.Frame(frame, 10 + (i - 1) * (CELL_W + GAP), 34, CELL_W, CELL_H, FULL, 6)
		cell.Name = "Misto" .. i
		Theme.Stroke(cell, Color3.fromRGB(20, 21, 25), 2)
		local view = modelView(cell, item.Id)
		local empty = Parts.Text(cell, CELL_W / 2, CELL_H / 2, CELL_W - 6, 30, "prázdné", 13, Color3.fromRGB(96, 102, 116))
		-- Klik na kus ho vezme, klik na prázdné místo vrátí ten, který mám u sebe
		Parts.Hit(cell, "Klik", 0, 0, CELL_W, CELL_H, function()
			if view.Visible and carriedTotal() == 0 then
				send("Take", item.Id)
			elseif carriedCount(item.Id) > 0 then
				send("Return", item.Id)
			end
		end)
		table.insert(cells, { Frame = cell, View = view, Empty = empty })
	end
	return {
		Item = item,
		Cells = cells,
		State = state,
		Take = button(frame, "Vzit", "Vzít", Theme.Colors.AccentGreen, 10, 82, function()
			send("Take", item.Id)
		end),
		Return = button(frame, "Vratit", "Vrátit", Theme.Colors.AccentBlue, 98, 82, function()
			send("Return", item.Id)
		end),
	}
end

local function refresh()
	local total = carriedTotal() -- hasič nese jen jednu věc
	for _, t in ipairs(tiles) do
		local count = stockOf(t.Item)
		local endless = count == EquipmentCatalog.UNLIMITED
		local mine = carriedCount(t.Item.Id)
		for i, cell in ipairs(t.Cells) do
			local there = endless or i <= count
			cell.View.Visible = there
			cell.Empty.Visible = not there
			cell.Frame.BackgroundColor3 = if there then FULL else HOLE
		end
		t.State.Text = if endless then "neomezeně" else string.format("%d z %d", count, t.Item.Count or 0)
		t.State.TextColor3 = if count == 0 then Theme.Colors.AccentAmber else Theme.Colors.TextMuted
		local canTake = count ~= 0 and total == 0
		t.Take.Text = if mine > 0 then "Máte" elseif count == 0 then "Rozebráno" elseif total > 0 then "Plné ruce" else "Vzít"
		t.Take.Active = canTake
		t.Take.AutoButtonColor = canTake
		t.Take.BackgroundColor3 = if canTake then Theme.Colors.AccentGreen else Theme.Colors.BgButton
		t.Return.Visible = mine > 0
	end
end

local function open(shutter: BasePart)
	close()
	local side = shutter:GetAttribute("Side") :: string
	local active = Workspace:FindFirstChild("ActiveScenario")

	local sg = Instance.new("ScreenGui")
	sg.Name = "CasLockerGui"
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 5
	gui = sg
	openShutter = shutter

	local panel = Parts.Frame(sg, 0, 0, WIDTH, 100, Theme.Colors.BgDark, 10)
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.47)
	panel.Active = true
	Theme.Stroke(panel, ALU, 2)
	local title = Parts.Text(panel, 20 + 250, HEADER / 2, 500, 24, TITLES[side] or "CAS", 18, Theme.Colors.TextMain)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local x = Instance.new("TextButton")
	x.Name = "Zavrit"
	x.Position = UDim2.fromOffset(WIDTH - 98, 10)
	x.Size = UDim2.fromOffset(86, 30)
	x.BackgroundColor3 = Theme.Colors.AccentRed
	x.BorderSizePixel = 0
	x.Font = Enum.Font.SourceSansBold
	x.TextSize = 15
	x.TextColor3 = WHITE
	x.Text = "Zavřít (E)"
	x.Modal = true -- uvolní myš i při pohledu z první osoby
	x.Parent = panel
	Theme.Corner(x, 6)
	x.MouseButton1Click:Connect(close)

	local inside = Instance.new("Frame")
	inside.Name = "Skrin"
	inside.Position = UDim2.fromOffset(0, HEADER)
	inside.BackgroundTransparency = 1
	inside.ClipsDescendants = true
	inside.Parent = panel

	-- Dlaždice se skládají do řádků; druh se šesti kusy zabere celý řádek
	local inner = WIDTH - 2 * PAD
	local third = (inner - 2 * GAP) / 3
	local px, py = PAD, 0
	for _, item in ipairs(EquipmentCatalog.Items) do
		if item.Side ~= side or not EquipmentCatalog.IsAvailable(item, active) then
			continue
		end
		local w = if (item.Count or 1) > 2 then inner else third
		if px + w > WIDTH - PAD + 1 then
			px = PAD
			py += TILE_H + GAP
		end
		table.insert(tiles, buildTile(inside, item, px, py, w))
		px += w + GAP
	end
	local height = py + TILE_H + PAD
	inside.Size = UDim2.fromOffset(WIDTH, height)
	panel.Size = UDim2.fromOffset(WIDTH, HEADER + height)

	local scale = Instance.new("UIScale")
	local cam = Workspace.CurrentCamera
	local screen = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	scale.Scale = math.clamp(math.min((screen.Y - 130) / (HEADER + height), (screen.X - 30) / WIDTH), 0.4, 1.25)
	scale.Parent = panel

	-- Hliníková roleta se vyhrne a odkryje obsah
	local roll = Parts.Frame(inside, 0, 0, WIDTH, height, ALU)
	roll.Name = "Roleta"
	roll.ZIndex = 30
	roll.Active = true
	for i = 1, math.floor(height / 22) do
		Parts.Frame(roll, 0, i * 22, WIDTH, 2, Color3.fromRGB(118, 123, 131)).ZIndex = 31
	end
	Parts.Frame(roll, 0, height - 12, WIDTH, 12, Color3.fromRGB(20, 21, 24)).ZIndex = 32
	local tween = TweenService:Create(roll, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromOffset(0, -height) })
	tween.Completed:Once(function()
		roll:Destroy()
	end)

	refresh()
	carriedBefore = carriedTotal()
	sg.Parent = player:WaitForChild("PlayerGui")
	tween:Play()
end

local function buildHint(): TextLabel
	local sg = Instance.new("ScreenGui")
	sg.Name = "DropHintGui"
	sg.ResetOnSpawn = false
	sg.Parent = player:WaitForChild("PlayerGui")
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -72)
	label.Size = UDim2.fromOffset(300, 22)
	label.BackgroundColor3 = Theme.Colors.BgDark
	label.BackgroundTransparency = 0.3
	label.Font = Enum.Font.SourceSansSemibold
	label.TextSize = 14
	label.TextColor3 = Theme.Colors.TextMuted
	label.Text = "G odložit na zem"
	label.Visible = false
	label.Parent = sg
	Theme.Corner(label, 6)
	return label
end

-- Má hasič v ruce něco, co jde odložit? Proudnice na hadici se pokládá i s ní, tu řeší hadice
local function canDrop(): boolean
	if HoseCarryController.IsCarrying() then
		return false
	end
	local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
	if tool then
		return EquipmentCatalog.Find(tool.Name) ~= nil and not (tool.Name == "Proudnice" and tool:GetAttribute("AttachedSocketId") ~= "")
	end
	return false
end

function EquipmentController.Init()
	local hint = buildHint()
	-- Kus se drží v ruce, dokud ho hasič neodloží; lišta Robloxu by ho uměla schovat
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		local shutter = prompt.Parent
		if who ~= player or not shutter or not shutter:IsA("BasePart") or not CollectionService:HasTag(shutter, "CAS_Shutter") then
			return
		end
		if openShutter == shutter then
			close()
		else
			local side = shutter:GetAttribute("Side")
			local cas = Workspace:FindFirstChild("CAS")
			local root = player.Character and player.Character.PrimaryPart
			if side == "RoofBox" and cas and root and cas:GetPivot():PointToObjectSpace(root.Position).Y < 8.5 then
				return
			end
			open(shutter)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.G and canDrop() then
			Remotes.Get("DropTool"):FireServer()
		end
	end)

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.1 then
			return
		end
		accum = 0.0
		hint.Visible = gui == nil and canDrop()
		local held = player.Character and player.Character:FindFirstChildOfClass("Tool")
		local item = held and EquipmentCatalog.Find(held.Name)
		if item then
			hint.Text = item.Title .. "   |   G odložit na zem"
		end
		local shutter = openShutter
		if not shutter then
			return
		end
		local root = player.Character and player.Character.PrimaryPart
		if not root or player:GetAttribute("Down") == true or not shutter:IsDescendantOf(Workspace) or (root.Position - shutter.Position).Magnitude > CLOSE_DISTANCE then
			close()
			return
		end
		-- Vzatý kus už má hasič v ruce, přehled se sám zavře. Když ho server nevydá, zůstane otevřený
		local now = carriedTotal()
		if now > carriedBefore then
			close()
			return
		end
		carriedBefore = now
		refresh()
	end)
end

return EquipmentController
