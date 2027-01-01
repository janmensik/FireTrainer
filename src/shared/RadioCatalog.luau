--!strict
-- Vysílačka velitele: hlášení na KOPIS, složky, které jde přivolat, a co který scénář vyžaduje.
-- Čísla kódů typických činností (statusů) jsou z Řádu rádiových komunikací HZS ČR (2020), příloha č. 3,
-- obsah hlášení z vyhlášky č. 247/2001 Sb., § 24 a § 15 (lokalizace a likvidace).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

export type Status = { Code: string, Text: string, Button: string }
export type Service = {
	Id: string,
	Title: string,
	Request: string, -- co velitel řekne na KOPIS
	Code: string, -- status příjezdu na místo
	Here: string, -- zpráva po příjezdu
	DelaySec: number, -- od konce hovoru do příjezdu na silnici (zkrácený čas)
	Vehicle: string, -- vzhled vozu ve VanBuilder.Styles, "Truck" = vůz jednotky PO
}
export type Situation = { Id: string, Text: string }
export type Profile = {
	Id: string,
	Variant: string?,
	Model: string, -- model scénáře ve Workspace.ActiveScenario
	Situation: string, -- správný výsledek průzkumu
	Survey: string?, -- atribut modelu, bez kterého průzkum není hotový
	HandedToUnit: boolean?, -- místo přebírá předurčená jednotka, lokalizace a likvidace požáru se nehlásí
	HandoverText: string?, -- text hlášení při automatickém předání místa
	HandoverStep: string?, -- název kroku předání ve vysílačce
}
export type Step = { Key: string, Text: string }

local RadioCatalog = {}

RadioCatalog.REQUEST = { Code = "09", Text = "Žádost o spojení s KOPIS", Button = "" } :: Status

RadioCatalog.Statuses = {
	{ Code = "02", Text = "Příjezd na místo zásahu", Button = "Příjezd na místo" },
	{ Code = "03", Text = "Lokalizace", Button = "Lokalizace" },
	{ Code = "04", Text = "Likvidace", Button = "Likvidace" },
	{ Code = "57", Text = "Místo události předáno majiteli", Button = "Předáno majiteli" },
	{ Code = "58", Text = "Místo události předáno uživateli", Button = "Předáno uživateli" },
	{ Code = "59", Text = "Místo události předáno PČR", Button = "Předáno Policii ČR" },
	{ Code = "05", Text = "Odjezd z místa zásahu", Button = "Odjezd z místa" },
} :: { Status }

-- Další složku stačí přidat sem, vzhled vozu do VanBuilder.Styles
RadioCatalog.Services = {
	{
		Id = "Ambulance",
		Title = "Záchranná služba",
		Request = "Na místo potřebuji zdravotnickou záchrannou službu.",
		Code = "22",
		Here = "Sanitka je na místě. Nosítka jsou připravená za vozem.",
		DelaySec = 25,
		Vehicle = "Ambulance",
	},
	{
		Id = "Police",
		Title = "Policie ČR",
		Request = "Na místo potřebuji hlídku Policie ČR.",
		Code = "21",
		Here = "Hlídka Policie ČR je na místě. Po zásahu jí můžete místo předat.",
		DelaySec = 25,
		Vehicle = "Police",
	},
	{
		Id = "Hazmat",
		Title = "Hasiči: nebezpečné látky",
		Request = "Na místo potřebuji jednotku předurčenou na nebezpečné látky.",
		Code = "20",
		Here = "Předurčená jednotka na nebezpečné látky je na místě.",
		DelaySec = 45,
		Vehicle = "Truck",
	},
	{
		Id = "Electric",
		Title = "Technik elektřiny",
		Request = "Na místo potřebuji technika distributora elektrické energie.",
		Code = "25",
		Here = "Technik distributora elektřiny je na místě.",
		DelaySec = 30,
		Vehicle = "Electric",
	},
	{
		Id = "Gas",
		Title = "Technik plynu",
		Request = "Na místo potřebuji technika distributora plynu.",
		Code = "24",
		Here = "Technik distributora plynu je na místě.",
		DelaySec = 30,
		Vehicle = "Gas",
	},
} :: { Service }

RadioCatalog.Situations = {
	{ Id = "House", Text = "Požár rodinného domu" },
	{ Id = "Garage", Text = "Požár garáže" },
	{ Id = "CarPetrol", Text = "Požár auta: benzin nebo nafta" },
	{ Id = "CarGas", Text = "Požár auta: LPG nebo CNG" },
	{ Id = "CarElectric", Text = "Požár auta: elektromobil" },
	{ Id = "Spill", Text = "Únik neznámé látky z nákladu" },
	{ Id = "Trafo", Text = "Požár trafostanice, spadlé vedení" },
	{ Id = "GasPipe", Text = "Únik plynu z poškozeného plynovodu" },
	{ Id = "Ammonia", Text = "Únik amoniaku (čpavku) v továrně" },
	{ Id = "Chlorine", Text = "Únik chloru (Cl2) v úpravně vody" },
	{ Id = "DustFire", Text = "Požár hořlavých prachů v průmyslové hale" },
	{ Id = "FalseAlarm", Text = "Planý poplach EPS — vadné čidlo" },
	{ Id = "Crash", Text = "Dopravní nehoda osobního vozu s únikem kapalin" },
} :: { Situation }

