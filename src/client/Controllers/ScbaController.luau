--!strict
-- HUD stavu dýchací techniky (IDP / SCBA) a vizuální efekt kouře v uzavřeném prostoru

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local ScbaController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

function ScbaController.Init()
	local sg = Instance.new("ScreenGui")
	sg.Name = "ScbaHudGui"
	sg.ResetOnSpawn = false
	sg.Parent = playerGui

	local panel = Instance.new("Frame")
	panel.Size = UDim2.new(0, 210, 0, 56)
	panel.Position = UDim2.new(0, 14, 0, 62)
	panel.BackgroundColor3 = Theme.Colors.BgDark
	panel.BackgroundTransparency = 0.12
	panel.Parent = sg
	Theme.Corner(panel, 8)
	Theme.Stroke(panel)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -12, 1, -8)
	label.Position = UDim2.new(0, 6, 0, 4)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.SourceSansBold
	label.TextSize = 14
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = Theme.Colors.TextMain
	label.Parent = panel

	-- Kouřová viněta přes obrazovku
	local smokeOverlay = Instance.new("Frame")
	smokeOverlay.Size = UDim2.new(1, 0, 1, 0)
	smokeOverlay.BackgroundColor3 = Color3.fromRGB(15, 15, 18)
	smokeOverlay.BackgroundTransparency = 1
	smokeOverlay.ZIndex = -1
	smokeOverlay.Parent = sg

	RunService.RenderStepped:Connect(function()
		local hasScba = player:GetAttribute("HasSCBA") == true
		local air = (player:GetAttribute("ScbaAirBar") or 0) :: number

		if hasScba then
			label.Text = string.format("IDP (SCBA): %.0f / %.0f bar\n%s", air, Config.SCBA.MAX_PRESSURE_BAR, if air <= Config.SCBA.WARN_PRESSURE_BAR then "⚠️ NÍZKÝ TLAK!" else "Vzduch OK")
			label.TextColor3 = if air <= Config.SCBA.WARN_PRESSURE_BAR then Theme.Colors.AccentRed else Theme.Colors.AccentGreen
		else
			label.Text = "IDP (SCBA): NENASAZENO\n(výstroj u skříně CAS)"
			label.TextColor3 = Theme.Colors.TextMuted
		end

		-- Zkontrolujeme, zda je hráč v zakouřeném kompartmentu
		local maxSmoke = 0.0
		local hrp = player.Character and player.Character.PrimaryPart
		if hrp then
			for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
				if zone:IsA("BasePart") then
					local inZone = math.abs(hrp.Position.X - zone.Position.X) < zone.Size.X / 2
						and math.abs(hrp.Position.Z - zone.Position.Z) < zone.Size.Z / 2
					if inZone then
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
