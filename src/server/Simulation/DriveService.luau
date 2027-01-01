--!strict
-- Jízda s CAS: družstvo 1+5 sedí v kabině, řidič dojede na místo zásahu a zařazením P vozidlo zabrzdí.
-- Stojící CAS je ukotvená po dílech jako dřív. Jen po dobu jízdy jsou díly přivařené k podvozku
-- a pohyb počítá klient řidiče (DriveController), aby řízení reagovalo bez zpoždění.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arrival = require(Shared:WaitForChild("Arrival"))
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local EquipmentService = require(Core:WaitForChild("EquipmentService"))
local InstructorService = require(Core:WaitForChild("InstructorService"))
local RoleService = require(Core:WaitForChild("RoleService"))

local HoseService = require(script.Parent:WaitForChild("HoseService"))
local IncidentService = require(script.Parent:WaitForChild("IncidentService"))
local StagingService = require(script.Parent:WaitForChild("StagingService"))
local TransformerService = require(script.Parent:WaitForChild("TransformerService"))

local DriveService = {}

local STEP = 0.25
local DRIVER = "SedadloRidic"
-- Místa v kabině 1+5 vůči středu vozu (vpředu -Z), řidič vlevo vpředu
local SEATS = {
	{ Name = DRIVER, At = Vector3.new(-1.7, 3.3, -9.2) },
	{ Name = "SedadloVelitel", At = Vector3.new(1.7, 3.3, -9.2) },
	{ Name = "Sedadlo3", At = Vector3.new(-1.95, 3.3, -6.3) },
	{ Name = "Sedadlo4", At = Vector3.new(-0.65, 3.3, -6.3) },
	{ Name = "Sedadlo5", At = Vector3.new(0.65, 3.3, -6.3) },
	{ Name = "Sedadlo6", At = Vector3.new(1.95, 3.3, -6.3) },
}
-- Za jízdy narážejí jen obálky vozu, drobné díly by se zachytávaly o obrubník
local BUMPERS = { Chassis = true, CabKolize = true, BodyKolize = true }

local cas: Model? = nil
local riders: { [Player]: Seat } = {}
local rolling = false -- díly jsou přivařené k podvozku a vůz může jet

local function humanoidOf(player: Player): Humanoid?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return if hum and hum.Health > 0 and char and char:IsDescendantOf(Workspace) then hum else nil
end

local function chassisOf(): BasePart?
	return if cas and cas.Parent == Workspace then cas.PrimaryPart else nil
end

-- Střed vozu na vozovce, stejný jako v CasBuilder.Build
local function groundPivot(model: Model): CFrame
	local chassis = model.PrimaryPart
	return if chassis then chassis.CFrame * CFrame.new(0, -Config.Drive.CHASSIS_Y, -Config.Drive.CHASSIS_Z) else model:GetPivot()
end

local function occupant(seat: Instance): Player?
	for player, taken in pairs(riders) do
		if taken == seat then
			return player
		end
	end
	return nil
end

local function driver(): Player?
	for player, seat in pairs(riders) do
		if seat.Name == DRIVER and humanoidOf(player) then
			return player
		end
	end
	return nil
end

local function freeSeat(preferDriver: boolean): Seat?
	local model = cas
	if not model then
		return nil
	end
	local fallback: Seat? = nil
	local hasFt = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("FiretruckCAS") ~= nil
	local FT_SEATS = {
		{ Name = DRIVER, At = Vector3.new(-2.36, 5.39, -9.46) },
		{ Name = "SedadloVelitel", At = Vector3.new(2.36, 5.39, -9.46) },
		{ Name = "Sedadlo3", At = Vector3.new(-2.53, 5.39, -6.05) },
		{ Name = "Sedadlo4", At = Vector3.new(-0.88, 5.39, -6.05) },
		{ Name = "Sedadlo5", At = Vector3.new(0.88, 5.39, -6.05) },
		{ Name = "Sedadlo6", At = Vector3.new(2.53, 5.39, -6.05) },
	}
	for _, info in ipairs(if hasFt then FT_SEATS else SEATS) do
		local seat = model:FindFirstChild(info.Name)
		if seat and seat:IsA("Seat") and not occupant(seat) then
			if info.Name ~= DRIVER or preferDriver then
				return seat
			end
			fallback = seat
		end
	end
	return fallback
end

