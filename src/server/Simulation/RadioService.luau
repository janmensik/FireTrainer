--!strict
-- Vysílačka velitele: kódy typických činností, hlášení po průzkumu a přivolání dalších složek přes KOPIS.
-- Stav je v atributech složky ReplicatedStorage.Radio (Reported_…, Called_…, Here_…, Busy), její děti jsou přepis provozu.
-- Kdo smí vysílat a co hlášení znamenají, určuje RadioCatalog.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arrival = require(Shared:WaitForChild("Arrival"))
local Config = require(Shared:WaitForChild("Config"))
local RadioCatalog = require(Shared:WaitForChild("RadioCatalog"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))
local ServiceVehicle = require(Core:WaitForChild("ServiceVehicle"))
local TrafficService = require(script.Parent:WaitForChild("TrafficService"))

local RadioService = {}

local STEP = 0.25
local KEEP_LINES = 40
local TITLE = "Vysílačka"

export type Handler = {
	Model: string, -- model scénáře, ve kterém si příjezd složky řídí scénář sám
	Here: string, -- atribut modelu, který scénář nastaví, až je složka na místě
	Call: (player: Player?) -> boolean, -- vyšle složku, false = nejde to
}
local handlers: { [string]: { Handler } } = {}

local folder: Folder
local run = 0 -- roste s každým scénářem, rozběhnuté hovory a příjezdy z minulého se zahodí
local lineCount = 0
local staged = 0.0 -- s od zaparkování CAS
local waiting = 0.0 -- s, po které je zraněný venku a sanitka není přivolaná
local firesAtStart = 0
local clearTraffic: (player: Player?) -> ()

-- Scénář si příjezd složky řídí sám místo obecného vozu, který zaparkuje na krajnici
function RadioService.SetHandler(serviceId: string, handler: Handler)
	assert(RadioCatalog.FindService(serviceId), "Neznámá složka: " .. serviceId)
	handlers[serviceId] = handlers[serviceId] or {}
	table.insert(handlers[serviceId], handler)
end

local function handlerFor(serviceId: string): (Handler?, Instance?)
	local active = Workspace:FindFirstChild("ActiveScenario")
	for _, handler in ipairs(handlers[serviceId] or {}) do
		local model = active and active:FindFirstChild(handler.Model)
		if model then
			return handler, model
		end
	end
	return nil, nil
end

local function running(): boolean
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	return simState ~= nil and simState:GetAttribute("Phase") == "Running"
end

local function say(speaker: string, text: string)
	lineCount += 1
	local line = Instance.new("StringValue")
	line.Name = string.format("%04d", lineCount)
	line.Value = text
	line:SetAttribute("Speaker", speaker)
	line.Parent = folder
	local old = folder:FindFirstChild(string.format("%04d", lineCount - KEEP_LINES))
	if old then
		old:Destroy()
	end
end

local function markReported(key: string)
	folder:SetAttribute("Reported_" .. key, true)
end

local function setHere(service: RadioCatalog.Service)
	if RadioCatalog.IsHere(service.Id) then
		return
	end
	folder:SetAttribute("Here_" .. service.Id, true)
	say(service.Title, service.Here)
	InstructorService.LogEvent(service.Here)
	if service.Id == "Police" then
		local active = Workspace:FindFirstChild("ActiveScenario")
		local van = active and active:FindFirstChild("Police")
		if van and van:IsA("Model") and van.PrimaryPart and not van.PrimaryPart:FindFirstChild("VykazatAuta") then
			local p = Instance.new("ProximityPrompt")
			p.Name = "VykazatAuta"
			p.ActionText = "Požádat o vykázání vozidel a uzavření silnice"
			p.ObjectText = "Hlídka Policie ČR"
			p.HoldDuration = 0.6
			p.MaxActivationDistance = 12
			p.RequiresLineOfSight = false
			p.Parent = van.PrimaryPart
			p.Triggered:Connect(function(who)
				clearTraffic(who)
				p.Enabled = false
			end)
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		InstructorService.Notify(player, service.Title, service.Here)
	end
end

