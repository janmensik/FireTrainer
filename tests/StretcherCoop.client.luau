-- Test nosítek ve dvou hráčích (Studio: Server & Clients, 2 hráči). Stejný skript běží u obou.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local CS = game:GetService("CollectionService")
local me = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local remotes = RS:WaitForChild("Remotes")
local cam = workspace.CurrentCamera
RS:WaitForChild("TestLog").OnClientEvent:Connect(function(t) print("COOP|", t) end)
local function log(t) srv:InvokeServer("log", t) end
local function check(name, ok, info) log((if ok then "OK   " else "FAIL ") .. name .. "  " .. tostring(info or "")) end
while #Players:GetPlayers() < 2 do task.wait(0.2) end
task.wait(5)
local other
for _, p in Players:GetPlayers() do if p ~= me then other = p end end
local A = me.UserId > other.UserId
local char, hum, hrp
local function set(inst, n, v) srv:InvokeServer("set", inst, n, v) end
local function sync(step) -- oba počkají na sebe
	set(me, "Krok", step)
	local t0 = os.clock()
	while (other:GetAttribute("Krok") or 0) < step do
		task.wait(0.1)
		if os.clock() - t0 > 60 then log("FAIL cekani na druheho hrace v kroku " .. step) break end
	end
end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function goto(pos) srv:InvokeServer("tp", flat(pos) + Vector3.new(0, 3.4, 0)) task.wait(0.6) end
local visible = {}
local pps = game:GetService("ProximityPromptService")
pps.PromptShown:Connect(function(q) visible[q] = true end)
pps.PromptHidden:Connect(function(q) visible[q] = nil end)
-- Výzva jde stisknout, jen když ji hráč vidí. V místnosti kameru přirazí zeď k postavě a osoba u nohou zmizí z obrazu,
-- proto se kamera nejdřív namíří na výzvu.
local function hold(p)
	local part = p.Parent
	local away = (hrp.Position - part.Position) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.zAxis
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(hrp.Position + away * 5 + Vector3.new(0, 4, 0), part.Position)
	task.wait(0.4)
	local t0 = os.clock()
	while not visible[p] and os.clock() - t0 < 2.5 do task.wait(0.1) end
	if not visible[p] then
		log(string.format("INFO vyzva %s se nezobrazila: zapnuta %s, vzdalenost %.1f z %.1f, CarryMode %s", p.Name, tostring(p.Enabled), (hrp.Position - part.Position).Magnitude, p.MaxActivationDistance, tostring(char:GetAttribute("CarryMode"))))
	end
	p:InputHoldBegin() task.wait(p.HoldDuration + 0.3) p:InputHoldEnd() task.wait(0.6)
	cam.CameraType = Enum.CameraType.Custom
end
local function mode() return char:GetAttribute("CarryMode") end
local function move(v, sec) remotes.StretcherMove:FireServer(v) task.wait(sec) remotes.StretcherMove:FireServer(Vector3.zero) task.wait(0.6) end
local function shot(name, s)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = CFrame.lookAt(s.Position + s.CFrame.RightVector * 10 + Vector3.new(0, 4, 0), s.Position)
	log("FOTO " .. name) task.wait(7)
	cam.CameraType = Enum.CameraType.Custom
end

