--!strict
-- Vzhled českého hasiče: zásahový oděv, přilba a tři stavy IDP
--   1) bez IDP   2) IDP na zádech, maska visí na prsou   3) maska nasazená, dýchá z přístroje
-- Barvy a pruhy podle vyhlášky č. 69/2014 Sb., označení přileb a vest podle pokynu GŘ HZS ČR č. 42/2014

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local StarterPlayer = game:GetService("StarterPlayer")
local ModelKit = require(script.Parent:WaitForChild("ModelKit"))

local FirefighterOutfit = {}

local NAVY = Color3.fromRGB(23, 29, 50)
local NAVY_DARK = Color3.fromRGB(14, 18, 34)
local YELLOW = Color3.fromRGB(212, 250, 40)
local SILVER = Color3.fromRGB(214, 218, 224)
local BLACK = Color3.fromRGB(18, 18, 20)
local RUBBER = Color3.fromRGB(28, 28, 31)
local HELMET = Color3.fromRGB(206, 232, 60)
local VEST_RED = Color3.fromRGB(255, 62, 44)
local STEEL = Color3.fromRGB(150, 155, 163)
local SKIN = Color3.fromRGB(226, 182, 150)
local LED_GREEN = Color3.fromRGB(60, 255, 110)

local FABRIC = Enum.Material.SmoothPlastic -- materiál Fabric je na malých dílech příliš hrubý
local FLAT: ModelKit.Opts = { Shadow = false }
local SHINY: ModelKit.Opts = { Shadow = false, Refl = 0.12 }

type Rig = {
	Head: BasePart,
	Torso: BasePart,
	Lower: BasePart?,
	Arms: { { Upper: BasePart, Lower: BasePart?, Hand: BasePart? } },
	Legs: { { Upper: BasePart, Lower: BasePart?, Foot: BasePart? } },
}

local function getRig(char: Model): Rig?
	local function g(n: string): BasePart?
		return char:FindFirstChild(n) :: BasePart?
	end
	local head = g("Head")
	if not head then
		return nil
	end
	local upper = g("UpperTorso")
	if upper then
		local rig: Rig = { Head = head, Torso = upper, Lower = g("LowerTorso"), Arms = {}, Legs = {} }
		for _, side in ipairs({ "Left", "Right" }) do
			local ua, ul = g(side .. "UpperArm"), g(side .. "UpperLeg")
			if not ua or not ul then
				return nil
			end
			table.insert(rig.Arms, { Upper = ua, Lower = g(side .. "LowerArm"), Hand = g(side .. "Hand") })
			table.insert(rig.Legs, { Upper = ul, Lower = g(side .. "LowerLeg"), Foot = g(side .. "Foot") })
		end
		return rig
	end
	local torso, la, ra, ll, rl = g("Torso"), g("Left Arm"), g("Right Arm"), g("Left Leg"), g("Right Leg")
	if torso and la and ra and ll and rl then
		return { Head = head, Torso = torso, Arms = { { Upper = la }, { Upper = ra } }, Legs = { { Upper = ll }, { Upper = rl } } }
	end
	return nil
end

-- Reflexní pás 75 mm: fluorescenční žlutá / stříbrná / fluorescenční žlutá
local function limbBand(k: ModelKit.Kit, y: number, dia: number, h: number)
	k:post("Pruh", h, dia, CFrame.new(0, y, 0), YELLOW, nil, FLAT)
	k:post("PruhStribro", h / 3, dia + 0.025, CFrame.new(0, y, 0), SILVER, nil, SHINY)
end

local function torsoBand(k: ModelKit.Kit, y: number, w: number, d: number, h: number)
	k:oval("Pruh", w, h, d, CFrame.new(0, y, 0), YELLOW, nil, FLAT)
	k:oval("PruhStribro", w + 0.025, h / 3, d + 0.025, CFrame.new(0, y, 0), SILVER, nil, SHINY)
end

local function limbDia(p: BasePart): number
	return math.max(p.Size.X, p.Size.Z) * 1.1
end

local function torsoSize(rig: Rig): (number, number)
	return rig.Torso.Size.X * 1.04, rig.Torso.Size.Z * 1.2
end

local function headDia(head: BasePart): number
	return math.min(head.Size.X, head.Size.Z) * (if head.Size.X > head.Size.Z * 1.6 then 1.2 else 1)
