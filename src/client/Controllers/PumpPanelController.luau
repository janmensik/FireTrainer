--!strict
-- Ovládací panel čerpadla CAS (PTO, sání, plnění z hydrantu, výtlaky B1/B2, otáčky RPM a manometr)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local PumpPanelController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local gui: ScreenGui? = nil
local conn: RBXScriptConnection? = nil

local function sendControl(control: string, value: any)
	Remotes.Get("UpdatePumpControl"):FireServer(control, value)
end

local function closePanel()
	if conn then
		conn:Disconnect()
		conn = nil
	end
	if gui then
		gui:Destroy()
		gui = nil
	end
end

local function openPanel()
	closePanel()
	local branches = ReplicatedStorage:WaitForChild("WaterBranches")

	local sg = Instance.new("ScreenGui")
	sg.Name = "PumpPanelGui"
	sg.ResetOnSpawn = false
	sg.Parent = playerGui
	gui = sg

	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(0, 420, 0, 386)
	frame.Position = UDim2.new(0.5, -210, 0.5, -193)
	frame.BackgroundColor3 = Theme.Colors.BgDark
	frame.Parent = sg
	Theme.Corner(frame, 10)
	Theme.Stroke(frame, Theme.Colors.AccentAmber, 2)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 38)
	title.BackgroundColor3 = Theme.Colors.BgPanel
	title.Font = Enum.Font.SourceSansBold
	title.TextSize = 16
	title.TextColor3 = Theme.Colors.TextMain
	title.Text = "OVLÁDACÍ PANEL ČERPADLA CAS"
	title.Parent = frame
	Theme.Corner(title, 10)

	local tankLbl = Instance.new("TextLabel")
	tankLbl.Size = UDim2.new(1, -24, 0, 22)
	tankLbl.Position = UDim2.new(0, 12, 0, 46)
	tankLbl.BackgroundTransparency = 1
	tankLbl.Font = Enum.Font.SourceSansBold
	tankLbl.TextSize = 14
	tankLbl.TextXAlignment = Enum.TextXAlignment.Left
	tankLbl.TextColor3 = Theme.Colors.TextMain
	tankLbl.Parent = frame

	local barBg = Instance.new("Frame")
	barBg.Size = UDim2.new(1, -24, 0, 14)
	barBg.Position = UDim2.new(0, 12, 0, 70)
	barBg.BackgroundColor3 = Theme.Colors.BgPanel
	barBg.Parent = frame
	Theme.Corner(barBg, 4)

	local barFill = Instance.new("Frame")
	barFill.Size = UDim2.new(1, 0, 1, 0)
	barFill.BackgroundColor3 = Theme.Colors.AccentBlue
	barFill.Parent = barBg
	Theme.Corner(barFill, 4)

	local pressLbl = Instance.new("TextLabel")
	pressLbl.Size = UDim2.new(1, -24, 0, 28)
	pressLbl.Position = UDim2.new(0, 12, 0, 92)
	pressLbl.BackgroundTransparency = 1
	pressLbl.Font = Enum.Font.SourceSansBold
	pressLbl.TextSize = 16
	pressLbl.TextColor3 = Theme.Colors.AccentAmber
	pressLbl.Parent = frame

	local function makeBtn(text: string, pos: UDim2, size: UDim2): TextButton
		local b = Instance.new("TextButton")
		b.Position = pos
		b.Size = size
		b.BackgroundColor3 = Theme.Colors.BgButton
		b.Font = Enum.Font.SourceSansBold
		b.TextSize = 13
		b.TextColor3 = Theme.Colors.TextMain
		b.Text = text
		b.Parent = frame
		Theme.Corner(b, 6)
		return b
	end

	local ptoBtn = makeBtn("PTO: VYPNUTO", UDim2.new(0, 12, 0, 130), UDim2.new(0, 190, 0, 38))
	local tankBtn = makeBtn("SÁNÍ NÁDRŽ: ZAVŘENO", UDim2.new(0, 218, 0, 130), UDim2.new(0, 190, 0, 38))
	local b1Btn = makeBtn("VÝTLAK B1: ZAVŘENO", UDim2.new(0, 12, 0, 176), UDim2.new(0, 190, 0, 38))
	local b2Btn = makeBtn("VÝTLAK B2: ZAVŘENO", UDim2.new(0, 218, 0, 176), UDim2.new(0, 190, 0, 38))
	local fillBtn = makeBtn("PLNĚNÍ HYDRANT: ZAVŘENO", UDim2.new(0, 12, 0, 222), UDim2.new(0, 190, 0, 38))
	local rpmMinus = makeBtn("RPM -", UDim2.new(0, 218, 0, 222), UDim2.new(0, 90, 0, 38))
	local rpmPlus = makeBtn("RPM +", UDim2.new(0, 318, 0, 222), UDim2.new(0, 90, 0, 38))
	local brakeBtn = makeBtn("RUČNÍ BRZDA CAS: VYP", UDim2.new(0, 12, 0, 268), UDim2.new(1, -24, 0, 38))
	local closeBtn = makeBtn("ZAVŘÍT PANEL", UDim2.new(0, 12, 0, 326), UDim2.new(1, -24, 0, 42))
	closeBtn.BackgroundColor3 = Theme.Colors.AccentRed

	brakeBtn.MouseButton1Click:Connect(function()
		Remotes.Get("ToggleCasFeature"):FireServer("Handbrake")
	end)

	ptoBtn.MouseButton1Click:Connect(function()
		sendControl("PtoActive", not (branches:GetAttribute("PtoActive") == true))
	end)
	tankBtn.MouseButton1Click:Connect(function()
		sendControl("TankValveOpen", not (branches:GetAttribute("TankValveOpen") == true))
	end)
	b1Btn.MouseButton1Click:Connect(function()
		sendControl("DischargeB1Open", not (branches:GetAttribute("DischargeB1Open") == true))
	end)
	b2Btn.MouseButton1Click:Connect(function()
		sendControl("DischargeB2Open", not (branches:GetAttribute("DischargeB2Open") == true))
	end)
	fillBtn.MouseButton1Click:Connect(function()
		sendControl("FillValveOpen", not (branches:GetAttribute("FillValveOpen") == true))
	end)
	rpmPlus.MouseButton1Click:Connect(function()
		local cur = (branches:GetAttribute("Rpm") or Config.Water.RPM.MIN) :: number
		sendControl("Rpm", math.min(Config.Water.RPM.MAX, cur + Config.Water.RPM.STEP))
	end)
	rpmMinus.MouseButton1Click:Connect(function()
		local cur = (branches:GetAttribute("Rpm") or Config.Water.RPM.MIN) :: number
		sendControl("Rpm", math.max(Config.Water.RPM.MIN, cur - Config.Water.RPM.STEP))
	end)
	closeBtn.MouseButton1Click:Connect(closePanel)

	conn = RunService.RenderStepped:Connect(function()
		local tank = (branches:GetAttribute("TankLevelLiters") or 0) :: number
		local press = (branches:GetAttribute("PumpPressureBar") or 0) :: number
		local rpm = (branches:GetAttribute("Rpm") or Config.Water.RPM.MIN) :: number
		local outLpm = (branches:GetAttribute("TotalOutflowLpm") or 0) :: number

		tankLbl.Text = string.format("Nádrž CAS: %.0f / %.0f l  |  Odběr: %.0f l/min", tank, Config.Water.TANK_CAPACITY, outLpm)
		barFill.Size = UDim2.new(math.clamp(tank / Config.Water.TANK_CAPACITY, 0, 1), 0, 1, 0)
		pressLbl.Text = string.format("Výtlačný tlak: %.1f bar  (%d RPM)", press, rpm)

		local function styleToggle(btn: TextButton, on: boolean, onTxt: string, offTxt: string)
			btn.Text = if on then onTxt else offTxt
			btn.BackgroundColor3 = if on then Theme.Colors.AccentGreen else Theme.Colors.BgButton
		end

		local cas = game:GetService("Workspace"):FindFirstChild("CAS")
		local casSecured = cas ~= nil and (cas:GetAttribute("ChocksPlaced") == true or cas:GetAttribute("HandbrakeSet") == true)
		local ptoOffTxt = if casSecured then "PTO: VYPNUTO" else "PTO: VYPNUTO (ZAJISTIT CAS)"

		styleToggle(ptoBtn, branches:GetAttribute("PtoActive") == true, "PTO: AKTIVNÍ", ptoOffTxt)
		styleToggle(tankBtn, branches:GetAttribute("TankValveOpen") == true, "SÁNÍ NÁDRŽ: OTEVŘENO", "SÁNÍ NÁDRŽ: ZAVŘENO")
		styleToggle(b1Btn, branches:GetAttribute("DischargeB1Open") == true, "VÝTLAK B1: OTEVŘENO", "VÝTLAK B1: ZAVŘENO")
		styleToggle(b2Btn, branches:GetAttribute("DischargeB2Open") == true, "VÝTLAK B2: OTEVŘENO", "VÝTLAK B2: ZAVŘENO")
		styleToggle(fillBtn, branches:GetAttribute("FillValveOpen") == true, "PLNĚNÍ HYDRANT: OTEVŘENO", "PLNĚNÍ HYDRANT: ZAVŘENO")
		styleToggle(brakeBtn, casSecured, "CAS ZAJIŠTĚNA (BRZDA / KLÍNY)", "RUČNÍ BRZDA CAS: NEZAJIŠTĚNO (KLIKNI)")
	end)
end

function PumpPanelController.Init()
	ProximityPromptService.PromptTriggered:Connect(function(prompt, triggerPlayer)
		if triggerPlayer ~= player then
			return
		end
		if prompt.Parent and CollectionService:HasTag(prompt.Parent, "CAS_PumpPanel") then
			openPanel()
		end
	end)
end

return PumpPanelController
