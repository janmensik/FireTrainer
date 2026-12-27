--!strict
-- Práškový a CO2 hasicí přístroj: stříkání s omezenou náplní, dosah a zásah ohnisek,
-- a trojitá ochrana (voda, prášek, CO2) připravená u místa zásahu.
-- Účinek na jednotlivé druhy požáru počítá FireService, hodnoty jsou v Config.Extinguisher.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Zones = require(Shared:WaitForChild("Zones"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))

local FireService = require(script.Parent:WaitForChild("FireService"))
local NozzleServerService = require(script.Parent:WaitForChild("NozzleServerService"))

local ExtinguisherService = {}

local IDS = { "HasiciPrasek", "HasiciCO2" }
local STEP = 0.1
local AIM_HOLD_SEC = 0.5 -- bez nové zprávy klienta se páka sama uvolní

local aims: { [Player]: { Dir: Vector3, Time: number } } = {}

local function chargeOf(inst: Instance): number
	local v = inst:GetAttribute("Charge")
	return if typeof(v) == "number" then v else 0
end

-- Přístroj, který hasič drží v ruce
local function held(player: Player): (Tool?, string)
	local char = player.Character
	if char then
		for _, id in ipairs(IDS) do
			local tool = char:FindFirstChild(id)
			if tool and tool:IsA("Tool") then
				return tool, id
			end
		end
	end
	return nil, ""
end

-- CO2 v domě nebo v garáži vytlačuje kyslík
local function checkEnclosed(player: Player, pos: Vector3)
	if player:GetAttribute("ScbaMaskOn") == true then
		return
	end
	for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
		if zone:IsA("BasePart") and Zones.Contains(zone, pos) then
			InstructorService.TriggerRule("EXT_CO2_ENCLOSED", player)
			return
		end
	end
end

local function spray(player: Player, tool: Tool, id: string, dir: Vector3, dt: number)
	local handle = tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return
	end
	local agent = Config.Extinguisher.Agents[id]
	local charge = math.max(0, chargeOf(tool) - 100 / agent.SPRAY_SEC * dt)
	tool:SetAttribute("Charge", charge)
	tool:SetAttribute("SprayDir", dir)
	if id == "HasiciCO2" then
		checkEnclosed(player, handle.Position)
	end
	for _, node in ipairs(NozzleServerService.NodesInReach(handle.Position, dir, agent.Distance, agent.HalfAngleDeg, player.Character)) do
		FireService.ApplyAgentToPart(node, id, dt, player)
	end
	if charge <= 0 then
		InstructorService.Notify(player, "Hasicí přístroj", "Přístroj je prázdný. Vrácením do levé rolety CAS ho vyměníte za plný.")
	end
end

local function step(dt: number)
	for _, player in ipairs(Players:GetPlayers()) do
		local tool, id = held(player)
		if not tool then
			aims[player] = nil
			continue
		end
		local aim = aims[player]
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local on = aim ~= nil and os.clock() - aim.Time < AIM_HOLD_SEC and chargeOf(tool) > 0 and hum ~= nil and hum.Health > 0
		if tool:GetAttribute("Spraying") ~= on then
			tool:SetAttribute("Spraying", on)
		end
		if on and aim then
			spray(player, tool, id, aim.Dir, dt)
		end
	end
end

-- Leží nebo drží někdo do dané vzdálenosti přístroj, ve kterém ještě něco je?
local function isReady(id: string, pos: Vector3, reach: number): boolean
	local function near(at: Vector3): boolean
		return ((at - pos) * Vector3.new(1, 0, 1)).Magnitude <= reach
	end
	local active = Workspace:FindFirstChild("ActiveScenario")
	for _, model in ipairs(if active then active:GetChildren() else {}) do
		if model:IsA("Model") and model.Name == "DroppedEquipment" and model:GetAttribute("Item") == id and chargeOf(model) > 0 and near(model:GetPivot().Position) then
			return true
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local tool = char and char:FindFirstChild(id)
		if char and tool and chargeOf(tool) > 0 and near(char:GetPivot().Position) then
			return true
		end
	end
	return false
end

-- Trojitá ochrana u místa zásahu. Každá část se počítá od chvíle, kdy ji tam družstvo poprvé připravilo,
-- přístroj se pak smí použít. Dílčí stav čte ObjectiveController z atributů modelu scénáře
function ExtinguisherService.StepCover(model: Model, pos: Vector3, reach: number, water: boolean): boolean
	local function part(name: string, now: boolean): boolean
		if now and model:GetAttribute(name) ~= true then
			model:SetAttribute(name, true)
		end
		return model:GetAttribute(name) == true
	end
	local voda = part("CoverVoda", water)
	local prasek = part("CoverPrasek", isReady("HasiciPrasek", pos, reach))
	local co2 = part("CoverCO2", isReady("HasiciCO2", pos, reach))
	return voda and prasek and co2
end

function ExtinguisherService.Init()
	-- Klient posílá směr, dokud hasič tiskne páku; bez směru ji pustil
	Remotes.Get("UseExtinguisher").OnServerEvent:Connect(function(player, dir)
		if typeof(dir) == "Vector3" and dir.Magnitude > 0.01 and dir.Magnitude < 10 then
			aims[player] = { Dir = dir.Unit, Time = os.clock() }
		else
			aims[player] = nil
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		aims[player] = nil
	end)

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < STEP then
			return
		end
		local stepDt = accum
		accum = 0.0
		step(stepDt)
	end)
end

return ExtinguisherService
