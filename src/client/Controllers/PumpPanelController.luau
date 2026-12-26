--!strict
-- Okno ovládacího panelu čerpadla CAS. Rozložení vychází z panelu v návodu k nástavbě THT CAS 30:
-- po stranách ruční kola výtlaků, nahoře budíky, uprostřed šedé pole s otočnými spínači a otáčkoměrem,
-- dole displej s předvolbou tlaku jako u systémů FTCS a vlevo páka ručního plynu.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Parts = require(UI:WaitForChild("PanelParts"))

local PumpPanelController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local gui: ScreenGui? = nil
local conns: { RBXScriptConnection } = {}

local WIDTH, HEIGHT = 920, 612
local MAX_DISTANCE = 16 -- studs od panelu, dál se okno samo zavře
local RPM = Config.Water.RPM

local RED = Color3.fromRGB(196, 30, 28)
local PLATE = Color3.fromRGB(196, 200, 206)
local INK = Color3.fromRGB(26, 28, 32)
local WHITE = Color3.new(1, 1, 1)
local LCD = Color3.fromRGB(10, 18, 24)
local LCD_TEXT = Color3.fromRGB(150, 230, 255)
local KNOB_GREEN = Color3.fromRGB(34, 140, 72)
local KNOB_BLUE = Color3.fromRGB(36, 88, 190)
local KNOB_RED = Color3.fromRGB(190, 38, 34)
local KNOB_YELLOW = Color3.fromRGB(240, 200, 40)
local KNOB_ORANGE = Color3.fromRGB(240, 130, 30)
local LAMP_OFF = Color3.fromRGB(74, 78, 86)

local function sendControl(control: string, value: any)
	Remotes.Get("UpdatePumpControl"):FireServer(control, value)
end

local function closePanel()
	for _, c in ipairs(conns) do
		c:Disconnect()
	end
	table.clear(conns)
	if gui then
		gui:Destroy()
		gui = nil
	end
end

local function getBranches(): Instance
	return ReplicatedStorage:WaitForChild("WaterBranches")
end

local function num(name: string): number
	return (getBranches():GetAttribute(name) or 0) :: number
end

local function on(name: string): boolean
	return getBranches():GetAttribute(name) == true
end

local function casAttr(name: string): boolean
	local cas = Workspace:FindFirstChild("CAS")
	return cas ~= nil and cas:GetAttribute(name) == true
end

local function connected(socketId: string): boolean
	for _, s in ipairs(CollectionService:GetTagged("WaterSocket")) do
		if s:GetAttribute("SocketId") == socketId then
			return ((s:GetAttribute("ConnectedHoseId") or "") :: string) ~= ""
		end
	end
	return false
end

-- Co má strojník udělat jako další krok (pořadí podle návodu k obsluze)
local function nextStep(): (string, Color3)
	local pressure = num("PumpPressureBar")
	if num("DrySeconds") > 0.5 and on("PtoActive") and not on("TankValveOpen") then
		return string.format("ČERPADLO BĚŽÍ BEZ VODY %.0f s (nejvýš 60 s). Otevřete SÁNÍ Z NÁDRŽE.", num("DrySeconds")), Theme.Colors.AccentAmber
	elseif num("TankLevelLiters") <= 1 then
		return "NÁDRŽ JE PRÁZDNÁ. Připojte hydrant a otevřete PLNĚNÍ Z HYDRANTU.", Theme.Colors.AccentAmber
	elseif not (casAttr("HandbrakeSet") or casAttr("ChocksPlaced")) then
		return "1. Zajistěte vozidlo: PARKOVACÍ BRZDA nebo zakládací klíny.", LCD_TEXT
	elseif not on("MainPower") then
		return "2. Zapněte HLAVNÍ VYPÍNAČ panelu.", LCD_TEXT
	elseif not on("PtoActive") then
		if num("Rpm") > Config.Water.PUMP.PTO_MAX_RPM then
			return "3. Stáhněte RUČNÍ PLYN na volnoběh, pak zapněte POMOCNÝ POHON.", LCD_TEXT
		end
		return "3. Při volnoběhu zapněte POMOCNÝ POHON čerpadla.", LCD_TEXT
	elseif not on("TankValveOpen") then
		return "4. Otevřete SÁNÍ Z NÁDRŽE.", LCD_TEXT
	elseif num("Primed") < 1 then
		return if on("VacuumAuto") then "5. Vývěva zavodňuje čerpadlo..." else "5. Čerpadlo se zavodňuje. S VÝVĚVOU v poloze AUT je to rychlejší.", LCD_TEXT
	elseif not on("DischargeB1Open") and not on("DischargeB2Open") then
		return "6. Pomalu otevřete výtlak, ke kterému je připojená hadice.", LCD_TEXT
	elseif pressure > Config.Water.PRESSURE.DANGER_KNOCKDOWN then
		return "TLAK JE NEBEZPEČNĚ VYSOKÝ! Stáhněte plyn, optimum je 6 až 8 bar.", Theme.Colors.AccentRed
	elseif pressure < Config.Water.PRESSURE.OPTIMAL_MIN - 0.1 then
		return "7. Přidejte RUČNÍ PLYN nebo zvolte předvolbu tlaku. Optimum je 6 až 8 bar.", LCD_TEXT
	end
	return "Čerpadlo pracuje. Sledujte tlak a zásobu vody v nádrži.", Color3.fromRGB(130, 240, 160)
