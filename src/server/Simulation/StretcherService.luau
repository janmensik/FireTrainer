--!strict
-- Zdravotnická nosítka ze střechy CAS. Prázdná nese jeden hasič pod paží. S osobou je drží dva, u hlavy
-- a u nohou; polohu obou i nosítek počítá server (StretcherMotion) a klient ji jen vyhlazuje
-- (StretcherController). Pustí-li jeden svůj konec, druhý stojí, dokud konec někdo znovu nezvedne.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local StretcherMotion = require(Shared:WaitForChild("StretcherMotion"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))
local EquipmentService = require(Core:WaitForChild("EquipmentService"))
local StretcherBuilder = require(Core:WaitForChild("StretcherBuilder"))
local VictimBuilder = require(Core:WaitForChild("VictimBuilder"))

local GarageService = require(script.Parent:WaitForChild("GarageService"))

local StretcherService = {}

local TITLE = "Nosítka"
local ROOF_HEIGHT = 9.5 -- výš než toto nad zemí stojí jen hasič na střeše CAS
local SIDE_SPEED = 13 -- chůze s prázdnými nosítky
local SIDE_OFFSET = CFrame.new(1.95, -0.55, 0) * CFrame.Angles(0, 0, math.rad(90)) -- na hraně podél boku
local HELD_HEIGHT = 2.1 -- madlo v ruce nad zemí
local GROUND_HEIGHT = 0.35 -- madlo položeného konce
local BEHIND_HANDLE = 0.62 -- o kolik stojí nosič za koncem madel
local LOAD_REACH = 8 -- jak daleko od nosítek smí ležet nakládaná osoba
local BED_REACH = 16 -- předání: střed nosítek od nosítek záchranky
local STEP_UP = 2.2
local STEP_DOWN = 3.0
local MAKE_ROOM = 4 -- o kolik se nosítka při uchopení odsunou od zdi
local FLAT = Vector3.new(1, 0, 1)

type End = string -- "Head" nebo "Foot"
type Holder = {
	Player: Player,
	Char: Model,
	Hum: Humanoid,
	Root: BasePart,
	WalkSpeed: number,
	JumpPower: number,
	JumpHeight: number,
	NoTools: RBXScriptConnection,
	Move: Vector3,
}
type Stretcher = {
	Root: Part,
	Victim: BasePart?,
	Side: Holder?, -- kdo nese prázdná nosítka
	Ends: { [End]: Holder },
	Center: Vector3,
	Dir: Vector3, -- vodorovně od hlavy k nohám
	Ground: { [End]: number }, -- výška země u konce
	Handle: { [End]: number }, -- výška madel u konce
	Active: boolean,
	Take: ProximityPrompt,
	Load: ProximityPrompt,
	Grip: { [End]: ProximityPrompt },
}

local ENDS: { End } = { "Head", "Foot" }
local SIGN: { [End]: number } = { Head = -1, Foot = 1 }
local MODE: { [End]: string } = { Head = "StretcherHead", Foot = "StretcherFoot" }
local PLACE_NAME: { [End]: string } = { Head = "u hlavy", Foot = "u nohou" }
local OTHER: { [End]: End } = { Head = "Foot", Foot = "Head" }

local current: Stretcher? = nil

local function notify(player: Player, text: string)
	InstructorService.Notify(player, TITLE, text)
end

-- Stav nosítek ve skladu střešní bedny CAS (CasStock.Nositka: 1 = v bedně, 0 = venku)
local function showOnRoof()
	if EquipmentService.SetStockValue then
		EquipmentService.SetStockValue("Nositka", if current then 0 else 1)
	end
end

-- Nosiči, nosítka a zraněný si navzájem nepřekážejí
local function ignored(): { Instance }
	local list: { Instance } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	if current then
		table.insert(list, current.Root)
	end
	for _, victim in ipairs(CollectionService:GetTagged("RescueVictim")) do
		table.insert(list, victim)
	end
	return list
end

local function rayParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignored()
	params.RespectCanCollide = true
	return params
end