xpcall(function()
	if A then set(RS.Traffic, "Enabled", false) end
	remotes.SelectRole:FireServer(if A then "VZ" else "S") task.wait(1)
	sync(1)
	if A then remotes.SelectScenario:FireServer("Garage", "Standard") end
	task.wait(4)
	char = me.Character or me.CharacterAdded:Wait()
	hum, hrp = char:WaitForChild("Humanoid"), char:WaitForChild("HumanoidRootPart")
	srv:InvokeServer("heal")
	sync(2)
	local site = workspace.ActiveScenario
	if A then srv:InvokeServer("service", "Ambulance") end
	local bed, v = site:WaitForChild("Ambulance"):WaitForChild("Nositka"), site.ScenarioGarage.Victim
	local out = flat(bed.CFrame.LookVector).Unit * -1
	local yard = flat(bed.Position) + out * 14 -- volná plocha mezi garáží a sanitkou
	-- A přinese nosítka, B osobu
	if A then
		srv:InvokeServer("tp", workspace.CAS.NositkaStrecha.Position + Vector3.new(0, 2.2, 0)) task.wait(0.8)
		hold(workspace.CAS.NositkaStrecha:FindFirstChildOfClass("ProximityPrompt"))
		check("A nese nositka", mode() == "StretcherSide")
		goto(yard) remotes.LayVictim:FireServer() task.wait(1.2)
	end
	sync(3)
	local s = CS:GetTagged("Stretcher")[1]
	check("nositka vidi oba", s ~= nil)
	if not A then
		goto(v.Position + Vector3.new(2.5, 0, 0)) hold(v.Nest)
		goto(s.Position + s.CFrame.RightVector * 3) hold(s.Nalozit)
		check("B nalozil osobu", v:FindFirstChild("CarryWeld") ~= nil and v.Postava:GetAttribute("Pose") == "Stretcher")
	end
	sync(4)
	local mine = if A then s.KonecHlava else s.KonecNohy
	local function gripMine() goto(mine.Position + s.CFrame.RightVector * 2.5) hold(mine.Uchopit) end
	if A then gripMine() end
	sync(5)
	if not A then gripMine() end
	sync(6) task.wait(0.6)
	check("drzim svuj konec", mode() == (if A then "StretcherHead" else "StretcherFoot") and hrp.Anchored, mode())
	check("nositka jsou vodorovne", math.abs(s.CFrame.LookVector.Y) < 0.1 and s.Position.Y > 1.6, tostring(s.Position))
	shot("nositka ve dvou", s)
	sync(7)

	local function axis() return flat(s.KonecNohy.Position - s.KonecHlava.Position).Unit end
	local from, dir, my = s.Position, axis(), hrp.Position
	local clear = if dir:Dot(out) >= 0 then dir else -dir -- podél nosítek pryč od sanitky
	-- Vede jen jeden
	if A then move(clear, 1.2) else task.wait(1.8) end
	task.wait(0.4)
	check("jeden vede, jde i druhy", (hrp.Position - my).Magnitude > 4 and flat(s.Position - from):Dot(clear) > 4, (hrp.Position - my).Magnitude)
	sync(8)
	-- Proti sobě
	from = s.Position
	move(if A then dir else -dir, 1.5)
	check("proti sobe se nehnou", (s.Position - from).Magnitude < 1, (s.Position - from).Magnitude)
	sync(9)
	-- Zatáčka: jeden sám a oba proti sobě do stran
	local function turned(before) return math.deg(math.acos(math.clamp(before:Dot(axis()), -1, 1))) end
	local side = Vector3.new(-dir.Z, 0, dir.X)
	if A then move(-side, 0.6) else task.wait(1.2) end
	task.wait(0.4) local alone = turned(dir)
	sync(10)
	local before = axis()
	side = Vector3.new(-before.Z, 0, before.X)
	move(if A then side else -side, 0.6) task.wait(0.4)
	local both = turned(before)
	check("ve dvou se zatoci vic", alone > 8 and both > alone * 1.4, string.format("jeden %.0f st., oba %.0f st.", alone, both))
	sync(11)
	-- A položí svůj konec, B stojí
	if A then remotes.LayVictim:FireServer() end
	task.wait(1.2) sync(12)
	if A then check("A je volny", mode() == nil and not hrp.Anchored) end
	from = s.Position my = hrp.Position
	if not A then
		move(axis(), 1.2)
		check("B se bez kolegy nehne", (s.Position - from).Magnitude < 0.3 and (hrp.Position - my).Magnitude < 0.3 and hrp.Anchored)
	else task.wait(1.8) end
	check("konec u hlavy lezi, u nohou je ve vzduchu", s.KonecNohy.Position.Y > s.KonecHlava.Position.Y + 1)
	shot("jeden konec polozeny", s)
	sync(13)
	if not A then remotes.LayVictim:FireServer() task.wait(1) check("B je po pusteni volny", mode() == nil and not hrp.Anchored) end
	sync(14)
	if not A then gripMine() end
	sync(15)
	if A then gripMine() end
	sync(16)
	-- K sanitce jdou oba, dokud na ni jeden nedosáhne
	local t0 = os.clock()
	while (bed.Position - other.Character.PrimaryPart.Position).Magnitude > 7.5 and (bed.Position - hrp.Position).Magnitude > 7.5 and os.clock() - t0 < 15 do
		remotes.StretcherMove:FireServer(flat(bed.Position - hrp.Position).Unit)
		task.wait(0.1)
	end
	remotes.StretcherMove:FireServer(Vector3.zero)
	task.wait(0.8) sync(17)
	local d, od = (bed.Position - hrp.Position).Magnitude, (bed.Position - other.Character.PrimaryPart.Position).Magnitude
	if d < od then
		hold(bed:FindFirstChildOfClass("ProximityPrompt"))
	else task.wait(2) end
	sync(18) task.wait(0.5)
	check("osoba predana zachrance", v:GetAttribute("Rescued") == true and v:GetAttribute("OutOfDanger") == true, string.format("%.1f studs", math.min(d, od)))
	local garage = workspace.ActiveScenario.ScenarioGarage
	local t1 = os.clock()
	while garage:GetAttribute("RescueDone") ~= true and os.clock() - t1 < 3 do task.wait(0.1) end
	check("prehled garaze: krok zachrana splneny u obou", garage:GetAttribute("RescueDone") == true)
	check("po predani jsou oba volni", mode() == nil and not hrp.Anchored)
	my = hrp.Position hum:MoveTo(my + out * 6) task.wait(1.2)
	check("po predani muzu chodit", (hrp.Position - my).Magnitude > 2)
	sync(19)
	-- Nový zásah, tentokrát jeden z nosičů padne
	if A then remotes.SelectScenario:FireServer("Garage", "Standard") end
	task.wait(4) sync(20)
	check("nositka jsou zpatky na strese", CS:GetTagged("Stretcher")[1] == nil)
	char = me.Character hum, hrp = char:WaitForChild("Humanoid"), char:WaitForChild("HumanoidRootPart")
	srv:InvokeServer("heal")
	v = workspace.ActiveScenario.ScenarioGarage.Victim
	if A then
		srv:InvokeServer("tp", workspace.CAS.NositkaStrecha.Position + Vector3.new(0, 2.2, 0)) task.wait(0.8)
		hold(workspace.CAS.NositkaStrecha:FindFirstChildOfClass("ProximityPrompt"))
		goto(yard) remotes.LayVictim:FireServer() task.wait(1.2)
	end
	sync(21)
	s = CS:GetTagged("Stretcher")[1]
	if not A then
		goto(v.Position + Vector3.new(2.5, 0, 0)) hold(v.Nest)
		goto(s.Position + s.CFrame.RightVector * 3) hold(s.Nalozit)
	end
	sync(22)
	mine = if A then s.KonecHlava else s.KonecNohy
	if A then gripMine() end
	sync(23)
	if not A then gripMine() end
	sync(24) task.wait(0.5)
	if not A then srv:InvokeServer("kill") end
	task.wait(2)
	if A then
		local body = other.Character.PrimaryPart
		check("padly nosic lezi, jeho konec je na zemi", body.Anchored and math.abs(body.CFrame.UpVector.Y) < 0.1 and s.KonecNohy.Position.Y < s.KonecHlava.Position.Y - 1)
		check("druhy porad drzi svuj konec", mode() == "StretcherHead")
		remotes.LayVictim:FireServer() task.wait(1)
		check("a muze ho polozit", mode() == nil and not hrp.Anchored)
	end
	sync(25)
	log("HOTOVO")
end, function(e) log("FAIL skript " .. e .. debug.traceback()) end)