end

type Update = (dt: number) -> ()

-- Ruční kolo výtlaku: plynule se roztočí při otevírání i zavírání
local function dischargeWheel(root: Frame, x: number, name: string, attr: string, socketId: string): Update
	Parts.Text(root, x, 58, 150, 20, "VÝTLAK " .. name, 17, WHITE)
	local wheel = Parts.Handwheel(root, x, 136, 116)
	local sticker = Parts.Frame(root, x - 58, 204, 116, 26, WHITE, 4)
	local state = Parts.Text(sticker, 58, 13, 114, 24, "", 15, INK)
	local hose = Parts.Text(root, x, 243, 150, 18, "", 13, Color3.fromRGB(255, 222, 214))
	Parts.Hit(root, "Vytlak_" .. name, x - 65, 70, 130, 162, function()
		sendControl(attr, not on(attr))
	end)
	local turn = if on(attr) then 540 else 0
	return function(dt)
		local open = on(attr)
		local goal = if open then 540 else 0
		turn += math.clamp(goal - turn, -900 * dt, 900 * dt)
		wheel.Rotation = -turn -- vřeteno se otevírá proti směru hodin
		state.Text = if open then "OTEVŘENO" else "ZAVŘENO"
		sticker.BackgroundColor3 = if open then Color3.fromRGB(120, 215, 140) else WHITE
		hose.Text = if connected(socketId) then "hadice B připojena" else "bez hadice"
	end
end

-- Páka ručního plynu (na skutečném voze bowden pod panelem vlevo)
local function throttle(root: Frame): Update
	local x, top, len = 95, 312, 214
	Parts.Text(root, x, 276, 150, 20, "RUČNÍ PLYN", 17, WHITE)
	Parts.Text(root, x, 294, 150, 14, "MAX", 12, WHITE)
	Parts.Text(root, x, top + len + 18, 150, 14, "VOLNOBĚH", 12, WHITE)
	Parts.Frame(root, x - 11, top - 4, 22, len + 8, Color3.fromRGB(120, 124, 130), 11)
	Parts.Frame(root, x - 6, top, 12, len, Color3.fromRGB(18, 18, 20), 6)
	for i = 0, 10 do
		Parts.Frame(root, x + 18, top + 10 + (len - 20) * i / 10, if i % 5 == 0 then 14 else 8, 2, WHITE)
	end
	local handle = Parts.Frame(root, x, top, 64, 22, INK, 8)
	handle.AnchorPoint = Vector2.new(0.5, 0.5)
	Parts.Gradient(handle, ColorSequence.new(Color3.fromRGB(150, 150, 156), Color3.fromRGB(80, 80, 86)), 90)
	handle.BackgroundColor3 = WHITE
	Parts.Frame(handle, 12, 10, 40, 2, Color3.fromRGB(250, 205, 40))
	handle.ZIndex = 5

	local dragging = false
	local wanted = num("Rpm")
	local lastSent = 0.0
	local hit = Parts.Hit(root, "RucniPlyn", x - 42, top - 14, 84, len + 28, function() end)
	local function follow(screenY: number)
		-- AbsoluteSize už obsahuje zmenšení okna podle obrazovky
		local pad = 24 / (len + 28)
		local share = 1 - ((screenY - hit.AbsolutePosition.Y) / hit.AbsoluteSize.Y - pad) / (1 - 2 * pad)
		wanted = RPM.MIN + (RPM.MAX - RPM.MIN) * math.clamp(share, 0, 1)
		wanted = math.round(wanted / 25) * 25
	end
	local function flush()
		lastSent = os.clock()
		sendControl("Rpm", wanted)
	end
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			follow(input.Position.Y)
			flush()
		end
	end)
	table.insert(conns, UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			follow(input.Position.Y)
			if os.clock() - lastSent > 0.08 then
				flush()
			end
		end
	end))
	table.insert(conns, UserInputService.InputEnded:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			flush()
		end
	end))
	hit.MouseWheelForward:Connect(function()
		sendControl("Rpm", num("Rpm") + RPM.STEP)
	end)
	hit.MouseWheelBackward:Connect(function()
		sendControl("Rpm", num("Rpm") - RPM.STEP)
	end)
	return function()
		local rpm = if dragging then wanted else num("Rpm")
		local share = math.clamp((rpm - RPM.MIN) / (RPM.MAX - RPM.MIN), 0, 1)
		handle.Position = UDim2.fromOffset(x, top + 10 + (len - 20) * (1 - share))
	end
