--!strict
-- Průmyslový komplex (továrna): únik amoniaku (BŘ ML L.15) a planý poplach EPS.
-- Obsluhuje TOTAL STOP / CENTRAL STOP dle vyhl. č. 246/2001 Sb. od 1. 1. 2026.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Arrival = require(Shared:WaitForChild("Arrival"))
local Cordon = require(Shared:WaitForChild("Cordon"))
local Ground = require(Shared:WaitForChild("Ground"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))
local DeconBuilder = require(Core:WaitForChild("DeconBuilder"))
local FireService = require(script.Parent:WaitForChild("FireService"))
local HoseService = require(script.Parent:WaitForChild("HoseService"))
local NozzleServerService = require(script.Parent:WaitForChild("NozzleServerService"))

local FactoryService = {}

local STEP = 0.25
local logged: { [string]: boolean } = {}
local exposed: { [Player]: boolean } = {}
local rinsed = 0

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

local function updateChlorineSurvey(model: Model)
	local count = (if model:GetAttribute("PlacardSeen") == true then 1 else 0) + (if model:GetAttribute("GasMeasured") == true then 1 else 0)
	model:SetAttribute("SurveyCount", count)
	setStep(model, "SurveyDone", count == 2, "Průzkum úniku chloru dokončen (štítek 265/1017 + detektor Cl2).")
end

local function markChlorinePlacard(model: Model, player: Player)
	if model:GetAttribute("PlacardSeen") == true then
		return
	end
	model:SetAttribute("PlacardSeen", true)
	InstructorService.Notify(player, "Identifikace látky", "ADR 265 / UN 1017 — jedovatý chlor (Cl2), 2,5× těžší než vzduch.")
	InstructorService.LogEvent(string.format("%s přečetl štítek 265 / 1017 (chlor, Cl2).", player.Name))
	updateChlorineSurvey(model)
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

local function hasDeconWater(model: Model): boolean
	if model:GetAttribute("DeconWaterForce") == true then
		return true
	end
	local station = model:FindFirstChild("DeconStation")
	local inlet = station and station:FindFirstChild("DeconInlet")
	local pressure = inlet and inlet:GetAttribute("PressureBar")
	return typeof(pressure) == "number" and pressure >= 2.0
end

local function placeDecon(player: Player, target: Vector3)
	local active = Workspace:FindFirstChild("ActiveScenario")
	local model = active and active:FindFirstChild("ScenarioFactory")
	if not model or not model:IsA("Model") or not model.PrimaryPart then
		return
	end
	local mode = model:GetAttribute("Variant")
	if mode ~= "Amoniak" and mode ~= "Chlor" then
		return
	end
	local char = player.Character
	local root = char and char.PrimaryPart
	if not char or not root or not char:FindFirstChild("Dekontaminace") or (root.Position - target).Magnitude > 18 then
		return
	end
	local center = model.PrimaryPart.Position
	local out = (target - center) * Vector3.new(1, 0, 1)
	local metres = out.Magnitude / Config.STUDS_PER_METER
	local zMin = if mode == "Chlor" then Config.Factory.CHLORINE_ZONE_RADIUS else Config.Factory.ZONE_RADIUS
	local zMax = zMin + 10
	if metres < zMin or metres > zMax then
		InstructorService.Notify(player, "Dekontaminace", string.format("Stanoviště patří na hranici zóny, %d až %d m od haly. Tady je to %d m.", zMin, zMax, math.floor(metres)))
		return
	end
	local wind = active:GetAttribute("WindDirection")
	if typeof(wind) == "Vector3" and out.Unit:Dot(wind) > 0 then
		InstructorService.Notify(player, "Dekontaminace", "Tady fouká vítr od místa úniku. Postavte stanoviště na návětrné straně.")
		return
	end
	local old = model:FindFirstChild("DeconStation")
	if old then
		old:Destroy()
	end
	local ground = Ground.Snap(target)
	local station, basin = DeconBuilder.Build(model, CFrame.lookAt(ground, ground - out.Unit))
	HoseService.RefreshSockets()
	model:SetAttribute("DeconBuilt", true)
	InstructorService.LogEvent(string.format("%s postavil improvizované dekontaminační stanoviště na hranici zóny.", player.Name))
	local prompt = basin:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	prompt.PromptButtonHoldBegan:Connect(function()
		if hasDeconWater(model) then
			DeconBuilder.Spray(station, true)
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function()
		DeconBuilder.Spray(station, false)
	end)
	prompt.Triggered:Connect(function(who)
		if not exposed[who] then
			InstructorService.Notify(who, "Dekontaminace", "V zóně jste nebyli, oplach nepotřebujete.")
			return
		end
		if not hasDeconWater(model) then
			InstructorService.Notify(who, "Dekontaminace", "Dekontaminace nemá vodu. Připojte hadici C pod tlakem (spojka u čisté strany).")
			return
		end
		exposed[who] = nil
		rinsed += 1
		InstructorService.LogEvent(string.format("%s prošel oplachem na dekontaminačním stanovišti.", who.Name))
	end)
