--!strict
-- Katalog rolí družstva 1+5 pro dynamické přiřazování a přebírání povinností

local Types = require(script.Parent:WaitForChild("Types"))

export type RoleInfo = {
	Id: Types.RoleId,
	Title: string,
	ShortDesc: string,
	Color: Color3,
}

local RoleCatalog = {}

RoleCatalog.Order = { "VZ", "S", "H1", "H2", "H3", "H4" } :: { Types.RoleId }

RoleCatalog.Roles = {
	VZ = {
		Id = "VZ",
		Title = "Velitel zásahu (VZ)",
		ShortDesc = "Průzkum, řízení taktiky, kontrola termokamerou (TIC) a bezpečnosti.",
		Color = Color3.fromRGB(220, 60, 60),
	},
	S = {
		Id = "S",
		Title = "Strojník (S)",
		ShortDesc = "Taktické ustavení CAS, klíny, majáky, obsluha čerpadla a zásobování vodou.",
		Color = Color3.fromRGB(230, 150, 40),
	},
	H1 = {
		Id = "H1",
		Title = "Hasič 1 – Útočný proud",
		ShortDesc = "Rozvinutí útočného proudu C1, ovládání proudnice a hašení.",
		Color = Color3.fromRGB(50, 140, 220),
	},
	H2 = {
		Id = "H2",
		Title = "Hasič 2 – Rozdělovač a jištění",
		ShortDesc = "Pokládka rozdělovače, vedení B, ventily, jištění H1, uzavírání ventilů.",
		Color = Color3.fromRGB(70, 180, 120),
	},
	H3 = {
		Id = "H3",
		Title = "Hasič 3 – Podpora a perimetr",
		ShortDesc = "Zajištění místa zásahu (kužely/páska), hydrantové vedení nebo 2. proud C2.",
		Color = Color3.fromRGB(140, 110, 210),
	},
	H4 = {
		Id = "H4",
		Title = "Hasič 4 – Vstup a ventilace",
		ShortDesc = "Násilný vstup (Halligan), přetlaková ventilace (PPV) a záloha.",
		Color = Color3.fromRGB(160, 160, 175),
	},
} :: { [Types.RoleId]: RoleInfo }

-- Mapování herních domén na primární roli (pokud je role neobsazená, může ji vykonat kdokoli)
RoleCatalog.DomainOwner = {
	StagingCAS = "S" :: Types.RoleId,
	PumpPanel = "S" :: Types.RoleId,
	AttackNozzle1 = "H1" :: Types.RoleId,
	Distributor = "H2" :: Types.RoleId,
	TrafficPerimeter = "H3" :: Types.RoleId,
	Ventilation = "H4" :: Types.RoleId,
}

return RoleCatalog
