--!strict
-- Zachraňovaná osoba: civilista v bezvědomí s kreslenými proporcemi postav Robloxu.
-- Souřadnice postavy: x vpravo, y k hlavě, -z dopředu (obličej), počátek v pánvi.
-- Díly jsou přivařené k neviditelné obálce "Victim", kterou hýbe GarageService.

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))

local VictimBuilder = {}

export type Pose = "Lying" | "Carried" | "Dragged" | "Stretcher" | "Seated"
export type Look = "Man" | "Woman"

type Style = {
	Skin: Color3,
	Hair: Color3,
	Top: Color3,
	TopTrim: Color3,
	Bottom: Color3,
	Shoe: Color3,
	Sole: Color3,
	LongHair: boolean,
	Beard: boolean,
}

local STYLES: { [Look]: Style } = {
	Man = {
		Skin = Color3.fromRGB(222, 176, 146),
		Hair = Color3.fromRGB(74, 50, 34),
		Top = Color3.fromRGB(74, 112, 128),
		TopTrim = Color3.fromRGB(52, 80, 94),
		Bottom = Color3.fromRGB(52, 66, 98),
		Shoe = Color3.fromRGB(226, 226, 222),
		Sole = Color3.fromRGB(150, 60, 48),
		LongHair = false,
		Beard = true,
	},
	Woman = {
		Skin = Color3.fromRGB(232, 190, 164),
		Hair = Color3.fromRGB(126, 72, 38),
		Top = Color3.fromRGB(196, 170, 208),
		TopTrim = Color3.fromRGB(240, 234, 240),
		Bottom = Color3.fromRGB(170, 144, 186),
		Shoe = Color3.fromRGB(238, 238, 240),
		Sole = Color3.fromRGB(205, 205, 212),
		LongHair = true,
		Beard = false,
	},
}

local FLAT: ModelKit.Opts = { Shadow = false }
local SOOT = Color3.fromRGB(38, 34, 32)
local LINE = Color3.fromRGB(62, 38, 30)

-- Vždy obličejem nahoru: vleže na zemi, v náruči hasiče s hlavou výš a tažená za ruce
local FRAMES: { [Pose]: CFrame } = {
	Lying = CFrame.fromMatrix(Vector3.new(0, -0.12, 0.1), -Vector3.xAxis, -Vector3.zAxis, -Vector3.yAxis),
	Carried = CFrame.Angles(math.rad(30), 0, 0) * CFrame.fromMatrix(Vector3.zero, -Vector3.xAxis, -Vector3.zAxis, -Vector3.yAxis),
	Stretcher = CFrame.fromMatrix(Vector3.new(0, -0.12, 0.1), -Vector3.xAxis, -Vector3.zAxis, -Vector3.yAxis),
	Dragged = CFrame.Angles(math.rad(20), 0, 0) * CFrame.fromMatrix(Vector3.zero, -Vector3.xAxis, -Vector3.zAxis, -Vector3.yAxis),
	Seated = CFrame.Angles(math.rad(-14), 0, 0),
}

