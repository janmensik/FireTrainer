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
}

local ScenarioCatalog = {}

ScenarioCatalog.List = {
	{
		Id = "House",
		Variant = "Standard",
		Title = "Požár rodinného domu",
		Desc = "V patře je osoba. Obhlídka domu, vypnutí energií, vstup s IDP, záchrana osoby a potom hašení.",
		LogTitle = "požár rodinného domu",
		Color = Color3.fromRGB(205, 45, 45),
	},
	{
		Id = "Car",
		Variant = "ICE",
		Title = "Požár auta: benzin",
		Desc = "Hořící motor, kabina a rozlité palivo na silnici s provozem.",
		LogTitle = "požár benzinového auta",
		Color = Color3.fromRGB(225, 155, 35),
	},
	{
		Id = "Car",
		Variant = "LPG",
		Title = "Požár auta: LPG",
		Desc = "Hořící plyn nechat kontrolovaně vyhořet, chladit nádrž a uhasit zbytek auta.",
		LogTitle = "požár auta na LPG",
		Color = Color3.fromRGB(70, 160, 90),
	},
	{
		Id = "Car",
		Variant = "EV",
		Title = "Požár auta: elektromobil",
		Desc = "Odpojení od nabíječky, vypnutí HV části a dlouhé chlazení baterie.",
		LogTitle = "požár elektromobilu",
		Color = Color3.fromRGB(45, 130, 215),
	},
	{
		Id = "Garage",
		Variant = "Standard",
		Title = "Požár v garáži",
		Desc = "Uzavřený prostor, nebezpečí backdraftu, záchrana osoby a ventilace.",
		LogTitle = "požár v garáži",
		Color = Color3.fromRGB(140, 110, 210),
	},
	{
		Id = "Incident",
		Variant = "Standard",
		Title = "Únik nebezpečné látky",
		Desc = "Rozpracováno: odstup CAS a zóna, řidič, ochrana okolí, změna větru a předání.",
		LogTitle = "únik nebezpečné látky",
		Color = Color3.fromRGB(60, 165, 165),
	},
	{
		Id = "Trafo",
		Variant = "Standard",
		Title = "Požár trafostanice",
		Desc = "Spadlé vedení vn: zóna 30 m, vypnutí provozovatelem, potom hašení CO2 a mlhou.",
		LogTitle = "požár trafostanice a spadlé vedení vysokého napětí",
		Color = Color3.fromRGB(240, 205, 40),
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

return ScenarioCatalog