-- Pošle vůz složky na místo; instant ho postaví rovnou, bez jízdy (automatické testy)
function RadioService.Send(service: RadioCatalog.Service, instant: boolean?)
	local active = Workspace:FindFirstChild("ActiveScenario")
	if not active or RadioCatalog.IsHere(service.Id) then
		return
	end
	folder:SetAttribute("Called_" .. service.Id, true)
	local wanted = active:GetAttribute("Spot_" .. service.Id)
	local place = if typeof(wanted) == "CFrame" then wanted else nil
	if instant then
		ServiceVehicle.Place(active, service.Id, service.Vehicle, place)
		setHere(service)
		return
	end
	local arrived, reached = ServiceVehicle.Drive(active, service.Id, service.Vehicle, place)
	if not arrived then
		return
	end
	setHere(service)
	if not reached then
		local text = service.Title .. ": vůz zastavil před uzávěrou, kužely nebo páska mu nedovolily dojet blíž."
		InstructorService.LogEvent(text)
		for _, player in ipairs(Players:GetPlayers()) do
			InstructorService.Notify(player, "Uzavřený příjezd", text)
		end
	end
end

-- Hovor s KOPIS: žádost o spojení kódem 09, výzva, zpráva, potvrzení. Po dobu hovoru je vysílačka obsazená.
local function talk(message: string, answer: string, after: () -> ())
	local mine = run
	folder:SetAttribute("Busy", true)
	say("Velitel", RadioCatalog.REQUEST.Code .. " " .. RadioCatalog.REQUEST.Text)
	task.spawn(function()
		for _, line in ipairs({ { "KOPIS", "Velitel zásahu, zde KOPIS, příjem." }, { "Velitel", "KOPIS, zde velitel zásahu. " .. message .. " Příjem." }, { "KOPIS", answer } }) do
			task.wait(Config.Radio.TALK_SEC)
			if run ~= mine then
				return
			end
			say(line[1], line[2])
		end
		folder:SetAttribute("Busy", false)
		after()
	end)
end

local function sendStatus(code: string, text: string)
	say("Velitel", code .. " " .. text)
	say("KOPIS", "Kód " .. code .. " přijat.")
	InstructorService.LogEvent(string.format("Velitel hlásí KOPIS: %s %s.", code, text))
end

local function firesLeft(model: Model): number?
	local left = model:GetAttribute("FiresLeft")
	return if typeof(left) == "number" then left else nil
end

local function isLocalized(model: Model): boolean
	if model.Name == "ScenarioFactory" then
		local v = model:GetAttribute("Variant")
		if v == "Chlor" then
			return model:GetAttribute("LeakStopped") == true or model:GetAttribute("KnockdownDone") == true
		elseif v == "Prach" then
			local left = firesLeft(model)
			return model:GetAttribute("FiresDone") == true or (left ~= nil and left <= 1)
		end
		return model:GetAttribute("ValveDone") == true or model:GetAttribute("KnockdownDone") == true
	end
	local left = firesLeft(model)
	if model:GetAttribute("FiresDone") == true then
		return true
	end
	-- Hořící plyn s otevřeným přívodem se může znovu rozšířit
	return left ~= nil and firesAtStart > 0 and left <= firesAtStart * Config.Radio.LOCALIZED_SHARE and model:GetAttribute("GasOn") ~= true
end

-- GasDone a BatteryDone mají jen některé scénáře, jinde atribut chybí
local function isLiquidated(model: Model): boolean
	if model.Name == "ScenarioFactory" then
		local v = model:GetAttribute("Variant")
		if v == "Chlor" then
			return model:GetAttribute("LeakStopped") == true and model:GetAttribute("KnockdownDone") == true
		elseif v == "Prach" then
			return model:GetAttribute("FiresDone") == true
		end
		return model:GetAttribute("ValveDone") == true and model:GetAttribute("KnockdownDone") == true
	end
	return model:GetAttribute("FiresDone") == true
		and model:GetAttribute("GasDone") ~= false
		and model:GetAttribute("BatteryDone") ~= false
		and (model:GetAttribute("Variant") ~= "Acetylen" or model:GetAttribute("BottleDone") == true)
end

local function victimWaits(model: Model): boolean
	local victim = model:FindFirstChild("Victim")
	return victim ~= nil and victim:GetAttribute("Rescued") ~= true
end

