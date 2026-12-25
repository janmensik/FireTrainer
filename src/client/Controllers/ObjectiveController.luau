--!strict
-- Přehled kroků zásahu u rodinného domu. Kroky lze plnit v libovolném pořadí.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local ObjectiveController = {}

local ROW = 24

type Step = { Attribute: string, Text: (Instance) -> string }

local function num(inst: Instance, name: string): number
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

local STEPS: { Step } = {
	{ Attribute = "LadderDone", Text = function()
		return "1. Žebříkem k oknu v patře"
	end },
	{ Attribute = "EnergyDone", Text = function(house)
		local power = if house:GetAttribute("PowerOn") == true then "zapnutá" else "vypnutá"
		local gas = if house:GetAttribute("GasOn") == true then "otevřený" else "zavřený"
		return string.format("2. Elektřina %s, plyn %s", power, gas)
	end },
	{ Attribute = "SurveyDone", Text = function(house)
		return string.format("3. Obhlídka domu: %d ze 4 stran", num(house, "SurveySeen"))
	end },
	{ Attribute = "EntryDone", Text = function()
		return "4. Vstup do domu s maskou IDP"
	end },
	{ Attribute = "FiresDone", Text = function(house)
		return string.format("5. Hašení: zbývá ohnisek %d", num(house, "FiresLeft"))
	end },
	{ Attribute = "RescueDone", Text = function()
		return "+  Záchrana osoby z patra"
	end },
}

function ObjectiveController.Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ObjectiveGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Size = UDim2.fromOffset(270, 34 + #STEPS * ROW + 6)
	panel.Position = UDim2.fromOffset(14, 162)
	panel.BackgroundColor3 = Theme.Colors.BgDark
	panel.BackgroundTransparency = 0.12
	panel.Visible = false
	panel.Parent = gui
	Theme.Corner(panel, 8)
	Theme.Stroke(panel)

	local function line(y: number, size: number): TextLabel
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.SourceSansBold
		l.TextSize = size
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextColor3 = Theme.Colors.TextMain
		l.Position = UDim2.fromOffset(10, y)
		l.Size = UDim2.new(1, -20, 0, ROW)
		l.Parent = panel
		return l
	end
	local title = line(6, 15)
	title.TextColor3 = Theme.Colors.AccentAmber
	local rows = {}
	for i in ipairs(STEPS) do
		rows[i] = line(32 + (i - 1) * ROW, 14)
	end

	task.spawn(function()
		while true do
			local active = Workspace:FindFirstChild("ActiveScenario")
			local house = active and active:FindFirstChild("ScenarioHouse")
			panel.Visible = house ~= nil
			if house then
				title.Text = if house:GetAttribute("AllDone") == true then "ZÁSAH SPLNĚN" else "POŽÁR RODINNÉHO DOMU"
				for i, step in ipairs(STEPS) do
					local done = house:GetAttribute(step.Attribute) == true
					rows[i].Text = (if done then "✓  " else "○  ") .. step.Text(house)
					rows[i].TextColor3 = if done then Theme.Colors.AccentGreen else Theme.Colors.TextMain
				end
			end
			task.wait(0.3)
		end
	end)
end

return ObjectiveController
