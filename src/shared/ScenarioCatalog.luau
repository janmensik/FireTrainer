--!strict
-- Seznam scénářů: jediné místo, ze kterého čte úvodní menu, horní lišta i server

local Types = require(script.Parent:WaitForChild("Types"))

export type ScenarioInfo = {
	Id: Types.ScenarioId,
	Variant: string,
	Title: string,
	Desc: string,
	LogTitle: string,
	Color: Color3,
	GroupTitle: string?,
	VariantLabel: string?,
}

export type ScenarioGroup = {
	Id: Types.ScenarioId,
	Title: string,
	Color: Color3,
	Variants: { ScenarioInfo },
}

local ScenarioCatalog = {}

ScenarioCatalog.List = {
	{
		Id = "House",
		Variant = "Standard",
		GroupTitle = "Požár rodinného domu",
		VariantLabel = "Bez FVE",
		Title = "Požár rodinného domu",
		Desc = "V patře je osoba. Obhlídka domu, vypnutí energií, vstup s IDP, záchrana osoby a potom hašení.",
		LogTitle = "požár rodinného domu",
		Color = Color3.fromRGB(205, 45, 45),
	},
	{
		Id = "House",
		Variant = "FVE",
		GroupTitle = "Požár rodinného domu",
		VariantLabel = "S FVE",
		Title = "Požár domu s FVE",
		Desc = "Na střeše je fotovoltaika. Panely zůstávají pod napětím i po vypnutí střídače (ML P.47).",
		LogTitle = "požár rodinného domu s FVE",
		Color = Color3.fromRGB(205, 45, 45),
	},
	{
		Id = "Car",
		Variant = "ICE",
		GroupTitle = "Požár automobilu",
		VariantLabel = "Benzin",
		Title = "Požár auta: benzin",
		Desc = "Hořící motor, kabina a rozlité palivo na silnici s provozem.",
		LogTitle = "požár benzinového auta",
		Color = Color3.fromRGB(225, 155, 35),
	},
	{
		Id = "Car",
		Variant = "LPG",
		GroupTitle = "Požár automobilu",
		VariantLabel = "LPG",
		Title = "Požár auta: LPG",
		Desc = "Hořící plyn nechat kontrolovaně vyhořet, chladit nádrž a uhasit zbytek auta.",
		LogTitle = "požár auta na LPG",
		Color = Color3.fromRGB(225, 155, 35),
	},
	{
		Id = "Car",
		Variant = "EV",
		GroupTitle = "Požár automobilu",
		VariantLabel = "EV",
		Title = "Požár auta: elektromobil",
		Desc = "Odpojení od nabíječky, vypnutí HV části a dlouhé chlazení baterie.",
		LogTitle = "požár elektromobilu",
		Color = Color3.fromRGB(225, 155, 35),
	},
	{
		Id = "Garage",
		Variant = "Standard",
		GroupTitle = "Požár v garáži / dílně",
		VariantLabel = "Osoba",
		Title = "Požár v garáži",
		Desc = "Uzavřený prostor, nebezpečí backdraftu, záchrana osoby a ventilace.",
		LogTitle = "požár v garáži",
		Color = Color3.fromRGB(140, 110, 210),
	},
	{
		Id = "Garage",
		Variant = "Acetylen",
		GroupTitle = "Požár v garáži / dílně",
		VariantLabel = "Acetylen",
		Title = "Požár dílny: acetylen",
		Desc = "Tlaková láhev acetylenu uvnitř: chlazení, kontrola teploty termokamerou a bezpečný odstup (ML P.33).",
		LogTitle = "požár dílny s acetylenovou láhví",
		Color = Color3.fromRGB(140, 110, 210),
	},
	{
		Id = "Garage",
		Variant = "FireOnly",
		GroupTitle = "Požár v garáži / dílně",
		VariantLabel = "Jen požár",
		Title = "Požár v garáži (jen požár)",
		Desc = "Uzavřený prostor bez osoby: nebezpečí backdraftu, hašení a odvětrání PPV.",
		LogTitle = "požár v garáži bez osoby",
		Color = Color3.fromRGB(140, 110, 210),
	},
	{
		Id = "Incident",
		Variant = "Standard",
		GroupTitle = "Únik nebezpečné látky",
		Title = "Únik nebezpečné látky",
		Desc = "Odstup CAS, zóna 15 m, dalekohled na ADR tabulku, utěsnění úniku, dekontaminace s vodou a předání.",
		LogTitle = "únik nebezpečné látky",
		Color = Color3.fromRGB(60, 165, 165),
	},
	{
		Id = "Trafo",
		Variant = "Standard",
		GroupTitle = "Požár trafostanice",
		Title = "Požár trafostanice",
		Desc = "Stožárový transformátor a spadlý vodič 22 kV. Zóna 30 m, krokové napětí, vypnutí provozovatelem.",
		LogTitle = "požár trafostanice a spadlé vedení",
		Color = Color3.fromRGB(215, 185, 45),
	},
	{
		Id = "GasPipe",
		Variant = "Standard",
		GroupTitle = "Únik plynu z plynovodu",
		Title = "Únik plynu z plynovodu",
		Desc = "Poškozený plynovod ve výkopu. Zákaz zdrojů zapálení, měření % DMV, evakuace a technik plynu (ML P.45).",
		LogTitle = "únik plynu z plynovodu",
		Color = Color3.fromRGB(235, 190, 35),
	},
	{
		Id = "Factory",
		Variant = "Amoniak",
		GroupTitle = "Průmyslový komplex",
		VariantLabel = "Amoniak",
		Title = "Továrna: únik amoniaku",
		Desc = "Únik čpavku (ML L.15): utěsnit vpusti, CENTRAL STOP, srážení par mlhou a uzavření ventilu.",
		LogTitle = "únik amoniaku v továrně",
		Color = Color3.fromRGB(85, 145, 200),
	},
	{
		Id = "Factory",
		Variant = "Chlor",
		GroupTitle = "Průmyslový komplex",
		VariantLabel = "Chlor",
		Title = "Továrna: únik chloru",
		Desc = "Únik chloru (ML L.16): těžší než vzduch, zóna 30 m, zákaz vody na louži, přesun do horních pater a utěsnění.",
		LogTitle = "únik chloru v úpravně vody",
		Color = Color3.fromRGB(85, 145, 200),
	},
	{
		Id = "Factory",
		Variant = "Prach",
		GroupTitle = "Průmyslový komplex",
		VariantLabel = "Prachy",
		Title = "Továrna: požár prachů",
		Desc = "Hořlavé prachy (ML P.34): zákaz plného proudu, přístrojů a PPV (výbuch!), vypnout odsávání a hasit jen mlhou.",
		LogTitle = "požár hořlavých prachů",
		Color = Color3.fromRGB(85, 145, 200),
	},
	{
		Id = "Factory",
		Variant = "FalesnyPoplach",
		GroupTitle = "Průmyslový komplex",
		VariantLabel = "EPS",
		Title = "Továrna: planý poplach EPS",
		Desc = "Houká siréna EPS. Kontrola ústředny, průzkum místa vadného čidla a potvrzení planého poplachu.",
		LogTitle = "planý poplach EPS v továrně",
		Color = Color3.fromRGB(85, 145, 200),
	},
	{
		Id = "Crash",
		Variant = "BezZraneni",
		GroupTitle = "Dopravní nehoda",
		VariantLabel = "Bez zranění",
		Title = "Dopravní nehoda bez zranění",
		Desc = "Náraz osobního auta do stromu. Zajištění místa, klíny, odpojení 12 V baterie, zasypání a úklid kapalin (ML D.1 / D.4).",
		LogTitle = "dopravní nehoda bez zranění",
		Color = Color3.fromRGB(220, 120, 50),
	},
	{
		Id = "Crash",
		Variant = "SeZranenim",
		GroupTitle = "Dopravní nehoda",
		VariantLabel = "Se zraněním",
		Title = "Dopravní nehoda se zraněním",
		Desc = "Náraz do stromu se zaklíněnou osobou. Stabilizace, otevření dveří Halliganem, záchrana k ZZS a úklid (ML D.1 / D.2 / D.4).",
		LogTitle = "dopravní nehoda se zraněním",
		Color = Color3.fromRGB(220, 120, 50),
	},
} :: { ScenarioInfo }

function ScenarioCatalog.Find(id: any, variant: any): ScenarioInfo?
	for _, info in ipairs(ScenarioCatalog.List) do
		if info.Id == id and info.Variant == variant then
			return info
		end
	end
	return nil
end

function ScenarioCatalog.Groups(): { ScenarioGroup }
	local groups: { ScenarioGroup } = {}
	local byId: { [string]: ScenarioGroup } = {}
	for _, info in ipairs(ScenarioCatalog.List) do
		local g = byId[info.Id]
		if not g then
			g = {
				Id = info.Id,
				Title = info.GroupTitle or info.Title,
				Color = info.Color,
				Variants = {},
			}
			byId[info.Id] = g
			table.insert(groups, g)
		end
		table.insert(g.Variants, info)
	end
	return groups
end

return ScenarioCatalog