RadioCatalog.Profiles = {
	{ Id = "House", Model = "ScenarioHouse", Situation = "House", Survey = "SurveyDone" },
	{ Id = "Garage", Model = "ScenarioGarage", Situation = "Garage", Survey = "SurveyDone" },
	{ Id = "Car", Variant = "ICE", Model = "ScenarioCar", Situation = "CarPetrol", Survey = "SurveyDone" },
	{ Id = "Car", Variant = "LPG", Model = "ScenarioCar", Situation = "CarGas", Survey = "SurveyDone" },
	{ Id = "Car", Variant = "EV", Model = "ScenarioCar", Situation = "CarElectric", Survey = "SurveyDone" },
	{ Id = "Incident", Model = "ScenarioIncident", Situation = "Spill", Survey = "IdentifyDone", HandedToUnit = true, HandoverText = "Místo zásahu předáno předurčené jednotce.", HandoverStep = "Předání předurčené jednotce" },
	{ Id = "Trafo", Model = "ScenarioTrafo", Situation = "Trafo", Survey = "SurveyDone" },
	{ Id = "GasPipe", Model = "ScenarioGasPipe", Situation = "GasPipe", Survey = "MeasureDone", HandedToUnit = true, HandoverText = "Místo zásahu předáno distributorovi plynu.", HandoverStep = "Předání distributorovi plynu" },
	{ Id = "Factory", Variant = "Amoniak", Model = "ScenarioFactory", Situation = "Ammonia", Survey = "SurveyDone" },
	{ Id = "Factory", Variant = "Chlor", Model = "ScenarioFactory", Situation = "Chlorine", Survey = "SurveyDone" },
	{ Id = "Factory", Variant = "Prach", Model = "ScenarioFactory", Situation = "DustFire", Survey = "SurveyDone" },
	{ Id = "Factory", Variant = "FalesnyPoplach", Model = "ScenarioFactory", Situation = "FalseAlarm", Survey = "SurveyDone", HandedToUnit = true, HandoverText = "Planý poplach EPS vyřešen, místo předáno uživateli objektu (58).", HandoverStep = "Předání uživateli objektu (58)" },
	{ Id = "Crash", Model = "ScenarioCrash", Situation = "Crash", Survey = "SurveyDone", HandedToUnit = true, HandoverText = "Dopravní nehoda vyřešena, místo předáno Policii ČR (59).", HandoverStep = "Předání Policii ČR (59)" },
} :: { Profile }

local FIRE_STEPS: { Step } = {
	{ Key = "02", Text = "Příjezd na místo" },
	{ Key = "Survey", Text = "Výsledek průzkumu" },
	{ Key = "03", Text = "Lokalizace" },
	{ Key = "04", Text = "Likvidace" },
	{ Key = "Handover", Text = "Předání místa" },
	{ Key = "05", Text = "Odjezd z místa" },
}
local UNIT_STEPS: { Step } = {
	{ Key = "02", Text = "Příjezd na místo" },
	{ Key = "Survey", Text = "Výsledek průzkumu" },
	{ Key = "Handover", Text = "Předání předurčené jednotce" },
	{ Key = "05", Text = "Odjezd z místa" },
}

function RadioCatalog.FindStatus(code: any): Status?
	for _, status in ipairs(RadioCatalog.Statuses) do
		if status.Code == code then
			return status
		end
	end
	return nil
end

function RadioCatalog.FindService(id: any): Service?
	for _, service in ipairs(RadioCatalog.Services) do
		if service.Id == id then
			return service
		end
	end
	return nil
end

function RadioCatalog.FindSituation(id: any): Situation?
	for _, situation in ipairs(RadioCatalog.Situations) do
		if situation.Id == id then
			return situation
		end
	end
	return nil
end

-- Běžící scénář a jeho model
function RadioCatalog.Current(): (Profile?, Model?)
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	local active = Workspace:FindFirstChild("ActiveScenario")
	if not simState or not active then
		return nil, nil
	end
	local id, variant = simState:GetAttribute("ScenarioId"), simState:GetAttribute("Variant")
	for _, profile in ipairs(RadioCatalog.Profiles) do
		local model = active:FindFirstChild(profile.Model)
		if profile.Id == id and (profile.Variant == nil or profile.Variant == variant) and model and model:IsA("Model") then
			return profile, model
		end
	end
	return nil, nil
end

-- Hlášení v pořadí, v jakém po sobě následují
function RadioCatalog.Steps(profile: Profile?): { Step }
	if profile and profile.HandedToUnit then
		return {
			UNIT_STEPS[1],
			UNIT_STEPS[2],
			{ Key = "Handover", Text = profile.HandoverStep or UNIT_STEPS[3].Text },
			UNIT_STEPS[4],
		}
	end
	return FIRE_STEPS
end

local function flag(name: string): boolean
	local folder = ReplicatedStorage:FindFirstChild("Radio")
	return folder ~= nil and folder:GetAttribute(name) == true
end

function RadioCatalog.Reported(key: string): boolean
	return flag("Reported_" .. key)
end

function RadioCatalog.Called(serviceId: string): boolean
	return flag("Called_" .. serviceId)
end

function RadioCatalog.IsHere(serviceId: string): boolean
	return flag("Here_" .. serviceId)
end

-- Další hlášení, které má velitel podat
function RadioCatalog.NextStep(profile: Profile?): Step?
	for _, step in ipairs(RadioCatalog.Steps(profile)) do
		if not RadioCatalog.Reported(step.Key) then
			return step
		end
	end
	return nil
end

-- Vysílačku má velitel zásahu. Když funkce není obsazená nebo velitel padl, může ji použít kdokoli z družstva.
function RadioCatalog.CanUse(player: Player): boolean
	if player:GetAttribute("Down") == true then
		return false
	end
	local roles = ReplicatedStorage:FindFirstChild("RoleAssignments")
	local name = roles and roles:GetAttribute("VZ")
	if typeof(name) ~= "string" or name == "" or name == player.Name then
		return true
	end
	local commander = Players:FindFirstChild(name)
	return commander == nil or commander:GetAttribute("Down") == true
end

return RadioCatalog