type Limb = { Vector3 }
local ARMS: { [Pose]: { Limb } } = {
	Lying = {
		{ Vector3.new(-0.74, 1.38, 0.08), Vector3.new(-1.3, 0.72, 0.16), Vector3.new(-1.62, 1.42, 0.18) },
		{ Vector3.new(0.74, 1.38, 0.08), Vector3.new(1.04, 0.5, 0.06), Vector3.new(0.34, 0.34, -0.42) },
	},
	Carried = {
		-- Ruka u hasiče leží na břiše, druhá volně visí
		{ Vector3.new(-0.74, 1.38, 0), Vector3.new(-0.78, 0.6, -0.2), Vector3.new(-0.12, 0.42, -0.5) },
		{ Vector3.new(0.74, 1.38, 0), Vector3.new(1.0, 1.0, 0.68), Vector3.new(1.02, 0.76, 1.4) },
	},
	Stretcher = {
		-- Obě ruce složené na břiše, aby nepřesahovaly přes tyče
		{ Vector3.new(-0.74, 1.38, 0.04), Vector3.new(-0.88, 0.62, 0.02), Vector3.new(-0.24, 0.46, -0.44) },
		{ Vector3.new(0.74, 1.38, 0.04), Vector3.new(0.88, 0.66, 0.02), Vector3.new(0.26, 0.72, -0.46) },
	},
	Dragged = {
		{ Vector3.new(-0.74, 1.4, 0), Vector3.new(-0.74, 2.0, -0.55), Vector3.new(-0.66, 2.5, -1.12) },
		{ Vector3.new(0.74, 1.4, 0), Vector3.new(0.74, 2.0, -0.55), Vector3.new(0.66, 2.5, -1.12) },
	},
	Seated = {
		{ Vector3.new(-0.74, 1.32, 0), Vector3.new(-0.72, 0.78, -0.52), Vector3.new(-0.34, 0.62, -0.96) },
		{ Vector3.new(0.74, 1.32, 0), Vector3.new(0.72, 0.78, -0.52), Vector3.new(0.32, 0.58, -0.92) },
	},
}
local LEGS: { [Pose]: { Limb } } = {
	Lying = {
		{ Vector3.new(-0.32, -0.1, 0.04), Vector3.new(-0.46, -1.2, 0.08), Vector3.new(-0.58, -2.2, 0.12) },
		{ Vector3.new(0.32, -0.1, 0.04), Vector3.new(0.98, -1.0, 0.06), Vector3.new(0.46, -1.86, 0.12) },
	},
	Carried = {
		{ Vector3.new(-0.32, -0.1, 0), Vector3.new(-0.34, -0.84, -0.66), Vector3.new(-0.34, -1.51, 0.11) },
		{ Vector3.new(0.32, -0.1, 0), Vector3.new(0.36, -0.88, -0.6), Vector3.new(0.4, -1.5, 0.2) },
	},
	Stretcher = {
		{ Vector3.new(-0.32, -0.1, 0.04), Vector3.new(-0.36, -1.15, 0.02), Vector3.new(-0.38, -2.15, 0.1) },
		{ Vector3.new(0.32, -0.1, 0.04), Vector3.new(0.36, -1.15, 0.02), Vector3.new(0.38, -2.15, 0.1) },
	},
	Dragged = {
		{ Vector3.new(-0.32, -0.1, 0), Vector3.new(-0.38, -1.12, -0.42), Vector3.new(-0.5, -2.1, -0.72) },
		{ Vector3.new(0.32, -0.1, 0), Vector3.new(0.42, -1.12, -0.4), Vector3.new(0.6, -2.08, -0.7) },
	},
	Seated = {
		{ Vector3.new(-0.32, -0.05, 0), Vector3.new(-0.34, -0.18, -1.12), Vector3.new(-0.36, -1.24, -1.22) },
		{ Vector3.new(0.32, -0.05, 0), Vector3.new(0.34, -0.18, -1.12), Vector3.new(0.36, -1.24, -1.22) },
	},
}
-- Kam míří špičky nohou
local TOES: { [Pose]: { Vector3 } } = {
	Lying = { Vector3.new(-0.55, 0, -0.84), Vector3.new(0.8, 0, -0.6) },
	Carried = { Vector3.new(0, -1, 0.3), Vector3.new(0, -1, 0.3) },
	Stretcher = { Vector3.new(-0.3, 0, -0.95), Vector3.new(0.3, 0, -0.95) },
	Dragged = { Vector3.new(-0.4, 0.2, -0.9), Vector3.new(0.5, 0.2, -0.85) },
	Seated = { Vector3.new(0, 0, -1), Vector3.new(0, 0, -1) },
}

