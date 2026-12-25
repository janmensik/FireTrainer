--!strict
-- Kreslené přístroje pro ovládací panely: budík, otočný spínač, ruční kolo a kontrolka.
-- Vše z běžných prvků GUI (bez obrázků), středy a rozměry v pixelech návrhu.

local PanelParts = {}

local WHITE = Color3.fromRGB(246, 246, 242)
local INK = Color3.fromRGB(26, 28, 32)
local CHROME = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(236, 238, 241)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(140, 145, 152)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(214, 217, 221)),
})

function PanelParts.Frame(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, radius: number?): Frame
	local f = Instance.new("Frame")
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Parent = parent
	if radius then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, radius)
		c.Parent = f
	end
	return f
end

-- Kruh daný středem
function PanelParts.Disc(parent: Instance, cx: number, cy: number, dia: number, color: Color3): Frame
	local f = PanelParts.Frame(parent, cx, cy, dia, dia, color)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = f
	return f
end

function PanelParts.Gradient(parent: Instance, seq: ColorSequence, rotation: number?)
	local g = Instance.new("UIGradient")
	g.Color = seq
	g.Rotation = rotation or 90
	g.Parent = parent
end

function PanelParts.Chrome(f: Frame): Frame
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	PanelParts.Gradient(f, CHROME, 60)
	return f
end

function PanelParts.Text(parent: Instance, x: number, y: number, w: number, h: number, text: string, size: number, color: Color3, font: Enum.Font?): TextLabel
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0.5)
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(w, h)
	l.BackgroundTransparency = 1
	l.Font = font or Enum.Font.SourceSansBold
	l.TextSize = size
	l.TextColor3 = color
	l.TextWrapped = true
	l.Text = text
	l.Parent = parent
	return l
end