end

-- Parkovací brzda a postup obsluhy na pravé straně panelu
local function vehicleSide(root: Frame): Update
	local x = 825
	Parts.Text(root, x, 276, 160, 20, "PARKOVACÍ BRZDA", 15, WHITE)
	-- Páka vzduchové brzdy jako v kabině: nahoře jízda, dole zataženo; vedle kontrolka (P)
	Parts.Chrome(Parts.Frame(root, x - 56, 290, 112, 100, WHITE, 10))
	Parts.Frame(root, x - 53, 293, 106, 94, Color3.fromRGB(34, 36, 41), 8)
	local px, py = x - 24, 340
	Parts.Frame(root, px - 11, py - 38, 22, 76, Color3.fromRGB(12, 13, 15), 11)
	for i, t in ipairs({ "JÍZDA", "PARK" }) do
		Parts.Text(root, x + 24, if i == 1 then 304 else 377, 52, 14, t, 13, WHITE)
	end
	for i, dia in ipairs({ 34, 26, 18 }) do -- pryžová manžeta u čepu páky
		Parts.Disc(root, px, py, dia, Color3.fromRGB(22 + i * 12, 23 + i * 12, 26 + i * 12))
	end
	local shaft = Parts.Chrome(Parts.Frame(root, px, py, 9, 26, WHITE, 3))
	shaft.AnchorPoint = Vector2.new(0.5, 0.5)
	local knob = Parts.Disc(root, px, py, 30, Color3.fromRGB(190, 24, 26))
	local rim = Instance.new("UIStroke")
	rim.Thickness = 2
	rim.Color = Color3.fromRGB(96, 10, 12)
	rim.Parent = knob
	Parts.Disc(knob, 11, 10, 9, Color3.fromRGB(236, 120, 118)) -- odlesk
	local lamp: { TextLabel } = {}
	local ring = Parts.Disc(root, x + 24, py, 24, Color3.fromRGB(34, 36, 41))
	local ringLine = Instance.new("UIStroke")
	ringLine.Thickness = 2.5
	ringLine.Parent = ring
	lamp[1] = Parts.Text(root, x + 24, py, 24, 22, "P", 20, WHITE)
	lamp[2] = Parts.Text(root, x + 6, py - 1, 10, 34, "(", 32, WHITE)
	lamp[3] = Parts.Text(root, x + 42, py - 1, 10, 34, ")", 32, WHITE)
	local lever = if casAttr("HandbrakeSet") then 1 else -1
	local state = Parts.Text(root, x, 400, 160, 18, "", 14, WHITE)
	Parts.Hit(root, "Brzda", x - 60, 270, 120, 140, function()
		Remotes.Get("ToggleCasFeature"):FireServer("Handbrake")
	end)

	-- Schéma postupu jako tabulka na skutečném panelu
	local card = Parts.Frame(root, x - 74, 426, 148, 160, Color3.fromRGB(240, 242, 244), 6)
	Parts.Text(card, 74, 14, 140, 18, "POSTUP OBSLUHY", 13, INK)
	local rows = {}
	for i, t in ipairs({ "zajistit vozidlo", "hlavní vypínač", "pomocný pohon", "sání z nádrže", "zavodnění", "výtlak", "tlak 6 až 8 bar" }) do
		local y = 14 + i * 19
		local dot = Parts.Disc(card, 14, y, 10, LAMP_OFF)
		local l = Parts.Text(card, 84, y, 122, 18, i .. ". " .. t, 14, INK, Enum.Font.SourceSansSemibold)
		l.TextXAlignment = Enum.TextXAlignment.Left
		rows[i] = dot
	end
	return function()
		local secured = casAttr("HandbrakeSet")
		lever += ((if secured then 1 else -1) - lever) * 0.35
		knob.Position = UDim2.fromOffset(px, py + lever * 24)
		shaft.Position = UDim2.fromOffset(px, py + lever * 12)
		local red = if secured then Color3.fromRGB(255, 62, 54) else Color3.fromRGB(92, 48, 48)
		ringLine.Color = red
		for _, l in ipairs(lamp) do
			l.TextColor3 = red
		end
		state.Text = if secured then "ZATAŽENA" elseif casAttr("ChocksPlaced") then "klíny založeny" else "UVOLNĚNA"
		local p = num("PumpPressureBar")
		local done = {
			secured or casAttr("ChocksPlaced"),
			on("MainPower"),
			on("PtoActive"),
			on("TankValveOpen"),
			num("Primed") >= 1,
			on("DischargeB1Open") or on("DischargeB2Open"),
			p >= Config.Water.PRESSURE.OPTIMAL_MIN - 0.1 and p <= Config.Water.PRESSURE.OPTIMAL_MAX + 0.1,
		}
		for i, dot in ipairs(rows) do
			dot.BackgroundColor3 = if done[i] then Color3.fromRGB(40, 175, 80) else Color3.fromRGB(190, 194, 200)
		end
	end
