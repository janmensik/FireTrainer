--!strict
-- Kontrola, jak velkou část obvodu kolem daného místa uzavírá natažená páska (čistý výpočet v půdorysu)

local Cordon = {}

export type Span = { A: Vector3, B: Vector3 }

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Nejmenší vodorovná vzdálenost pásky od středu
function Cordon.Distance(center: Vector3, span: Span): number
	local a, b, c = flat(span.A), flat(span.B), flat(center)
	local ab = b - a
	local len2 = ab:Dot(ab)
	local t = if len2 > 1e-6 then math.clamp((c - a):Dot(ab) / len2, 0, 1) else 0
	return (a + ab * t - c).Magnitude
end

-- Počet výsečí (z bins), které kryje páska vzdálená od středu aspoň minRadius
function Cordon.Covered(center: Vector3, spans: { Span }, minRadius: number, bins: number): number
	local hit = table.create(bins, false)
	local width = 2 * math.pi / bins
	for _, span in ipairs(spans) do
		if Cordon.Distance(center, span) >= minRadius then
			local a, b = flat(span.A - center), flat(span.B - center)
			local from = math.atan2(a.Z, a.X)
			-- Úhel, pod kterým je páska ze středu vidět, kratší cestou
			local sweep = math.atan2(a.X * b.Z - a.Z * b.X, a:Dot(b))
			local steps = math.max(1, math.ceil(math.abs(sweep) / (width / 4)))
			for i = 0, steps do
				local angle = (from + sweep * i / steps) % (2 * math.pi)
				hit[math.floor(angle / width) % bins + 1] = true
			end
		end
	end
	local count = 0
	for _, covered in ipairs(hit) do
		if covered then
			count += 1
		end
	end
	return count
end

return Cordon
