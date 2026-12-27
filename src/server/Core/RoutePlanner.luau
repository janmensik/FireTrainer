--!strict
-- Trasa vozu po silnici: vyhne se kuželům, pásce, CAS a zaparkovaným vozům a najde průjezd i po krajnici.
-- Čistý výpočet bez zásahu do světa, překážky a zkoušku krajnice dodá ServiceVehicle.

local RoutePlanner = {}

export type Goal = CFrame
export type Options = {
	Side: number, -- 1 = vůz přijíždí od +Z, -1 = od -Z
	StartZ: number,
	Lane: number, -- pruh, kterého se vůz drží, když nemusí uhýbat
	FixedStart: boolean?, -- vůz už jede, začátek trasy se nesmí posunout do strany
	HalfLength: number, -- polovina délky vozu
	Goals: { Goal }, -- místa k zastavení v pořadí, jak jsou výhodná
	Obstacles: { Vector3 }, -- body, přes které vůz nesmí
	VergeFree: (CFrame) -> boolean, -- je na krajnici volno
}
export type Route = {
	Poses: { CFrame },
	Turn: number, -- index, od kterého vůz zajíždí na místo a trasa už se nedá přeplánovat
	Goal: Goal?, -- nil = k žádnému místu nešlo dojet, trasa končí před překážkou
}

local HALF_WIDTH = 4.7 -- studs, polovina šířky vozu, patky kužele a rezerva
local ROAD = 10 -- studs od středu, kde vůz ještě jede celý po vozovce
local VERGE = 18
local DZ = 2 -- studs, krok trasy podél silnice; do strany se za krok posune nejvýš o 1 stud
local SMOOTH = 4 -- kroků na každou stranu, vyhlazení trasy
local RESERVES = { 8, 4, 1 } -- studs před a za překážkou, zkouší se od největší
local S_CURVE = 24.0

-- Projede vůz touto polohou, aniž by něco přejel?
function RoutePlanner.IsClear(pose: CFrame, halfLength: number, obstacles: { Vector3 }): boolean
	for _, point in ipairs(obstacles) do
		local p = pose:PointToObjectSpace(Vector3.new(point.X, pose.Position.Y, point.Z))
		if math.abs(p.X) < HALF_WIDTH and math.abs(p.Z) < halfLength + 0.7 then
			return false
		end
	end
	return true
end

local function allClear(poses: { CFrame }, options: Options): boolean
	for _, pose in ipairs(poses) do
		if not RoutePlanner.IsClear(pose, options.HalfLength, options.Obstacles) then
			return false
		end
	end
	return true
end

local function yawOf(side: number): number
	return if side > 0 then 0 else math.pi
end

-- Úhel, o který se vůz musí na místě otočit proti směru příjezdu (-pi až pi)
local function turnOf(goal: Goal, side: number): number
	local look = goal.LookVector
	return (math.atan2(-look.X, -look.Z) - yawOf(side) + math.pi) % (2 * math.pi) - math.pi
end

-- Kde (z) vůz z pruhu x opustí přímou jízdu
local function turnZ(goal: Goal, side: number): number
	return if math.abs(turnOf(goal, side)) > math.pi * 0.98 then goal.Position.Z else goal.Position.Z + side * S_CURVE
end