-- Vrátí důvod, proč hlášení teď podat nejde; rule = chyba, kterou zapíše instruktor
local function refuse(code: string, profile: RadioCatalog.Profile, model: Model): (string?, string?)
	if RadioCatalog.Reported(code) then
		return "Kód " .. code .. " už KOPIS přijalo.", nil
	elseif code ~= "02" and not RadioCatalog.Reported("02") then
		return "Nejdřív ohlaste příjezd na místo (02).", nil
	elseif code == "02" then
		return nil, nil
	elseif not RadioCatalog.Reported("Survey") then
		return "Nejdřív ohlaste výsledek průzkumu.", nil
	elseif code == "05" then
		return if RadioCatalog.Reported("Handover") then nil else "Před odjezdem předejte místo zásahu.", nil
	elseif profile.HandedToUnit then
		local msg = if profile.Id == "GasPipe"
			then "U úniku plynu přebírá místo distributor plynu, lokalizaci a likvidaci ohlásí po uzavření."
			elseif profile.Id == "Factory" then "U planého poplachu EPS se lokalizace ani likvidace požáru nehlásí — předejte objekt (58) a ohlaste odjezd (05)."
			elseif profile.Id == "Crash" then "U dopravní nehody bez požáru se lokalizace ani likvidace požáru nehlásí — předejte místo Policii ČR (59) a ohlaste odjezd (05)."
			else "U úniku látky přebírá místo předurčená jednotka, likvidaci ohlásí ona."
		return msg, nil
	elseif code == "03" then
		return nil, if isLocalized(model) then nil else "RADIO_LOCALIZED_EARLY"
	elseif not RadioCatalog.Reported("03") then
		return "Nejdřív ohlaste lokalizaci (03).", nil
	elseif code == "04" then
		return nil, if isLiquidated(model) then nil else "RADIO_LIQUIDATED_EARLY"
	end
	-- Kódy 57 až 59: předání místa
	if RadioCatalog.Reported("Handover") then
		return "Předání místa už je ohlášené.", nil
	elseif not RadioCatalog.Reported("04") then
		return "Místo se předává až po likvidaci (04).", nil
	elseif victimWaits(model) then
		return "Zraněná osoba ještě není předaná záchranné službě.", nil
	elseif code == "59" and not RadioCatalog.IsHere("Police") then
		return "Policie ČR na místě není, nejdřív ji přivolejte.", nil
	end
	return nil, nil
end

local function onStatus(player: Player, code: string, profile: RadioCatalog.Profile, model: Model)
	local status = RadioCatalog.FindStatus(code)
	if not status then
		return
	end
	local reason, rule = refuse(code, profile, model)
	if reason then
		InstructorService.Notify(player, TITLE, reason)
		return
	elseif rule then
		InstructorService.TriggerRule(rule)
		return
	end
	sendStatus(status.Code, status.Text)
	markReported(code)
	if code == "57" or code == "58" or code == "59" then
		markReported("Handover")
	elseif code == "05" then
		for _, member in ipairs(Players:GetPlayers()) do
			InstructorService.Notify(member, "Konec zásahu", "Odjezd z místa je ohlášený. Průběh najdete v deníku (Tab), další scénář v Menu.")
		end
	end
end

