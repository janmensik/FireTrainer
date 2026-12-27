--!strict
-- Spadlý vodič pod napětím: vzdálenost k němu a krátké kroky (klávesa C) proti krokovému napětí (BŘ ML N.14)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local TrafoLine = require(Shared:WaitForChild("TrafoLine"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local TrafoController = {}

local SHOW_DIST = 45.0 -- m od vodiče, odkud se ukazuje vzdálenost
local TEXT_SEC = 0.1

local player = Players.LocalPlayer
local short = false
local normalSpeed = 16.0

local function humanoid(): Humanoid?
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

-- Krátké kroky zapnout nebo vypnout; platí jen ve scénáři se spadlým vedením
function TrafoController.SetShortSteps(on: boolean)
	local hum = humanoid()
	if on == short or not hum then
		return
	end
	if on then
		normalSpeed = hum.WalkSpeed
		hum.WalkSpeed = Config.Trafo.SHORT_STEP_SPEED
	else
		hum.WalkSpeed = normalSpeed
	end
	short = on
end

function TrafoController.Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "TrafoGui"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local label = Instance.new("TextLabel")
	label.Name = "Vodic"
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -112)
	label.Size = UDim2.fromOffset(560, 32)
	label.BackgroundColor3 = Theme.Colors.BgDark
	label.BackgroundTransparency = 0.15
	label.Font = Enum.Font.SourceSansBold
	label.TextSize = 17
	label.TextColor3 = Theme.Colors.TextMain
	label.Parent = gui
	Theme.Corner(label, 6)

	player.CharacterAdded:Connect(function()
		short = false -- nová postava má běžnou rychlost
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		local hum = humanoid()
		if not processed and input.KeyCode == Enum.KeyCode.C and gui.Enabled and hum and not hum.SeatPart then
			TrafoController.SetShortSteps(not short)
		end
	end)

	local nextText = 0.0
	RunService.Heartbeat:Connect(function()
		if os.clock() < nextText then
			return
		end
		nextText = os.clock() + TEXT_SEC
		local model = TrafoLine.Scenario()
		local hum = humanoid()
		local root = player.Character and player.Character.PrimaryPart
		if not model or not hum or not root or hum.Health <= 0 or hum.SeatPart or model:GetAttribute("PowerOn") ~= true then
			gui.Enabled = false
			TrafoController.SetShortSteps(false)
			return
		end
		local cfg = Config.Trafo
		local dist = TrafoLine.Distance(model, root.Position) / Config.STUDS_PER_METER
		gui.Enabled = dist < SHOW_DIST
		if not gui.Enabled then
			TrafoController.SetShortSteps(false)
			return
		end
		local steps = if short then "C: běžná chůze" else "C: krátké kroky"
		if dist < cfg.STEP_RADIUS then
			label.Text = string.format("Vodič pod napětím %.0f m: krokové napětí, ven krátkými kroky  |  %s", dist, steps)
			label.BackgroundColor3 = Theme.Colors.AccentRed:Lerp(Color3.new(), 0.35)
		elseif dist < cfg.ZONE_RADIUS then
			label.Text = string.format("Vodič pod napětím %.0f m: zákaz vstupu do 30 m  |  %s", dist, steps)
			label.BackgroundColor3 = Theme.Colors.AccentAmber:Lerp(Color3.new(), 0.5)
		else
			label.Text = string.format("Vodič pod napětím: %.0f m", dist)
			label.BackgroundColor3 = Theme.Colors.BgDark
		end
	end)
end

return TrafoController
