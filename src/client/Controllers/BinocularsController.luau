--!strict
-- Dalekohled: přiblížení pohledu a přečtení výstražné ADR tabulky z bezpečné vzdálenosti (BŘ ML L.1)

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local BinocularsController = {}

local ZOOM_FOV = 18
local NORMAL_FOV = 70
local MAX_DIST = 450
local READ_SEC = 1.0

local player = Players.LocalPlayer
local zoomed = false
local holding = false
local spotted = false
local readAccum = 0.0
local gui: ScreenGui
local statusLabel: TextLabel
local maskFrame: Frame

local function hasBinoculars(): boolean
	local char = player.Character
	return char ~= nil and char:FindFirstChild("Dalekohled") ~= nil
end

local function setZoom(on: boolean)
	if zoomed == on then
		return
	end
	zoomed = on
	local cam = Workspace.CurrentCamera
	if cam then
		cam.FieldOfView = if on then ZOOM_FOV else NORMAL_FOV
	end
	maskFrame.Visible = on
end

function BinocularsController.Init()
	gui = Instance.new("ScreenGui")
	gui.Name = "BinocularsGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 18
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	maskFrame = Instance.new("Frame")
	maskFrame.Size = UDim2.fromScale(1, 1)
	maskFrame.BackgroundTransparency = 1
	maskFrame.Visible = false
	maskFrame.Parent = gui

	-- Okrajové clony
	local function bar(pos: UDim2, size: UDim2)
		local f = Instance.new("Frame")
		f.Position = pos
		f.Size = size
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BackgroundTransparency = 0.25
		f.BorderSizePixel = 0
		f.Parent = maskFrame
	end
	bar(UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.14))
	bar(UDim2.fromScale(0, 0.86), UDim2.fromScale(1, 0.14))
	bar(UDim2.fromScale(0, 0.14), UDim2.fromScale(0.14, 0.72))
	bar(UDim2.fromScale(0.86, 0.14), UDim2.fromScale(0.14, 0.72))

	-- Záměrný kříž uprostřed
	local h = Instance.new("Frame")
	h.AnchorPoint = Vector2.new(0.5, 0.5)
	h.Position = UDim2.fromScale(0.5, 0.5)
	h.Size = UDim2.fromOffset(36, 2)
	h.BackgroundColor3 = Color3.fromRGB(240, 220, 120)
	h.BorderSizePixel = 0
	h.Parent = maskFrame
	local v = Instance.new("Frame")
	v.AnchorPoint = Vector2.new(0.5, 0.5)
	v.Position = UDim2.fromScale(0.5, 0.5)
	v.Size = UDim2.fromOffset(2, 36)
	v.BackgroundColor3 = Color3.fromRGB(240, 220, 120)
	v.BorderSizePixel = 0
	v.Parent = maskFrame

	statusLabel = Instance.new("TextLabel")
	statusLabel.AnchorPoint = Vector2.new(0.5, 0)
	statusLabel.Position = UDim2.new(0.5, 0, 0.88, 0)
	statusLabel.Size = UDim2.fromOffset(520, 32)
	statusLabel.BackgroundColor3 = Theme.Colors.BgDark
	statusLabel.BackgroundTransparency = 0.25
	statusLabel.Font = Enum.Font.SourceSansBold
	statusLabel.TextSize = 16
	statusLabel.TextColor3 = Theme.Colors.TextMain
	statusLabel.Text = "LMB / Q: přiblížit  |  miřte na ADR tabulku"
	statusLabel.Parent = gui
	Theme.Corner(statusLabel, 6)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not hasBinoculars() then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			holding = true
			setZoom(true)
		elseif input.KeyCode == Enum.KeyCode.Q then
			setZoom(not zoomed)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 and holding then
			holding = false
			setZoom(false)
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local equipped = hasBinoculars()
		gui.Enabled = equipped
		if not equipped then
			if zoomed then
				holding = false
				setZoom(false)
			end
			readAccum = 0
			spotted = false
			return
		end
		if not zoomed then
			readAccum = 0
			statusLabel.Text = "Dalekohled: držte LMB nebo stiskněte Q pro přiblížení"
			return
		end
		local active = Workspace:FindFirstChild("ActiveScenario")
		local plate = active and (active:FindFirstChild("AdrPlate", true) or active:FindFirstChild("ChlorinePlacard", true))
		local cam = Workspace.CurrentCamera
		if plate and plate:IsA("BasePart") and cam then
			local isChlorine = plate.Name == "ChlorinePlacard"
			local toPlate = plate.Position - cam.CFrame.Position
			local dist = toPlate.Magnitude
			local aimDot = if dist > 1 then cam.CFrame.LookVector:Dot(toPlate.Unit) else 0
			local already = if isChlorine
				then (active:FindFirstChild("ScenarioFactory") ~= nil and active:FindFirstChild("ScenarioFactory"):GetAttribute("PlacardSeen") == true)
				else (active:FindFirstChild("ScenarioIncident") ~= nil and active:FindFirstChild("ScenarioIncident"):GetAttribute("IdentifyDone") == true)
			if already or spotted then
				statusLabel.Text = if isChlorine
					then "Štítek přečten: 265 / 1017 — jedovatý chlor (Cl2)"
					else "ADR tabulka přečtena: 80 / 1789 — žíravá kapalina"
			elseif dist <= MAX_DIST and aimDot > (if isChlorine then 0.988 else 0.992) then
				readAccum += dt
				statusLabel.Text = string.format(if isChlorine then "Čtení štítku… %d %%" else "Čtení ADR tabulky… %d %%", math.min(100, math.floor(readAccum / READ_SEC * 100)))
				if readAccum >= READ_SEC then
					spotted = true
					Remotes.Get("BinocularsSpot"):FireServer(plate)
				end
			else
				readAccum = math.max(0, readAccum - dt * 0.5)
				statusLabel.Text = if isChlorine then "Zamiřte kříž na štítek 265 / 1017" else "Zamiřte kříž na oranžovou ADR tabulku"
			end
		else
			statusLabel.Text = "Přiblížení 4×"
		end
	end)
end

return BinocularsController