-- Zajetí z pruhu x na místo: ve směru jízdy esíčkem, do protisměru půlkruhem, jinak obloukem
local function finish(goal: Goal, x: number, side: number): { CFrame }?
	local spot = goal.Position
	local across = spot.X - x
	local delta = turnOf(goal, side)
	local yaw = yawOf(side)
	local poses = {}
	if math.abs(delta) > math.pi * 0.98 then
		if math.abs(across) < 16 then
			return nil -- tak malý kruh vůz neopíše
		end
		local toward = -side * math.sign(across)
		for i = 1, 24 do
			local angle = i / 24 * math.pi
			local at = Vector3.new(x + across / 2 * (1 - math.cos(angle)), 0, spot.Z - side * math.abs(across) / 2 * math.sin(angle))
			table.insert(poses, CFrame.new(at) * CFrame.Angles(0, yaw + toward * angle, 0))
		end
	elseif math.abs(delta) < 0.05 then
		if math.abs(across) > 14 then
			return nil -- příliš prudké vybočení
		end
		for i = 1, 16 do
			local t = i / 16
			local slope = across * 6 * t * (1 - t) / S_CURVE
			local at = Vector3.new(x + across * t * t * (3 - 2 * t), 0, spot.Z + side * S_CURVE * (1 - t))
			table.insert(poses, CFrame.new(at) * CFrame.Angles(0, yaw - side * math.atan(slope), 0))
		end
	else
		local a, b, c = Vector3.new(x, 0, turnZ(goal, side)), Vector3.new(x, 0, spot.Z), Vector3.new(spot.X, 0, spot.Z)
		for i = 1, 16 do
			local t = i / 16
			table.insert(poses, CFrame.new(a:Lerp(b, t):Lerp(b:Lerp(c, t), t)) * CFrame.Angles(0, yaw + delta * t, 0))
		end
	end
	-- Přesně na místo, bez zaokrouhlení
	poses[#poses] = CFrame.new(spot.X, 0, spot.Z) * goal.Rotation
	return poses
end

type Cell = { Cost: number, From: number } -- From = předchozí směr posunu
type Grid = {
	Count: number, -- počet kroků podél silnice
	First: number,
	Last: number,
	Cells: { { [number]: Cell } }, -- [krok][klíč polohy a směru]
}

local function key(column: number, dir: number): number
	return column * 3 + dir
end

-- Nejlevnější průjezd každým krokem silnice (dynamické programování přes polohu v šířce a směr posunu)
local function search(options: Options, count: number, reserve: number, verge: boolean): Grid
	local limit = if verge then VERGE else ROAD
	-- Sloupec 0 je pruh vozu, při přeplánování musí být v rozsahu vždy
	local first: number = math.min(0, math.ceil(-limit - options.Lane))
	local last: number = math.max(0, math.floor(limit - options.Lane))
	local reach = options.HalfLength + 0.7 + reserve
	local blocked: { [number]: boolean } = {}
	local width = last - first + 1
	for _, point in ipairs(options.Obstacles) do
		local along = (options.StartZ - point.Z) * options.Side
		for i = math.max(1, math.ceil((along - reach) / DZ) + 1), math.min(count, math.floor((along + reach) / DZ) + 1) do
			for column = math.max(first, math.ceil(point.X - HALF_WIDTH - options.Lane)), math.min(last, math.floor(point.X + HALF_WIDTH - options.Lane)) do
				blocked[i * width + column - first] = true
			end
		end
	end
	local function isBlocked(i: number, column: number): boolean
		local id = i * width + column - first
		if blocked[id] == nil then
			local x = options.Lane + column
			local z = options.StartZ - options.Side * (i - 1) * DZ
			blocked[id] = math.abs(x) > ROAD and not options.VergeFree(CFrame.new(x, 0, z))
		end
		return blocked[id]
	end

	local cells: { { [number]: Cell } } = { {} }
	for column = first, last do
		if (column == 0 or not options.FixedStart) and not isBlocked(1, column) then
			cells[1][key(column, 0)] = { Cost = math.abs(column) * 3, From = 0 }
		end
	end
	for i = 2, count do
		local row: { [number]: Cell } = {}
		local before = cells[i - 1]
		for column = first, last do
			for dir = -1, 1 do
				local from = column - dir
				local best, bestFrom = math.huge, 0
				for old = -1, 1 do
					local cell = before[key(from, old)]
					if cell and cell.Cost + math.abs(dir - old) * 4 < best then
						best, bestFrom = cell.Cost + math.abs(dir - old) * 4, old
					end
				end
				if best < math.huge and not isBlocked(i, column) then
					local x = math.abs(options.Lane + column)
					local cost = best + math.abs(column) * 0.05 + math.abs(dir) * 0.5 + (if x > ROAD then 1 else 0)
					row[key(column, dir)] = { Cost = cost, From = bestFrom }
				end
			end
		end
		cells[i] = row
	end
	return { Count = count, First = first, Last = last, Cells = cells }
end

-- Vyhlazené polohy vozu od začátku do kroku, ve kterém má být v daném pruhu a jet rovně
local function trace(grid: Grid, options: Options, i: number, column: number): { CFrame }
	local xs = table.create(i, 0)
	local dir = 0
	for step = i, 1, -1 do
		xs[step] = options.Lane + column
		local cell = grid.Cells[step][key(column, dir)]
		column -= dir
		dir = cell.From
	end
	for _ = 1, 2 do
		local smooth = table.create(i, 0)
		for step = 1, i do
			local window = math.min(SMOOTH, step - 1, i - step)
			local sum = 0
			for other = step - window, step + window do
				sum += xs[other]
			end
			smooth[step] = sum / (2 * window + 1)
		end
		xs = smooth
	end
	local poses = {}
	for step = 1, i do
		local slope = if step == 1 or step == i then 0 else (xs[step + 1] - xs[step - 1]) / (2 * DZ)
		local z = options.StartZ - options.Side * (step - 1) * DZ
		table.insert(poses, CFrame.new(xs[step], 0, z) * CFrame.Angles(0, yawOf(options.Side) - options.Side * math.atan(slope), 0))
	end
	return poses
end

-- Trasa k prvnímu dosažitelnému místu. Když se k žádnému nedá dojet, trasa končí co nejblíž před překážkou;
-- nil = vůz se nemůže ani rozjet.
function RoutePlanner.Plan(options: Options): Route?
	local side = options.Side
	local count = 1
	for _, goal in ipairs(options.Goals) do
		count = math.max(count, math.floor((options.StartZ - turnZ(goal, side)) * side / DZ) + 1)
	end
	local grids: { Grid } = {}
	local function grid(index: number): Grid
		if not grids[index] then
			local reserve = RESERVES[(index - 1) % #RESERVES + 1]
			grids[index] = search(options, count, reserve, index > #RESERVES)
		end
		return grids[index]
	end

	for _, goal in ipairs(options.Goals) do
		local z = turnZ(goal, side)
		local i = math.floor((options.StartZ - z) * side / DZ) + 1
		if i >= 1 then
			local ends: { [number]: { CFrame } | false } = {}
			for index = 1, 2 * #RESERVES do
				local found = grid(index)
				local best, bestCost = 0, math.huge
				for column = found.First, found.Last do
					local cell = found.Cells[i][key(column, 0)]
					if cell and cell.Cost < bestCost then
						if ends[column] == nil then
							local poses = finish(goal, options.Lane + column, side)
							ends[column] = if poses and allClear(poses, options) then poses else false
						end
						if ends[column] then
							best, bestCost = column, cell.Cost
						end
					end
				end
				if bestCost < math.huge then
					local poses = trace(found, options, i, best)
					if allClear(poses, options) then
						local turn = #poses
						for _, pose in ipairs(ends[best] :: { CFrame }) do
							table.insert(poses, pose)
						end
						return { Poses = poses, Turn = turn, Goal = goal }
					end
				end
			end
		end
	end

	local furthest: Route? = nil
	for index = 1, 2 * #RESERVES do
		local found = grid(index)
		for i = found.Count, 1, -1 do
			if furthest and i <= #furthest.Poses then
				break
			end
			local best, bestCost = 0, math.huge
			for column = found.First, found.Last do
				local cell = found.Cells[i][key(column, 0)]
				if cell and cell.Cost < bestCost then
					best, bestCost = column, cell.Cost
				end
			end
			if bestCost < math.huge then
				local poses = trace(found, options, i, best)
				if allClear(poses, options) then
					furthest = { Poses = poses, Turn = #poses, Goal = nil }
					break
				end
			end
		end
	end
	return furthest
end

return RoutePlanner
