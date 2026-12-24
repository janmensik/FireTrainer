--!strict
-- Přetlaková ventilace (PPV) dle BŘ ML P.9 a odvod kouře z uzavřeného prostoru

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local Core = script.Parent.Parent:WaitForChild("Core")
local RoleService = require(Core:WaitForChild("RoleService"))
local InstructorService = require(Core:WaitForChild("InstructorService"))

local VentilationService = {}

local function bindPpvPrompts()
	local active = Workspace:FindFirstChild("ActiveScenario")
	if not active then
		return
	end
	local ppv = active:FindFirstChild("PlacedPPV")
	if not ppv or not ppv.PrimaryPart then
		return
	end
	local prompt = ppv.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
	if prompt and not prompt:GetAttribute("Bound") then
		prompt:SetAttribute("Bound", true)
		prompt.Triggered:Connect(function(player)
			if not RoleService.CanPerform(player, "Ventilation") then
				return
			end
			local running = ppv:GetAttribute("FanRunning") == true
			ppv:SetAttribute("FanRunning", not running)
			InstructorService.LogEvent(if not running then "PPV ventilátor spuštěn." else "PPV ventilátor zastaven.")
		end)
	end
end

function VentilationService.Init()
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.5 then
			return
		end
		local stepDt = accum
		accum = 0.0

		bindPpvPrompts()

		local active = Workspace:FindFirstChild("ActiveScenario")
		if not active then
			return
		end
		local ppv = active:FindFirstChild("PlacedPPV")
		local fanRunning = ppv and ppv:GetAttribute("FanRunning") == true

		-- Najdeme stav přiváděcího a odváděcího otvoru garáže
		local hasIntake = false
		local hasExhaust = false
		for _, door in ipairs(CollectionService:GetTagged("GarageDoor")) do
			if door:GetAttribute("IsOpen") == true then
				hasIntake = true
			end
		end
		for _, vent in ipairs(CollectionService:GetTagged("VentOpening")) do
			if vent:GetAttribute("IsOpen") == true then
				hasExhaust = true
			end
		end

		for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
			if not zone:IsA("BasePart") then
				continue
			end
			local smoke = (zone:GetAttribute("SmokeDensity") or 0) :: number
			local gasTemp = (zone:GetAttribute("CeilingGasTemp") or Config.Fire.TEMP_AMBIENT) :: number

			if fanRunning and ppv and ppv.PrimaryPart then
				local nearDoor = (ppv.PrimaryPart.Position - zone.Position).Magnitude < 26
				if nearDoor then
					if not hasExhaust then
						InstructorService.TriggerRule("PPV_NO_EXHAUST")
					elseif hasIntake and hasExhaust then
						-- Účinné odvětrání (BŘ ML P.9)
						zone:SetAttribute("SmokeDensity", math.max(0.0, smoke - 0.14 * stepDt))
						zone:SetAttribute("CeilingGasTemp", math.max(Config.Fire.TEMP_AMBIENT, gasTemp - 32.0 * stepDt))
						zone:SetAttribute("IsVentilated", true)
					end
				end
			elseif hasExhaust and not hasIntake then
				-- Otevřené okno vypouští horké zplodiny, snižuje riziko backdraftu
				zone:SetAttribute("SmokeDensity", math.max(0.0, smoke - 0.012 * stepDt))
				zone:SetAttribute("CeilingGasTemp", math.max(Config.Fire.TEMP_AMBIENT, gasTemp - 5.0 * stepDt))
			elseif hasIntake and hasExhaust then
				-- Pomalé přirozené větrání
				zone:SetAttribute("SmokeDensity", math.max(0.0, smoke - 0.02 * stepDt))
			end
		end
	end)
end

return VentilationService