end

local function buildClothes(parent: Instance, rig: Rig, vest: boolean)
	local w, d = torsoSize(rig)
	local th = rig.Torso.Size.Y
	local k = ModelKit.new(parent, nil, rig.Torso)
	k:oval("Kabat", w, th * 1.0, d, CFrame.new(0, -0.02, 0), NAVY, FABRIC)
	-- Ramena a límec
	k:ell("Ramena", Vector3.new(w * 1.02, 0.5, d * 0.98), CFrame.new(0, th / 2 - 0.05, 0), NAVY, FABRIC)
	k:post("Limec", 0.34, headDia(rig.Head) * 0.86, CFrame.new(0, th / 2 + 0.12, 0), NAVY_DARK, FABRIC)
	-- Légou krytý zip, kapsy, karabina a radiostanice
	k:block("Lega", Vector3.new(0.2, th * 0.95, 0.05), CFrame.new(0, -0.02, -d / 2 - 0.01), NAVY_DARK, FABRIC, FLAT)
	k:block("Radiostanice", Vector3.new(0.2, 0.38, 0.14), CFrame.new(-w * 0.27, th * 0.3, -d / 2 - 0.05), BLACK, nil, FLAT)
	k:tube("Antena", Vector3.new(-w * 0.27 - 0.06, th * 0.3 + 0.18, -d / 2 - 0.05), Vector3.new(-w * 0.27 - 0.06, th * 0.3 + 0.46, -d / 2 - 0.05), 0.04, BLACK, nil, FLAT)
	torsoBand(k, -th * 0.02, w + 0.04, d + 0.04, 0.26)
	-- Nápis HASIČI v žlutém rámečku na horní části zad
	if not vest then -- vesta velitele má vlastní nápis
		local sign = k:block("NapisZada", Vector3.new(w * 0.56, 0.3, 0.04), CFrame.new(0, th * 0.27, d / 2 + 0.01), YELLOW, nil, FLAT)
		ModelKit.label(sign, Enum.NormalId.Back, "HASIČI", NAVY_DARK)
	end

	local lower = rig.Lower
	if lower then
		local kl = ModelKit.new(parent, nil, lower)
		local lh = lower.Size.Y
		kl:oval("KabatSpodek", w * 1.01, lh + 0.5, d * 1.02, CFrame.new(0, -0.1, 0), NAVY, FABRIC)
		torsoBand(kl, -0.12, w * 1.01 + 0.04, d * 1.02 + 0.04, 0.26)
		for _, s in ipairs({ -1, 1 }) do
			kl:block("Kapsa", Vector3.new(w * 0.26, 0.24, 0.06), CFrame.new(s * w * 0.27, 0.16, -d * 0.51 - 0.01), NAVY_DARK, FABRIC, FLAT)
		end
	end

	for i, arm in ipairs(rig.Arms) do
		local dia = limbDia(arm.Upper) * 0.76
		local inward = if i == 1 then 1 else -1
		local ku = ModelKit.new(parent, nil, arm.Upper)
		local h = arm.Upper.Size.Y
		local low = arm.Lower
		if low then
			ku:post("Rukav", h * 0.8, dia, CFrame.new(0, -h * 0.1, 0), NAVY, FABRIC)
			ku:ell("RukavRameno", Vector3.new(dia * 1.5, dia * 1.1, dia * 1.06), CFrame.new(inward * dia * 0.22, h * 0.28, 0) * CFrame.Angles(0, 0, inward * math.rad(16)), NAVY, FABRIC)
			limbBand(ku, -h * 0.08, dia + 0.05, 0.22)
			local kl = ModelKit.new(parent, nil, low)
			local lh = low.Size.Y
			kl:ell("RukavLoket", Vector3.new(dia, dia * 0.9, dia) * 0.98, CFrame.new(0, lh * 0.42, 0), NAVY, FABRIC)
			kl:post("Rukav", lh * 0.92, dia * 0.96, CFrame.new(0, 0.02, 0), NAVY, FABRIC)
			limbBand(kl, -lh * 0.2, dia * 0.96 + 0.04, 0.24)
			kl:post("RukaviceManzeta", 0.2, dia * 0.9, CFrame.new(0, -lh * 0.5, 0), BLACK, FABRIC)
			local hand = arm.Hand
			if hand then
				ModelKit.new(parent, nil, hand):ell("Rukavice", Vector3.new(dia * 0.86, 0.5, dia * 0.95), CFrame.new(0, -0.02, 0), BLACK, FABRIC)
			end
		else
			ku:post("Rukav", h * 0.78, dia, CFrame.new(0, h * 0.11, 0), NAVY, FABRIC)
			limbBand(ku, h * 0.12, dia + 0.04, 0.24)
			limbBand(ku, -h * 0.16, dia + 0.04, 0.24)
			ku:post("Rukavice", h * 0.22, dia * 0.94, CFrame.new(0, -h * 0.38, 0), BLACK, FABRIC)
		end
	end

	for _, leg in ipairs(rig.Legs) do
		local dia = limbDia(leg.Upper)
		local ku = ModelKit.new(parent, nil, leg.Upper)
		local h = leg.Upper.Size.Y
		local low = leg.Lower
		if low then
			ku:post("Kalhoty", h * 1.0, dia, CFrame.new(0, -0.02, 0), NAVY, FABRIC)
			local kl = ModelKit.new(parent, nil, low)
			local lh = low.Size.Y
			kl:ell("KalhotyKoleno", Vector3.new(dia, dia, dia), CFrame.new(0, lh * 0.42, 0), NAVY, FABRIC)
			kl:block("Nakolenik", Vector3.new(dia * 0.62, 0.42, 0.12), CFrame.new(0, lh * 0.36, -dia * 0.46), NAVY_DARK, FABRIC, FLAT)
			kl:post("Kalhoty", lh * 0.86, dia * 1.0, CFrame.new(0, 0.06, 0), NAVY, FABRIC)
			limbBand(kl, -lh * 0.1, dia + 0.04, 0.26)
			kl:post("BotaHolen", lh * 0.3, dia * 0.86, CFrame.new(0, -lh * 0.4, 0), BLACK)
			local foot = leg.Foot
			if foot then
				local kf = ModelKit.new(parent, nil, foot)
				local fz = math.max(foot.Size.Z, 0.9)
				kf:ell("Bota", Vector3.new(dia * 0.84, 0.62, fz * 1.12), CFrame.new(0, 0.05, -0.1), BLACK, nil, { Refl = 0.03 })
				kf:block("Podrazka", Vector3.new(dia * 0.6, 0.12, fz * 0.86), CFrame.new(0, -foot.Size.Y / 2 + 0.06, -0.1), RUBBER, nil, FLAT)
			end
		else
			ku:post("Kalhoty", h * 0.8, dia, CFrame.new(0, h * 0.1, 0), NAVY, FABRIC)
			limbBand(ku, -h * 0.17, dia + 0.04, 0.26)
			ku:post("BotaHolen", h * 0.2, dia * 0.94, CFrame.new(0, -h * 0.38, 0), BLACK)
			ku:ell("Bota", Vector3.new(dia * 0.94, 0.6, dia * 1.35), CFrame.new(0, -h * 0.36, -0.12), BLACK)
		end
	end
