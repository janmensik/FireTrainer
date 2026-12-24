--!strict
-- Hlavní lišta pro výběr role 1+5, přepnutí scénáře a vstup do taktického ustavení CAS

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RoleCatalog = require(Shared:WaitForChild("RoleCatalog"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local StagingController = require(script.Parent:WaitForChild("StagingController"))

local RoleMenuController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

function RoleMenuController.Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "MainMenuGui"
	gui.ResetOnSpawn = false
	gui.Parent = playerGui

	local topBar = Instance.new("Frame")
	topBar.Size = UDim2.new(0, 560, 0, 40)
	topBar.Position = UDim2.new(0, 14, 0, 14)
	topBar.BackgroundColor3 = Theme.Colors.BgDark
	topBar.BackgroundTransparency = 0.12
	topBar.Parent = gui
	Theme.Corner(topBar, 8)
	Theme.Stroke(topBar)

	local roleBtn = Instance.new("TextButton")
	roleBtn.Size = UDim2.new(0, 165, 0, 30)
	roleBtn.Position = UDim2.new(0, 6, 0, 5)
	roleBtn.BackgroundColor3 = Theme.Colors.BgButton
	roleBtn.Font = Enum.Font.SourceSansBold
	roleBtn.TextSize = 14
	roleBtn.TextColor3 = Theme.Colors.TextMain
	roleBtn.Text = "Role: --"
	roleBtn.Parent = topBar
	Theme.Corner(roleBtn, 6)

	local scenBtn = Instance.new("TextButton")
	scenBtn.Size = UDim2.new(0, 185, 0, 30)
	scenBtn.Position = UDim2.new(0, 177, 0, 5)
	scenBtn.BackgroundColor3 = Theme.Colors.BgButton
	scenBtn.Font = Enum.Font.SourceSansBold
	scenBtn.TextSize = 14
	scenBtn.TextColor3 = Theme.Colors.TextMain
	scenBtn.Text = "Požár auta: Benzín"
	scenBtn.Parent = topBar
	Theme.Corner(scenBtn, 6)

	local stageBtn = Instance.new("TextButton")
	stageBtn.Size = UDim2.new(0, 185, 0, 30)
	stageBtn.Position = UDim2.new(0, 368, 0, 5)
	stageBtn.BackgroundColor3 = Theme.Colors.AccentAmber
	stageBtn.Font = Enum.Font.SourceSansBold
	stageBtn.TextSize = 14
	stageBtn.TextColor3 = Theme.Colors.BgDark
	stageBtn.Text = "Takticky ustavit CAS"
	stageBtn.Parent = topBar
	Theme.Corner(stageBtn, 6)

	-- Rozbalovací panel rolí 1+5
	local roleMenu = Instance.new("Frame")
	roleMenu.Size = UDim2.new(0, 260, 0, 250)
	roleMenu.Position = UDim2.new(0, 14, 0, 60)
	roleMenu.BackgroundColor3 = Theme.Colors.BgDark
	roleMenu.Visible = false
	roleMenu.Parent = gui
	Theme.Corner(roleMenu, 8)
	Theme.Stroke(roleMenu)

	local rLayout = Instance.new("UIListLayout")
	rLayout.Padding = UDim.new(0, 4)
	rLayout.Parent = roleMenu

	for _, roleId in ipairs(RoleCatalog.Order) do
		local info = RoleCatalog.Roles[roleId]
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -12, 0, 36)
		b.BackgroundColor3 = Theme.Colors.BgPanel
		b.Font = Enum.Font.SourceSansBold
		b.TextSize = 14
		b.TextColor3 = info.Color
		b.Text = info.Title
		b.Parent = roleMenu
		Theme.Corner(b, 6)
		b.MouseButton1Click:Connect(function()
			Remotes.Get("SelectRole"):FireServer(roleId)
			roleMenu.Visible = false
		end)
	end

	-- Rozbalovací panel scénářů
	local scenMenu = Instance.new("Frame")
	scenMenu.Size = UDim2.new(0, 240, 0, 175)
	scenMenu.Position = UDim2.new(0, 190, 0, 60)
	scenMenu.BackgroundColor3 = Theme.Colors.BgDark
	scenMenu.Visible = false
	scenMenu.Parent = gui
	Theme.Corner(scenMenu, 8)
	Theme.Stroke(scenMenu)

	local sLayout = Instance.new("UIListLayout")
	sLayout.Padding = UDim.new(0, 4)
	sLayout.Parent = scenMenu

	local scenarios = {
		{ Label = "Požár auta: Benzín", Id = "Car", Var = "ICE" },
		{ Label = "Požár auta: LPG", Id = "Car", Var = "LPG" },
		{ Label = "Požár auta: Elektromobil", Id = "Car", Var = "EV" },
		{ Label = "Požár v garáži (IDP + PPV)", Id = "Garage", Var = "Standard" },
	}
	for _, sc in ipairs(scenarios) do
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -12, 0, 38)
		b.BackgroundColor3 = Theme.Colors.BgPanel
		b.Font = Enum.Font.SourceSansBold
		b.TextSize = 14
		b.TextColor3 = Theme.Colors.TextMain
		b.Text = sc.Label
		b.Parent = scenMenu
		Theme.Corner(b, 6)
		b.MouseButton1Click:Connect(function()
			Remotes.Get("SelectScenario"):FireServer(sc.Id, sc.Var)
			scenMenu.Visible = false
		end)
	end

	-- Popisek podle skutečně běžícího scénáře, i když ho přepnul jiný hráč
	task.spawn(function()
		local simState = ReplicatedStorage:WaitForChild("SimulationState")
		local function updateLabel()
			for _, sc in ipairs(scenarios) do
				if sc.Id == simState:GetAttribute("ScenarioId") and sc.Var == simState:GetAttribute("Variant") then
					scenBtn.Text = sc.Label
				end
			end
		end
		simState.AttributeChanged:Connect(updateLabel)
		updateLabel()
	end)

	roleBtn.MouseButton1Click:Connect(function()
		roleMenu.Visible = not roleMenu.Visible
		scenMenu.Visible = false
	end)

	scenBtn.MouseButton1Click:Connect(function()
		scenMenu.Visible = not scenMenu.Visible
		roleMenu.Visible = false
	end)

	stageBtn.MouseButton1Click:Connect(function()
		roleMenu.Visible = false
		scenMenu.Visible = false
		StagingController.EnterStagingMode()
	end)

	local function updateRoleLabel()
		local r = player:GetAttribute("Role")
		if typeof(r) == "string" and RoleCatalog.Roles[r :: any] then
			roleBtn.Text = "Role: " .. RoleCatalog.Roles[r :: any].Title
		end
	end
	player:GetAttributeChangedSignal("Role"):Connect(updateRoleLabel)
	updateRoleLabel()
end

return RoleMenuController