end

-- Sváděcí rampa na zádi vozu: tři tlačítka směru, druhé stisknutí rampu zhasne. Nad nimi běží náhled šesti lamp
local function alleyButtons(plate: Frame, cx: number, cy: number): Update
	local title = Parts.Frame(plate, cx - 68, cy - 45, 136, 20, KNOB_ORANGE, 4)
	Parts.Text(title, 68, 10, 134, 18, "SVÁDĚCÍ RAMPA", 13, INK)
	local buttons: { [string]: TextButton } = {}
	for i, stop in ipairs({ { "Left", "<<" }, { "Both", "||" }, { "Right", ">>" } }) do
		local mode, label = stop[1], stop[2]
		local b = Instance.new("TextButton")
		b.Name = "Rampa_" .. mode
		b.Position = UDim2.fromOffset(cx - 68 + (i - 1) * 47, cy - 20)
		b.Size = UDim2.fromOffset(42, 34)
		b.Font = Enum.Font.SourceSansBold
		b.TextSize = 22
		b.Text = label
		b.Parent = plate
		Theme.Corner(b, 6)
		b.MouseButton1Click:Connect(function()
			local cas = Workspace:FindFirstChild("CAS")
			local current = cas and cas:GetAttribute("AlleyMode")
			Remotes.Get("ToggleCasFeature"):FireServer("Alley", if current == mode then "Off" else mode)
		end)
		buttons[mode] = b
	end
	Parts.Frame(plate, cx - 68, cy + 19, 136, 14, INK, 4)
	local dots = {}
	for i = 1, 6 do
		dots[i] = Parts.Disc(plate, cx - 55 + (i - 1) * 22, cy + 26, 8, LAMP_OFF)
	end
	return function()
		local cas = Workspace:FindFirstChild("CAS")
		local mode = cas and cas:GetAttribute("AlleyMode")
		for name, b in pairs(buttons) do
			b.BackgroundColor3 = if name == mode then KNOB_ORANGE else INK
			b.TextColor3 = if name == mode then INK else WHITE
		end
		-- Náhled opisuje skutečné lampy na voze
		if cas then
			for _, lamp in ipairs(CollectionService:GetTagged("CAS_Alley")) do
				local dot = lamp:IsDescendantOf(cas) and dots[lamp:GetAttribute("Index") :: number]
				if dot then
					dot.BackgroundColor3 = if lamp:GetAttribute("Lit") == true then KNOB_YELLOW else LAMP_OFF
				end
			end
		end
	end
end

