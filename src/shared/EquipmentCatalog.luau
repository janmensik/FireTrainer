--!strict
-- Co se veze v CAS: na které straně a kolik kusů. Hasič nese vždy jen jednu věc.
-- Stav skladu drží server (EquipmentService) v ReplicatedStorage.CasStock, jeden atribut na druh vybavení.

export type Side = "Left" | "Right" | "Roof" | "RoofBox"

export type Item = {
	Id: string, -- jméno nástroje (Tool)
	Title: string,
	Side: Side,
	Count: number?, -- nil = neomezeně
	Scenario: string?, -- jen ve scénáři s tímto modelem
}

local EquipmentCatalog = {}

EquipmentCatalog.UNLIMITED = -1 -- hodnota ve skladu pro vybavení, které nedojde

EquipmentCatalog.Items = {
	{ Id = "HadiceB", Title = "Hadice B75, 20 m", Side = "Left", Count = 6 },
	{ Id = "HadiceC", Title = "Hadice C52, 20 m", Side = "Left", Count = 6 },
	{ Id = "Proudnice", Title = "Proudnice C52", Side = "Left", Count = 2 },
	{ Id = "Rozdelovac", Title = "Rozdělovač B-CBC", Side = "Left", Count = 1 },
	{ Id = "Prechod", Title = "Přechod B-C", Side = "Left" },
	{ Id = "HasiciPrasek", Title = "Práškový hasicí přístroj", Side = "Left", Count = 1 },
	{ Id = "HasiciCO2", Title = "Hasicí přístroj CO2", Side = "Left", Count = 1 },
	{ Id = "Halligan", Title = "Páčidlo Halligan", Side = "Right", Count = 1 },
	{ Id = "Termokamera", Title = "Termokamera", Side = "Right", Count = 1 },
	{ Id = "Dalekohled", Title = "Dalekohled", Side = "Right", Count = 1 },
	{ Id = "DetektorPlynu", Title = "Detektor plynů (% DMV)", Side = "Right", Count = 1 },
	{ Id = "PPV", Title = "Přetlakový ventilátor", Side = "Right", Count = 1 },
	{ Id = "Kuzel", Title = "Výstražné kužely", Side = "Right" },
	{ Id = "Klin", Title = "Zakládací klíny", Side = "Right" },
	{ Id = "Paska", Title = "Vytyčovací páska", Side = "Right" },
	{ Id = "Zebrik", Title = "Nastavovací žebřík", Side = "Roof", Count = 1 },
	{ Id = "Sorbent", Title = "Sorbent", Side = "RoofBox", Count = 2 },
	{ Id = "Smetak", Title = "Smeták a lopata", Side = "RoofBox", Count = 1 },
	{ Id = "Nositka", Title = "Zdravotnická nosítka", Side = "RoofBox", Count = 1 },
	{ Id = "Ucpavka", Title = "Rychloucpávka", Side = "Right", Count = 1 },
	{ Id = "TesniciKlin", Title = "Těsnicí klín / bandáž", Side = "Right", Count = 1 },
	{ Id = "Dekontaminace", Title = "Dekontaminační souprava", Side = "Right", Count = 1 },
} :: { Item }

function EquipmentCatalog.Find(id: string): Item?
	for _, item in ipairs(EquipmentCatalog.Items) do
		if item.Id == id then
			return item
		end
	end
	return nil
end

-- Veze CAS tento kus v právě načteném scénáři?
function EquipmentCatalog.IsAvailable(item: Item, active: Instance?): boolean
	return item.Scenario == nil or (active ~= nil and active:FindFirstChild(item.Scenario) ~= nil)
end

return EquipmentCatalog
