--!strict
-- HUD stavu dýchací techniky (IDP / SCBA) a vizuální efekt kouře v uzavřeném prostoru

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Zones = require(Shared:WaitForChild("Zones"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local ScbaController = {}

local BREATH_PERIOD = 3.4 -- s mezi výdechy
local FIRST_PERSON_DIST = 1.5 -- studs od hlavy, blíž už se hasič dívá vlastníma očima

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

-- Díly vlastní postavy skryje v 1. osobě Roblox sám, ohebnou hadici k masce (RopeConstraint) ne a visela by
-- uprostřed výhledu. Skrývá se jen u sebe, ostatní hráči i pohled z 3. osoby ji vidí dál
local function updateOwnHose()
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	local outfit = char and char:FindFirstChild("Vystroj")
	local hose = outfit and outfit:FindFirstChild("IDP_HadiceKMasce", true)
	local cam = Workspace.CurrentCamera
	if cam and head and head:IsA("BasePart") and hose and hose:IsA("RopeConstraint") then
		hose.Visible = (cam.CFrame.Position - head.Position).Magnitude > FIRST_PERSON_DIST
	end
end

function ScbaController.Init()
	local sg = Instance.new("ScreenGui")
	sg.Name = "ScbaHudGui"
	sg.ResetOnSpawn = false
	sg.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Size = UDim2.new(0, 230, 0, 92)
	panel.Position = UDim2.new(0, 14, 0, 62)
	panel.BackgroundColor3 = Theme.Colors.BgDark
	panel.BackgroundTransparency = 0.12
	panel.Parent = sg
	Theme.Corner(panel, 8)
	Theme.Stroke(panel)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -12, 0, 48)
	label.Position = UDim2.new(0, 6, 0, 4)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.SourceSansBold
	label.TextSize = 14
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = Theme.Colors.TextMain
	label.Parent = panel

	local maskBtn = Instance.new("TextButton")
	maskBtn.Size = UDim2.new(1, -12, 0, 30)
	maskBtn.Position = UDim2.new(0, 6, 1, -36)
	maskBtn.BackgroundColor3 = Theme.Colors.BgButton
	maskBtn.Font = Enum.Font.SourceSansBold
	maskBtn.TextSize = 14
	maskBtn.TextColor3 = Theme.Colors.TextMain
	maskBtn.Parent = panel
	Theme.Corner(maskBtn, 6)

	local function toggleMask()
		Remotes.Get("ToggleScbaMask"):FireServer()
	end
	maskBtn.MouseButton1Click:Connect(toggleMask)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.M then
			toggleMask()
		end
	end)

	-- Okraj zorníku nasazené masky, z první i třetí osoby. Vlastní vrstva pod všemi panely a hláškami
	local maskGui = Instance.new("ScreenGui")
	maskGui.Name = "MaskGui"
	maskGui.ResetOnSpawn = false
	maskGui.IgnoreGuiInset = true
	maskGui.DisplayOrder = -9
	maskGui.Parent = playerGui
	local visor = Instance.new("Frame")
	visor.Name = "Zornik"
	visor.AnchorPoint = Vector2.new(0.5, 0.5)
	visor.Position = UDim2.fromScale(0.5, 0.48)
	visor.Size = UDim2.fromScale(0.94, 0.9)
	visor.BackgroundTransparency = 1
	visor.Visible = false
	visor.Parent = maskGui
	Theme.Corner(visor, 220)
	Theme.Stroke(visor, Color3.fromRGB(10, 10, 12), 400)

	local nextBreath = 0.0

	-- Kouřová viněta přes obrazovku
	local smokeOverlay = Instance.new("Frame")
	smokeOverlay.Size = UDim2.new(1, 0, 1, 0)
	smokeOverlay.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
	smokeOverlay.BackgroundTransparency = 1
	smokeOverlay.ZIndex = -1
	-- Vlastní vrstva pod ostatními panely, přes celou obrazovku včetně horního okraje
	local smokeGui = Instance.new("ScreenGui")
	smokeGui.Name = "SmokeGui"
	smokeGui.ResetOnSpawn = false
	smokeGui.IgnoreGuiInset = true
	smokeGui.DisplayOrder = -10
	smokeGui.Parent = playerGui
	smokeOverlay.Parent = smokeGui

	RunService.RenderStepped:Connect(function()
		local hasScba = player:GetAttribute("HasSCBA") == true
		local air = (player:GetAttribute("ScbaAirBar") or 0) :: number

		local maskOn = hasScba and player:GetAttribute("ScbaMaskOn") == true
		local low = air <= Config.SCBA.WARN_PRESSURE_BAR
		maskBtn.Visible = hasScba
		panel.Size = UDim2.new(0, 230, 0, if hasScba then 92 else 56)
		if hasScba then
			label.Text = string.format(
				"IDP: %s\n%.0f / %.0f bar%s",
				if maskOn then "V POUŽITÍ, dýcháte z přístroje" else "NA ZÁDECH, maska na prsou",
				air,
				Config.SCBA.MAX_PRESSURE_BAR,
				if air <= 0 then "  PRÁZDNÁ LÁHEV!" elseif low then "  ⚠️ VYMĚŇTE LÁHEV U CAS" else ""
			)
			label.TextColor3 = if low
				then Theme.Colors.AccentRed
				elseif maskOn then Theme.Colors.AccentGreen
				else Theme.Colors.AccentAmber
			maskBtn.Text = if maskOn then "Sejmout masku (M)" else "Nasadit masku (M)"
		else
			label.Text = "IDP: NENASAZENO\n(výstroj u skříně CAS)"
			label.TextColor3 = Theme.Colors.TextMuted
		end

		visor.Visible = maskOn and player:GetAttribute("Down") ~= true
		if maskOn then
			updateOwnHose()
		end

		-- Výdechy všech hasičů, kteří právě dýchají z IDP
		if os.clock() >= nextBreath then
			nextBreath = os.clock() + BREATH_PERIOD
			for _, other in ipairs(Players:GetPlayers()) do
				local outfit = other.Character and other.Character:FindFirstChild("Vystroj")
				local emitter = outfit and outfit:FindFirstChild("Vydech", true)
				if emitter and emitter:IsA("ParticleEmitter") then
					emitter:Emit(7)
				end
			end
		end

		-- Zkontrolujeme, zda je hráč v zakouřeném kompartmentu
		local maxSmoke = 0.0
		local hrp = player.Character and player.Character.PrimaryPart
		if hrp then
			for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
				if zone:IsA("BasePart") then
					if Zones.Contains(zone, hrp.Position) then
						local s = (zone:GetAttribute("SmokeDensity") or 0) :: number
						if s > maxSmoke then
							maxSmoke = s
						end
					end
				end
			end
		end

		smokeOverlay.BackgroundTransparency = 1.0 - math.clamp(maxSmoke * 0.78, 0, 0.78)
	end)
end

return ScbaController