end

-- Zásahová přilba: fluorescenční žlutozelená skořepina, vzadu reflexní pás se jménem
local function buildHelmet(parent: Instance, rig: Rig, player: Player, masked: boolean)
	local s = headDia(rig.Head) / 1.2
	local k = ModelKit.new(parent, nil, rig.Head)
	local function v(x: number, y: number, z: number): Vector3
		return Vector3.new(x, y, z) * s
	end
	local function c(x: number, y: number, z: number): CFrame
		return CFrame.new(Vector3.new(x, y, z) * s)
	end
	k:ell("Skorepina", v(1.48, 1.12, 1.66), c(0, 0.45, 0.07), HELMET, nil, { Refl = 0.06 })
	k:ell("PrilbaTyl", v(1.42, 1.2, 1.14), c(0, 0.12, 0.3), HELMET, nil, { Refl = 0.06 })
	k:ell("PrilbaKsilt", v(1.42, 0.13, 1.6), c(0, 0.31, -0.08) * CFrame.Angles(math.rad(4), 0, 0), BLACK)
	k:ell("PrilbaHreben", v(0.2, 0.96, 1.58), c(0, 0.58, 0.09), HELMET, nil, { Refl = 0.06 })
	k:ell("PrilbaOdznak", v(0.46, 0.36, 0.12), c(0, 0.58, -0.68) * CFrame.Angles(math.rad(24), 0, 0), SILVER, Enum.Material.Metal, SHINY)
	k:ell("Zatylnik", v(1.2, 0.7, 0.9), c(0, -0.32, 0.28), NAVY_DARK, FABRIC)
	for _, sx in ipairs({ -1, 1 }) do
		k:cyl("PrilbaKloub", 0.08 * s, 0.3 * s, c(sx * 0.71, 0.16, -0.08), BLACK, nil, FLAT)
		k:block("PrilbaReflex", v(0.03, 0.12, 0.5), c(sx * 0.735, 0.42, 0.12), SILVER, nil, SHINY)
	end
	-- Svítilna na levé straně
	k:cyl("Svitilna", 0.46 * s, 0.17 * s, c(-0.8, 0.3, -0.22) * CFrame.Angles(0, math.rad(90), 0), BLACK, nil, FLAT)
	k:cyl("SvitilnaSklo", 0.04 * s, 0.14 * s, c(-0.8, 0.3, -0.47) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(255, 252, 230), Enum.Material.Neon, FLAT)

	-- Velitel družstva modrý pás s bílým textem, ostatní stříbrný s černým
	local commander = player:GetAttribute("Role") == "VZ"
	local band = k:block("PrilbaPas", v(0.86, 0.17, 0.05), c(0, 0.13, 0.865), if commander then Color3.fromRGB(25, 80, 190) else SILVER, nil, FLAT)
	ModelKit.label(band, Enum.NormalId.Back, string.upper(string.sub(player.DisplayName, 1, 14)), if commander then Color3.new(1, 1, 1) else BLACK)

	if not masked then
		-- Čirý obličejový štít přilby
		k:ell("Stit", v(1.36, 0.84, 1.5), c(0, 0.06, -0.12), Color3.fromRGB(190, 205, 215), Enum.Material.Glass, { Trans = 0.78, Shadow = false })
	end