-- Šedé pole: kontrolky, stavoznak, otočné spínače a otáčkoměr
local function switchPlate(root: Frame): Update
	Parts.Frame(root, 176, 196, 568, 236, Color3.fromRGB(110, 114, 120), 8)
	local plate = Parts.Frame(root, 179, 199, 562, 230, PLATE, 6)

	-- Kontrolka přehřátí (chod nasucho) a stavoznak vody
	Parts.Text(plate, 38, 15, 74, 26, "PŘEHŘÁTÍ ČERPADLA", 11, INK)
	local lampBase = Parts.Chrome(Parts.Disc(plate, 38, 44, 30, WHITE))
	local lamp = Parts.Disc(lampBase, 15, 15, 22, LAMP_OFF)
	Parts.Text(plate, 38, 76, 74, 16, "VODA", 14, Color3.fromRGB(28, 78, 170))
	Parts.Frame(plate, 14, 88, 22, 122, INK, 3)
	local leds = {}
	for i = 0, 4 do
		local y = 194 - i * 25
		leds[i] = Parts.Frame(plate, 18, y, 14, 12, LAMP_OFF, 2)
		Parts.Text(plate, 54, y + 6, 32, 14, ({ "0", "1/4", "1/2", "3/4", "1" })[i + 1], 13, INK)
	end

	local function toggle(attr: string): () -> ()
		return function()
			sendControl(attr, not on(attr))
		end
	end
	local two = { { Label = "0", Angle = -45 }, { Label = "I", Angle = 45 } }
	local main = Parts.Knob(plate, "HlavniVypinac", 134, 72, KNOB_GREEN, "HLAVNÍ VYPÍNAČ", two, toggle("MainPower"))
	local suction = Parts.Knob(plate, "SaniZNadrze", 246, 72, KNOB_BLUE, "SÁNÍ Z NÁDRŽE", two, toggle("TankValveOpen"))
	local fill = Parts.Knob(plate, "PlneniHydrant", 358, 72, KNOB_BLUE, "PLNĚNÍ Z HYDRANTU", two, toggle("FillValveOpen"))
	local vacuum = Parts.Knob(plate, "Vyveva", 134, 184, KNOB_RED, "VÝVĚVA", { { Label = "0", Angle = -45 }, { Label = "AUT", Angle = 45 } }, toggle("VacuumAuto"))
	local starting = 0.0
	local pto = Parts.Knob(plate, "PomocnyPohon", 246, 184, KNOB_YELLOW, "POMOCNÝ POHON", {
		{ Label = "0", Angle = -60 }, { Label = "I", Angle = 0 }, { Label = "II", Angle = 60 },
	}, function()
		if on("PtoActive") then
			sendControl("PtoActive", false)
		else
			starting = 0.6 -- přepínač se podrží v poloze II a pružina ho vrátí do I
			sendControl("PtoActive", true)
		end
	end)
	local beacons = Parts.Knob(plate, "Majaky", 358, 184, KNOB_ORANGE, "VÝSTRAŽNÁ SVĚTLA", two, function()
		Remotes.Get("ToggleCasFeature"):FireServer("Beacons")
	end)
	local tacho = Parts.Gauge(plate, 486, 66, 118, {
		Min = 0, Max = 3000, Major = 500, Minor = 100, Unit = "x100", Title = "OTÁČKY\nmin⁻¹", Dark = true, Scale = 0.01,
	})
	local running = Parts.Text(plate, 486, 135, 140, 16, "", 14, INK)
	local alley = alleyButtons(plate, 486, 192)

	local shown = 0.0
	return function(dt)
		local power = on("MainPower")
		local level = num("TankLevelLiters") / Config.Water.TANK_CAPACITY
		for i = 0, 4 do
			local lit = power and level > (if i == 0 then 0 else i / 4 - 0.02)
			leds[i].BackgroundColor3 = if not lit then LAMP_OFF elseif i == 0 then Color3.fromRGB(235, 60, 45) else Color3.fromRGB(70, 180, 255)
		end
		local hot = num("DrySeconds") > Config.Water.PUMP.DRY_WARN_SEC and os.clock() % 0.6 < 0.35
		lamp.BackgroundColor3 = if hot then Color3.fromRGB(255, 50, 36) else Color3.fromRGB(110, 34, 30)
		main(if power then 2 else 1)
		suction(if on("TankValveOpen") then 2 else 1)
		fill(if on("FillValveOpen") then 2 else 1)
		vacuum(if on("VacuumAuto") then 2 else 1)
		starting = math.max(0, starting - dt)
		pto(if starting > 0 then 3 elseif on("PtoActive") then 2 else 1)
		beacons(if casAttr("BeaconsOn") then 2 else 1)
		alley(dt)
		shown += (num("Rpm") - shown) * math.min(1, dt * 7)
		tacho(shown)
		running.Text = if on("PtoActive") then "ČERPADLO V CHODU" else "ČERPADLO STOJÍ"
		running.TextColor3 = if on("PtoActive") then Color3.fromRGB(16, 110, 50) else Color3.fromRGB(90, 94, 100)
	end
