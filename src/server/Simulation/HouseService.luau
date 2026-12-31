--!strict
-- Požár rodinného domu: obhlídka, elektřina a plyn, vstup, žebřík a plnění kroků zásahu
-- (BŘ ML O.6, P.2, P.12, N.14). Stav kroků je v atributech modelu ScenarioHouse, čte je ObjectiveController.
-- CasDone, WaterDone a AirDone hodnotí společně s garáží ChecklistService.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Zones = require(Shared:WaitForChild("Zones"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))

local FireService = require(script.Parent:WaitForChild("FireService"))
local LadderService = require(script.Parent:WaitForChild("LadderService"))
local NozzleServerService = require(script.Parent:WaitForChild("NozzleServerService"))

local HouseService = {}

local STEP = 0.25

local SURVEY_TEXT: { [string]: string } = {
	A = "Obhlídka zepředu: z kuchyňského okna šlehají plameny, okno nad ním je ohrožené. Okno vpravo od vchodu je volné.",
	B = "Obhlídka zleva: na zdi je hlavní uzávěr plynu (HUP).",
	C = "Obhlídka zezadu: okno ložnice v patře je volné, lze k němu postavit žebřík.",
	D = "Obhlídka zprava: na zdi je elektroměrový rozvaděč s hlavním vypínačem.",
}

type Inside = { Player: Player, Root: BasePart, Hum: Humanoid }

local aloneFor = 0.0

local function num(inst: Instance, name: string): number
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

local function living(): { Inside }
	local list: { Inside } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char.PrimaryPart
		if hum and root and hum.Health > 0 then
			table.insert(list, { Player = p, Root = root, Hum = hum })
		end
	end
	return list
end

local function complete(house: Model, step: string, message: string)
	if house:GetAttribute(step) ~= true then
		house:SetAttribute(step, true)
		InstructorService.LogEvent(message)
	end
end

local function bindDoor(door: BasePart)
	local prompt = door:FindFirstChildOfClass("ProximityPrompt")
	if not prompt then
		return
	end
	prompt.Triggered:Connect(function(player)
		if door:GetAttribute("IsOpen") == true then
			return
		end
		if not player.Character or not player.Character:FindFirstChild("Halligan") then
			InstructorService.Notify(player, "Vybavení", "Dveře jsou zamčené. Vezměte do ruky Halligan (pravá roleta CAS).")
			return
		end
		NozzleServerService.CheckOpening(player, door)
		door:SetAttribute("IsOpen", true)
		-- Dveře se otočí v levém závěsu dovnitř chodby
		local hinge = CFrame.new(-door.Size.X / 2, 0, 0)
		door.CFrame = door.CFrame * hinge * CFrame.Angles(0, math.rad(100), 0) * hinge:Inverse()
		door.CanCollide = false
		prompt.Enabled = false
		InstructorService.LogEvent(string.format("%s vypáčil vchodové dveře.", player.Name))
	end)
end

local function bindEnergy(house: Model, box: BasePart)
	local prompt = box:FindFirstChildOfClass("ProximityPrompt")
	if not prompt then
		return
	end
	prompt.Triggered:Connect(function(player)
		if box:GetAttribute("Done") == true then
			return
		end
		box:SetAttribute("Done", true)
		prompt.Enabled = false
		if box:GetAttribute("PointKind") == "Power" then
			house:SetAttribute("PowerOn", false)
			for _, lamp in ipairs(house:GetChildren()) do
				if lamp.Name == "Svetlo" and lamp:IsA("BasePart") then
					lamp.Material = Enum.Material.SmoothPlastic
					lamp.Color = Color3.fromRGB(120, 118, 110)
					local light = lamp:FindFirstChildOfClass("PointLight")
					if light then
						light.Enabled = false
					end
				end
			end
			InstructorService.LogEvent(string.format("%s vypnul elektřinu hlavním vypínačem.", player.Name))
		elseif box:GetAttribute("PointKind") == "Fve" then
			house:SetAttribute("FveOff", true)
			InstructorService.LogEvent(string.format("%s vypnul střídač FVE. Pozor: panely na střeše zůstávají na světle pod napětím (BŘ ML P.47)!", player.Name))
			InstructorService.Notify(player, "Fotovoltaika (ML P.47)", "Střídač je vypnutý, ale samotné panely zůstávají na světle pod napětím! Haste roztříštěným proudem z ≥ 5 m.")
		else
			house:SetAttribute("GasOn", false)
			InstructorService.LogEvent(string.format("%s uzavřel hlavní uzávěr plynu.", player.Name))
		end
	end)
end