local function groundAt(at: Vector3, near: number, params: RaycastParams): number?
	local hit = Workspace:Raycast(Vector3.new(at.X, near + STEP_UP, at.Z), Vector3.new(0, -STEP_UP - STEP_DOWN, 0), params)
	return if hit then hit.Position.Y else nil
end

-- Vodorovná vzdálenost madel od středu; na schodech jsou nosítka šikmo a půdorys se zkrátí
local function reach(s: Stretcher): number
	local rise = (s.Handle.Head - s.Handle.Foot) / 2
	return math.sqrt(math.max(StretcherBuilder.HANDLE ^ 2 - rise ^ 2, 1))
end

local function standHalf(s: Stretcher): number
	return reach(s) + BEHIND_HANDLE
end

local function footHeight(holder: Holder): number
	return holder.Hum.HipHeight + holder.Root.Size.Y / 2
end

-- Kolizní díly, které by v dané poloze zasáhly nosítka nebo některého z nosičů; nil = není na čem stát
local function touching(s: Stretcher, center: Vector3, dir: Vector3, ends: { End }): { [BasePart]: boolean }?
	local rays = rayParams()
	local half = standHalf(s)
	local floor: { [End]: number } = {}
	for _, e in ipairs(ENDS) do
		local y = groundAt(center + dir * (SIGN[e] * half), s.Ground[e], rays)
		if not y then
			return nil
		end
		floor[e] = y
	end
	local params = OverlapParams.new()
	params.FilterDescendantsInstances = rays.FilterDescendantsInstances
	params.RespectCanCollide = true
	local found: { [BasePart]: boolean } = {}
	local function add(cf: CFrame, size: Vector3)
		for _, part in ipairs(Workspace:GetPartBoundsInBox(cf, size, params)) do
			found[part] = true
		end
	end
	for _, e in ipairs(ends) do
		local at = center + dir * (SIGN[e] * half)
		local feet = Vector3.new(at.X, floor[e], at.Z)
		-- Spodek boxu je nad obrubníkem a schodem
		add(CFrame.lookAt(feet, feet + dir) + Vector3.new(0, 2.8, 0), Vector3.new(1.6, 2.7, 1.3))
	end
	local mid = Vector3.new(center.X, (floor.Head + floor.Foot) / 2 + HELD_HEIGHT + 0.25, center.Z)
	local slope = Vector3.new(0, (floor.Foot - floor.Head) / 2, 0) + dir * half
	add(CFrame.lookAt(mid, mid + slope), Vector3.new(2.2, 0.6, StretcherBuilder.HANDLE * 2))
	return found
end

local function isClear(s: Stretcher, center: Vector3, dir: Vector3, ends: { End }): boolean
	local found = touching(s, center, dir, ends)
	return found ~= nil and next(found) == nil
end

local function writePose(s: Stretcher)
	local r = reach(s)
	local head = s.Center - s.Dir * r
	local foot = s.Center + s.Dir * r
	local headAt = Vector3.new(head.X, s.Handle.Head, head.Z)
	local footAt = Vector3.new(foot.X, s.Handle.Foot, foot.Z)
	local pose = CFrame.lookAt((headAt + footAt) / 2, headAt)
	s.Root.CFrame = pose
	s.Root:SetAttribute("PoseBody", pose)
	for e, holder in pairs(s.Ends) do
		-- Oba se dívají stejným směrem, k nohám pacienta: vpředu jde ten u nohou, vzadu ten u hlavy
		local at = s.Center + s.Dir * (SIGN[e] * standHalf(s))
		local stand = Vector3.new(at.X, s.Ground[e] + footHeight(holder), at.Z)
		local cf = CFrame.lookAt(stand, stand + s.Dir)
		holder.Root.CFrame = cf
		s.Root:SetAttribute("Pose" .. e, cf)
	end
end

local function setActive(s: Stretcher, on: boolean)
	s.Active = on
	s.Root:SetAttribute("Active", on) -- klient podle toho začne a přestane vyhlazovat pohyb
end

