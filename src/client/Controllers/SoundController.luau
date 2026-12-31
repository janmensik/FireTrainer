--!strict
-- Zvuky zásahu. Smyčky se zapínají podle stavu objektů ve scéně, jednorázové zvuky podle jejich změny.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local SoundController = {}

-- Zvuky z knihovny Robloxu (Pro Sound Effects a volně použitelné nahrávky)
local IDS = {
	Fire = 111280053910468,
	Water = 9120560219,
	Diesel = 71482635231754,
	SmallEngine = 117335006707856,
	Whistle = 9125965988,
	Breathing = 9113073932,
	GasLeak = 9116496050,
	Steam = 9113079144,
	Explosion = 138533090376585,
	Backdraft = 105556169770784, -- assets/sounds/backdraft.mp3
	Siren = 124140270214701, -- assets/sounds/cas_siren.mp3
	Car = 74532914640475,
	Horn = 9114402205,
	Skid = 9126103903,
	Valve = 9114383649,
	Coupling = 99402090325513,
	Shock = 9114237705,
	Pry = 9125785734,
	GlassBreak = 12222005,
	Metal = 9116673678,
}
SoundController.IDS = IDS

local function newSound(name: string, id: number, parent: Instance, near: number, far: number): Sound
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = "rbxassetid://" .. id
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = near
	s.RollOffMaxDistance = far
	s.Parent = parent
	return s
end

-- Smyčka na dílu: hraje, jen když má být slyšet
local function loop(parent: Instance, name: string, id: number, on: boolean, volume: number, speed: number, near: number?, far: number?)
	local s = parent:FindFirstChild(name) :: Sound?
	if not s then
		if not on then
			return
		end
		s = newSound(name, id, parent, near or 8, far or 120)
		s.Looped = true
	end
	if on then
		s.Volume = volume
		s.PlaybackSpeed = speed
		if not s.Playing then
			s:Play()
		end
	elseif s.Playing then
		s:Stop()
	end
end

local function once(parent: Instance, id: number, volume: number, speed: number?, near: number?, far: number?)
	local s = newSound("Efekt", id, parent, near or 8, far or 120)
	s.Volume = volume
	s.PlaybackSpeed = speed or 1
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	task.delay(12, function()
		s:Destroy()
	end)
end

-- Zvuk na místě, i když díl mezitím zmizí
local function onceAt(pos: Vector3, id: number, volume: number, speed: number?, near: number?, far: number?)
	local att = Instance.new("Attachment")
	att.WorldPosition = pos
	att.Parent = Workspace.Terrain
	once(att, id, volume, speed, near, far)
	task.delay(12, function()
		att:Destroy()
	end)
end

local function num(inst: Instance, name: string): number
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

local function stepFires()
	for _, node in ipairs(CollectionService:GetTagged("FireNode")) do
		local heat = num(node, "Heat")
		loop(node, "ZvukOhne", IDS.Fire, node:GetAttribute("Active") == true, math.clamp(heat / 1100, 0.15, 0.7), 0.9 + (heat % 7) / 50, 8, 110)
	end
	for _, tank in ipairs(CollectionService:GetTagged("LpgValve")) do
		local car = tank.Parent
		local flame = car and car:FindFirstChild("LpgTankFire")
		local relief = tank:GetAttribute("ReliefOpen") == true
		local leaking = flame ~= nil and flame:GetAttribute("Leaking") == true
		loop(tank, "ZvukPlynu", IDS.GasLeak, relief or leaking, if relief then 1.4 else 0.45, if relief then 0.7 else 1.15, 8, if relief then 160 else 60)
	end
end

