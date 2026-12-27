--!strict
-- Kam míří proudnice nebo hasicí přístroj: kroužek v místě, kam voda nebo hasivo opravdu dopadne.
-- U hořícího auta a trafostanice je pod ním řádek, co hoří v cestě proudu a jestli tam voda dosáhla. Zásah potvrzuje server atributem WaterLpm.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local FireLook = require(Shared:WaitForChild("FireLook"))
local WaterJet = require(Shared:WaitForChild("WaterJet"))
local NozzleController = require(script.Parent:WaitForChild("NozzleController"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local WaterAimController = {}

local NAMES: { [string]: string } = {
	CabinFire = "kabina",
	EngineFire = "motor",
	SpillFire = "rozlitý benzin",
	LpgTankFire = "hořící plyn",
	LpgMultivalve = "nádrž LPG",
	EvBatteryFire = "baterie pod podlahou",
	TrafoFire = "transformátor",
	OlejFire = "hořící olej",
	TravaFire = "tráva",
	KitchenFire = "kuchyň",
	KitchenGasFire = "sporák (plyn)",
	SofaFire = "obývák",
	ChildRoomFire = "dětský pokoj",
	FveFire = "FVE panely na střeše",
	GarageCarFire = "auto v garáži",
	TireRackFire = "pneumatiky",
	AcetyleneBottle = "acetylenová láhev",
}
local MAX_NAMES = 2
local TEXT_SEC = 0.15 -- jak často se mění text, ať nebliká
local SHELL_DEPTH = 5.0 -- studs, o kolik voda zateče za plech auta (stejně počítá NozzleServerService)
local REST_BAR = 6.0 -- předpokládaný tlak, dokud voda neteče

type Target = { Part: BasePart, Off: number, Far: boolean, Blocked: boolean }

local player = Players.LocalPlayer

local function num(inst: Instance, name: string): number
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

-- Má smysl na díl stříkat? Hoří, žhne, nebo je to horká baterie či nádrž
local function needsWater(part: BasePart): boolean
	if part.Name == "LpgMultivalve" then
		-- Nádrž se chladí od začátku, dokud u ní hoří plyn, ne až když je horká
		local flame = part.Parent and part.Parent:FindFirstChild("LpgTankFire")
		return num(part, "SurfaceTemp") > Config.Fire.TEMP_EV_SAFE or (flame ~= nil and flame:GetAttribute("Active") == true)
	elseif part.Name == "AcetyleneBottle" then
		return part:GetAttribute("Exploded") ~= true and num(part, "SurfaceTemp") > Config.Acetylene.SAFE_TEMP
	elseif part.Name == "EvBatteryFire" and num(part, "Heat") > Config.Fire.TEMP_EV_SAFE then
		return true
	end
	return part:GetAttribute("Active") == true or part:GetAttribute("Glowing") == true
end

local function isBlocked(part: BasePart): boolean
	local name = part:GetAttribute("BlockedBy")
	local cover = if typeof(name) == "string" and part.Parent then part.Parent:FindFirstChild(name) else nil
	return cover ~= nil and cover:GetAttribute("IsOpen") ~= true
end

local function rayParams(char: Model): RaycastParams
	local ignored: { Instance } = { char }
	for _, tag in ipairs({ "FireNode", "CompartmentZone", "LpgValve", "LadderTruss" }) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			table.insert(ignored, inst)
		end
	end
	local rc = RaycastParams.new()
	rc.FilterType = Enum.RaycastFilterType.Exclude
	rc.FilterDescendantsInstances = ignored
	return rc
end

-- Kam plný proud doletí: místo dopadu a délka dráhy
local function landing(trace: WaterJet.Trace, rc: RaycastParams): (Vector3, number)
	for i = 2, #trace.Points do
		local a, b = trace.Points[i - 1], trace.Points[i]
		local res = Workspace:Raycast(a, b - a, rc)
		if res then
			return res.Position, trace.Lengths[i - 1] + (res.Position - a).Magnitude
		end
	end
	return trace.Points[#trace.Points], trace.Lengths[#trace.Lengths]
end

-- Hořící díly auta v cestě proudu, nejblíž ose první
local function findTargets(car: Instance, origin: Vector3, dir: Vector3, pattern: string, trace: WaterJet.Trace?, length: number): { Target }
	local list: { Target } = {}
	local cfg = Config.Fire.COOLING[pattern :: any]
	local half = math.rad(cfg.HalfAngleDeg)
	for _, part in ipairs(car:GetChildren()) do
		if not part:IsA("BasePart") or not NAMES[part.Name] or not needsWater(part) then
			continue
		end
		local to = part.Position - origin
		local dist = math.max(to.Magnitude, 0.2)
		local radius = if part.Name == "LpgMultivalve" then 1.2 else (part.Size.X + part.Size.Y + part.Size.Z) / 6
		local off = math.acos(math.clamp(to.Unit:Dot(dir), -1, 1))
		local inWay, far = false, false
		if trace then
			if part:GetAttribute("FuelClass") == "Liquid" then
				inWay = WaterJet.HitsPool(trace, part, length)
			else
				local miss, at = WaterJet.Closest(trace, part.Position, length + SHELL_DEPTH)
				inWay = miss <= radius + 0.4 + at * math.tan(half)
			end
		else
			inWay = off <= half + math.atan(radius / dist)
			far = dist > cfg.Distance
		end
		if inWay then
			table.insert(list, { Part = part, Off = off, Far = far, Blocked = isBlocked(part) })
		end
	end
	table.sort(list, function(a: Target, b: Target)
		return a.Off < b.Off
	end)
	return list
end

local function names(list: { Target }): string
	local out = {}
	for i = 1, math.min(#list, MAX_NAMES) do
		table.insert(out, NAMES[list[i].Part.Name])
	end
	return table.concat(out, ", ")
end

local function describe(targets: { Target }, pattern: string, spraying: boolean): (string, Color3)
	local first = targets[1]
	if not spraying then
		return if first then "Míříte na: " .. names(targets) else "", Theme.Colors.TextMain
	end
	local hit: { Target } = {}
	for _, t in ipairs(targets) do
		if num(t.Part, "WaterLpm") > 0 then
			if FireLook.IsBoilover(t.Part) then
				return if t.Part.Name == "SpillFire" then "Plný proud rozstřikuje hořící benzin" else "Plný proud rozstřikuje hořící olej", Theme.Colors.AccentRed
			end
			table.insert(hit, t)
		end
	end
	if first and first.Blocked then
		return "Motor je pod zavřenou kapotou, voda se k němu nedostane", Theme.Colors.AccentAmber
	elseif #hit > 0 then
		local cooling = true
		for _, t in ipairs(hit) do
			if t.Part.Name ~= "LpgMultivalve" and t.Part.Name ~= "AcetyleneBottle" and (t.Part.Name ~= "EvBatteryFire" or t.Part:GetAttribute("Active") == true) then
				cooling = false
			end
		end
		return (if cooling then "Voda chladí: " else "Voda zasahuje: ") .. names(hit), Theme.Colors.AccentGreen
	elseif pattern == Config.NozzlePatterns.SHIELD then
		return "Clona chrání hasiče, k hašení změňte tvar proudu (R)", Theme.Colors.AccentAmber
	elseif first then
		return if first.Far then "Oheň je mimo dosah, jděte blíž" else "Oheň je za překážkou", Theme.Colors.AccentAmber
	end
	return "Voda jde mimo oheň", Theme.Colors.AccentAmber
end

-- Proudnice nebo hasicí přístroj v ruce
local function heldTool(char: Model): (Tool?, BasePart?)
	for _, name in ipairs({ "Proudnice", "HasiciPrasek", "HasiciCO2" }) do
		local tool = char:FindFirstChild(name)
		local handle = tool and tool:FindFirstChild("Handle")
		if tool and tool:IsA("Tool") and handle and handle:IsA("BasePart") then
			return tool, handle
		end
	end
	return nil, nil
end

function WaterAimController.Init()
	local sg = Instance.new("ScreenGui")
	sg.Name = "WaterAimGui"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.Enabled = false
	sg.Parent = player:WaitForChild("PlayerGui")

	local ring = Instance.new("Frame")
	ring.Name = "Dopad"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.BackgroundTransparency = 1
	ring.Parent = sg
	Theme.Corner(ring, 100)
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2.5
	stroke.Parent = ring
	local dot = Instance.new("Frame")
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(5, 5)
	dot.BorderSizePixel = 0
	dot.Parent = ring
	Theme.Corner(dot, 3)

	local label = Instance.new("TextLabel")
	label.Name = "Popis"
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0.5, 74)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 28)
	label.BackgroundColor3 = Theme.Colors.BgDark
	label.BackgroundTransparency = 0.2
	label.Font = Enum.Font.SourceSansBold
	label.TextSize = 17
	label.TextColor3 = Theme.Colors.TextMain
	label.Parent = sg
	Theme.Corner(label, 6)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.Parent = label

	local nextText = 0.0
	RunService.RenderStepped:Connect(function()
		local char = player.Character
		local scenario = Workspace:FindFirstChild("ActiveScenario")
		local car = scenario and (scenario:FindFirstChild("ScenarioCar") or scenario:FindFirstChild("ScenarioTrafo") or scenario:FindFirstChild("ScenarioHouse") or scenario:FindFirstChild("ScenarioGarage"))
		local cam = Workspace.CurrentCamera
		if not char or not cam then
			sg.Enabled = false
			return
		end
		local tool, handle = heldTool(char)
		if not tool or not handle then
			sg.Enabled = false
			nextText = 0
			return
		end
		local agent = Config.Extinguisher.Agents[tool.Name]
		local origin = if agent then handle.Position else NozzleController.StreamOrigin(tool, handle)
		local dir = NozzleController.AimDirection(origin)
		if not dir then
			sg.Enabled = false
			return
		end
		sg.Enabled = true

		local spraying = tool:GetAttribute("NozzleOpen") == true and num(tool, "EffectiveFlow") > 0
		local pattern = (tool:GetAttribute("Pattern") or Config.NozzlePatterns.COMPACT) :: string
		local rc = rayParams(char)
		local trace: WaterJet.Trace? = nil
		local point, length
		if not agent and pattern == Config.NozzlePatterns.COMPACT then
			local bar = if spraying then num(tool, "EffectivePressure") else REST_BAR
			local flow = if spraying then num(tool, "EffectiveFlow") else Config.Water.DEFAULT_FLOW
			local path = WaterJet.Trace(WaterJet.Launch(origin, dir, bar, flow))
			point, length = landing(path, rc)
			trace = path
			ring.Size = UDim2.fromOffset(26, 26)
		else
			local reach = if agent then agent.Distance else Config.Fire.COOLING[pattern :: any].Distance
			local res = Workspace:Raycast(origin, dir * reach, rc)
			point = if res then res.Position else origin + dir * reach
			length = (point - origin).Magnitude
			local size = if agent then 50 else 84
			ring.Size = UDim2.fromOffset(size, size)
		end
		local at, visible = cam:WorldToViewportPoint(point)
		ring.Visible = visible
		ring.Position = UDim2.fromOffset(at.X, at.Y)

		if os.clock() >= nextText then
			nextText = os.clock() + TEXT_SEC
			local text, color = "", Theme.Colors.TextMain
			if car and not agent then
				text, color = describe(findTargets(car, origin, dir, pattern, trace, length), pattern, spraying)
			end
			label.Text = text
			label.Visible = text ~= ""
			label.BackgroundColor3 = if color == Theme.Colors.TextMain then Theme.Colors.BgDark else color:Lerp(Color3.new(), 0.45)
			stroke.Color = color
			dot.BackgroundColor3 = color
		end
	end)
end

return WaterAimController
