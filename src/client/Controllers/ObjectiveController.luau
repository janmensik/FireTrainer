--!strict
-- Přehled kroků zásahu u scénářů, které je mají (rodinný dům, únik látky). U domu má záchrana osoby přednost před hašením (BŘ ML O.7).
-- Kroky lze plnit v libovolném pořadí, chybný postup hlásí HouseService a FireService.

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

local HOUSE_STEPS: { Step } = {
	{ Attribute = "SurveyDone", Text = function(house)
		return string.format("1. Obhlídka domu: %d ze 4 stran", num(house, "SurveySeen"))
	end },
	{ Attribute = "EnergyDone", Text = function(house)
		local power = if house:GetAttribute("PowerOn") == true then "zapnutá" else "vypnutá"
		local gas = if house:GetAttribute("GasOn") == true then "otevřený" else "zavřený"
		return string.format("2. Elektřina %s, plyn %s", power, gas)
	end },
	{ Attribute = "LadderDone", Text = function()
		return "3. Žebříkem k oknu v patře"
	end },
	{ Attribute = "EntryDone", Text = function()
		return "4. Vstup do domu s maskou IDP"
	end },
	{ Attribute = "RescueDone", Text = function(house)
		return if house:GetAttribute("VictimOut") == true then "5. Záchrana: předat osobu záchrance" else "5. Záchrana osoby z patra"
	end },
	{ Attribute = "FiresDone", Text = function(house)
		return string.format("6. Hašení: zbývá ohnisek %d", num(house, "FiresLeft"))
	end },
}

local INCIDENT_STEPS: { Step } = {
	{ Attribute = "DistanceDone", Text = function(site)
		return string.format("1. CAS aspoň 100 m daleko: %d m", num(site, "CasDistance"))
	end },
	{ Attribute = "UpwindDone", Text = function()
		return "2. CAS na návětrné straně"
	end },
	{ Attribute = "RearDone", Text = function()
		return "3. CAS zádí k místu úniku"
	end },
	{ Attribute = "RoadDone", Text = function(site)
		return string.format("4. Silnice uzavřená před zónou: %d ze 2", num(site, "RoadClosed"))
	end },
	{ Attribute = "ZoneDone", Text = function(site)
		return string.format("5. Zóna 15 m vytyčená páskou: %d %%", num(site, "ZonePercent"))
	end },
	{ Attribute = "RescueDone", Text = function()
		return "6. Řidič vynesený mimo zónu"
	end },
	{ Attribute = "DriverDone", Text = function()
		return "7. Řidič předaný záchrance"
	end },
	{ Attribute = "AroundDone", Text = function(site)
		return string.format("8. Dům, vpusť, akumulátor: %d ze 3", num(site, "AroundCount"))
	end },
	{ Attribute = "WindDone", Text = function()
		return "9. Změna větru zkontrolovaná"
	end },
	{ Attribute = "DeconDone", Text = function(site)
		if site:GetAttribute("DeconBuilt") ~= true then
			return "10. Dekontaminační stanoviště na hranici zóny"
		end
		return string.format("10. Dekontaminace: zbývá opláchnout %d", num(site, "DeconLeft"))
	end },
	{ Attribute = "AllDone", Text = function(site)
		return if site:GetAttribute("UnitHere") == true then "11. Předat místo předurčené jednotce" else "11. Předání: jednotka je na cestě"
	end },
}

type Panel = { Model: string, Title: string, Done: string, Steps: { Step } }

local PANELS: { Panel } = {
	{ Model = "ScenarioHouse", Title = "POŽÁR RODINNÉHO DOMU", Done = "ZÁSAH SPLNĚN", Steps = HOUSE_STEPS },
	{ Model = "ScenarioIncident", Title = "ÚNIK NEBEZPEČNÉ LÁTKY", Done = "MÍSTO ZÁSAHU PŘEDÁNO", Steps = INCIDENT_STEPS },
}

local MAX_ROWS = math.max(#HOUSE_STEPS, #INCIDENT_STEPS)

function ObjectiveController.Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ObjectiveGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -1
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.Size = UDim2.fromOffset(270, 34 + MAX_ROWS * ROW + 6)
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
	local rows: { TextLabel } = {}
	for i = 1, MAX_ROWS do
		rows[i] = line(32 + (i - 1) * ROW, 14)
	end

	task.spawn(function()
		while true do
			local active = Workspace:FindFirstChild("ActiveScenario")
			local shown = false
			for _, info in ipairs(PANELS) do
				local model = active and active:FindFirstChild(info.Model)
				if model then
					shown = true
					panel.Size = UDim2.fromOffset(270, 34 + #info.Steps * ROW + 6)
					title.Text = if model:GetAttribute("AllDone") == true then info.Done else info.Title
					for i, row in ipairs(rows) do
						local step = info.Steps[i]
						row.Visible = step ~= nil
						if step then
							local done = model:GetAttribute(step.Attribute) == true
							row.Text = (if done then "✓  " else "○  ") .. step.Text(model)
							row.TextColor3 = if done then Theme.Colors.AccentGreen else Theme.Colors.TextMain
						end
					end
					break
				end
			end
			panel.Visible = shown
			task.wait(0.3)
		end
	end)
end

return ObjectiveController