end

function FactoryService.Bind(model: Model)
	table.clear(logged)
	table.clear(exposed)
	rinsed = 0
	local mode = (model:GetAttribute("Variant") or "Amoniak") :: string
	local sealed = 0

	bindPrompt(model, "CentralStopBtn", function(player)
		if model:GetAttribute("PowerOff") == true then
			return false
		end
		model:SetAttribute("PowerOff", true)
		model:SetAttribute("PbzAlive", true)
		setStep(model, "PowerDone", true, "CENTRAL STOP aktivován: běžné spotřebiče a vedení vypnuty, PBZ zůstávají funkční (vyhl. č. 246/2001 Sb.).")
		InstructorService.Notify(player, "CENTRAL STOP (PBZ)", "Běžné spotřebiče vypnuty. EPS a nouzové osvětlení dál fungují.")
		return true
	end)

	bindPrompt(model, "TotalStopBtn", function(player)
		if model:GetAttribute("PowerOff") == true then
			return false
		end
		model:SetAttribute("PowerOff", true)
		model:SetAttribute("PbzAlive", false)
		local beacon = model:FindFirstChild("EpsBeacon")
		if beacon and beacon:IsA("BasePart") then
			beacon.Material = Enum.Material.SmoothPlastic
			beacon.Color = Color3.fromRGB(60, 60, 64)
		end
		setStep(model, "PowerDone", true, "TOTAL STOP aktivován — vypnuta naprosto veškerá elektřina včetně PBZ.")
		InstructorService.TriggerRule("FACTORY_TOTAL_STOP_WARN", player)
		return true
	end)

	bindPrompt(model, "Drain1", function(player, drain)
		local plug = player.Character and player.Character:FindFirstChild("Ucpavka")
		if not plug then
			InstructorService.Notify(player, "Vybavení", "K utěsnění vpusti vezměte rychloucpávku z pravé rolety CAS.")
			return false
		end
		plug:Destroy()
		drain.Color = Color3.fromRGB(190, 40, 36)
		drain.Material = Enum.Material.Rubber
		sealed = 1
		model:SetAttribute("DrainsSealed", sealed)
		InstructorService.LogEvent(string.format("%s utěsnil kanálovou vpusť.", player.Name))
		setStep(model, "DrainsDone", true, "Kanálová vpusť je utěsněná proti čpavkové vodě.")
		return true
	end)

	if mode == "Amoniak" then
		local valve = model:FindFirstChild("AmmoniaValve")
		local valvePrompt = valve and valve:FindFirstChildOfClass("ProximityPrompt")
		local holding = false
		if valve and valvePrompt then
			valvePrompt.PromptButtonHoldBegan:Connect(function()
				if holding then
					return
				end
				holding = true
				local dir = if model:GetAttribute("ValveDone") ~= true then -1 else 1
				task.spawn(function()
					local wheel = model:FindFirstChild("ValveWheel")
					while holding and model.Parent ~= nil and wheel and wheel:IsA("Model") do
						local dt = RunService.Heartbeat:Wait()
						wheel:PivotTo(wheel:GetPivot() * CFrame.Angles(0, dir * math.rad(300) * dt, 0))
					end
				end)
			end)
			valvePrompt.PromptButtonHoldEnded:Connect(function()
				holding = false
			end)
			valvePrompt.Triggered:Connect(function(player)
				local cloud = model:FindFirstChild("AmmoniaCloud")
				local vapor = cloud and cloud:FindFirstChild("CpevekPary")
				local pBreak = model:FindFirstChild("PipeBreak")
				local jet = pBreak and pBreak:FindFirstChild("UnikCpevku")
				local nowClosed = model:GetAttribute("ValveDone") ~= true
				if nowClosed then
					local masked = player:GetAttribute("ScbaMaskOn") == true and ((player:GetAttribute("ScbaAirBar") or 0) :: number) > 0
					if not masked then
						InstructorService.TriggerRule("AMMONIA_NO_MASK", player)
					end
					if vapor and vapor:IsA("ParticleEmitter") then
						vapor.Enabled = false
					end
					if jet and jet:IsA("ParticleEmitter") then
						jet.Enabled = false
					end
					valvePrompt.ActionText = "Otevřít ventil čpavku"
					setStep(model, "ValveDone", true, "Ventil čpavku je uzavřen.")
				else
					model:SetAttribute("ValveDone", false)
					model:SetAttribute("AllDone", false)
					model:SetAttribute("KnockdownDone", false)
					if vapor and vapor:IsA("ParticleEmitter") then
						vapor.Enabled = true
					end
					if jet and jet:IsA("ParticleEmitter") then
						jet.Enabled = true
					end
					valvePrompt.ActionText = "Uzavřít ventil čpavku (s IDP)"
					InstructorService.LogEvent("Ventil čpavku byl znovu otevřen — únik pokračuje.")
				end
			end)
		end
	elseif mode == "Chlor" then
		bindPrompt(model, "ChlorinePlacard", function(player)
			markChlorinePlacard(model, player)
			return true
		end)
		bindPrompt(model, "AdminDoor", function(player)
			setStep(model, "ShelterDone", true, "Osoby v provozní budově varovány: zavřít okna a přesunout se do horních pater (ML L.16).")
			InstructorService.Notify(player, "Varování osob (ML L.16)", "Chlor je těžší než vzduch — osoby se přesouvají do horních pater se zavřenými okny.")
			return true
		end)
		bindPrompt(model, "ChlorineLeak", function(player, leak)
			local wedge = player.Character and player.Character:FindFirstChild("TesniciKlin")
			if not wedge then
				InstructorService.Notify(player, "Vybavení", "K utěsnění úniku chloru vezměte těsnicí klín / bandáž z pravé rolety CAS.")
				return false
			end
			wedge:Destroy()
			local jet = leak:FindFirstChild("ChlorJet")
			if jet and jet:IsA("ParticleEmitter") then
				jet.Enabled = false
			end
			setStep(model, "LeakStopped", true, "Únik chloru ze sudu byl provizorně utěsněn těsnicím klínem.")
			return true
		end)
	elseif mode == "Prach" then
		-- Zásah probíhá pomocí CENTRAL STOP, mlhového proudu a termokamery
	else
		bindPrompt(model, "EpsPanel", function(player)
			if model:GetAttribute("EpsChecked") ~= true then
				setStep(model, "EpsChecked", true, "Ústředna EPS zkontrolována: poplach hlásí hlásič č. 4 (Chladírna).")
				InstructorService.Notify(player, "Ústředna EPS", "Poplach hlásí hlásič č. 4 — Chladírna. Proveďte průzkum uvnitř.")
				return false
			elseif model:GetAttribute("SurveyDone") == true then
				local beacon = model:FindFirstChild("EpsBeacon")
				if beacon and beacon:IsA("BasePart") then
					beacon.Material = Enum.Material.SmoothPlastic
					beacon.Color = Color3.fromRGB(40, 140, 60)
				end
				setStep(model, "ResetDone", true, "Planý poplach EPS potvrzen a ústředna resetována.")
				return true
			end
			InstructorService.Notify(player, "Ústředna EPS", "Nejdřív zkontrolujte čidlo č. 4 uvnitř haly.")
			return false
		end)
		bindPrompt(model, "SensorCheck", function(player)
			setStep(model, "SurveyDone", true, "Zjištěno vadné čidlo EPS č. 4 (bez kouře a bez zvýšené teploty).")
			InstructorService.Notify(player, "Průzkum EPS", "Hlásič č. 4 je vadný — žádný požár ani kouř. Resetujte ústřednu EPS.")
			return true
		end)
	end