end

local function buildVest(parent: Instance, rig: Rig)
	local w, d = torsoSize(rig)
	local th = rig.Torso.Size.Y
	local k = ModelKit.new(parent, nil, rig.Torso)
	k:oval("Vesta", w + 0.08, th * 0.94, d + 0.08, CFrame.new(0, -0.03, 0), VEST_RED, FABRIC)
	k:ell("VestaRamena", Vector3.new(w * 0.86, 0.5, d + 0.1), CFrame.new(0, th / 2 - 0.02, 0), VEST_RED, FABRIC)
	for _, y in ipairs({ -0.12, -0.36 }) do
		k:oval("VestaPruh", w + 0.12, 0.13, d + 0.12, CFrame.new(0, th * y, 0), SILVER, nil, SHINY)
	end
	for _, f in ipairs({ -1, 1 }) do
		local sign = k:block("VestaNapis", Vector3.new(w * 0.62, 0.46, 0.03), CFrame.new(0, th * 0.17, f * (d / 2 + 0.05)), VEST_RED, FABRIC, FLAT)
		ModelKit.label(sign, if f < 0 then Enum.NormalId.Front else Enum.NormalId.Back, "VELITEL\nZÁSAHU", Color3.fromRGB(240, 243, 246))
	end
end

local function buildScba(parent: Instance, rig: Rig, masked: boolean)
	local w, d = torsoSize(rig)
	local th = rig.Torso.Size.Y
	local k = ModelKit.new(parent, nil, rig.Torso)
	local back = d / 2
	-- Nosič
	k:block("IDP_Nosic", Vector3.new(w * 0.5, th * 1.05, 0.12), CFrame.new(0, -0.08, back + 0.09), BLACK)
	k:block("IDP_Bederni", Vector3.new(w * 0.72, 0.34, 0.16), CFrame.new(0, -th * 0.52, back + 0.07), RUBBER, FABRIC)
	-- Kompozitní láhev ventilem dolů: tmavomodrý obal se svislým reflexním pásem
	local cd = 0.66
	local cz = back + 0.15 + cd / 2
	local ch = th * 0.92
	k:post("IDP_Lahev", ch, cd, CFrame.new(0, 0.06, cz), Color3.fromRGB(24, 34, 70), FABRIC)
	k:ell("IDP_LahevDno", Vector3.new(cd, cd * 0.8, cd), CFrame.new(0, 0.06 + ch / 2, cz), Color3.fromRGB(24, 34, 70), FABRIC)
	k:ell("IDP_LahevHrdlo", Vector3.new(cd, cd * 0.8, cd), CFrame.new(0, 0.06 - ch / 2, cz), Color3.fromRGB(24, 34, 70), FABRIC)
	k:block("IDP_LahevPas", Vector3.new(0.27, ch * 0.96, 0.05), CFrame.new(0, 0.06, cz + cd / 2 - 0.01), YELLOW, nil, FLAT)
	k:block("IDP_LahevPasStribro", Vector3.new(0.09, ch * 0.96, 0.05), CFrame.new(0, 0.06, cz + cd / 2), SILVER, nil, SHINY)
	k:post("IDP_Upinka", 0.09, cd + 0.05, CFrame.new(0, th * 0.18, cz), BLACK)
	k:post("IDP_Ventil", 0.22, 0.2, CFrame.new(0, -ch / 2 - 0.24, cz), STEEL, Enum.Material.Metal)
	k:cyl("IDP_VentilKolo", 0.16, 0.26, CFrame.new(0.2, -ch / 2 - 0.26, cz), BLACK)
	-- Ramenní popruhy přes ramena, bederní pás a přezka
	for _, s in ipairs({ -1, 1 }) do
		local x = s * w * 0.24
		local top = th / 2 + 0.16
		k:tube("IDP_Popruh", Vector3.new(x, top - 0.02, back + 0.05), Vector3.new(x, top, -back * 0.55), 0.17, BLACK, FABRIC)
		k:block("IDP_Popruh", Vector3.new(0.24, th * 0.86, 0.09), CFrame.new(x, th * 0.1, -back - 0.06), BLACK, FABRIC)
		k:ell("IDP_PopruhOhyb", Vector3.new(0.26, 0.3, 0.36), CFrame.new(x, th / 2 + 0.04, -back * 0.78), BLACK, FABRIC)
		k:block("IDP_PopruhReflex", Vector3.new(0.08, th * 0.4, 0.03), CFrame.new(x, th * 0.26, -back - 0.11), SILVER, nil, SHINY)
	end
	k:oval("IDP_Pas", w + 0.12, 0.16, d + 0.12, CFrame.new(0, -th * 0.47, 0), BLACK, FABRIC)
	k:block("IDP_Prezka", Vector3.new(0.3, 0.22, 0.08), CFrame.new(0, -th * 0.47, -back - 0.09), STEEL, Enum.Material.Metal, FLAT)

	-- Tlakoměr a hlídač pohybu na pravém popruhu
	local gx = w * 0.24
	k:cyl("IDP_Manometr", 0.1, 0.3, CFrame.new(gx, -th * 0.16, -back - 0.15) * CFrame.Angles(0, math.rad(90), 0), BLACK, nil, FLAT)
	k:cyl("IDP_ManometrCifernik", 0.11, 0.22, CFrame.new(gx, -th * 0.16, -back - 0.155) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(225, 240, 210), nil, FLAT)
	k:block("IDP_Hlidac", Vector3.new(0.14, 0.1, 0.06), CFrame.new(gx, th * 0.02, -back - 0.13), if masked then LED_GREEN else RUBBER, if masked then Enum.Material.Neon else nil, FLAT)

	local shoulder = Vector3.new(-w * 0.24, th / 2 + 0.2, back * 0.4)
	k:hose("IDP_Hadice", { Vector3.new(-0.12, -th * 0.3, back + 0.2), Vector3.new(-w * 0.24, th * 0.1, back + 0.22), Vector3.new(-w * 0.24, th / 2 + 0.08, back + 0.12), shoulder }, 0.12, BLACK)

	if not masked then
		-- Maska visí na šíjovém popruhu na prsou, zorník od těla, automatika dole
		local my = th * 0.1
		local mz = -back - 0.26
		k:ell("Maska_Lic", Vector3.new(0.62, 0.74, 0.4), CFrame.new(0, my, mz), RUBBER)
		k:ell("Maska_Zornik", Vector3.new(0.54, 0.42, 0.36), CFrame.new(0, my + 0.1, mz - 0.06), Color3.fromRGB(70, 95, 115), Enum.Material.Glass, { Trans = 0.1, Refl = 0.2, Shadow = false })
		k:cyl("Maska_Automatika", 0.2, 0.26, CFrame.new(0, my - 0.22, mz - 0.18) * CFrame.Angles(0, math.rad(90), 0), BLACK)
		k:cyl("Maska_Tlacitko", 0.22, 0.14, CFrame.new(0, my - 0.22, mz - 0.18) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(240, 190, 30), nil, FLAT)
		for _, s in ipairs({ -1, 1 }) do
			k:tube("Maska_Popruh", Vector3.new(s * 0.24, my + 0.28, mz), Vector3.new(s * 0.36, th / 2 + 0.14, -back * 0.5), 0.06, BLACK, nil, FLAT)
		end
		k:hose("IDP_Hadice", { shoulder, Vector3.new(-w * 0.3, th * 0.36, -back - 0.16), Vector3.new(-w * 0.22, -th * 0.22, -back - 0.24), Vector3.new(-0.06, my - 0.26, mz - 0.14) }, 0.11, BLACK)
		return
	end

	-- Nasazená maska: kukla kolem obličeje, lícnice, panoramatický zorník a plicní automatika
	local s = headDia(rig.Head) / 1.2
	local m = ModelKit.new(parent, nil, rig.Head)
	local function sv(x: number, y: number, z: number): Vector3
		return Vector3.new(x, y, z) * s
	end
	local function cf(x: number, y: number, z: number): CFrame
		return CFrame.new(Vector3.new(x, y, z) * s)
	end
	m:ell("Kukla", sv(1.3, 1.36, 1.3), cf(0, -0.04, 0.02), NAVY_DARK, FABRIC)
	m:ell("Maska_Lic", sv(1.12, 1.16, 0.9), cf(0, -0.1, -0.34), RUBBER)
	m:ell("Maska_Zornik", sv(1.0, 0.62, 0.86), cf(0, 0.04, -0.41), Color3.fromRGB(96, 128, 150), Enum.Material.Glass, { Trans = 0.08, Refl = 0.25, Shadow = false })
	m:ell("Maska_Polomaska", sv(0.52, 0.5, 0.5), cf(0, -0.36, -0.68), BLACK)
	m:cyl("Maska_Automatika", 0.3 * s, 0.38 * s, cf(0, -0.37, -0.92) * CFrame.Angles(0, math.rad(90), 0), BLACK)
	m:cyl("Maska_Tlacitko", 0.32 * s, 0.2 * s, cf(0, -0.37, -0.94) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(240, 190, 30), nil, FLAT)
	m:block("Maska_Displej", sv(0.12, 0.05, 0.05), cf(0.2, -0.14, -0.86), LED_GREEN, Enum.Material.Neon, FLAT)

	-- Hadice od ramene k automatice: ohebná, aby sledovala otáčení hlavy
	local valve = m:ell("Maska_Koleno", sv(0.2, 0.2, 0.2), cf(-0.22, -0.4, -0.9), BLACK)
	local shoulderPart = k:ell("IDP_HadiceKoleno", Vector3.one * 0.14, CFrame.new(shoulder), BLACK)
	k:hose("IDP_Hadice", { shoulder, Vector3.new(-w * 0.27, th * 0.4, -back - 0.14) }, 0.12, BLACK)
	local a0 = Instance.new("Attachment")
	a0.CFrame = CFrame.new(Vector3.new(-w * 0.27, th * 0.4, -back - 0.14) - shoulder)
	a0.Parent = shoulderPart
	local a1 = Instance.new("Attachment")
	a1.Parent = valve
	local rope = Instance.new("RopeConstraint")
	rope.Name = "IDP_HadiceKMasce"
	rope.Attachment0 = a0
	rope.Attachment1 = a1
	rope.Length = 1.25
	rope.Thickness = 0.12
	rope.Color = BrickColor.new("Really black")
	rope.Visible = true
	rope.Parent = shoulderPart

	-- Výdech (obláčky spouští klient v rytmu dýchání)
	local breath = Instance.new("ParticleEmitter")
	breath.Name = "Vydech"
	breath.Texture = "rbxasset://textures/particles/smoke_main.dds"
	breath.Color = ColorSequence.new(Color3.fromRGB(235, 240, 245))
	breath.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) })
	breath.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 0.9) })
	breath.Lifetime = NumberRange.new(0.6, 1.0)
	breath.Speed = NumberRange.new(1, 1.8)
	breath.SpreadAngle = Vector2.new(25, 25)
	breath.EmissionDirection = Enum.NormalId.Bottom
	breath.Rate = 0
	breath.Parent = valve