local function onSurvey(player: Player, situationId: any, persons: any, profile: RadioCatalog.Profile, model: Model)
	local situation = RadioCatalog.FindSituation(situationId)
	if not situation or typeof(persons) ~= "boolean" then
		return
	end
	if RadioCatalog.Reported("Survey") then
		InstructorService.Notify(player, TITLE, "Výsledek průzkumu už KOPIS má.")
	elseif not RadioCatalog.Reported("02") then
		InstructorService.Notify(player, TITLE, "Nejdřív ohlaste příjezd na místo (02).")
	elseif profile.Survey and model:GetAttribute(profile.Survey) ~= true then
		InstructorService.Notify(player, TITLE, "Průzkum ještě není hotový, podívejte se do přehledu kroků.")
	elseif situation.Id ~= profile.Situation or persons ~= (model:FindFirstChild("Victim") ~= nil) then
		InstructorService.TriggerRule("RADIO_SURVEY_WRONG")
	else
		local text = situation.Text .. (if persons then ", na místě je ohrožená osoba." else ", bez ohrožených osob.")
		local reply = "Velitel zásahu, KOPIS rozumí. Další složky přivolejte podle potřeby. Konec."
		if profile.Id == "Incident" then
			reply = "Velitel zásahu, KOPIS rozumí. Látka UN 1789, Kemler 80: kyselina chlorovodíková (žíravá kapalina, prudce dráždí dýchací cesty a poleptává pokožku). Použijte IDP, vytyčte zónu 15 m a dekontaminaci s vodou. Konec."
		elseif profile.Id == "GasPipe" then
			reply = "Velitel zásahu, KOPIS rozumí. Zemní plyn (UN 1971, výbušný se vzduchem). Nehaste, vylučte zdroje zapálení, měřte % DMV a přivolejte technika plynu (24). Konec."
		elseif profile.Id == "Factory" and model:GetAttribute("Variant") == "Amoniak" then
			reply = "Velitel zásahu, KOPIS rozumí. Amoniak (UN 1005, Kemler 268 — toxický žíravý plyn lehčí než vzduch). Utěsněte kanalizaci, použijte CENTRAL STOP, srážejte páry mlhou a pracujte v IDP. Konec."
		elseif profile.Id == "Factory" and model:GetAttribute("Variant") == "Chlor" then
			reply = "Velitel zásahu, KOPIS rozumí. Chlor (UN 1017, Kemler 265 — jedovatý plyn 2,5× těžší než vzduch). Vytyčte zónu 30 m, nestříkejte vodu na kapalnou louži, přesuňte osoby do horních pater a utěsněte únik i kanalizaci. Konec."
		elseif profile.Id == "Factory" and model:GetAttribute("Variant") == "Prach" then
			reply = "Velitel zásahu, KOPIS rozumí. Požár hořlavých prachů (ML P.34). Vypněte odsávání (CENTRAL STOP), zákaz plného proudu, hasicích přístrojů i PPV — hrozí výbuch prachu! Haste jen roztříštěným / mlhovým proudem. Konec."
		elseif profile.Id == "Factory" and model:GetAttribute("Variant") == "FalesnyPoplach" then
			reply = "Velitel zásahu, KOPIS rozumí. Planý poplach EPS potvrzen, zaznamenáváme vadné čidlo. Konec."
		elseif profile.Id == "Crash" then
			reply = "Velitel zásahu, KOPIS rozumí. Dopravní nehoda osobního vozu s únikem kapalin. Zajistěte místo, stabilizujte vozidlo klíny, odpojte 12 V baterii, zasypejte únik sorbentem ze střešní bedny a předejte místo Policii ČR (59). Konec."
		elseif profile.Id == "Garage" and model:GetAttribute("Variant") == "Acetylen" then
			reply = "Velitel zásahu, KOPIS rozumí. Pozor na acetylen (UN 1001, třída 2.1 — extrémně hořlavý plyn): hrozí tepelný rozklad a výbuch i po uhašení ohně! Láhev chlaďte z krytu a hlídejte teplotu termokamerou. Konec."
		end
		talk(text, reply, function()
			markReported("Survey")
			InstructorService.LogEvent("Velitel hlásí KOPIS výsledek průzkumu: " .. text)
		end)
	end
end

local function onCall(player: Player, service: RadioCatalog.Service)
	if RadioCatalog.Called(service.Id) then
		InstructorService.Notify(player, TITLE, service.Title .. (if RadioCatalog.IsHere(service.Id) then " už je na místě." else " už je na cestě."))
		return
	end
	folder:SetAttribute("Called_" .. service.Id, true)
	talk(service.Request, "Velitel zásahu, KOPIS rozumí, posílám. Konec.", function()
		InstructorService.LogEvent("Velitel přivolal: " .. service.Title .. ".")
		local handler = handlerFor(service.Id)
		if handler then
			if not handler.Call(player) then
				folder:SetAttribute("Called_" .. service.Id, nil)
			end
			return
		end
		local mine = run
		task.wait(service.DelaySec)
		if run == mine then
			RadioService.Send(service)
		end
	end)
end

