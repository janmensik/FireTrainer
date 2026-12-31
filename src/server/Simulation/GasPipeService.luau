--!strict
-- Únik plynu z poškozeného plynovodu / výkopu (BŘ ML P.45, N.16)

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Arrival = require(Shared:WaitForChild("Arrival"))
local Cordon = require(Shared:WaitForChild("Cordon"))
local RadioCatalog = require(Shared:WaitForChild("RadioCatalog"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))

local ExtinguisherService = require(script.Parent:WaitForChild("ExtinguisherService"))
local NozzleServerService = require(script.Parent:WaitForChild("NozzleServerService"))

local GasPipeService = {}

local STEP = 0.25
local logged: { [string]: boolean } = {}

local function setStep(model: Model, step: string, done: boolean, msg: string?)
	model:SetAttribute(step, done)
	if done and msg and not logged[step] then
		logged[step] = true
		InstructorService.LogEvent(msg)
	end
end

local function flatDist(a: Vector3, b: Vector3): number
	return ((a - b) * Vector3.new(1, 0, 1)).Magnitude
end

local function bindPrompt(model: Model, name: string, fn: (Player, BasePart) -> boolean)
	local part = model:FindFirstChild(name)
	local prompt = part and part:FindFirstChildOfClass("ProximityPrompt")
	if part and part:IsA("BasePart") and prompt then
		prompt.Triggered:Connect(function(player)
			if prompt.Enabled and fn(player, part) then
				prompt.Enabled = false
			end
		end)
	end
end

local function closeGasValve(model: Model, player: Player): boolean
	if not RadioCatalog.IsHere("Gas") then
		InstructorService.Notify(player, "Plynovod", "Plynovod uzavírejte až po příjezdu technika plynáren (vysílačka, kód 24).")
		return false
	end
	if model:GetAttribute("ValveDone") == true then
		return true
	end
	model:SetAttribute("Leaking", false)
	local leak = model:FindFirstChild("LeakPoint")
	local jet = leak and leak:FindFirstChild("UnikPlynu")
	if jet and jet:IsA("ParticleEmitter") then
		jet.Enabled = false
	end
	setStep(model, "ValveDone", true, "Technik plynáren uzavřel přívod plynu na vzdáleném uzávěru — únik zastaven.")
	return true
end

function GasPipeService.Bind(model: Model)
	table.clear(logged)
	local safetyCount = 0
	local function addSafety(player: Player, text: string)
		safetyCount += 1
		model:SetAttribute("SafetyCount", safetyCount)
		InstructorService.LogEvent(string.format("%s: %s", player.Name, text))
		if safetyCount >= 2 then
			setStep(model, "SafetyDone", true, "Zdroje zapálení vypnuty a obyvatelé evakuováni.")
		end
	end
	bindPrompt(model, "PowerBox", function(player)
		addSafety(player, "vypnul elektřinu v domě.")
		return true
	end)
	bindPrompt(model, "HomeDoor", function(player)
		addSafety(player, "varoval a evakuoval obyvatele domu.")
		return true
	end)
end

