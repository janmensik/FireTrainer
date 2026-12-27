--!strict
-- Vozy přivolaných složek: najde volné místo k zaparkování a přijede k němu po silnici.
-- Kužely a pásku objede (i po krajnici). Když uzavírají celou silnici, zastaví před nimi a tam také zaparkuje.
-- Díly jsou přivařené k ukotvené karoserii, za jízdy se tak posouvá jediný díl.

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Arrival = require(Shared:WaitForChild("Arrival"))
local Config = require(Shared:WaitForChild("Config"))

local RoutePlanner = require(script.Parent:WaitForChild("RoutePlanner"))
local UnitTruckBuilder = require(script.Parent:WaitForChild("UnitTruckBuilder"))
local VanBuilder = require(script.Parent:WaitForChild("VanBuilder"))

local ServiceVehicle = {}

local SPEED = 30.0 -- studs/s
local RUN = 200.0 -- studs, z jaké dálky vůz přijíždí
local BRAKE = 12.0 -- studs/s^2, plynulé zastavení na konci trasy
local VAN_HALF = 8.3 -- studs, polovina délky dodávky
local BLEND = 5.0 -- studs, na kterých se vůz po přeplánování natočí do nové trasy
local BEHIND_CAS = 120.0 -- studs, jak daleko za CAS vůz nejblíž vyjede
local BEHIND_CONES = 80.0 -- studs, jak daleko za kužely a páskou vůz nejblíž vyjede
local VERGE = 21.0 -- studs od středu silnice, kde se parkuje
local STEP = 9.0

local reserved: { [string]: CFrame } = {} -- místa vozů, které jsou na místě nebo k němu jedou

-- Nový scénář: parkovací místa jsou zase volná
function ServiceVehicle.Reset()
	table.clear(reserved)
end

local function roadEnd(side: number): number
	return if side > 0 then Config.Road.FAR_END else Config.Road.NEAR_END
end

local function casPosition(): Vector3?
	local cas = Workspace:FindFirstChild("CAS")
	return if cas and cas:IsA("Model") then cas:GetPivot().Position else nil
end

-- Body na obrysu obdélníku, aby se s nimi počítalo jako s kužely
local function outline(points: { Vector3 }, at: CFrame, halfWidth: number, halfLength: number)
	for x = -halfWidth, halfWidth, halfWidth do
		for z = -halfLength, halfLength, halfLength / 6 do
			table.insert(points, at * Vector3.new(x, 0, z))
		end
	end
end

-- Kužely a páska s jejími sloupky
local function perimeter(): { Vector3 }
	local points = {}
	for _, marker in ipairs(CollectionService:GetTagged("SafetyPerimeter")) do
		if marker:IsA("Model") and marker:IsDescendantOf(Workspace) then
			table.insert(points, marker:GetPivot().Position)
		end
	end
	local active = Workspace:FindFirstChild("ActiveScenario")
	for _, tape in ipairs(if active then active:GetChildren() else {}) do
		local from, to = tape:GetAttribute("From"), tape:GetAttribute("To")
		if tape.Name == "DeployedTape" and typeof(from) == "Vector3" and typeof(to) == "Vector3" then
			local count = math.max(1, math.ceil((to - from).Magnitude))
			for i = 0, count do
				table.insert(points, from:Lerp(to, i / count))
			end
		end
	end
	return points
end

-- Přes co vůz nesmí: uzávěra, CAS a vozy ostatních složek
local function obstacles(name: string): { Vector3 }
	local points = perimeter()
	local cas = Workspace:FindFirstChild("CAS")
	if cas and cas:IsA("Model") then
		outline(points, cas:GetPivot(), 3.5, 12)
	end
	for other, place in pairs(reserved) do
		if other ~= name then
			outline(points, place, 2.9, 8)
		end
	end
	return points
end