local function sit(player: Player, seat: Seat)
	local hum = humanoidOf(player)
	local char = player.Character
	if hum and char and hum.SeatPart ~= seat then
		hum:UnequipTools()
		-- Postava se nejdřív přesune, aby svar sedadla nepohnul vozem
		char:PivotTo(seat.CFrame * CFrame.new(0, 2.5, 0))
		seat:Sit(hum)
	end
end

local function detach(player: Player, seat: Seat)
	local weld = seat:FindFirstChild("SeatWeld")
	if weld then
		weld:Destroy()
	end
	local hum = humanoidOf(player)
	if hum then
		hum.Sit = false
	end
end

-- Volné místo vedle kabiny; u zdi se zkusí druhá strana a pak místo za vozem
local function exitSpot(index: number, char: Model): CFrame?
	if not cas or not chassisOf() then
		return nil
	end
	local base = groundPivot(cas)
	local side = if index % 2 == 1 then -1 else 1
	local z = -7.2 + ((index - 1) // 2) * 3
	local params = OverlapParams.new()
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = { char }
	local spots = { Vector3.new(side * 5.8, 3.4, z), Vector3.new(-side * 5.8, 3.4, z), Vector3.new(side * 1.5, 3.4, 15 + index) }
	for _, spot in ipairs(spots) do
		local at = base * CFrame.new(spot)
		if #Workspace:GetPartBoundsInBox(at + Vector3.new(0, 0.4, 0), Vector3.new(2, 4, 2), params) == 0 then
			return at
		end
	end
	return base * CFrame.new(spots[1])
end

local function seatIndex(seat: Seat): number
	for i, info in ipairs(SEATS) do
		if info.Name == seat.Name then
			return i
		end
	end
	return 1
end

local function leave(player: Player)
	local seat = riders[player]
	if not seat then
		return
	end
	riders[player] = nil
	detach(player, seat)
	task.wait(0.05)
	local char = player.Character
	local spot = if char and humanoidOf(player) and not riders[player] then exitSpot(seatIndex(seat), char) else nil
	if char and spot then
		char:PivotTo(spot)
	end
end

-- Přivaří díly k podvozku. Podvozek zůstává ukotvený, dokud nikdo neřídí
local function startRolling()
	local model, chassis = cas, chassisOf()
	if rolling or not model or not chassis then
		return
	end
	rolling = true
	local parts: { BasePart } = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= chassis then
			local weld = Instance.new("Weld")
			weld.Name = "JizdniSvar"
			weld.Part0 = chassis
			weld.Part1 = d
			weld.C0 = chassis.CFrame:ToObjectSpace(d.CFrame)
			weld.Parent = d
			d.Massless = true
			if d.CanCollide and not BUMPERS[d.Name] then
				d:SetAttribute("PevnyVStoje", true)
				d.CanCollide = false
			end
			table.insert(parts, d)
		end
	end
	for _, d in ipairs(parts) do
		d.Anchored = false
	end
	StagingService.ApplyCasFeatures(model, false, nil, nil)
	model:SetAttribute("Gear", "D")
end

-- Vyrovná vůz na vozovku a zase ukotví všechny díly
local function stopRolling()
	local model, chassis = cas, chassisOf()
	if not rolling or not model or not chassis then
		return
	end
	rolling = false
	chassis.Anchored = true
	local look = chassis.CFrame.LookVector
	chassis.CFrame = CFrame.new(chassis.Position.X, Config.Drive.CHASSIS_Y, chassis.Position.Z) * CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			if d:GetAttribute("PevnyVStoje") == true then
				d:SetAttribute("PevnyVStoje", nil)
				d.CanCollide = true
			end
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d.Name == "JizdniSvar" then
			d:Destroy()
		end
	end
	model:SetAttribute("Gear", "P")
end

-- Uvolní podvozek řidiči; bez řidiče vůz stojí
local function updateOwner()
	local chassis = chassisOf()
	if not rolling or not chassis then
		return
	end
	local who = driver()
	local hum = who and humanoidOf(who)
	if not who or not hum or hum.SeatPart ~= riders[who] then
		chassis.Anchored = true
		return
	end
	chassis.Anchored = false
	local lift = chassis:FindFirstChild("Nadlehceni")
	if lift and lift:IsA("VectorForce") then
		lift.Force = Vector3.new(0, chassis.AssemblyMass * Workspace.Gravity, 0)
	end
	if chassis:CanSetNetworkOwnership() and chassis:GetNetworkOwner() ~= who then
		chassis:SetNetworkOwner(who)
	end
end

local function park(player: Player)
	local model, chassis = cas, chassisOf()
	if not rolling or not model or not chassis or driver() ~= player or chassis.AssemblyLinearVelocity.Magnitude > Config.Drive.PARK_SPEED then
		return
	end
	stopRolling()
	StagingService.ApplyCasFeatures(model, true, nil, nil)
	InstructorService.LogEvent(string.format("%s zastavil CAS a zařadil P, vozidlo je zabrzděné.", player.Name))
	StagingService.FinishStaging(model)
	IncidentService.CheckCas()
	TransformerService.CheckCas()
end

-- Proč teď s CAS nejde odjet, nebo nil
local function blocked(model: Model): string?
	if HoseService.IsCasConnected() then
		return "K vozu je připojená hadice. Nejdřív ji smotejte (H)."
	elseif model:GetAttribute("ChocksPlaced") == true then
		return "Pod koly jsou zakládací klíny. Nejdřív je odstraňte."
	end
	local branches = ReplicatedStorage:FindFirstChild("WaterBranches")
	if branches and branches:GetAttribute("PtoActive") == true then
		return "Běží pomocný pohon čerpadla. Nejdřív ho vypněte."
	end
	return nil
end

local function release(player: Player)
	local model = cas
	if rolling or not model or driver() ~= player then
		return
	end
	local reason = blocked(model)
	if reason then
		InstructorService.Notify(player, "Řízení CAS", reason)
		return
	end
	startRolling()
	updateOwner()
end

-- Spolujezdec převezme volant, když je volný nebo když vůz stojí; dosavadní řidič si přesedne na jeho místo
local function takeWheel(player: Player)
	local model, chassis = cas, chassisOf()
	local mine = riders[player]
	local wheel = model and model:FindFirstChild(DRIVER)
	if not chassis or not mine or not wheel or not wheel:IsA("Seat") or mine == wheel then
		return
	end
	local current = occupant(wheel)
	if current and rolling and chassis.AssemblyLinearVelocity.Magnitude > Config.Drive.PARK_SPEED then
		InstructorService.Notify(player, "Řízení CAS", "Řidiče lze vystřídat, až vozidlo stojí.")
		return
	end
	if rolling then
		chassis.Anchored = true
	end
	detach(player, mine)
	if current then
		detach(current, wheel)
		riders[current] = mine
	end
	riders[player] = wheel
	task.wait(0.1)
	sit(player, wheel)
	if current then
		sit(current, mine)
	end
end

-- Nástup do kabiny; wantsWheel posadí hráče za volant, pokud je volný
function DriveService.Board(player: Player, wantsWheel: boolean): boolean
	if riders[player] or not humanoidOf(player) or player:GetAttribute("Down") == true then
		return false
	end
	local seat = freeSeat(wantsWheel)
	if not seat then
		return false
	end
	riders[player] = seat
	sit(player, seat)
	return true
end

-- Řídí strojník, bez něj první hráč
function DriveService.IsPlannedDriver(player: Player, index: number): boolean
	if RoleService.GetPlayerRole(player) == "S" then
		return true
	end
	for _, other in ipairs(Players:GetPlayers()) do
		if RoleService.GetPlayerRole(other) == "S" then
			return false
		end
	end
	return index == 1
end

local function addDoor(model: Model, name: string, x: number, wantsWheel: boolean)
	local door = Instance.new("Part")
	door.Name = name
	door.Size = Vector3.new(0.4, 1, 1)
	door.Transparency = 1
	door.Anchored = true
	door.CanCollide = false
	door.CanQuery = false
	door.CanTouch = false
	door.CFrame = groundPivot(model) * CFrame.new(x, 4, -9.4)
	door.Parent = model
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = if wantsWheel then "Nastoupit a řídit" else "Nastoupit"
	prompt.ObjectText = "Kabina CAS"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 6
	prompt.RequiresLineOfSight = false
	prompt.Parent = door
	prompt.Triggered:Connect(function(player)
		local full = EquipmentService.HandsFull(player)
		if HoseService.IsCarrying(player) then
			InstructorService.Notify(player, "Kabina CAS", "S nataženou hadicí nastoupit nejde. Nejdřív ji položte (G).")
		elseif player.Character and player.Character:GetAttribute("CarryMode") then
			InstructorService.Notify(player, "Kabina CAS", "S nesenou osobou do kabiny nenastoupíte. Odneste ji k vozu záchranné služby.")
		elseif full then
			InstructorService.Notify(player, "Kabina CAS", full .. ": do kabiny jen s prázdnýma rukama. Nejdřív ji odložte na zem (G) nebo vraťte do CAS.")
		elseif not DriveService.Board(player, wantsWheel) then
			InstructorService.Notify(player, "Kabina CAS", "V kabině už není volné místo.")
		end
	end)
end

-- Sedadla, dveře a síla proti tíži na právě postavené CAS (volá StagingService)
local function bind(model: Model)
	cas = model
	rolling = false
	local chassis = model.PrimaryPart
	if not chassis then
		return
	end
	local hasFt = ReplicatedStorage:FindFirstChild("Assets") and ReplicatedStorage.Assets:FindFirstChild("FiretruckCAS") ~= nil
	local FT_SEATS = {
		{ Name = DRIVER, At = Vector3.new(-2.36, 5.39, -9.46) },
		{ Name = "SedadloVelitel", At = Vector3.new(2.36, 5.39, -9.46) },
		{ Name = "Sedadlo3", At = Vector3.new(-2.53, 5.39, -6.05) },
		{ Name = "Sedadlo4", At = Vector3.new(-0.88, 5.39, -6.05) },
		{ Name = "Sedadlo5", At = Vector3.new(0.88, 5.39, -6.05) },
		{ Name = "Sedadlo6", At = Vector3.new(2.53, 5.39, -6.05) },
	}
	for _, info in ipairs(if hasFt then FT_SEATS else SEATS) do
		local seat = Instance.new("Seat")
		seat.Name = info.Name
		seat.Size = Vector3.new(1.1, 0.4, 1.4)
		seat.Transparency = 1
		seat.Anchored = true
		seat.CanCollide = false
		seat.CanQuery = false
		seat.CanTouch = false -- sedá se jen výzvou u dveří, ne dotykem
		seat.CFrame = groundPivot(model) * CFrame.new(info.At)
		seat.Parent = model
	end
	addDoor(model, "DvereRidic", if hasFt then -5.17 else -3.8, true)
	addDoor(model, "DvereVelitel", if hasFt then 5.17 else 3.8, false)
	chassis.RootPriority = 127
	local center = Instance.new("Attachment")
	center.Name = "Teziste"
	center.Parent = chassis
	local lift = Instance.new("VectorForce")
	lift.Name = "Nadlehceni"
	lift.Attachment0 = center
	lift.ApplyAtCenterOfMass = true
	lift.RelativeTo = Enum.ActuatorRelativeTo.World
	lift.Force = Vector3.zero
	lift.Parent = chassis
	model:SetAttribute("Gear", "P")
	model:SetAttribute("SirenOn", false)
end

local function step()
	local model = cas
	if not model then
		return
	end
	for player, seat in pairs(riders) do
		local hum = humanoidOf(player)
		if player.Parent ~= Players or not hum or not seat:IsDescendantOf(Workspace) then
			riders[player] = nil
		elseif hum.SeatPart ~= seat then
			if rolling or Arrival.EnRoute() then
				sit(player, seat) -- za jízdy se nevystupuje
			else
				task.spawn(leave, player)
			end
		end
	end
	updateOwner()
end

function DriveService.Init()
	StagingService.Placing = function()
		for player, seat in pairs(riders) do
			detach(player, seat)
		end
	end
	StagingService.Placed = function(model)
		local crew = riders
		riders = {}
		bind(model)
		-- Přesun až po uvolnění ze sedadla, jinak klient vrátí postavu na místo, kde vůz stál
		task.delay(0.1, function()
			for player, seat in pairs(crew) do
				local char = player.Character
				local spot = if char and humanoidOf(player) and not riders[player] then exitSpot(seatIndex(seat), char) else nil
				if char and spot then
					char:PivotTo(spot)
				end
			end
		end)
	end
	StagingService.Depart = startRolling

	Remotes.Get("DriveAction").OnServerEvent:Connect(function(player, action)
		if not riders[player] then
			return
		end
		if action == "Park" then
			park(player)
		elseif action == "Release" then
			release(player)
		elseif action == "TakeWheel" then
			takeWheel(player)
		elseif action == "Exit" then
			if rolling or Arrival.EnRoute() then
				InstructorService.Notify(player, "Kabina CAS", "Vystoupit jde, až řidič zastaví a zařadí P.")
			else
				leave(player)
			end
		elseif action == "Siren" and cas then
			cas:SetAttribute("SirenOn", cas:GetAttribute("SirenOn") ~= true)
		end
	end)

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum >= STEP then
			accum = 0.0
			step()
		end
	end)
end

return DriveService