local function stepPlayers()
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		local head = char and char:FindFirstChild("Head")
		if not char or not head then
			continue
		end
		local root = char.PrimaryPart
		if root then
			local spill = num(root, "SpillLpm") -- voda z neseného konce hadice
			loop(root, "ZvukVytoku", IDS.Water, spill > 0, math.clamp(spill / 700, 0.2, 0.8), 0.8, 8, 90)
		end
		local air = num(p, "ScbaAirBar")
		local breathing = p:GetAttribute("ScbaMaskOn") == true and air > 0
		loop(head, "ZvukDychani", IDS.Breathing, breathing, if p == Players.LocalPlayer then 0.35 else 0.25, 1, 3, 25)
		loop(head, "ZvukPistalky", IDS.Whistle, breathing and air <= Config.SCBA.WARN_PRESSURE_BAR, 0.5, 1.15, 6, 70)
		for id in pairs(Config.Extinguisher.Agents) do
			local bottle = char:FindFirstChild(id)
			local body = bottle and bottle:FindFirstChild("Handle")
			if bottle and body then
				loop(body, "ZvukHasiva", IDS.GasLeak, bottle:GetAttribute("Spraying") == true, 0.8, if id == "HasiciCO2" then 0.85 else 1.05, 6, 70)
			end
		end
		local nozzle = char:FindFirstChild("Proudnice")
		local handle = nozzle and nozzle:FindFirstChild("Handle")
		if nozzle and handle then
			local flow = num(nozzle, "EffectiveFlow")
			loop(handle, "ZvukVody", IDS.Water, nozzle:GetAttribute("NozzleOpen") == true and flow > 5, math.clamp(flow / 300, 0.15, 0.8),
				if nozzle:GetAttribute("Pattern") == "Compact" then 0.95 else 1.15, 6, 80)
		end
	end
end

-- Zvuk motoru CAS doznívá k novým otáčkám plynule, jako skutečný motor
local engineShare = 0.0

local function stepMachines()
	local cas = Workspace:FindFirstChild("CAS")
	local branches = ReplicatedStorage:FindFirstChild("WaterBranches")
	if cas and cas:IsA("Model") and cas.PrimaryPart and branches then
		local running = branches:GetAttribute("PtoActive") == true
		local range = Config.Water.RPM
		local share = math.clamp((num(branches, "Rpm") - range.MIN) / (range.MAX - range.MIN), 0, 1)
		-- Za jízdy jdou otáčky za rychlostí, převodovka řadí po třetinách
		local pace = cas.PrimaryPart.AssemblyLinearVelocity.Magnitude / Config.Drive.MAX_SPEED
		if pace > 0.02 and pace < 1.5 then
			share = math.max(share, 0.25 + 0.45 * (pace * 3 % 1))
		end
		engineShare += (share - engineShare) * 0.45
		-- Výška tónu jde za plynem i bez čerpadla; zapnutý pomocný pohon motor zatíží a zesílí
		local load = if running then 1 else 0
		loop(cas.PrimaryPart, "ZvukCerpadla", IDS.Diesel, true, 0.3 + 0.5 * engineShare + 0.12 * load, 0.75 + 1.05 * engineShare + 0.05 * load, 12, 140)
	end
	local roof = cas and cas:FindFirstChild("BeaconBar")
	if cas and roof then
		loop(roof, "ZvukSireny", IDS.Siren, cas:GetAttribute("SirenOn") == true, 0.65, 1, 18, 280)
	end
	for _, nozzle in ipairs(CollectionService:GetTagged("LaidNozzle")) do
		local handle = nozzle:FindFirstChild("Handle")
		if handle then
			local flow = num(nozzle, "EffectiveFlow")
			loop(handle, "ZvukVody", IDS.Water, nozzle:GetAttribute("NozzleOpen") == true and flow > 5, math.clamp(flow / 300, 0.15, 0.8), 1, 6, 80)
		end
	end
	for _, socket in ipairs(CollectionService:GetTagged("WaterSocket")) do
		local spill = num(socket, "SpillLpm")
		loop(socket, "ZvukVytoku", IDS.Water, spill > 0, math.clamp(spill / 700, 0.2, 0.8), 0.8, 8, 90)
	end
	local active = Workspace:FindFirstChild("ActiveScenario")
	local fan = active and active:FindFirstChild("PlacedPPV")
	if fan and fan:IsA("Model") and fan.PrimaryPart then
		loop(fan.PrimaryPart, "ZvukVentilatoru", IDS.SmallEngine, fan:GetAttribute("FanRunning") == true, 0.7, 1.7, 8, 100)
	end
end