-- Neviditelná plocha pro klik přes celý prvek
function PanelParts.Hit(parent: Instance, name: string, x: number, y: number, w: number, h: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundTransparency = 1
	b.Text = ""
	b.ZIndex = 20
	b.Parent = parent
	b.MouseButton1Click:Connect(onClick)
	return b
end

function PanelParts.Screw(parent: Instance, x: number, y: number)
	PanelParts.Chrome(PanelParts.Disc(parent, x, y, 11, WHITE))
	local slot = PanelParts.Frame(parent, x, y, 7, 2, Color3.fromRGB(70, 74, 80))
	slot.AnchorPoint = Vector2.new(0.5, 0.5)
	slot.Rotation = 35
end

local SWEEP = 270 -- stupňů mezi nejnižší a nejvyšší hodnotou

export type GaugeSpec = {
	Min: number,
	Max: number,
	Major: number,
	Minor: number,
	Unit: string,
	Title: string,
	Dark: boolean?,
	Scale: number?, -- násobek pro popisky (otáčky x100)
	Zones: { { From: number, To: number, Color: Color3 } }?,
}

-- Kruhový budík; vrací funkci, která nastaví ručičku
function PanelParts.Gauge(parent: Instance, cx: number, cy: number, dia: number, spec: GaugeSpec): (number) -> ()
	local face = if spec.Dark then INK else WHITE
	local ink = if spec.Dark then WHITE else INK
	PanelParts.Disc(parent, cx + 2, cy + 4, dia + 4, Color3.fromRGB(20, 8, 8)).BackgroundTransparency = 0.6
	PanelParts.Chrome(PanelParts.Disc(parent, cx, cy, dia, WHITE))
	PanelParts.Disc(parent, cx, cy, dia - 10, face)

	local r = dia / 2 - 8
	local span = spec.Max - spec.Min
	local function angle(v: number): number
		return -SWEEP / 2 + SWEEP * math.clamp((v - spec.Min) / span, 0, 1)
	end
	local function tick(v: number, len: number, width: number, color: Color3, inset: number)
		local a = math.rad(angle(v))
		local d = r - inset - len / 2
		local t = PanelParts.Frame(parent, cx + math.sin(a) * d, cy - math.cos(a) * d, width, len, color)
		t.AnchorPoint = Vector2.new(0.5, 0.5)
		t.Rotation = angle(v)
	end
	-- Barevné pásmo z krátkých dílků po obvodu
	for _, z in ipairs(spec.Zones or {}) do
		local steps = math.max(1, math.ceil((z.To - z.From) / span * 54))
		for i = 0, steps do
			tick(z.From + (z.To - z.From) * i / steps, 5, r * 0.105, z.Color, 0)
		end
	end
	for i = 0, math.round(span / spec.Minor) do
		tick(spec.Min + i * spec.Minor, 5, 1, ink, 2)
	end
	for i = 0, math.round(span / spec.Major) do
		local v = spec.Min + i * spec.Major
		tick(v, 9, 2, ink, 2)
		local a = math.rad(angle(v))
		local label = string.format("%g", v * (spec.Scale or 1))
		PanelParts.Text(parent, cx + math.sin(a) * (r - 20), cy - math.cos(a) * (r - 20), 30, 14, label, math.max(11, dia * 0.1), ink)
	end
	PanelParts.Text(parent, cx, cy - dia * 0.17, dia * 0.6, 14, spec.Unit, math.max(11, dia * 0.095), ink)
	PanelParts.Text(parent, cx, cy + dia * 0.33, dia * 0.6, 26, spec.Title, math.max(11, dia * 0.095), ink)

	-- Ručička se otáčí kolem středu držáku
	local arm = PanelParts.Frame(parent, cx, cy, 10, r * 2, WHITE)
	arm.AnchorPoint = Vector2.new(0.5, 0.5)
	arm.BackgroundTransparency = 1
	local needle = PanelParts.Frame(arm, 5, r * 0.16, 3, r * 1.06, Color3.fromRGB(206, 28, 26), 2)
	needle.AnchorPoint = Vector2.new(0.5, 0)
	PanelParts.Disc(parent, cx, cy, dia * 0.12, Color3.fromRGB(40, 42, 46))
	return function(v: number)
		arm.Rotation = angle(v)
	end
end

export type KnobStop = { Label: string, Angle: number }

-- Otočný spínač s popsanými polohami; vrací funkci, která ho natočí na danou polohu
function PanelParts.Knob(parent: Instance, name: string, cx: number, cy: number, color: Color3, title: string, stops: { KnobStop }, onClick: () -> ()): (number) -> ()
	local plate = PanelParts.Frame(parent, cx, cy - 47, 104, 30, color, 4)
	plate.AnchorPoint = Vector2.new(0.5, 0.5)
	local luma = color.R * 0.3 + color.G * 0.59 + color.B * 0.11
	PanelParts.Text(plate, 52, 15, 100, 28, title, 13, if luma > 0.6 then INK else Color3.new(1, 1, 1))
	for _, s in ipairs(stops) do
		local a = math.rad(s.Angle)
		PanelParts.Text(parent, cx + math.sin(a) * 34, cy + 2 - math.cos(a) * 28, 30, 14, s.Label, 14, INK)
	end
	PanelParts.Disc(parent, cx + 1, cy + 5, 44, Color3.fromRGB(90, 94, 100))
	PanelParts.Chrome(PanelParts.Disc(parent, cx, cy + 3, 44, WHITE))
	local body = PanelParts.Disc(parent, cx, cy + 3, 36, color:Lerp(Color3.new(0, 0, 0), 0.35))
	local grip = PanelParts.Frame(body, 18, 18, 13, 38, color, 5)
	grip.AnchorPoint = Vector2.new(0.5, 0.5)
	local mark = PanelParts.Frame(grip, 6.5, 3, 3, 15, WHITE, 1)
	mark.AnchorPoint = Vector2.new(0.5, 0)
	PanelParts.Hit(parent, name, cx - 52, cy - 62, 104, 92, onClick)
	return function(stop: number)
		body.Rotation = stops[stop].Angle
	end
end

-- Hliníkové ruční kolo vřetenového ventilu ve tvaru květu; vrací otočný díl
function PanelParts.Handwheel(parent: Instance, cx: number, cy: number, dia: number): Frame
	local wheel = PanelParts.Frame(parent, cx, cy, dia, dia, WHITE)
	wheel.AnchorPoint = Vector2.new(0.5, 0.5)
	wheel.BackgroundTransparency = 1
	local c = dia / 2
	for i = 0, 5 do
		local a = math.rad(i * 60)
		local lobe = PanelParts.Disc(wheel, c + math.sin(a) * dia * 0.31, c - math.cos(a) * dia * 0.31, dia * 0.36, WHITE)
		lobe.BackgroundTransparency = 1
		local ring = Instance.new("UIStroke")
		ring.Color = if i % 2 == 0 then Color3.fromRGB(196, 200, 205) else Color3.fromRGB(176, 181, 187)
		ring.Thickness = dia * 0.055
		ring.Parent = lobe
	end
	PanelParts.Chrome(PanelParts.Disc(wheel, c, c, dia * 0.34, WHITE))
	PanelParts.Disc(wheel, c, c, dia * 0.15, Color3.fromRGB(110, 114, 120))
	-- Barevná značka, podle které je vidět otáčení
	PanelParts.Disc(wheel, c, dia * 0.03, dia * 0.09, Color3.fromRGB(250, 205, 40))
	return wheel
end

return PanelParts