end

local function gauges(root: Frame): Update
	local GREEN, DANGER = Color3.fromRGB(50, 170, 80), Color3.fromRGB(214, 40, 34)
	local suction = Parts.Gauge(root, 286, 114, 136, {
		Min = -1, Max = 5, Major = 1, Minor = 0.25, Unit = "bar", Title = "SÁNÍ",
		Zones = { { From = -1, To = 0, Color = DANGER } },
	})
	local delivery = Parts.Gauge(root, 460, 112, 150, {
		Min = 0, Max = 16, Major = 2, Minor = 0.5, Unit = "bar", Title = "VÝTLAK NT",
		Zones = { { From = 6, To = 8, Color = GREEN }, { From = 10, To = 16, Color = DANGER } },
	})
	local hydrant = Parts.Gauge(root, 634, 114, 136, {
		Min = 0, Max = 10, Major = 2, Minor = 0.5, Unit = "bar", Title = "PŘÍVOD\nHYDRANT",
	})
	local s, d, h = 0.0, 0.0, 0.0
	return function(dt)
		local k = math.min(1, dt * 6)
		s += (num("SuctionBar") - s) * k
		d += (num("PumpPressureBar") - d) * k
		h += ((if num("HydrantInflowLpm") > 0 then 4.5 else 0) - h) * k
		-- Lehké chvění ručičky za chodu čerpadla
		local shake = if d > 0.5 then math.noise(os.clock() * 9, 3.1) * 0.12 else 0
		suction(s)
		delivery(d + shake)
		hydrant(h)
	end
end

local function display(root: Frame): Update
	Parts.Frame(root, 176, 442, 568, 148, INK, 10)
	local lcd = Parts.Frame(root, 186, 450, 548, 82, LCD, 5)
	local cells = {}
	for i, title in ipairs({ "TLAK", "PRŮTOK", "NÁDRŽ", "VYDRŽÍ" }) do
		local x = 68 + (i - 1) * 137
		Parts.Text(lcd, x, 10, 130, 14, title, 12, Color3.fromRGB(104, 146, 166))
		cells[i] = Parts.Text(lcd, x, 30, 136, 28, "", 24, LCD_TEXT, Enum.Font.RobotoMono)
	end
	Parts.Frame(lcd, 8, 47, 532, 1, Color3.fromRGB(44, 70, 84))
	local step = Parts.Text(lcd, 274, 65, 532, 32, "", 15, LCD_TEXT)

	Parts.Text(root, 240, 561, 110, 34, "REGULACE\nTLAKU", 14, WHITE)
	local buttons: { [number]: TextButton } = {}
	local options = { 0 }
	for _, bar in ipairs(Config.Water.PUMP.PRESETS) do
		table.insert(options, bar)
	end
	local w = 432 / #options
	for i, bar in ipairs(options) do
		local b = Instance.new("TextButton")
		b.Name = "Predvolba_" .. bar
		b.Position = UDim2.fromOffset(302 + (i - 1) * w, 542)
		b.Size = UDim2.fromOffset(w - 8, 38)
		b.Font = Enum.Font.SourceSansBold
		b.TextSize = 17
		b.TextColor3 = WHITE
		b.Text = if bar == 0 then "RUČNÍ PLYN" else "AUT " .. bar .. " bar"
		b.Parent = root
		Theme.Corner(b, 6)
		b.MouseButton1Click:Connect(function()
			sendControl("TargetBar", bar)
		end)
		buttons[bar] = b
	end
	return function()
		local power = on("MainPower")
		local flow, tank = num("TotalOutflowLpm"), num("TankLevelLiters")
		local net = flow - num("HydrantInflowLpm")
		cells[1].Text = if power then string.format("%.1f bar", num("PumpPressureBar")) else ""
		cells[2].Text = if power then string.format("%.0f l/min", flow) else ""
		cells[3].Text = if power then string.format("%.0f l", tank) else ""
		cells[4].Text = if not power then "" elseif net > 1 then string.format("%.0f min", math.floor(tank / net)) else "--"
		step.Text, step.TextColor3 = nextStep()
		for bar, b in pairs(buttons) do
			local active = power and num("TargetBar") == bar
			b.BackgroundColor3 = if active then Theme.Colors.AccentGreen else Theme.Colors.BgButton
		end
	end