-- Hořící únik plynu u sporáku: dokud je HUP otevřený, plamen nejde trvale uhasit
local function stepGas(house: Model, dt: number, people: { Inside })
	local node = house:FindFirstChild("KitchenGasFire")
	if not node or not node:IsA("BasePart") then
		return
	end
	local open = house:GetAttribute("GasOn") == true
	node:SetAttribute("Leaking", open)
	if open then
		node:SetAttribute("Fuel", 100)
	else
		node:SetAttribute("Fuel", math.max(0, num(node, "Fuel") - 20 * dt))
	end

	local cloud = num(house, "GasCloud")
	if not open or node:GetAttribute("Active") == true then
		house:SetAttribute("GasCloud", math.max(0, cloud - dt / Config.House.CLOUD_CLEAR_SEC))
		return
	end
	InstructorService.TriggerRule("HOUSE_GAS_LEAK")
	cloud = math.min(1, cloud + dt / Config.House.CLOUD_FILL_SEC)
	if cloud >= 1 then
		-- Směs zapálí jiné ohnisko v přízemí nebo jiskra z elektroinstalace
		local spark = house:GetAttribute("PowerOn") == true
		for _, name in ipairs({ "KitchenFire", "SofaFire" }) do
			local other = house:FindFirstChild(name)
			spark = spark or (other ~= nil and other:GetAttribute("Active") == true)
		end
		if spark then
			cloud = 0
			local exp = Instance.new("Explosion")
			exp.Position = node.Position
			exp.BlastRadius = 10
			exp.BlastPressure = 0
			exp.DestroyJointRadiusPercent = 0
			exp.ExplosionType = Enum.ExplosionType.NoCraters
			exp.Parent = Workspace
			for _, who in ipairs(people) do
				local d = (who.Root.Position - node.Position).Magnitude
				if d < Config.House.CLOUD_RADIUS then
					who.Hum:TakeDamage(Config.House.CLOUD_DAMAGE * (1 - 0.6 * d / Config.House.CLOUD_RADIUS))
				end
			end
			node:SetAttribute("Heat", 650)
			node:SetAttribute("Active", true)
			InstructorService.TriggerRule("HOUSE_GAS_EXPLOSION")
		end
	end
	house:SetAttribute("GasCloud", cloud)
end

local function stepSurvey(house: Model, people: { Inside })
	local seen, total = 0, 0
	for _, point in ipairs(house:GetChildren()) do
		if point:IsA("BasePart") and point:HasTag("SurveyPoint") then
			total += 1
			if point:GetAttribute("Seen") ~= true then
				for _, who in ipairs(people) do
					local d = (who.Root.Position - point.Position) * Vector3.new(1, 0, 1)
					if d.Magnitude < Config.House.SURVEY_RADIUS and who.Root.Position.Y < 7 then
						point:SetAttribute("Seen", true)
						local text = SURVEY_TEXT[(point:GetAttribute("Side") or "") :: string] or "Obhlídka domu."
						InstructorService.LogEvent(text)
						InstructorService.Notify(who.Player, "Průzkum", text)
						break
					end
				end
			end
			if point:GetAttribute("Seen") == true then
				seen += 1
			end
		end
	end
	house:SetAttribute("SurveySeen", seen)
	if seen == total then
		complete(house, "SurveyDone", "Dům je obhlédnutý ze všech stran.")
	end
end

local function stepEntry(house: Model, dt: number, people: { Inside })
	local ground, upper = house:FindFirstChild("ZoneGround"), house:FindFirstChild("ZoneUpper")
	if not ground or not upper or not ground:IsA("BasePart") or not upper:IsA("BasePart") then
		return
	end
	local count = 0
	local lone: Player? = nil
	for _, who in ipairs(people) do
		local pos = who.Root.Position
		local inGround = Zones.Contains(ground, pos)
		if inGround or Zones.Contains(upper, pos) then
			count += 1
			lone = who.Player
			if house:GetAttribute("SurveyDone") ~= true and house:GetAttribute("EntryDone") ~= true then
				InstructorService.TriggerRule("HOUSE_NO_SURVEY", who.Player)
			end
			local fveOn = house:GetAttribute("Variant") == "FVE" and house:GetAttribute("FveOff") ~= true
			if house:GetAttribute("PowerOn") == true or house:GetAttribute("GasOn") == true or fveOn then
				InstructorService.TriggerRule("HOUSE_ENERGY_ON", who.Player)
			end
			local inUpper = Zones.Contains(upper, pos)
			if inGround and who.Player:GetAttribute("HasSCBA") == true and who.Player:GetAttribute("ScbaMaskOn") == true and num(who.Player, "ScbaAirBar") > 0 then
				complete(house, "EntryDone", string.format("%s vstoupil do domu v dýchací technice.", who.Player.Name))
			end
			if inUpper and who.Player:GetAttribute("HasSCBA") == true and who.Player:GetAttribute("ScbaMaskOn") == true and num(who.Player, "ScbaAirBar") > 0 then
				complete(house, "LadderDone", string.format("%s postoupil do patra vnitřní cestou.", who.Player.Name))
			end
		end
	end
	-- Do zakouřeného domu se vstupuje nejméně ve dvou; při hře v jednom hráči to splnit nejde
	aloneFor = if count == 1 and #people > 1 then aloneFor + dt else 0
	if lone and aloneFor > Config.House.ALONE_SEC then
		InstructorService.TriggerRule("HOUSE_ALONE", lone)
	end
end

