--!strict
-- Zobrazování instruktorských toastů podle BŘ a Deníku zásahu (klávesa Tab)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local ToastController = {}

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
local toastStack: Frame
local logModal: Frame

local function showToast(mlCode: string, message: string, severity: string)
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, 68)
	card.BackgroundColor3 = Theme.Colors.BgDark
	card.BackgroundTransparency = 0.08
	Theme.Corner(card, 8)
	local borderCol = if severity == "Danger"
		then Theme.Colors.AccentRed
		elseif severity == "Warning" then Theme.Colors.AccentAmber
		else Theme.Colors.AccentBlue
	Theme.Stroke(card, borderCol, 2)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -16, 0, 20)
	title.Position = UDim2.new(0, 8, 0, 4)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.SourceSansBold
	title.TextSize = 14
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = borderCol
	title.Text = string.format("[%s]", mlCode)
	title.Parent = card

	local body = Instance.new("TextLabel")
	body.Size = UDim2.new(1, -16, 0, 40)
	body.Position = UDim2.new(0, 8, 0, 24)
	body.BackgroundTransparency = 1
	body.Font = Enum.Font.SourceSans
	body.TextSize = 14
	body.TextWrapped = true
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.TextColor3 = Theme.Colors.TextMain
	body.Text = message
	body.Parent = card

	card.Parent = toastStack
	task.delay(6.5, function()
		if card and card.Parent then
			card:Destroy()
		end
	end)
end

local function refreshLogModal()
	local scroll = logModal:FindFirstChild("Scroll") :: ScrollingFrame?
	if not scroll then
		return
	end
	for _, c in ipairs(scroll:GetChildren()) do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	local logFolder = ReplicatedStorage:FindFirstChild("IncidentLog")
	if not logFolder then
		return
	end
	local items = logFolder:GetChildren()
	table.sort(items, function(a, b)
		return a.Name < b.Name
	end)
	for i, item in ipairs(items) do
		if item:IsA("StringValue") then
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, -10, 0, 24)
			lbl.LayoutOrder = i
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.SourceSans
			lbl.TextSize = 14
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextWrapped = true
			local sev = item:GetAttribute("Severity")
			lbl.TextColor3 = if sev == "Danger"
				then Theme.Colors.AccentRed
				elseif sev == "Warning" then Theme.Colors.AccentAmber
				else Theme.Colors.TextMain
			lbl.Text = "• " .. item.Value
			lbl.Parent = scroll
		end
	end
end

function ToastController.Init()
	-- Klávesu Tab jinak zabere seznam hráčů Robloxu a Deník zásahu se neotevře
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)

	local gui = Instance.new("ScreenGui")
	gui.Name = "InstructorToastGui"
	gui.ResetOnSpawn = false
	gui.Parent = playerGui

	toastStack = Instance.new("Frame")
	toastStack.Size = UDim2.new(0, 360, 0, 380)
	toastStack.Position = UDim2.new(1, -376, 0, 16)
	toastStack.BackgroundTransparency = 1
	toastStack.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.Parent = toastStack

	-- Modální okno Deníku zásahu (Tab)
	logModal = Instance.new("Frame")
	logModal.Size = UDim2.new(0, 540, 0, 380)
	logModal.Position = UDim2.new(0.5, -270, 0.5, -190)
	logModal.BackgroundColor3 = Theme.Colors.BgDark
	logModal.Visible = false
	logModal.Parent = gui
	Theme.Corner(logModal, 10)
	Theme.Stroke(logModal, Theme.Colors.AccentBlue, 2)

	local header = Instance.new("TextLabel")
	header.Size = UDim2.new(1, 0, 0, 36)
	header.BackgroundColor3 = Theme.Colors.BgPanel
	header.Font = Enum.Font.SourceSansBold
	header.TextSize = 17
	header.TextColor3 = Theme.Colors.TextMain
	header.Text = "DENÍK ZÁSAHU (Tab – zavřít)"
	header.Parent = logModal
	Theme.Corner(header, 10)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Scroll"
	scroll.Size = UDim2.new(1, -20, 1, -50)
	scroll.Position = UDim2.new(0, 10, 0, 42)
	scroll.BackgroundTransparency = 1
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.Parent = logModal

	local sLayout = Instance.new("UIListLayout")
	sLayout.Padding = UDim.new(0, 4)
	sLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sLayout.Parent = scroll

	Remotes.Get("InstructorToast").OnClientEvent:Connect(function(_, mlCode, msg, sev)
		showToast(mlCode, msg, sev)
		if logModal.Visible then
			refreshLogModal()
		end
	end)

	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then
			return
		end
		if input.KeyCode == Enum.KeyCode.Tab then
			logModal.Visible = not logModal.Visible
			if logModal.Visible then
				refreshLogModal()
			end
		end
	end)
end

return ToastController
