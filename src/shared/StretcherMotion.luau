--!strict
-- Pohyb nosítek nesených ve dvou. Nosítka jsou pevná tyč: tah i tlak podél ní přenáší jeden nosič
-- na druhého, krok do strany otáčí jen vlastním koncem kolem toho druhého.

local StretcherMotion = {}

StretcherMotion.SPEED_ONE = 7.5 -- studs/s, když nosítka vede jeden
StretcherMotion.SPEED_BOTH = 11.5 -- když oba jdou stejným směrem (nejrychlejší a nejšetrnější)
StretcherMotion.TURN_SPEED = 5.0 -- krok jednoho konce do strany

-- Rychlost podél nosítek; protichůdné kroky se odečtou, stejně silné se vyruší
function StretcherMotion.AxialSpeed(head: number, foot: number): number
	local sum = math.clamp(head + foot, -2, 2)
	local size = math.abs(sum)
	local speed = if size <= 1
		then size * StretcherMotion.SPEED_ONE
		else StretcherMotion.SPEED_ONE + (size - 1) * (StretcherMotion.SPEED_BOTH - StretcherMotion.SPEED_ONE)
	return if sum < 0 then -speed else speed
end

-- Jeden krok. center je střed nosítek, dir vodorovný směr od hlavy k nohám pacienta, half vzdálenost
-- nosiče od středu, head a foot přání nosičů (délka nejvýš 1). isFree zamítne polohu ve zdi; složky
-- pohybu se zkoušejí zvlášť, proto se dá podél překážky sunout.
function StretcherMotion.Step(
	center: Vector3,
	dir: Vector3,
	half: number,
	head: Vector3,
	foot: Vector3,
	dt: number,
	isFree: (Vector3, Vector3) -> boolean
): (Vector3, Vector3)
	local headAxial, footAxial = head:Dot(dir), foot:Dot(dir)
	local headSide, footSide = head - dir * headAxial, foot - dir * footAxial

	local function try(newCenter: Vector3, newDir: Vector3)
		if isFree(newCenter, newDir) then
			center, dir = newCenter, newDir
		end
	end

	local speed = StretcherMotion.AxialSpeed(headAxial, footAxial)
	if math.abs(speed) > 0.01 then
		try(center + dir * (speed * dt), dir)
	end
	if headSide.Magnitude > 0.01 then
		local footAt = center + dir * half
		local headAt = center - dir * half + headSide * (StretcherMotion.TURN_SPEED * dt)
		local newDir = (footAt - headAt).Unit
		try(footAt - newDir * half, newDir)
	end
	if footSide.Magnitude > 0.01 then
		local headAt = center - dir * half
		local footAt = center + dir * half + footSide * (StretcherMotion.TURN_SPEED * dt)
		local newDir = (footAt - headAt).Unit
		try(headAt + newDir * half, newDir)
	end
	return center, dir
end

return StretcherMotion