local function nearestVictim(s: Stretcher): BasePart?
	local best: BasePart? = nil
	local bestDist = LOAD_REACH
	for _, victim in ipairs(CollectionService:GetTagged("RescueVictim")) do
		if victim:IsA("BasePart") and victim:IsDescendantOf(Workspace) and victim:GetAttribute("Rescued") ~= true and victim:GetAttribute("Trapped") ~= true and not victim:FindFirstChild("CarryWeld") then
			local dist = (victim.Position - s.Root.Position).Magnitude
			if dist < bestDist then
				best, bestDist = victim, dist
			end
		end
	end
	return best
end

local function someoneCarriesNear(s: Stretcher): boolean
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local mode = char and char:GetAttribute("CarryMode")
		if char and char.PrimaryPart and (mode == "Arms" or mode == "Drag") and (char.PrimaryPart.Position - s.Root.Position).Magnitude < LOAD_REACH then
			return true
		end
	end
	return false
end

-- Výzvy a nápovědy podle toho, kdo co právě drží
local function refresh(s: Stretcher)
	local free = not s.Side and next(s.Ends) == nil
	local loaded = s.Victim ~= nil
	s.Take.Enabled = free and not loaded
	s.Load.ActionText = if loaded then "Sundat osobu z nosítek" else "Naložit osobu na nosítka"
	s.Load.Enabled = free and (loaded or nearestVictim(s) ~= nil or someoneCarriesNear(s))
	for _, e in ipairs(ENDS) do
		local holder = s.Ends[e]
		s.Grip[e].Enabled = loaded and holder == nil
		s.Root:SetAttribute(e .. "By", if holder then holder.Player.UserId else 0)
		if holder then
			holder.Char:SetAttribute(
				"CarryHint",
				if s.Ends[OTHER[e]]
					then string.format("Nesete nosítka %s  |  krokem do strany zatáčíte  |  G položit svůj konec", PLACE_NAME[e])
					else string.format("Držíte nosítka %s. Druhý konec musí zvednout kolega  |  G položit", PLACE_NAME[e])
			)
		end
	end
	if s.Side then
		s.Side.Char:SetAttribute("CarryHint", "Nesete nosítka, položte je vedle zraněné osoby  |  G položit")
	end
end

local function newHolder(player: Player): Holder?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char.PrimaryPart
	if not char or not hum or not root or hum.Health <= 0 or hum.SeatPart then
		return nil
	end
	local full = EquipmentService.HandsFull(player)
	if full then
		notify(player, full .. ": na nosítka potřebujete obě ruce. Nejdřív to odložte (G).")
		return nil
	end
	return {
		Player = player,
		Char = char,
		Hum = hum,
		Root = root,
		WalkSpeed = hum.WalkSpeed,
		JumpPower = hum.JumpPower,
		JumpHeight = hum.JumpHeight,
		NoTools = GarageService.LockHands(player, char, hum, TITLE, "Máte plné ruce. Nosítka nejdřív položte (G)."),
		Move = Vector3.zero,
	}
end

local function isFit(holder: Holder): boolean
	return holder.Hum.Health > 0 and holder.Root:IsDescendantOf(Workspace) and holder.Player.Parent == Players
end

local function freeHolder(holder: Holder)
	holder.NoTools:Disconnect()
	holder.Char:SetAttribute("CarryMode", nil)
	holder.Char:SetAttribute("CarryHint", nil)
	holder.Hum.WalkSpeed = holder.WalkSpeed
	holder.Hum.JumpPower = holder.JumpPower
	holder.Hum.JumpHeight = holder.JumpHeight
end

local function releaseEnd(s: Stretcher, e: End)
	local holder = s.Ends[e]
	if not holder then
		return
	end
	s.Ends[e] = nil
	freeHolder(holder)
	-- Tělo padlého ukotvil CasualtyService, to se už nehýbe
	if isFit(holder) then
		holder.Root.Anchored = false
		pcall(function()
			holder.Root:SetNetworkOwner(holder.Player)
		end)
	end
	refresh(s)
end