local function buildHead(k: ModelKit.Kit, base: CFrame, s: Style)
	local function c(x: number, y: number, z: number): CFrame
		return base * CFrame.new(x, y, z)
	end
	k:ell("Hlava", Vector3.new(0.98, 1.1, 1.0), base, s.Skin)
	k:ell("Celist", Vector3.new(0.74, 0.56, 0.78), c(0, -0.3, -0.08), s.Skin)
	k:ell("Nos", Vector3.new(0.13, 0.22, 0.17), c(0, -0.07, -0.49), s.Skin, nil, FLAT)
	for _, x in ipairs({ -1, 1 }) do
		k:ell("Ucho", Vector3.new(0.12, 0.27, 0.2), c(x * 0.48, -0.04, 0.02), s.Skin, nil, FLAT)
		-- Zavřené oči: víčko a pod ním řasy ze tří dílků do oblouku, nad nimi obočí
		k:ell("Vicko", Vector3.new(0.23, 0.15, 0.08), c(x * 0.2, 0.05, -0.445) * CFrame.Angles(0, math.rad(-x * 20), 0), s.Skin:Lerp(LINE, 0.12), nil, FLAT)
		for n = -1, 1 do
			k:block("Rasy", Vector3.new(0.085, 0.026, 0.03), c(x * 0.2 + n * 0.072, 0.0 + math.abs(n) * 0.018, -0.488 + (x * n + 1) * 0.02) * CFrame.Angles(0, math.rad(-x * 22), math.rad(n * 26)), LINE, nil, FLAT)
		end
		k:ell("Oboci", Vector3.new(0.23, 0.05, 0.06), c(x * 0.21, 0.185, -0.435) * CFrame.Angles(math.rad(-16), math.rad(-x * 22), math.rad(-x * 7)), s.Hair, nil, FLAT)
	end
	k:ell("Usta", Vector3.new(0.23, 0.075, 0.06), c(0, -0.31, -0.445), Color3.fromRGB(150, 82, 76), nil, FLAT)
	if s.Beard then
		k:ell("Vousy", Vector3.new(0.78, 0.5, 0.7), c(0, -0.4, -0.1), s.Hair:Lerp(s.Skin, 0.35), nil, FLAT)
	end
	k:ell("Vlasy", Vector3.new(1.08, 1.0, 1.02), c(0, 0.18, 0.1), s.Hair)
	k:ell("Vlasy", Vector3.new(0.92, 0.42, 0.66), c(0.04, 0.37, -0.1) * CFrame.Angles(math.rad(-10), 0, math.rad(-7)), s.Hair)
	if s.LongHair then
		-- Prameny rozprostřené kolem hlavy
		for i, p in ipairs({ { -0.5, 0.1, 32 }, { -0.36, -0.3, 14 }, { 0.36, -0.34, -14 }, { 0.52, 0.06, -34 } }) do
			k:ell("Vlasy", Vector3.new(0.36, 1.05 + (i % 2) * 0.15, 0.24), c(p[1], p[2], 0.34) * CFrame.Angles(0, 0, math.rad(-p[3])), s.Hair)
		end
	end
end

-- Úd ze dvou článků: rukáv nebo nohavice, zápěstí či kotník bez látky
local function limb(k: ModelKit.Kit, f: CFrame, name: string, pts: Limb, dia: number, cloth: Color3, trim: Color3, skin: Color3)
	local a, b, e = f * pts[1], f * pts[2], f * pts[3]
	local cuff = b:Lerp(e, 0.84)
	k:ell(name, Vector3.one * dia * 1.08, CFrame.new(a), cloth)
	k:tube(name, a, b, dia, cloth)
	k:ell(name, Vector3.one * dia, CFrame.new(b), cloth)
	k:tube(name, b, cuff, dia * 0.88, cloth)
	k:tube(name .. "Lem", b:Lerp(e, 0.78), cuff, dia * 0.95, trim, nil, FLAT)
	k:tube(name .. "Kuze", b:Lerp(e, 0.8), e, dia * 0.6, skin, nil, FLAT)
end