end

local function openPanel(anchor: BasePart?)
	closePanel()
	getBranches()

	local sg = Instance.new("ScreenGui")
	sg.Name = "PumpPanelGui"
	sg.ResetOnSpawn = false
	sg.DisplayOrder = 5
	sg.Parent = playerGui
	gui = sg

	local root = Parts.Frame(sg, 0, 0, WIDTH, HEIGHT, WHITE, 20)
	root.Name = "Panel"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Active = true -- kliknutí mimo ovladače nepropadne do hry
	Parts.Gradient(root, ColorSequence.new(RED:Lerp(WHITE, 0.08), RED:Lerp(Color3.new(0, 0, 0), 0.18)), 90)
	Theme.Stroke(root, Color3.fromRGB(70, 74, 80), 5)
	local scale = Instance.new("UIScale")
	scale.Parent = root

	Parts.Frame(root, 168, 20, 2, HEIGHT - 40, Color3.fromRGB(130, 16, 16))
	Parts.Frame(root, 750, 20, 2, HEIGHT - 40, Color3.fromRGB(130, 16, 16))
	for _, p in ipairs({ { 18, 18 }, { 18, 594 }, { 902, 594 }, { 158, 258 }, { 762, 258 }, { 18, 258 }, { 902, 258 } }) do
		Parts.Screw(root, p[1], p[2])
	end
	Parts.Text(root, 460, 20, 400, 20, "ČERPADLO CAS 30  ·  3000 l/min při 10 bar", 14, Color3.fromRGB(255, 226, 220))

	local updates: { Update } = {
		dischargeWheel(root, 95, "B1", "DischargeB1Open", "CAS_B1"),
		dischargeWheel(root, 825, "B2", "DischargeB2Open", "CAS_B2"),
		throttle(root),
		vehicleSide(root),
		gauges(root),
		switchPlate(root),
		display(root),
	}

	local close = Instance.new("TextButton")
	close.Name = "Zavrit"
	close.Position = UDim2.fromOffset(WIDTH - 40, 10)
	close.Size = UDim2.fromOffset(30, 30)
	close.BackgroundColor3 = INK
	close.Font = Enum.Font.SourceSansBold
	close.TextSize = 20
	close.TextColor3 = WHITE
	close.Text = "X"
	close.ZIndex = 30
	close.Modal = true -- uvolní kurzor i při pohledu z první osoby
	close.Parent = root
	Theme.Corner(close, 6)
	close.MouseButton1Click:Connect(closePanel)

	table.insert(conns, RunService.RenderStepped:Connect(function(dt)
		local view = sg.AbsoluteSize
		scale.Scale = math.clamp(math.min(view.X / (WIDTH + 24), view.Y / (HEIGHT + 24)), 0.4, 1.25)
		local hrp = player.Character and player.Character.PrimaryPart
		if anchor and (not anchor.Parent or not hrp or player:GetAttribute("Down") == true or (hrp.Position - anchor.Position).Magnitude > MAX_DISTANCE) then
			closePanel()
			return
		end
		for _, update in ipairs(updates) do
			update(dt)
		end
	end))
end

function PumpPanelController.Init()
	ProximityPromptService.PromptTriggered:Connect(function(prompt, triggerPlayer)
		if triggerPlayer ~= player then
			return
		end
		local part = prompt.Parent
		if part and part:IsA("BasePart") and CollectionService:HasTag(part, "CAS_PumpPanel") then
			if gui then
				closePanel()
			else
				openPanel(part)
			end
		end
	end)

	-- Displej na skutečném panelu vozu ukazuje živý tlak
	task.spawn(function()
		while task.wait(0.25) do
			local cas = Workspace:FindFirstChild("CAS")
			local screen = cas and cas:FindFirstChild("DisplejCerpadla")
			local label = screen and screen:FindFirstChildWhichIsA("TextLabel", true)
			if label then
				label.Text = if on("MainPower") then (string.gsub(string.format("%.1f bar", num("PumpPressureBar")), "%.", ",")) else ""
			end
		end
	end)
end

return PumpPanelController
