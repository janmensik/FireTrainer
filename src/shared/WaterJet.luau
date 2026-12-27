--!strict
-- Dráha plného proudu: výtoková rychlost podle tlaku, tíže a odpor vzduchu.
-- Server podle ní počítá zásah, klient podle ní proud kreslí.

local Config = require(script.Parent:WaitForChild("Config"))

local WaterJet = {}

local STUDS = Config.STUDS_PER_METER
local GRAVITY = Vector3.new(0, -9.81 * STUDS, 0)
local AIR_DRAG = 1.2 -- 1/s při 150 l/min; při 6 barech pak vychází dostřik asi 24 m
local STEP_SEC = 0.04
local MAX_DROP = 40.0 -- studs pod ústí, dál se dráha nepočítá

export type Launch = {
	Origin: Vector3,
	Velocity: Vector3,
	Drag: number, -- 1/s
}

export type Trace = {
	Points: { Vector3 },
	Lengths: { number }, -- délka dráhy od ústí k jednotlivým bodům
}

function WaterJet.Launch(origin: Vector3, dir: Vector3, bar: number, lpm: number): Launch
	-- Torricelli: v = √(2p/ρ), 6 bar dává asi 35 m/s. Silnější proud vzduch brzdí méně
	local speed = math.sqrt(200 * math.max(bar, 0.5)) * STUDS
	return {
		Origin = origin,
		Velocity = dir.Unit * speed,
		Drag = AIR_DRAG * math.sqrt(150 / math.max(lpm, 30)),
	}
end

function WaterJet.Position(l: Launch, t: number): Vector3
	local fall = GRAVITY / l.Drag -- ustálená rychlost pádu
	return l.Origin + fall * t + (l.Velocity - fall) * ((1 - math.exp(-l.Drag * t)) / l.Drag)
end

function WaterJet.VelocityAt(l: Launch, t: number): Vector3
	local fall = GRAVITY / l.Drag
	return fall + (l.Velocity - fall) * math.exp(-l.Drag * t)
end

function WaterJet.Trace(l: Launch): Trace
	local points, lengths = { l.Origin }, { 0 }
	local total, t = 0.0, 0.0
	while total < Config.Fire.COOLING.Compact.Distance do
		t += STEP_SEC
		local p = WaterJet.Position(l, t)
		total += (p - points[#points]).Magnitude
		table.insert(points, p)
		table.insert(lengths, total)
		if l.Origin.Y - p.Y > MAX_DROP then
			break
		end
	end
	return { Points = points, Lengths = lengths }
end

-- Za jak dlouho voda urazí danou délku dráhy
function WaterJet.TimeAt(trace: Trace, length: number): number
	for i = 2, #trace.Lengths do
		local a, b = trace.Lengths[i - 1], trace.Lengths[i]
		if b >= length then
			return (i - 2 + math.clamp((length - a) / math.max(b - a, 1e-4), 0, 1)) * STEP_SEC
		end
	end
	return (#trace.Lengths - 1) * STEP_SEC
end

-- Nejbližší místo dráhy (nejdál maxLength od ústí) k danému bodu: vzdálenost, délka dráhy a místo
function WaterJet.Closest(trace: Trace, point: Vector3, maxLength: number): (number, number, Vector3)
	local best, bestLength, bestPoint = math.huge, 0.0, trace.Points[1]
	for i = 2, #trace.Points do
		local a, b = trace.Points[i - 1], trace.Points[i]
		local from = trace.Lengths[i - 1]
		if from >= maxLength then
			break
		end
		local seg = b - a
		local len = math.max(seg.Magnitude, 1e-4)
		local along = math.clamp((point - a):Dot(seg) / len, 0, math.min(len, maxLength - from))
		local q = a + seg * (along / len)
		local d = (point - q).Magnitude
		if d < best then
			best, bestLength, bestPoint = d, from + along, q
		end
	end
	return best, bestLength, bestPoint
end

-- Dopadne proud do louže? Louže je plochá: proud, který nad ní jen přeletí, ji nezasáhne
function WaterJet.HitsPool(trace: Trace, pool: BasePart, maxLength: number): boolean
	local half = pool.Size / 2
	local spread = math.tan(math.rad(Config.Fire.COOLING.Compact.HalfAngleDeg))
	for i = 2, #trace.Points do
		local a, b = trace.Points[i - 1], trace.Points[i]
		local from, to = trace.Lengths[i - 1], trace.Lengths[i]
		if from >= maxLength then
			break
		end
		local steps = math.max(1, math.ceil((to - from) / 0.5))
		for n = 1, steps do
			local length = from + (to - from) * n / steps
			if length > maxLength then
				length = maxLength
			end
			local p = pool.CFrame:PointToObjectSpace(a:Lerp(b, (length - from) / math.max(to - from, 1e-4)))
			local gap = Vector3.new(math.max(math.abs(p.X) - half.X, 0), math.max(math.abs(p.Y) - half.Y, 0), math.max(math.abs(p.Z) - half.Z, 0))
			if gap.Magnitude <= 0.4 + length * spread then
				return true
			end
			if length >= maxLength then
				break
			end
		end
	end
	return false
end

return WaterJet