-- Příjezd složky na místo ohlásí velitel jejím kódem
clearTraffic = function(player: Player?)
	if not RadioCatalog.IsHere("Police") then
		if player then
			InstructorService.Notify(player, TITLE, "Policie ČR ještě není na místě, nejdřív ji přivolejte.")
		end
		return
	end
	local traffic = ReplicatedStorage:FindFirstChild("Traffic")
	if traffic and traffic:GetAttribute("PoliceCleared") == true then
		if player then
			InstructorService.Notify(player, TITLE, "Policie ČR už komunikaci uzavřela a vyklízí provoz.")
		end
		return
	end
	TrafficService.PoliceClear()
	say("Velitel", "Policie ČR, žádám o vykázání civilních vozidel z prostoru a uzavření komunikace dál od místa.")
	say("Policie ČR", "Rozumím, komunikaci uzavíráme dál od místa a vykazujeme stojící vozidla pryč. Složky IZS pustíme.")
	InstructorService.LogEvent("Policie ČR uzavřela komunikaci dál od místa a vykazuje civilní vozidla pryč.")
end

local function onArrived(player: Player, service: RadioCatalog.Service)
	if RadioCatalog.Reported(service.Code) then
		InstructorService.Notify(player, TITLE, "Kód " .. service.Code .. " už KOPIS přijalo.")
	elseif RadioCatalog.IsHere(service.Id) then
		sendStatus(service.Code, service.Title .. " na místě zásahu")
		markReported(service.Code)
	end
end

local function onAction(player: Player, action: any, a: any, b: any)
	local profile, model = RadioCatalog.Current()
	if not running() or not profile or not model then
		return
	end
	if not RadioCatalog.CanUse(player) then
		InstructorService.Notify(player, TITLE, "Vysílačku má velitel zásahu.")
	elseif Arrival.EnRoute() then
		InstructorService.Notify(player, TITLE, "Jednotka je ještě na cestě. Hlásit můžete, až CAS zastaví a řidič zařadí P.")
	elseif folder:GetAttribute("Busy") == true then
		InstructorService.Notify(player, TITLE, "Probíhá hovor s KOPIS, počkejte na jeho konec.")
	elseif action == "Status" and typeof(a) == "string" then
		onStatus(player, a, profile, model)
	elseif action == "Survey" then
		onSurvey(player, a, b, profile, model)
	elseif action == "ClearTraffic" then
		clearTraffic(player)
	else
		local service = RadioCatalog.FindService(a)
		if service and action == "Call" then
			onCall(player, service)
		elseif service and action == "Arrived" then
			onArrived(player, service)
		end
	end
end

local function step(dt: number)
	local profile, model = RadioCatalog.Current()
	if not profile or not model or Arrival.EnRoute() then
		return
	end
	firesAtStart = math.max(firesAtStart, firesLeft(model) or 0)
	-- Složky, jejichž příjezd řídí scénář
	for _, service in ipairs(RadioCatalog.Services) do
		local handler, site = handlerFor(service.Id)
		if handler and site and site:GetAttribute(handler.Here) == true then
			folder:SetAttribute("Called_" .. service.Id, true)
			setHere(service)
		end
	end
	if profile.HandedToUnit and model:GetAttribute("AllDone") == true and not RadioCatalog.Reported("Handover") then
		markReported("Handover")
		say("Velitel", profile.HandoverText or "Místo zásahu předáno.")
	end
	staged += dt
	if staged >= Config.Radio.ARRIVAL_REMIND_SEC and staged - dt < Config.Radio.ARRIVAL_REMIND_SEC and not RadioCatalog.Reported("02") then
		InstructorService.TriggerRule("RADIO_ARRIVAL_MISSING")
	end
	local victim = model:FindFirstChild("Victim")
	if victim and victim:GetAttribute("OutOfDanger") == true and victimWaits(model) and not RadioCatalog.Called("Ambulance") then
		waiting += dt
		if waiting >= Config.Radio.AMBULANCE_REMIND_SEC then
			InstructorService.TriggerRule("RADIO_NO_AMBULANCE")
		end
	end
end

-- Nový scénář: prázdný přepis, žádná složka není přivolaná (volá ScenarioService)
function RadioService.Reset()
	run += 1
	lineCount, staged, waiting, firesAtStart = 0, 0, 0, 0
	ServiceVehicle.Reset()
	folder:ClearAllChildren()
	for name in pairs(folder:GetAttributes()) do
		folder:SetAttribute(name, nil)
	end
end

function RadioService.Init()
	folder = Instance.new("Folder")
	folder.Name = "Radio"
	folder.Parent = ReplicatedStorage

	Remotes.Get("RadioAction").OnServerEvent:Connect(onAction)

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum >= STEP then
			if running() then
				step(accum)
			end
			accum = 0.0
		end
	end)
end

return RadioService