end

-- Stejná postava pro celé družstvo; přezdívka hráče je na přilbě a nad hlavou
local function normalizeBody(char: Model)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	if hum.RigType == Enum.HumanoidRigType.R15 then
		local desc = Instance.new("HumanoidDescription")
		desc.BodyTypeScale = 0.75
		desc.ProportionScale = 0.3
		desc.HeadScale = 0.95
		desc.HeightScale = 1.05
		desc.WidthScale = 0.86
		desc.DepthScale = 0.92
		desc.HeadColor = SKIN
		desc.TorsoColor = NAVY
		desc.LeftArmColor = SKIN
		desc.RightArmColor = SKIN
		desc.LeftLegColor = NAVY
		desc.RightLegColor = NAVY
		local ok, err = pcall(function()
			hum:ApplyDescription(desc)
		end)
		if not ok then
			warn("[FirefighterOutfit] Nelze upravit postavu:", err)
		end
	else
		for _, p in ipairs(char:GetChildren()) do
			if p:IsA("BasePart") then
				p.Color = if p.Name == "Head" or string.find(p.Name, "Arm") then SKIN else NAVY
			end
		end
	end
end

local function rebuild(player: Player, char: Model)
	local rig = getRig(char)
	if not rig then
		return
	end
	local old = char:FindFirstChild("Vystroj")
	if old then
		old:Destroy()
	end
	local outfit = Instance.new("Model")
	outfit.Name = "Vystroj"

	local ppe = player:GetAttribute("HasPPE") ~= false
	local scba = player:GetAttribute("HasSCBA") == true
	local masked = scba and player:GetAttribute("ScbaMaskOn") == true
	outfit:SetAttribute("StavIDP", if masked then "Pouziva" elseif scba then "NaZadech" else "Bez")

	-- Zásahový oděv nahrazuje tělo postavy; bez něj zůstává jen tmavomodrý stejnokroj
	for _, p in ipairs(char:GetChildren()) do
		if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" and p.Name ~= "Head" then
			p.Transparency = if ppe then 1 else 0
		end
	end
	local vest = player:GetAttribute("HasVest") == true and player:GetAttribute("Role") == "VZ"
	if ppe then
		buildClothes(outfit, rig, vest)
		buildHelmet(outfit, rig, player, masked)
	end
	if vest then
		buildVest(outfit, rig)
	end
	if scba then
		buildScba(outfit, rig, masked)
	end
	outfit.Parent = char
end

function FirefighterOutfit.Init()
	-- Osobní avatar (vlasy, oblečení) se nenačítá, výstroj je pro všechny stejná
	StarterPlayer.LoadCharacterAppearance = false

	local function bind(player: Player)
		local pending = false
		local ready: Model? = nil
		local function request()
			if pending then
				return
			end
			pending = true
			task.defer(function()
				pending = false
				local char = player.Character
				if char and char == ready and char.Parent then
					rebuild(player, char)
				end
			end)
		end
		local function onCharacter(char: Model)
			char:WaitForChild("Humanoid", 10)
			char:WaitForChild("Head", 10)
			-- ApplyDescription funguje až po vložení postavy do světa
			local deadline = os.clock() + 10
			while not char:IsDescendantOf(Workspace) and os.clock() < deadline do
				task.wait()
			end
			normalizeBody(char)
			ready = char
			request()
		end
		for _, attr in ipairs({ "HasPPE", "HasSCBA", "ScbaMaskOn", "HasVest", "Role" }) do
			player:GetAttributeChangedSignal(attr):Connect(request)
		end
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			task.spawn(onCharacter, player.Character)
		end
	end
	Players.PlayerAdded:Connect(bind)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(bind, player)
	end
end

return FirefighterOutfit