local function stepLadders(house: Model, dt: number, people: { Inside })
	local kitchen = house:FindFirstChild("KitchenFire")
	local flames = kitchen ~= nil and kitchen:GetAttribute("Active") == true
	local jet = house:FindFirstChild("KitchenWindowJet")
	if jet and jet:IsA("BasePart") then
		for _, fx in ipairs(jet:GetChildren()) do
			if fx:IsA("ParticleEmitter") then
				fx.Enabled = flames
			end
		end
	end
	for _, ladder in ipairs(house:GetChildren()) do
		local foot = ladder.Name == "PlacedLadder" and ladder:IsA("Model") and ladder.PrimaryPart
		if not foot or not ladder:IsA("Model") then
			continue
		end
		for _, who in ipairs(people) do
			if LadderService.IsOn(ladder, who.Root.Position) then
				if who.Root.Position.Y > Config.Ladder.DONE_HEIGHT then
					complete(house, "LadderDone", string.format("%s vystoupil po žebříku k oknu v patře.", who.Player.Name))
				end
				if #people > 1 then
					local held = false
					for _, other in ipairs(people) do
						local d = other.Root.Position - foot.Position
						held = held or (other ~= who and d.Magnitude < Config.Ladder.HOLD_DISTANCE)
					end
					if not held then
						InstructorService.TriggerRule("LADDER_UNSECURED", who.Player)
					end
				end
				-- Plameny z okna pod žebříkem
				if flames and jet and jet:IsA("BasePart") then
					local side = (who.Root.Position - jet.Position) * Vector3.new(1, 0, 1)
					if side.Magnitude < 4 then
						who.Hum:TakeDamage(Config.Ladder.FLAME_DAMAGE * dt)
						InstructorService.TriggerRule("LADDER_OVER_FIRE", who.Player)
					end
				end
			end
		end
	end
end

local function stepFires(house: Model)
	local left = 0
	for _, node in ipairs(house:GetChildren()) do
		if node:HasTag("FireNode") and FireService.IsBurning(node) then
			left += 1
		end
	end
	house:SetAttribute("FiresLeft", left)
	local victim = house:FindFirstChild("Victim")
	house:SetAttribute("VictimOut", victim ~= nil and victim:GetAttribute("OutOfDanger") == true)
	if victim and (victim:GetAttribute("OutOfDanger") == true or victim:GetAttribute("Rescued") == true) then
		complete(house, "LadderDone", "Přístup k osobě v patře splněn.")
	end
	if victim and victim:GetAttribute("Rescued") == true then
		complete(house, "RescueDone", "Osobu z patra převzala záchranná služba.")
	end
	-- Dokud uniká plyn, není uhašeno: směs se může znovu vznítit
	if left == 0 and house:GetAttribute("GasOn") ~= true then
		complete(house, "FiresDone", "Všechna ohniska v domě jsou uhašená.")
	end
	local fveOk = house:GetAttribute("Variant") ~= "FVE" or house:GetAttribute("FveOff") == true
	if house:GetAttribute("EnergyDone") ~= true and house:GetAttribute("PowerOn") ~= true and house:GetAttribute("GasOn") ~= true and fveOk then
		complete(house, "EnergyDone", if house:GetAttribute("Variant") == "FVE"
			then "Elektřina, plyn a střídač FVE jsou vypnuté (panely zůstávají na světle pod napětím)."
			else "Elektřina i plyn jsou vypnuté.")
	end
	if house:GetAttribute("AllDone") ~= true then
		for _, step in ipairs({ "CasDone", "SurveyDone", "EnergyDone", "LadderDone", "WaterDone", "EntryDone", "RescueDone", "FiresDone", "AirDone" }) do
			if house:GetAttribute(step) ~= true then
				return
			end
		end
		complete(house, "AllDone", "Zásah splněn. Místo zásahu předejte.")
		for _, p in ipairs(Players:GetPlayers()) do
			InstructorService.Notify(p, "Zásah splněn", "Všechny úkoly jsou hotové. Místo zásahu předejte. Průběh najdete v deníku (Tab).")
		end
	end
end

-- Napojí ovládání právě postaveného domu (volá ScenarioService)
function HouseService.Bind(house: Model)
	aloneFor = 0
	for _, part in ipairs(house:GetChildren()) do
		if part:IsA("BasePart") then
			if part:HasTag("HouseDoor") then
				bindDoor(part)
			elseif part:HasTag("HouseSafetyPoint") then
				bindEnergy(house, part)
			end
		end
	end
end

function HouseService.Init()
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < STEP then
			return
		end
		local stepDt = accum
		accum = 0.0
		local active = Workspace:FindFirstChild("ActiveScenario")
		local house = active and active:FindFirstChild("ScenarioHouse")
		if not house or not house:IsA("Model") then
			return
		end
		local people = living()
		stepGas(house, stepDt, people)
		stepSurvey(house, people)
		stepEntry(house, stepDt, people)
		stepLadders(house, stepDt, people)
		stepFires(house)
	end)
end

return HouseService
