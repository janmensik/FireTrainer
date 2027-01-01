--!strict
-- Ruční detektor plynů (% DMV / LEL): živé zobrazení koncentrace vlevo dole

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local GasDetectorController = {}

local player = Players.LocalPlayer

function GasDetectorController.Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "GasDetectorGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local frame = Instance.new("Frame")
	frame.Position = UDim2.new(0, 18, 1, -138)
	frame.Size = UDim2.fromOffset(220, 74)
	frame.BackgroundColor3 = Theme.Colors.BgDark
	frame.BackgroundTransparency = 0.08
	frame.Parent = gui
	Theme.Corner(frame, 8)
	Theme.Stroke(frame, Color3.fromRGB(235, 190, 25), 2)

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(10, 6)
	title.Size = UDim2.fromOffset(200, 18)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.SourceSansBold
	title.TextSize = 14
	title.TextColor3 = Theme.Colors.AccentAmber
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "DETEKTOR PLYNŮ (% DMV)"
	title.Parent = frame

	local value = Instance.new("TextLabel")
	value.Position = UDim2.fromOffset(10, 26)
	value.Size = UDim2.fromOffset(200, 40)
	value.BackgroundTransparency = 1
	value.Font = Enum.Font.SourceSansBold
	value.TextSize = 28
	value.TextColor3 = Theme.Colors.AccentGreen
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.Text = "0 % DMV"
	value.Parent = frame

	RunService.Heartbeat:Connect(function()
		local char = player.Character
		local equipped = char ~= nil and char:FindFirstChild("DetektorPlynu") ~= nil
		gui.Enabled = equipped
		if not equipped then
			return
		end
		local rawUnit = player:GetAttribute("GasUnit")
		local unit = if typeof(rawUnit) == "string" and rawUnit ~= "" then rawUnit else "% DMV"
		title.Text = "DETEKTOR PLYNŮ (" .. unit .. ")"
		local lel = player:GetAttribute("GasLel")
		local n = if typeof(lel) == "number" then math.clamp(math.round(lel), 0, 100) else 0
		local alarmAt, warnAt = 20, 10
		if unit == "ppm Cl2" then
			alarmAt, warnAt = 6, 1
		elseif unit == "ppm NH3" then
			alarmAt, warnAt = 50, 25
		end
		local dispUnit = if unit == "% DMV" then "%% DMV" else unit
		if n >= alarmAt then
			value.Text = string.format("%d %s  ALARM!", n, dispUnit)
			value.TextColor3 = Theme.Colors.AccentRed
		elseif n >= warnAt then
			value.Text = string.format("%d %s  POZOR", n, dispUnit)
			value.TextColor3 = Theme.Colors.AccentAmber
		else
			value.Text = string.format("%d %s", n, dispUnit)
			value.TextColor3 = Theme.Colors.AccentGreen
		end
	end)
end

return GasDetectorController