end

function FactoryService.Init()
	Remotes.Get("PlaceEquipment").OnServerEvent:Connect(function(player, kind, cf)
		if kind == "Dekontaminace" and typeof(cf) == "CFrame" then
			placeDecon(player, cf.Position)
		end
	end)
	Remotes.Get("BinocularsSpot").OnServerEvent:Connect(function(player, target)
		local active = Workspace:FindFirstChild("ActiveScenario")
		local model = active and active:FindFirstChild("ScenarioFactory")
		if model and model:IsA("Model") and model:GetAttribute("Variant") == "Chlor" and typeof(target) == "Instance" and target.Name == "ChlorinePlacard" and target:IsDescendantOf(model) then
			markChlorinePlacard(model, player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		exposed[player] = nil
	end)

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < STEP then
			return
		end
		local stepDt = accum
		accum = 0.0
		local active = Workspace:FindFirstChild("ActiveScenario")
		local model = active and active:FindFirstChild("ScenarioFactory")
		if not model or not model:IsA("Model") or not model.PrimaryPart then
			return
		end
		local center = model.PrimaryPart.Position
		local mode = (model:GetAttribute("Variant") or "Amoniak") :: string

		local cas = Workspace:FindFirstChild("CAS")
		local chassis = cas and cas:IsA("Model") and cas.PrimaryPart
		local distM = if chassis then flatDist(chassis.Position, center) / Config.STUDS_PER_METER else 0
		model:SetAttribute("CasDistance", math.floor(distM))
		local placed = not Arrival.EnRoute() and cas ~= nil and cas:GetAttribute("Gear") == "P"
		local secured = cas ~= nil and cas:GetAttribute("ChocksPlaced") == true and cas:GetAttribute("HandbrakeSet") == true and cas:GetAttribute("BeaconsOn") == true
		local minCasDist = if mode == "FalesnyPoplach"
			then Config.Tactics.CAS_MIN_SAFE_DISTANCE
			elseif mode == "Prach" then Config.Factory.DUST_CAS_DISTANCE
			else Config.Factory.CAS_DISTANCE
		local wind = active:GetAttribute("WindDirection")
		local upwind = true
		if (mode == "Amoniak" or mode == "Chlor") and chassis and typeof(wind) == "Vector3" then
			local toCas = (chassis.Position - center) * Vector3.new(1, 0, 1)
			upwind = toCas.Magnitude > 1 and toCas.Unit:Dot(wind) < 0
			model:SetAttribute("CasUpwind", upwind)
			if placed and not upwind then
				InstructorService.TriggerRule("FACTORY_CAS_DOWNWIND")
			end
		end
		setStep(model, "CasDone", placed and secured and upwind and distM >= minCasDist, if mode == "Amoniak" or mode == "Chlor" then "CAS stojí na návětrné straně v bezpečném odstupu ≥ 50 m." else string.format("CAS stojí v bezpečném odstupu ≥ %d m.", minCasDist))

		if mode == "Amoniak" then
			local sock = model:FindFirstChild("Rukav")
			if sock and sock:IsA("Model") and typeof(wind) == "Vector3" then
				local at = sock:GetPivot().Position
				sock:PivotTo(CFrame.lookAt(at, at + wind))
			end
			local spans: { Cordon.Span } = {}
			for _, tape in ipairs(active:GetChildren()) do
				local a, b = tape:GetAttribute("From"), tape:GetAttribute("To")
				if tape.Name == "DeployedTape" and typeof(a) == "Vector3" and typeof(b) == "Vector3" then
					table.insert(spans, { A = a, B = b })
				end
			end
			local covered = Cordon.Covered(center, spans, Config.Factory.ZONE_RADIUS * Config.STUDS_PER_METER, 72)
			local zoneDone = covered >= 70
			model:SetAttribute("ZonePercent", if zoneDone then 100 else math.floor(covered / 72 * 100))
			setStep(model, "ZoneDone", zoneDone, "Nebezpečná zóna 20 m je vytyčená páskou.")

			local cloud = model:FindFirstChild("AmmoniaCloud")
			local conc = if cloud then ((cloud:GetAttribute("Concentration") or 0) :: number) else 0
			if model:GetAttribute("ValveDone") ~= true and cloud and conc < 100 then
				conc = math.min(100, conc + 8 * stepDt)
				cloud:SetAttribute("Concentration", conc)
			end
			model:SetAttribute("AmmoniaPercent", math.max(0, math.round(conc)))
			if cloud then
				local vapor = cloud:FindFirstChild("CpevekPary")
				if vapor and vapor:IsA("ParticleEmitter") then
					vapor.Enabled = model:GetAttribute("ValveDone") ~= true
					vapor.Rate = if model:GetAttribute("ValveDone") == true then 0 else math.max(0, conc * 0.55)
				end
			end
			if conc <= 5 then
				setStep(model, "KnockdownDone", true, "Páry amoniaku byly sraženy vodní mlhou.")
			elseif model:GetAttribute("KnockdownDone") == true then
				model:SetAttribute("KnockdownDone", false)
			end
			local cloudPos = if cloud and cloud:IsA("BasePart") then cloud.Position else center
			local detRadius = Config.Factory.AMMONIA_RADIUS * 1.4
			for _, p in ipairs(Players:GetPlayers()) do
				local char = p.Character
				local root = char and char.PrimaryPart
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local lel = 0
				if root and conc > 0 then
					local detDist = flatDist(root.Position, cloudPos) / Config.STUDS_PER_METER
					if detDist < detRadius then
						lel = math.clamp(math.round((1 - detDist / detRadius) * conc), 0, 100)
					end
				end
				p:SetAttribute("GasLel", lel)
				if root and hum and hum.Health > 0 and conc > 5 then
					local dM = flatDist(root.Position, center) / Config.STUDS_PER_METER
					if dM < Config.Factory.AMMONIA_RADIUS then
						exposed[p] = true
						local masked = p:GetAttribute("ScbaMaskOn") == true and ((p:GetAttribute("ScbaAirBar") or 0) :: number) > 0
						if masked then
							setStep(model, "MaskDone", true, "Hasič zasahuje v mraku amoniaku s maskou IDP.")
						else
							InstructorService.TriggerRule("AMMONIA_NO_MASK", p)
							hum:TakeDamage(Config.Factory.AMMONIA_DAMAGE * stepDt)
						end
					end
					if dM < 45 then
						setStep(model, "SurveyDone", true, "Průzkum úniku amoniaku dokončen.")
					end
				end
				if p:GetAttribute("Down") == true then
					exposed[p] = nil
				end
			end
			local deconWater = hasDeconWater(model)
			model:SetAttribute("DeconWater", deconWater)
			local deconLeft = 0
			for _ in pairs(exposed) do
				deconLeft += 1
			end
			model:SetAttribute("DeconLeft", deconLeft)
			setStep(model, "DeconDone", model:GetAttribute("DeconBuilt") == true and deconWater and rinsed > 0 and deconLeft == 0, "Hasiči, kteří byli v zóně, prošli dekontaminačním stanovištěm.")
			if model:GetAttribute("AllDone") ~= true then
				local all = true
				for _, s in ipairs({ "CasDone", "SurveyDone", "ZoneDone", "DrainsDone", "PowerDone", "MaskDone", "KnockdownDone", "ValveDone", "DeconDone" }) do
					if model:GetAttribute(s) ~= true then
						all = false
						break
					end
				end
				if all then
					setStep(model, "AllDone", true, "Únik amoniaku je zlikvidován.")
				end
			end
		elseif mode == "Chlor" then
			local sock = model:FindFirstChild("Rukav")
			if sock and sock:IsA("Model") and typeof(wind) == "Vector3" then
				local at = sock:GetPivot().Position
				sock:PivotTo(CFrame.lookAt(at, at + wind))
			end
			local spans: { Cordon.Span } = {}
			for _, tape in ipairs(active:GetChildren()) do
				local a, b = tape:GetAttribute("From"), tape:GetAttribute("To")
				if tape.Name == "DeployedTape" and typeof(a) == "Vector3" and typeof(b) == "Vector3" then
					table.insert(spans, { A = a, B = b })
				end
			end
			local covered = Cordon.Covered(center, spans, Config.Factory.CHLORINE_ZONE_RADIUS * Config.STUDS_PER_METER, 72)
			local zoneDone = covered >= 70
			model:SetAttribute("ZonePercent", if zoneDone then 100 else math.floor(covered / 72 * 100))
			setStep(model, "ZoneDone", zoneDone, "Nebezpečná zóna 30 m pro chlor je vytyčená páskou.")

			local cloud = model:FindFirstChild("ChlorineCloud")
			local conc = if cloud then ((cloud:GetAttribute("Concentration") or 0) :: number) else 0
			if model:GetAttribute("LeakStopped") ~= true and cloud and conc < 100 then
				conc = math.min(100, conc + 6 * stepDt)
				cloud:SetAttribute("Concentration", conc)
			end
			model:SetAttribute("ChlorinePercent", math.max(0, math.round(conc)))
			if cloud then
				local vapor = cloud:FindFirstChild("ChlorPary")
				if vapor and vapor:IsA("ParticleEmitter") then
					vapor.Enabled = conc > 1
					vapor.Rate = math.max(0, conc * 0.6)
				end
			end
			if conc <= 5 then
				setStep(model, "KnockdownDone", true, "Mrak plynného chloru byl zředěn vodní mlhou.")
			elseif model:GetAttribute("KnockdownDone") == true then
				model:SetAttribute("KnockdownDone", false)
			end
			local cloudPos = if cloud and cloud:IsA("BasePart") then cloud.Position else center
			local detRadius = Config.Factory.CHLORINE_RADIUS * 1.4
			for _, p in ipairs(Players:GetPlayers()) do
				local char = p.Character
				local root = char and char.PrimaryPart
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local lel = 0
				if root and conc > 0 then
					local detDist = flatDist(root.Position, cloudPos) / Config.STUDS_PER_METER
					if detDist < detRadius then
						lel = math.clamp(math.round((1 - detDist / detRadius) * conc * 0.6), 0, 100)
					end
				end
				p:SetAttribute("GasUnit", "ppm Cl2")
				p:SetAttribute("GasLel", lel)
				if root and lel >= 1 and char:FindFirstChild("DetektorPlynu") and model:GetAttribute("GasMeasured") ~= true then
					model:SetAttribute("GasMeasured", true)
					InstructorService.LogEvent("Detektor plynů naměřil koncentraci chloru (ppm Cl2).")
					updateChlorineSurvey(model)
				end
				if root and hum and hum.Health > 0 and conc > 5 then
					local dM = flatDist(root.Position, center) / Config.STUDS_PER_METER
					if dM < Config.Factory.CHLORINE_RADIUS then
						exposed[p] = true
						local masked = p:GetAttribute("ScbaMaskOn") == true and ((p:GetAttribute("ScbaAirBar") or 0) :: number) > 0
						if masked then
							setStep(model, "MaskDone", true, "Hasič zasahuje v mraku chloru s maskou IDP.")
						else
							InstructorService.TriggerRule("CHLORINE_NO_MASK", p)
							hum:TakeDamage(Config.Factory.CHLORINE_DAMAGE * stepDt)
						end
					end
				end
				if p:GetAttribute("Down") == true then
					exposed[p] = nil
				end
			end
			local deconWater = hasDeconWater(model)
			model:SetAttribute("DeconWater", deconWater)
			local deconLeft = 0
			for _ in pairs(exposed) do
				deconLeft += 1
			end
			model:SetAttribute("DeconLeft", deconLeft)
			setStep(model, "DeconDone", model:GetAttribute("DeconBuilt") == true and deconWater and rinsed > 0 and deconLeft == 0, "Hasiči, kteří byli v zóně, prošli dekontaminačním stanovištěm.")
			if model:GetAttribute("AllDone") ~= true then
				local all = true
				for _, s in ipairs({ "CasDone", "SurveyDone", "ZoneDone", "DrainsDone", "ShelterDone", "MaskDone", "LeakStopped", "KnockdownDone", "DeconDone" }) do
					if model:GetAttribute(s) ~= true then
						all = false
						break
					end
				end
				if all then
					setStep(model, "AllDone", true, "Únik chloru (UN 1017) je zlikvidován.")
				end
			end
		elseif mode == "Prach" then
			local left = 0
			for _, child in ipairs(model:GetChildren()) do
				if child:GetAttribute("IsDust") == true and FireService.IsBurning(child) then
					left += 1
				end
			end
			model:SetAttribute("FiresLeft", left)
			setStep(model, "FiresDone", left == 0, "Všechna ohniska hořlavého prachu jsou uhašená.")
			if model:GetAttribute("WaterDone") ~= true and NozzleServerService.IsChargedLineNear(center, 35) then
				setStep(model, "WaterDone", true, "Mlhový proud je připravený u haly.")
			end
			local silo = model:FindFirstChild("DustSilo")
			local duct = model:FindFirstChild("ExtractionDuct")
			for _, p in ipairs(Players:GetPlayers()) do
				p:SetAttribute("GasLel", 0)
				local char = p.Character
				local root = char and char.PrimaryPart
				if root then
					local dM = flatDist(root.Position, center) / Config.STUDS_PER_METER
					if dM < 30 then
						setStep(model, "SurveyDone", true, "Průzkum požáru hořlavých prachů dokončen.")
					end
					if dM < 18 then
						local masked = p:GetAttribute("ScbaMaskOn") == true and ((p:GetAttribute("ScbaAirBar") or 0) :: number) > 0
						if masked then
							setStep(model, "MaskDone", true, "Hasič zasahuje v hale s maskou IDP.")
						end
					end
					if model:GetAttribute("FiresDone") == true and char:FindFirstChild("Termokamera") then
						local nearSilo = silo and silo:IsA("BasePart") and (root.Position - silo.Position).Magnitude < 22
						local nearDuct = duct and duct:IsA("BasePart") and (root.Position - duct.Position).Magnitude < 22
						if nearSilo or nearDuct then
							setStep(model, "ThermalDone", true, "Silo i odsávací potrubí zkontrolováno termokamerou (ML P.34).")
						end
					end
				end
			end
			if model:GetAttribute("AllDone") ~= true then
				local all = true
				for _, s in ipairs({ "CasDone", "SurveyDone", "PowerDone", "MaskDone", "WaterDone", "FiresDone", "ThermalDone" }) do
					if model:GetAttribute(s) ~= true then
						all = false
						break
					end
				end
				if all then
					setStep(model, "AllDone", true, "Požár hořlavých prachů je zlikvidován.")
				end
			end
		else
			for _, p in ipairs(Players:GetPlayers()) do
				p:SetAttribute("GasLel", 0)
			end
			if model:GetAttribute("AllDone") ~= true and model:GetAttribute("CasDone") == true and model:GetAttribute("EpsChecked") == true and model:GetAttribute("SurveyDone") == true and model:GetAttribute("ResetDone") == true then
				setStep(model, "AllDone", true, "Planý poplach EPS vyřešen, objekt předán uživateli.")
			end
		end
	end)
end

return FactoryService