local function attachSide(s: Stretcher, holder: Holder)
	s.Side = holder
	s.Root.CFrame = holder.Root.CFrame * SIDE_OFFSET
	local weld = Instance.new("WeldConstraint")
	weld.Name = "SideWeld"
	weld.Part0 = holder.Root
	weld.Part1 = s.Root
	weld.Parent = s.Root
	s.Root.Anchored = false
	setActive(s, false)
	holder.Hum.WalkSpeed = SIDE_SPEED
	holder.Char:SetAttribute("CarryMode", "StretcherSide")
	refresh(s)
end

-- Sundá prázdná nosítka z boku a položí je na zem podél hasiče; u zdi se posunou k němu
local function laySide(s: Stretcher)
	local holder = s.Side
	if not holder then
		return
	end
	local at = holder.Root.CFrame
	local weld = s.Root:FindFirstChild("SideWeld")
	if weld then
		weld:Destroy()
	end
	s.Root.Anchored = true
	s.Side = nil
	freeHolder(holder)

	local look = at.LookVector * FLAT
	look = if look.Magnitude > 0.01 then look.Unit else -Vector3.zAxis
	local right = look:Cross(Vector3.yAxis)
	local params = rayParams()
	local half = StretcherBuilder.HANDLE + 0.3
	local function clearance(dir: Vector3, limit: number): number
		local hit = Workspace:Raycast(at.Position, dir * limit, params)
		return if hit then hit.Distance else limit
	end
	local ahead, behind = clearance(look, half * 2), clearance(-look, half * 2)
	local shift = if ahead < half then ahead - half elseif behind < half then half - behind else 0
	local aside = math.max(clearance(right, 3.2) - 1.3, 0)
	local center = at.Position + right * aside + look * shift
	local feet = at.Position.Y - footHeight(holder)
	s.Center = center * FLAT
	s.Dir = -look -- hlavová část vepředu
	for _, e in ipairs(ENDS) do
		local spot = center + s.Dir * (SIGN[e] * StretcherBuilder.HANDLE)
		s.Ground[e] = groundAt(spot, feet, params) or feet
		s.Handle[e] = s.Ground[e] + 1.2
	end
	writePose(s)
	setActive(s, true)
	refresh(s)
end

-- Pustí všechny nosiče; volá se i tehdy, když nosítka zmizela se starým scénářem
local function releaseAll(s: Stretcher)
	for _, e in ipairs(ENDS) do
		releaseEnd(s, e)
	end
end

local function forget(s: Stretcher)
	releaseAll(s)
	if s.Side then
		freeHolder(s.Side)
		s.Side = nil
	end
	s.Root:Destroy()
	current = nil
	showOnRoof()
end

local function unload(s: Stretcher): BasePart?
	local victim = s.Victim
	s.Victim = nil
	StretcherBuilder.ShowBelts(s.Root, false)
	return victim
end

local function load(s: Stretcher, player: Player)
	if s.Victim or s.Side or next(s.Ends) then
		return
	end
	local victim = GarageService.TakeFromHands(player)
	if not victim then
		local full = EquipmentService.HandsFull(player)
		if full then
			notify(player, full .. ": na nakládání osoby potřebujete obě ruce. Nejdřív to odložte (G).")
			return
		end
		victim = nearestVictim(s)
	end
	if not victim then
		notify(player, "Položte nosítka blíž ke zraněné osobě.")
		return
	end
	GarageService.SetVictimPrompts(victim, false)
	victim.CanCollide = false
	victim.Massless = true
	VictimBuilder.SetPose(victim, "Stretcher")
	victim.CFrame = s.Root.CFrame * StretcherBuilder.PATIENT
	local weld = Instance.new("WeldConstraint")
	weld.Name = "CarryWeld" -- stejné jméno jako při nošení v náruči: osoba je v péči hasičů (FireService)
	weld.Part0 = s.Root
	weld.Part1 = victim
	weld.Parent = victim
	victim.Anchored = false
	s.Victim = victim
	StretcherBuilder.ShowBelts(s.Root, true)
	InstructorService.LogEvent(string.format("%s naložil osobu na nosítka.", player.Name))
	notify(player, "Osoba je připoutaná. Nosítka teď musí nést dva: jeden u hlavy, druhý u nohou (E).")
	refresh(s)