local function stepTraffic()
	local views = Workspace:FindFirstChild("ClientTraffic")
	local states = ReplicatedStorage:FindFirstChild("Traffic")
	if not views or not states then
		return
	end
	for _, model in ipairs(views:GetChildren()) do
		local state = states:FindFirstChild(model.Name)
		local root = model:FindFirstChild("TrafficCar")
		if not state or not root then
			continue
		end
		local v = num(state, "V")
		loop(root, "ZvukAuta", IDS.Car, true, 0.12 + v / 60, 0.65 + v / 60, 10, 140)
		for name, id in pairs({ Horn = IDS.Horn, Skid = IDS.Skid }) do
			local count = num(state, name)
			if count > num(root, "Slyseno" .. name) then
				root:SetAttribute("Slyseno" .. name, count)
				once(root, id, 0.8, 1, 12, 180)
			end
		end
	end
end

local function watchAttribute(tag: string, attribute: string, react: (Instance) -> ())
	local function bind(inst: Instance)
		inst:GetAttributeChangedSignal(attribute):Connect(function()
			react(inst)
		end)
	end
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		bind(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(bind)
end

function SoundController.Init()
	if ReplicatedStorage:FindFirstChild("TestPlan") then
		return
	end
	watchAttribute("WaterSocket", "ValveOpen", function(socket)
		once(socket, IDS.Valve, 0.6, 1, 6, 60)
	end)
	local function clicked(socket: Instance)
		if socket:GetAttribute("ConnectedHoseId") ~= "" then
			once(socket, IDS.Coupling, 0.5, 1.2, 6, 50)
		end
	end
	watchAttribute("WaterSocket", "ConnectedHoseId", clicked)
	watchAttribute("WaterSocket", "HasNozzle", function(socket)
		if socket:GetAttribute("HasNozzle") == true then
			clicked(socket)
		end
	end)
	watchAttribute("BreachablePart", "IsOpen", function(part)
		once(part, IDS.Pry, 0.8)
	end)
	watchAttribute("VentOpening", "IsOpen", function(part)
		if part:GetAttribute("IsOpen") == true then
			once(part, IDS.GlassBreak, 1.0, 1, 10, 140)
		end
	end)
	watchAttribute("HouseDoor", "IsOpen", function(part)
		once(part, IDS.Pry, 0.9, 0.9)
	end)
	watchAttribute("HouseSafetyPoint", "Done", function(part)
		once(part, IDS.Valve, 0.9, 0.9)
	end)
	watchAttribute("LadderTarget", "Ladder", function(part)
		once(part, IDS.Metal, 0.6, 1.3)
	end)
	watchAttribute("GarageDoor", "IsOpen", function(part)
		if part:GetAttribute("IsOpen") ~= true then
			return
		end
		once(part, IDS.Metal, 0.5, 0.55, 8, 90)
		task.delay(0.12, function()
			if part.Parent then
				once(part, IDS.Pry, 0.9, 0.45, 10, 120)
			end
		end)
	end)
	watchAttribute("CompartmentZone", "BackdraftHappened", function(zone)
		if zone:GetAttribute("BackdraftHappened") == true and zone:IsA("BasePart") then
			onceAt(zone.Position, IDS.Backdraft, 1.8, 1, 30, 420)
		end
	end)

	-- Výbuchy: malé vzkypění paliva jen zasyčí, velké duní i z dálky
	local lastSmall, lastBig = 0.0, 0.0
	Workspace.ChildAdded:Connect(function(child)
		if not child:IsA("Explosion") then
			return
		end
		local now = os.clock()
		if child.BlastRadius <= 5 then
			if now - lastSmall > 0.8 then
				lastSmall = now
				onceAt(child.Position, IDS.Steam, 1)
			end
		elseif now - lastBig > 0.3 then
			lastBig = now
			onceAt(child.Position, IDS.Explosion, 1.5, if child.BlastRadius > 12 then 0.75 else 1, 25, 400)
		end
	end)

	local lastShock = 0.0
	Remotes.Get("InstructorToast").OnClientEvent:Connect(function(ruleId)
		local head = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChild("Head")
		if (ruleId == "EV_CHARGING_SHOCK" or ruleId == "HOUSE_POWER_SHOCK") and head and os.clock() - lastShock > 1 then
			lastShock = os.clock()
			once(head, IDS.Shock, 0.8)
		end
	end)

	task.spawn(function()
		while true do
			stepFires()
			stepPlayers()
			stepMachines()
			stepTraffic()
			task.wait(0.2)
		end
	end)
end

return SoundController