local function isFree(place: CFrame, name: string, blocks: { Vector3 }): boolean
	if not RoutePlanner.IsClear(place, VAN_HALF, blocks) then
		return false
	end
	for key, other in pairs(reserved) do
		if key == name then
			continue
		end
		local gap = other.Position - place.Position
		if math.abs(gap.X) < 9 and math.abs(gap.Z) < 27 then
			return false
		end
	end
	local params = OverlapParams.new()
	params.RespectCanCollide = true
	params.MaxParts = 1
	-- Vůz i s nosítky za zádí; silnice, obrubník a terén jsou pod kontrolovaným prostorem
	return #Workspace:GetPartBoundsInBox(place * CFrame.new(0, 4.6, 3), Vector3.new(8, 7, 26), params) == 0
end

-- Místa k zaparkování od nejlepšího: to, které určil scénář, a jeho okolí, jinak krajnice u CAS, zádí k zásahu
local function findSpots(name: string, wanted: CFrame?): { CFrame }
	local blocks = obstacles(name)
	local places = {}
	local function try(place: CFrame)
		if isFree(place, name, blocks) then
			table.insert(places, place)
		end
	end
	if wanted then
		try(wanted)
		for i = 1, 8 do
			try(wanted + Vector3.new(0, 0, i * STEP))
			try(wanted - Vector3.new(0, 0, i * STEP))
		end
		return places
	end
	local target = Arrival.Target()
	local cas = casPosition() or target + Vector3.new(0, 0, 60)
	local away = if cas.Z >= target.Z then 1 else -1
	local turn = CFrame.Angles(0, if away > 0 then math.pi else 0, 0)
	local near = if cas.X >= 0 then 1 else -1
	for i = 4, 18 do
		local z = cas.Z + away * i * STEP
		if math.abs(z) > roadEnd(away) then
			break
		end
		try(CFrame.new(near * VERGE, 0, z) * turn)
		try(CFrame.new(-near * VERGE, 0, z) * turn)
	end
	return places
end

-- Když není volné žádné místo, zůstane to, které určil scénář, nebo krajnice u CAS
local function anySpot(wanted: CFrame?): CFrame
	local cas = casPosition() or Arrival.Target() + Vector3.new(0, 0, 60)
	return wanted or CFrame.new(if cas.X >= 0 then VERGE else -VERGE, 0, cas.Z)
end

-- Z kterého konce silnice přijet, aby vůz neprojížděl místem zásahu ani kolem CAS
local function pickSide(place: CFrame): number
	local best, bestScore = 1, math.huge
	for _, side in ipairs({ 1, -1 }) do
		local function between(z: number): boolean
			return (z - place.Position.Z) * side > 0
		end
		local score = if between(Arrival.Target().Z) then 2 else 0
		local cas = casPosition()
		if cas and between(cas.Z) then
			score += 1
		end
		if score < bestScore then
			best, bestScore = side, score
		end
	end
	return best
end