end

local function takeOff(s: Stretcher, player: Player)
	if next(s.Ends) then
		return
	end
	local victim = unload(s)
	if not victim then
		return
	end
	local params = rayParams()
	local side = s.Dir:Cross(Vector3.yAxis)
	local from = s.Root.Position + Vector3.new(0, 1, 0)
	if Workspace:Raycast(from, side * 3.4, params) then
		side = -side
	end
	local at = s.Center + side * 2.3
	local ground = groundAt(at, s.Ground.Head, params) or s.Ground.Head
	local pos = Vector3.new(at.X, ground + 0.5, at.Z)
	GarageService.LayAt(victim, CFrame.lookAt(pos, pos - s.Dir))
	GarageService.SetVictimPrompts(victim, true)
	InstructorService.LogEvent(string.format("%s sundal osobu z nosítek.", player.Name))
	refresh(s)
end

local function grip(s: Stretcher, e: End, player: Player)
	if not s.Victim or s.Ends[e] then
		return
	end
	local root = player.Character and player.Character.PrimaryPart
	if not root then
		return
	end
	-- Kdo stojí za zdí, ke konci nosítek nedosáhne
	local handle = s.Root.CFrame * Vector3.new(0, 1, SIGN[e] * StretcherBuilder.HANDLE)
	if Workspace:Raycast(root.Position, handle - root.Position, rayParams()) then
		notify(player, "Ke konci nosítek se odtud nedostanete.")
		return
	end
	-- Nosič se musí mezi nosítka a zeď vejít, jinak se nosítka o kus odsunou
	local ends = { e }
	if s.Ends[OTHER[e]] then
		table.insert(ends, OTHER[e])
	end
	local spot: Vector3? = nil
	for shift = 0, MAKE_ROOM, 0.25 do
		local center = s.Center - s.Dir * (SIGN[e] * shift)
		if isClear(s, center, s.Dir, ends) then
			spot = center
			break
		end
	end
	if not spot then
		notify(player, "Na tomhle místě není u nosítek dost prostoru pro oba nosiče.")
		return
	end
	local holder = newHolder(player)
	if not holder then
		return
	end
	s.Center = spot
	s.Ends[e] = holder
	holder.Hum.JumpPower = 0
	holder.Hum.JumpHeight = 0
	holder.Root.Anchored = true
	holder.Char:SetAttribute("CarryMode", MODE[e])
	writePose(s)
	setActive(s, true)
	refresh(s)
	if s.Ends[OTHER[e]] then
		InstructorService.LogEvent(string.format("%s a %s nesou osobu na nosítkách.", s.Ends.Head.Player.Name, s.Ends.Foot.Player.Name))
	end
end

local function take(s: Stretcher, player: Player)
	if s.Victim or s.Side or next(s.Ends) then
		return
	end
	local holder = newHolder(player)
	if holder then
		attachSide(s, holder)
	end
end

local function addPrompt(part: BasePart, name: string, action: string, key: Enum.KeyCode, hold: number, distance: number, row: number): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.Name = name
	p.ActionText = action
	p.ObjectText = "Zdravotnická nosítka"
	p.KeyboardKeyCode = key
	p.HoldDuration = hold
	p.MaxActivationDistance = distance
	p.RequiresLineOfSight = false
	p.UIOffset = Vector2.new(0, row * 80)
	p.Enabled = false
	p.Parent = part
	return p
end

