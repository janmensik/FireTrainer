--!strict
-- Výzvy na boku CAS: hasič vidí jen tu, před kterou právě stojí (dveře kabiny, skříň IDP, roleta, klíny).
-- S plnýma rukama se nenabízejí dveře kabiny, s koncem hadice v ruce ani roleta.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local HoseCarryController = require(script.Parent:WaitForChild("HoseCarryController"))

local CasPromptController = {}

local player = Players.LocalPlayer
local SIDE = 3.5 -- studs od osy vozu k boku; blíž je hasič na střeše nebo za zádí
local MARGIN = 0.4 -- o tolik blíž musí být sousední místo, ať výzvy na rozhraní neproblikávají

type Spot = { Name: string, Side: number }
local SPOTS: { Spot } = {
	{ Name = "DvereRidic", Side = -1 },
	{ Name = "Locker_PPE", Side = -1 },
	{ Name = "Shutter_Hoses", Side = -1 },
	{ Name = "WheelChockSpot", Side = -1 },
	{ Name = "DvereVelitel", Side = 1 },
	{ Name = "Shutter_Tech", Side = 1 },
}

local current: string? = nil
local shutterDistance: number? = nil
local atChocks = false

-- Vzdálenost k roletě, před kterou hasič stojí a může ji otevřít; jinak nil
function CasPromptController.ShutterDistance(): number?
	return shutterDistance
end

-- Stojí hasič u klínů blíž než u výtlaku B1? Volný výtlak se mu pak nepřipomíná
function CasPromptController.AtChocks(): boolean
	return atChocks
end

local function setPrompt(prompt: Instance?, on: boolean)
	if prompt and prompt:IsA("ProximityPrompt") and prompt.Enabled ~= on then
		prompt.Enabled = on
	end
end

-- Místo na boku vozu, které je hasiči nejblíž podél vozu
local function nearestSpot(cas: Model, chassis: BasePart, root: BasePart): string?
	local me = chassis.CFrame:PointToObjectSpace(root.Position)
	if math.abs(me.X) < SIDE then
		return nil
	end
	local best: string? = nil
	local bestDist = math.huge
	for _, spot in ipairs(SPOTS) do
		local part = cas:FindFirstChild(spot.Name)
		if spot.Side == math.sign(me.X) and part and part:IsA("BasePart") then
			local d = math.abs(chassis.CFrame:PointToObjectSpace(part.Position).Z - me.Z)
			if spot.Name == current then
				d -= MARGIN
			end
			if d < bestDist then
				best, bestDist = spot.Name, d
			end
		end
	end
	return best
end

local function update()
	shutterDistance = nil
	atChocks = false
	local cas = Workspace:FindFirstChild("CAS")
	local char = player.Character
	local root = char and char.PrimaryPart
	local chassis = if cas and cas:IsA("Model") then cas.PrimaryPart else nil
	if not cas or not cas:IsA("Model") or not chassis or not char or not root then
		return
	end
	current = nearestSpot(cas, chassis, root)
	local chocks, outlet = cas:FindFirstChild("WheelChockSpot"), cas:FindFirstChild("Outlet_B1")
	if current == "WheelChockSpot" and chocks and chocks:IsA("BasePart") and outlet and outlet:IsA("BasePart") then
		local function along(part: BasePart): number
			return math.abs(chassis.CFrame:PointToObjectSpace(part.Position).Z - chassis.CFrame:PointToObjectSpace(root.Position).Z)
		end
		atChocks = along(chocks) < along(outlet)
	end

	-- Panel čerpadla patří zádi, z boku vozu u klínů a výtlaků se nenabízí
	local panel = cas:FindFirstChild("PumpPanelPart")
	if panel and panel:IsA("BasePart") then
		local meZ = chassis.CFrame:PointToObjectSpace(root.Position).Z
		local panelZ = chassis.CFrame:PointToObjectSpace(panel.Position).Z
		setPrompt(panel:FindFirstChildOfClass("ProximityPrompt"), meZ >= panelZ)
	end

	local dragging = HoseCarryController.IsCarrying() or char:GetAttribute("CarryMode") ~= nil
	local full = dragging or char:FindFirstChildOfClass("Tool") ~= nil
	local hasScba = player:GetAttribute("HasSCBA") == true
	for _, spot in ipairs(SPOTS) do
		local part = cas:FindFirstChild(spot.Name)
		if not part or not part:IsA("BasePart") then
			continue
		end
		local here = spot.Name == current
		if spot.Name == "Locker_PPE" then
			local gear = part:FindFirstChild("VystrojIDP")
			setPrompt(gear, here)
			setPrompt(part:FindFirstChild("VymenaLahve"), here and hasScba)
			if gear and gear:IsA("ProximityPrompt") then
				-- Odložit IDP trvá déle než obléci, aby se to nestalo omylem
				gear.ActionText = if hasScba then "Odložit IDP" else "Obléci výstroj a IDP"
				gear.HoldDuration = if hasScba then 1.2 else 0.4
			end
		else
			local prompt = part:FindFirstChildOfClass("ProximityPrompt")
			local isShutter = string.sub(spot.Name, 1, 8) == "Shutter_"
			local blocked = if isShutter then dragging elseif spot.Name == "WheelChockSpot" then false else full
			setPrompt(prompt, here and not blocked)
			if isShutter and here and not blocked and prompt then
				local d = (root.Position - part.Position).Magnitude
				if d <= prompt.MaxActivationDistance then
					shutterDistance = d
				end
			end
		end
	end
end

function CasPromptController.Init()
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.1 then
			return
		end
		accum = 0.0
		update()
	end)
end

return CasPromptController