local function weldTo(body: BasePart, model: Model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= body then
			local weld = Instance.new("Weld")
			weld.Part0 = body
			weld.Part1 = d
			weld.C0 = body.CFrame:ToObjectSpace(d.CFrame)
			weld.Parent = d
			d.Massless = true
			d.Anchored = false
		end
	end
end

local function build(parent: Instance, name: string, kind: string, base: CFrame): (Model, BasePart)
	if kind == "Truck" then
		return UnitTruckBuilder.Build(parent, base)
	end
	local body = VanBuilder.Van(parent, name, base, VanBuilder.Styles[kind])
	local model = body.Parent :: Model
	weldTo(body, model)
	return model, body
end

-- Zaparkovaná sanitka má otevřenou záď a vystavená nosítka, ostatní vozy zůstanou, jak přijely
local function park(parent: Instance, name: string, kind: string, place: CFrame)
	reserved[name] = place
	if kind == "Ambulance" then
		VanBuilder.Ambulance(parent, place)
	else
		build(parent, name, kind, place)
	end
end

-- Postaví vůz rovnou na místo, bez jízdy (automatické testy)
function ServiceVehicle.Place(parent: Instance, name: string, kind: string, wanted: CFrame?)
	park(parent, name, kind, findSpots(name, wanted)[1] or anySpot(wanted))
end

export type Trip = {
	Side: number, -- 1 = přijíždí od +Z, -1 = od -Z
	StartZ: number,
	Lane: number,
	HalfLength: number,
	Speed: number,
	Goals: { CFrame }, -- místa k zastavení od nejlepšího
	Obstacles: () -> { Vector3 },
	Heading: ((CFrame) -> ())?, -- kde vůz zastaví; volá se po naplánování i po každé změně trasy
}

local function vergeFree(halfLength: number): (CFrame) -> boolean
	local params = OverlapParams.new()
	params.RespectCanCollide = true
	params.MaxParts = 1
	local size = Vector3.new(8, 6, 2 * halfLength + 1)
	return function(pose: CFrame): boolean
		return #Workspace:GetPartBoundsInBox(pose * CFrame.new(0, 4, 0), size, params) == 0
	end
end

-- Projede trasu a zastaví na jejím konci. Kužel nebo pásku položené během jízdy objede, nebo před nimi zastaví.
-- make postaví vůz v dané poloze. Vrací vůz, jeho nosný díl a jestli dojel až na místo;
-- nil = mezitím se načetl jiný scénář.
function ServiceVehicle.Travel(trip: Trip, make: (CFrame) -> (Model, BasePart)): (Model?, BasePart?, CFrame, boolean)
	local options: RoutePlanner.Options = {
		Side = trip.Side,
		StartZ = trip.StartZ,
		Lane = trip.Lane,
		HalfLength = trip.HalfLength,
		Goals = trip.Goals,
		Obstacles = trip.Obstacles(),
		VergeFree = vergeFree(trip.HalfLength),
	}
	local start = CFrame.new(trip.Lane, 0, trip.StartZ) * CFrame.Angles(0, if trip.Side > 0 then 0 else math.pi, 0)
	local route: RoutePlanner.Route = RoutePlanner.Plan(options) or { Poses = { start }, Turn = 1 }
	local at = route.Poses[1]
	local model, body = make(at)
	UnitTruckBuilder.SetSolid(model, false)
	local offset = at:ToObjectSpace(body.CFrame)

	local changed = false
	local connection = CollectionService:GetInstanceAddedSignal("SafetyPerimeter"):Connect(function()
		changed = true
	end)
	local index, along = 1, 0.0 -- mezi kterými polohami trasy vůz je a kolik za první z nich
	local travelled, turnedFrom = BLEND, at.Rotation
	local left = 0.0
	local function measure()
		left = 0
		for i = 1, #route.Poses - 1 do
			left += (route.Poses[i + 1].Position - route.Poses[i].Position).Magnitude
		end
		if trip.Heading then
			trip.Heading(route.Poses[#route.Poses])
		end
	end
	measure()

	-- Nová překážka na trase: jiná cesta, a když už vůz zajíždí na místo nebo cesta není, zastavit před ní
	local function replan()
		options.Obstacles = trip.Obstacles()
		local clearTo = #route.Poses
		for i = index + 1, #route.Poses do
			if not RoutePlanner.IsClear(route.Poses[i], trip.HalfLength, options.Obstacles) then
				clearTo = i - 1
				break
			end
		end
		if clearTo == #route.Poses then
			return
		end
		local other: RoutePlanner.Route? = nil
		if index < route.Turn then
			options.StartZ, options.Lane, options.FixedStart = at.Position.Z, at.Position.X, true
			other = RoutePlanner.Plan(options)
		end
		if other then
			route = other
			index, along, travelled, turnedFrom = 1, 0, 0, at.Rotation
		else
			local poses = { at }
			for i = index + 1, clearTo do
				table.insert(poses, route.Poses[i])
			end
			route = { Poses = poses, Turn = 1 }
			index, along = 1, 0
		end
		measure()
	end

	while index < #route.Poses do
		local dt = RunService.Heartbeat:Wait()
		if not model:IsDescendantOf(Workspace) then
			connection:Disconnect()
			return nil, nil, at, false
		end
		if changed then
			changed = false
			replan()
		end
		local step = math.min(left, math.min(trip.Speed, math.sqrt(2 * BRAKE * left) + 0.5) * dt)
		left -= step
		travelled += step
		along += step
		while index < #route.Poses do
			local length = (route.Poses[index + 1].Position - route.Poses[index].Position).Magnitude
			if along < length and left > 0.01 then
				at = route.Poses[index]:Lerp(route.Poses[index + 1], along / length)
				break
			end
			along -= length
			index += 1
			at = route.Poses[index]
		end
		if travelled < BLEND then
			at = CFrame.new(at.Position) * turnedFrom:Lerp(at.Rotation, travelled / BLEND)
		end
		body.CFrame = at * offset
	end
	connection:Disconnect()
	UnitTruckBuilder.SetSolid(model, true)
	return model, body, at, route.Goal ~= nil
end

-- Přivolaný vůz přijede a zaparkuje. Vrací, jestli je na místě (false = mezitím se načetl jiný scénář)
-- a jestli dojel až na parkovací místo (false = zůstal před uzávěrou).
function ServiceVehicle.Drive(parent: Instance, name: string, kind: string, wanted: CFrame?): (boolean, boolean)
	local goals = findSpots(name, wanted)
	if #goals == 0 then
		goals = { anySpot(wanted) }
	end
	local place = goals[1]
	local side = pickSide(place)
	-- Za místo zásahu vůz nejezdí
	local targetZ = Arrival.Target().Z
	if (place.Position.Z - targetZ) * side > 0 then
		for i = #goals, 1, -1 do
			if (goals[i].Position.Z - targetZ) * side <= 0 then
				table.remove(goals, i)
			end
		end
	end

	local run = side * place.Position.Z + RUN
	local lane = side * 7 -- jezdí se vpravo
	local cas = casPosition()
	if cas and (cas.Z - place.Position.Z) * side > 0 then
		run = math.max(run, side * cas.Z + BEHIND_CAS)
		if math.abs(cas.X) < 14 then
			lane = if cas.X >= 0 then -9 else 9 -- objede CAS volným pruhem
		end
	end
	if wanted and wanted.Position.X * lane < 0 then
		lane = -lane -- scénář určil místo na druhé straně silnice
	end
	-- Vyjede až za uzávěrou, aby měl místo se jí vyhnout
	for _, point in ipairs(perimeter()) do
		if (point.Z - place.Position.Z) * side > 0 and math.abs(point.X) < VERGE then
			run = math.max(run, side * point.Z + BEHIND_CONES)
		end
	end
	local model, _, at, reached = ServiceVehicle.Travel({
		Side = side,
		StartZ = side * math.min(run, roadEnd(side)),
		Lane = lane,
		HalfLength = VAN_HALF,
		Speed = SPEED,
		Goals = goals,
		Obstacles = function()
			return obstacles(name)
		end,
		Heading = function(stop)
			reserved[name] = stop
		end,
	}, function(from)
		return build(parent, name, kind, from)
	end)
	if not model then
		return false, false
	end
	if kind == "Ambulance" then
		model:Destroy()
		park(parent, name, kind, at)
	end
	return true, reached
end

-- Uzávěra, CAS a ostatní vozy pro vůz, kterému místo k zastavení určuje scénář sám
function ServiceVehicle.Obstacles(name: string?): { Vector3 }
	return obstacles(name or "")
end

-- Ostatní složky takovému vozu uhnou a nezaparkují na jeho místě
function ServiceVehicle.Reserve(name: string, place: CFrame)
	reserved[name] = place
end

return ServiceVehicle