local function build(at: CFrame): Stretcher
	local parts = StretcherBuilder.Build(Workspace:FindFirstChild("ActiveScenario") or Workspace, at)
	local s: Stretcher = {
		Root = parts.Root,
		Victim = nil,
		Side = nil,
		Ends = {},
		Center = at.Position * FLAT,
		Dir = Vector3.zAxis,
		Ground = { Head = 0, Foot = 0 },
		Handle = { Head = GROUND_HEIGHT, Foot = GROUND_HEIGHT },
		Active = false,
		-- E patří zraněné osobě vedle, proto mají nosítka vlastní klávesy
		Take = addPrompt(parts.Root, "Zvednout", "Vzít prázdná nosítka", Enum.KeyCode.R, 0.3, 7, 0),
		Load = addPrompt(parts.Root, "Nalozit", "Naložit osobu na nosítka", Enum.KeyCode.F, 1.0, 8, 1),
		Grip = {
			Head = addPrompt(parts.Head, "Uchopit", "Uchopit nosítka u hlavy", Enum.KeyCode.E, 0.3, 6.5, 0),
			Foot = addPrompt(parts.Foot, "Uchopit", "Uchopit nosítka u nohou", Enum.KeyCode.E, 0.3, 6.5, 0),
		},
	}
	s.Take.Triggered:Connect(function(player)
		take(s, player)
	end)
	s.Load.Triggered:Connect(function(player)
		if s.Victim then
			takeOff(s, player)
		else
			load(s, player)
		end
	end)
	for _, e in ipairs(ENDS) do
		s.Grip[e].Triggered:Connect(function(player)
			grip(s, e, player)
		end)
	end
	CollectionService:AddTag(parts.Root, "Stretcher")
	return s
end

-- Výzva na střeše CAS: nosítka vezme, nebo prázdná vrátí na místo
local function roofUsed(player: Player, spot: Instance)
	local cas = spot.Parent
	local root = player.Character and player.Character.PrimaryPart
	if not root or not cas or not cas:IsA("Model") then
		return
	end
	if cas:GetPivot():PointToObjectSpace(root.Position).Y < ROOF_HEIGHT then
		notify(player, "Nosítka leží na střeše CAS. Vylezte k nim po žebříku na zádi vozu.")
		return
	end
	local s = current
	if s then
		if s.Side and s.Side.Player == player then
			forget(s)
			notify(player, "Nosítka jsou zpátky na střeše CAS.")
		else
			notify(player, "Nosítka už jsou venku u zásahu.")
		end
		return
	end
	local holder = newHolder(player)
	if holder then
		local new = build(holder.Root.CFrame)
		current = new
		attachSide(new, holder)
		showOnRoof()
		InstructorService.LogEvent(string.format("%s vzal ze střechy CAS zdravotnická nosítka.", player.Name))
	end
end

local function bindRoof(spot: Instance)
	local prompt = spot:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Triggered:Connect(function(player)
			roofUsed(player, spot)
		end)
	end
	-- Díly CAS mohou přibýt až po značce
	task.defer(showOnRoof)
end

-- Osobu přebírá záchranka: stačí, když některý z nosičů vyzve zdravotníky u jejich nosítek
local function patientFor(player: Player, bed: BasePart): BasePart?
	local s = current
	if not s or not s.Victim or (bed.Position - s.Root.Position).Magnitude > BED_REACH then
		return nil
	end
	for _, holder in pairs(s.Ends) do
		if holder.Player == player then
			local victim = unload(s)
			releaseAll(s)
			refresh(s)
			return victim
		end
	end
	return nil
end

local function layDown(player: Player)
	local s = current
	if not s then
		return
	end
	if s.Side and s.Side.Player == player then
		laySide(s)
		return
	end
	for _, e in ipairs(ENDS) do
		local holder = s.Ends[e]
		if holder and holder.Player == player then
			releaseEnd(s, e)
			local other = s.Ends[OTHER[e]]
			if other then
				notify(other.Player, "Kolega položil svůj konec. Počkejte, až ho někdo zvedne, nebo nosítka také položte (G).")
			end
			return
		end
	end
end

local function toward(value: number, target: number, limit: number): number
	return value + math.clamp(target - value, -limit, limit)
end