function GasPipeService.Init()
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < STEP then
			return
		end
		accum = 0.0
		local active = Workspace:FindFirstChild("ActiveScenario")
		local model = active and active:FindFirstChild("ScenarioGasPipe")
		if not model or not model:IsA("Model") or not model.PrimaryPart then
			return
		end
		local center = model.PrimaryPart.Position
		local leaking = model:GetAttribute("Leaking") == true
		local wind = active:GetAttribute("WindDirection")
		local cas = Workspace:FindFirstChild("CAS")
		local chassis = cas and cas:IsA("Model") and cas.PrimaryPart
		local distM = if chassis then flatDist(chassis.Position, center) / Config.STUDS_PER_METER else 0
		model:SetAttribute("CasDistance", math.floor(distM))
		local placed = not Arrival.EnRoute() and cas ~= nil and cas:GetAttribute("Gear") == "P"
		local secured = cas ~= nil and cas:GetAttribute("ChocksPlaced") == true and cas:GetAttribute("HandbrakeSet") == true and cas:GetAttribute("BeaconsOn") == true
		local upwind = false
		if chassis and typeof(wind) == "Vector3" then
			local toCas = (chassis.Position - center) * Vector3.new(1, 0, 1)
			upwind = toCas.Magnitude > 1 and toCas.Unit:Dot(wind) < 0
		end
		model:SetAttribute("CasUpwind", upwind)
		if placed and distM < Config.GasPipe.CAS_DISTANCE then
			InstructorService.TriggerRule("GASPIPE_CAS_CLOSE")
		end
		if placed and not upwind then
			InstructorService.TriggerRule("GASPIPE_CAS_DOWNWIND")
		end
		setStep(model, "CasDone", placed and secured and upwind and distM >= Config.GasPipe.CAS_DISTANCE, "CAS stojí na návětrné straně v bezpečném odstupu ≥ 50 m.")

		-- Uzavřená silnice
		local traffic = ReplicatedStorage:FindFirstChild("Traffic")
		local closed = (if traffic and traffic:GetAttribute("ClosedPlus") == true then 1 else 0) + (if traffic and traffic:GetAttribute("ClosedMinus") == true then 1 else 0)
		model:SetAttribute("RoadClosed", closed)
		setStep(model, "RoadDone", closed == 2, "Silnice je uzavřená v obou směrech.")

		-- Vytyčení zóny páskou
		local spans: { Cordon.Span } = {}
		for _, tape in ipairs(active:GetChildren()) do
			local a, b = tape:GetAttribute("From"), tape:GetAttribute("To")
			if tape.Name == "DeployedTape" and typeof(a) == "Vector3" and typeof(b) == "Vector3" then
				table.insert(spans, { A = a, B = b })
			end
		end
		local covered = Cordon.Covered(center, spans, Config.GasPipe.ZONE_RADIUS * Config.STUDS_PER_METER, 72)
		local zoneDone = covered >= 70
		model:SetAttribute("ZonePercent", if zoneDone then 100 else math.floor(covered / 72 * 100))
		setStep(model, "ZoneDone", zoneDone, "Nebezpečná zóna 25 m je vytyčená páskou.")

		-- Ochranný proud a přístroje
		if model:GetAttribute("CoverDone") ~= true then
			local reach = (Config.GasPipe.ZONE_RADIUS + 10) * Config.STUDS_PER_METER
			setStep(model, "CoverDone", ExtinguisherService.StepCover(model, center, reach, NozzleServerService.IsChargedLineNear(center, reach)), "Ochranné hasební prostředky jsou připravené.")
		end

		-- Technik plynu
		local gasHere = RadioCatalog.IsHere("Gas")
		setStep(model, "GasTechHere", gasHere, "Technik distributora plynu je na místě — uzavření plynu domluvte u vozu plynáren.")
		if gasHere and model:GetAttribute("ValveDone") ~= true then
			local gasVan = active:FindFirstChild("Gas")
			local target = if gasVan and gasVan:IsA("Model") then gasVan.PrimaryPart else nil
			if target and not target:FindFirstChild("GasClosePrompt") then
				local p = Instance.new("ProximityPrompt")
				p.Name = "GasClosePrompt"
				p.ActionText = "Uzavřít přívod plynu (technik plynáren)"
				p.ObjectText = "Vůz plynáren (24) — uzavření mimo zónu"
				p.HoldDuration = 0.8
				p.MaxActivationDistance = 12
				p.RequiresLineOfSight = false
				p.Parent = target
				p.Triggered:Connect(function(player)
					if closeGasValve(model, player) then
						p.Enabled = false
					end
				end)
			end
		end

		-- Větrný rukáv
		local sock = model:FindFirstChild("Rukav")
		if sock and sock:IsA("Model") and typeof(wind) == "Vector3" then
			local at = sock:GetPivot().Position
			sock:PivotTo(CFrame.lookAt(at, at + wind))
		end

		-- Výpočet % DMV (LEL) pro každého hráče
		for _, p in ipairs(Players:GetPlayers()) do
			local char = p.Character
			local root = char and char.PrimaryPart
			local lel = 0
			if root and leaking then
				local dM = flatDist(root.Position, center) / Config.STUDS_PER_METER
				if dM < Config.GasPipe.LEL_RADIUS then
					local factor = 1 - dM / Config.GasPipe.LEL_RADIUS
					if typeof(wind) == "Vector3" then
						local toP = (root.Position - center) * Vector3.new(1, 0, 1)
						if toP.Magnitude > 1 and toP.Unit:Dot(wind) > 0.2 then
							factor = math.min(1, factor * 1.35)
						end
					end
					lel = math.round(factor * 100)
				end
				if lel >= 10 and char:FindFirstChild("DetektorPlynu") then
					setStep(model, "MeasureDone", true, "Koncentrace plynu změřena detektorem (% DMV).")
				end
				if lel >= 30 then
					local masked = p:GetAttribute("ScbaMaskOn") == true and ((p:GetAttribute("ScbaAirBar") or 0) :: number) > 0
					if masked then
						setStep(model, "MaskDone", true, "Hasič vstoupil do zóny s maskou IDP.")
					else
						InstructorService.TriggerRule("GASPIPE_NO_MASK", p)
					end
				end
			end
			p:SetAttribute("GasLel", lel)
		end

		-- Dokončení zásahu
		if model:GetAttribute("AllDone") ~= true then
			local all = true
			for _, s in ipairs({ "CasDone", "RoadDone", "MeasureDone", "ZoneDone", "MaskDone", "SafetyDone", "CoverDone", "GasTechHere", "ValveDone" }) do
				if model:GetAttribute(s) ~= true then
					all = false
					break
				end
			end
			if all then
				setStep(model, "AllDone", true, "Únik plynu je zastavený a místo předáno plynárnám.")
			end
		end
	end)
end

return GasPipeService