local function buildBody(k: ModelKit.Kit, pose: Pose, s: Style)
	local f = FRAMES[pose]
	local function c(x: number, y: number, z: number): CFrame
		return f * CFrame.new(x, y, z)
	end
	-- Trup: hrudník širší než pas, kulatá ramena
	k:oval("Hrud", 1.42, 0.86, 0.74, c(0, 1.02, 0), s.Top)
	k:ell("Ramena", Vector3.new(1.56, 0.62, 0.74), c(0, 1.38, 0), s.Top)
	k:ell("HrudKlenba", Vector3.new(1.3, 0.9, 0.86), c(0, 1.02, -0.02), s.Top)
	k:oval("Pas", 1.3, 0.62, 0.7, c(0, 0.4, 0), s.Top)
	k:oval("Lem", 1.36, 0.1, 0.75, c(0, 0.13, 0), s.TopTrim, nil, FLAT)
	k:oval("Panev", 1.28, 0.42, 0.68, c(0, -0.06, 0), s.Bottom)
	k:post("Limec", 0.14, 0.6, c(0, 1.62, 0) * CFrame.Angles(math.rad(8), 0, 0), s.TopTrim, nil, FLAT)
	k:post("Krk", 0.36, 0.42, c(0, 1.72, 0), s.Skin)
	for i = 0, 3 do
		k:ell("Knoflik", Vector3.new(0.07, 0.07, 0.04), c(0, 1.36 - i * 0.28, if i < 3 then -0.44 else -0.36), s.TopTrim, nil, FLAT)
	end

	-- Hlava bezvládně skloněná na stranu
	local tilt = if pose == "Lying" or pose == "Stretcher" then CFrame.Angles(0, math.rad(-26), math.rad(7))
		elseif pose == "Carried" then CFrame.Angles(math.rad(14), 0, math.rad(16))
		elseif pose == "Seated" then CFrame.Angles(math.rad(-22), math.rad(12), math.rad(-14))
		else CFrame.Angles(math.rad(18), 0, math.rad(8))
	buildHead(k, c(0, 1.76, -0.04) * tilt * CFrame.new(0, 0.5, -0.02), s)

	for i, arm in ipairs(ARMS[pose]) do
		limb(k, f, "Rukav", arm, 0.44, s.Top, s.TopTrim, s.Skin)
		local dir = (arm[3] - arm[2]).Unit
		local palm = f * CFrame.lookAt(arm[3] + dir * 0.14, arm[3] + dir, Vector3.zAxis)
		k:ell("Dlan", Vector3.new(0.32, 0.17, 0.36), palm, s.Skin)
		for n = -1, 1 do
			k:ell("Prst", Vector3.new(0.1, 0.11, 0.3), palm * CFrame.new(n * 0.095, 0.01, -0.2) * CFrame.Angles(math.rad(-14), math.rad(-n * 8), 0), s.Skin, nil, FLAT)
		end
		k:ell("Palec", Vector3.new(0.11, 0.11, 0.24), palm * CFrame.new(if i == 1 then 0.17 else -0.17, 0, -0.04) * CFrame.Angles(0, math.rad(if i == 1 then -38 else 38), 0), s.Skin, nil, FLAT)
	end

	for i, leg in ipairs(LEGS[pose]) do
		limb(k, f, "Nohavice", leg, 0.56, s.Bottom, s.Bottom:Lerp(SOOT, 0.25), s.Skin)
		local up = -(leg[3] - leg[2]).Unit
		local toe = TOES[pose][i]
		toe = (toe - up * toe:Dot(up)).Unit
		local foot = f * CFrame.fromMatrix(leg[3], up:Cross(-toe), up, -toe)
		k:ell("Bota", Vector3.new(0.44, 0.46, 0.96), foot * CFrame.new(0, -0.1, -0.2), s.Shoe)
		k:post("BotaKotnik", 0.22, 0.42, foot * CFrame.new(0, 0.02, 0), s.Shoe, nil, FLAT)
		k:block("Podrazka", Vector3.new(0.34, 0.09, 0.78), foot * CFrame.new(0, -0.28, -0.18), s.Sole, nil, FLAT)
		k:block("Tkanicky", Vector3.new(0.2, 0.05, 0.3), foot * CFrame.new(0, 0.09, -0.3) * CFrame.Angles(math.rad(-22), 0, 0), s.Sole, nil, FLAT)
	end
end

-- Postaví (nebo přestaví) viditelnou postavu na obálce victim
function VictimBuilder.SetPose(victim: BasePart, pose: Pose)
	local old = victim:FindFirstChild("Postava")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "Postava"
	model:SetAttribute("Pose", pose)
	local look = (victim:GetAttribute("Look") or "Man") :: any
	buildBody(ModelKit.new(model, nil, victim), pose, STYLES[look :: Look])
	model.Parent = victim
end

return VictimBuilder