local function step(s: Stretcher, dt: number)
	if s.Side then
		if not isFit(s.Side) then
			laySide(s)
		end
		return
	end
	for _, e in ipairs(ENDS) do
		if s.Ends[e] and not isFit(s.Ends[e]) then
			releaseEnd(s, e)
		end
	end
	if not s.Active then
		return
	end
	local head, foot = s.Ends.Head, s.Ends.Foot
	if head and foot and (head.Move.Magnitude > 0.01 or foot.Move.Magnitude > 0.01) then
		local here = touching(s, s.Center, s.Dir, ENDS) or {}
		s.Center, s.Dir = StretcherMotion.Step(s.Center, s.Dir, standHalf(s), head.Move, foot.Move, dt, function(center, dir)
			local found = touching(s, center, dir, ENDS)
			if not found then
				return false
			end
			-- Díl, kterého se už dotýkají (třeba dovřené dveře), je v místě nezablokuje
			for part in pairs(found) do
				if not here[part] then
					return false
				end
			end
			return true
		end)
	end
	local params = rayParams()
	local settled = head == nil and foot == nil
	for _, e in ipairs(ENDS) do
		local half = if s.Ends[e] then standHalf(s) else reach(s)
		local ground = groundAt(s.Center + s.Dir * (SIGN[e] * half), s.Ground[e], params) or s.Ground[e]
		s.Ground[e] = toward(s.Ground[e], ground, 9 * dt)
		local target = s.Ground[e] + (if s.Ends[e] then HELD_HEIGHT else GROUND_HEIGHT)
		s.Handle[e] = toward(s.Handle[e], target, 10 * dt)
		if math.abs(s.Handle[e] - target) > 0.01 or math.abs(s.Ground[e] - ground) > 0.01 then
			settled = false
		end
	end
	writePose(s)
	if settled then
		setActive(s, false)
	end
end

local function takeFromBox(player: Player): boolean
	if current then
		notify(player, "Nosítka už jsou venku u zásahu.")
		return false
	end
	local holder = newHolder(player)
	if not holder then
		return false
	end
	local new = build(holder.Root.CFrame)
	current = new
	attachSide(new, holder)
	showOnRoof()
	InstructorService.LogEvent(string.format("%s vzal ze střešní bedny CAS zdravotnická nosítka.", player.Name))
	return true
end

local function returnToBox(player: Player): boolean
	local s = current
	if not s or not s.Side or s.Side.Player ~= player then
		return false
	end
	forget(s)
	notify(player, "Nosítka jsou zpátky ve střešní bedně CAS.")
	return true
end

function StretcherService.Init()
	EquipmentService.TakeStretcher = takeFromBox
	EquipmentService.ReturnStretcher = returnToBox
	GarageService.PatientFromStretcher = patientFor
	CollectionService:GetInstanceAddedSignal("CAS_Stretcher"):Connect(bindRoof)
	for _, spot in ipairs(CollectionService:GetTagged("CAS_Stretcher")) do
		bindRoof(spot)
	end

	-- Klávesa G pokládá osobu i nosítka
	Remotes.Get("LayVictim").OnServerEvent:Connect(layDown)

	Remotes.Get("StretcherMove").OnServerEvent:Connect(function(player: Player, move: unknown)
		local s = current
		if not s or typeof(move) ~= "Vector3" or not (move.Magnitude < 1e3) then
			return
		end
		local flat = move * FLAT
		if flat.Magnitude > 1 then
			flat = flat.Unit
		end
		for _, holder in pairs(s.Ends) do
			if holder.Player == player then
				holder.Move = flat
			end
		end
	end)

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		local s = current
		if not s then
			return
		end
		if not s.Root:IsDescendantOf(Workspace) or (s.Victim and not s.Victim:IsDescendantOf(Workspace)) then
			forget(s) -- nový scénář: nosítka jsou zase na střeše
			return
		end
		step(s, math.min(dt, 0.1))
		accum += dt
		if accum < 0.25 then
			return
		end
		accum = 0.0
		refresh(s)
		local _, holder = next(s.Ends)
		if s.Victim and holder then
			GarageService.CheckSafety(s.Victim, s.Root.Position, holder.Player)
		end
	end)
end

return StretcherService
