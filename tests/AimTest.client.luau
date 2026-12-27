-- Test míření proudnicí ve 3. a 1. osobě (aim.project.json)
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer
local srv = RS:WaitForChild("AutoTestServer")
local water = RS:WaitForChild("CarFireTestServer")
local remotes = RS:WaitForChild("Remotes")
local cam = workspace.CurrentCamera
local PHOTO = 6 -- s na snímek obrazovky
local char, hrp, car
local function log(...) print("TEST|", ...) end
local function check(name, ok, info) log(if ok then "OK  " else "FAIL", name, info or "") end
local function waitFor(limit, fn)
	local t0 = os.clock()
	while os.clock() - t0 < limit do
		if fn() then return true end
		task.wait(0.05)
	end
	return false
end
local function hold(name) srv:InvokeServer("hold", name) task.wait(0.8) return name and char:FindFirstChild(name) end
local function zoom(d)
	-- Nejmenší přiblížení nesmí být ani na chvíli větší než největší, jinak ho Roblox odmítne
	if d > player.CameraMaxZoomDistance then player.CameraMaxZoomDistance = d end
	player.CameraMinZoomDistance = d
	player.CameraMaxZoomDistance = d
	task.wait(0.8)
end
-- Postaví hasiče čelem k cíli a kameru za něj se sklonem dolů, dál ji řídí výchozí skript hry
local function face(from, target, pitch)
	local at = Vector3.new(from.X, 3.2, from.Z)
	local flat = ((target - at) * Vector3.new(1, 0, 1)).Unit
	srv:InvokeServer("tp", at) task.wait(0.3)
	hrp.CFrame = CFrame.lookAt(at, at + flat)
	cam.CameraType = Enum.CameraType.Custom
	local look = flat * math.cos(math.rad(pitch)) - Vector3.yAxis * math.sin(math.rad(pitch))
	cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + look)
	task.wait(0.8)
	return look
end
local function headX() return cam:WorldToViewportPoint(char.Head.Position).X / cam.ViewportSize.X end
-- Vzdálenost bodu od dílu (uvnitř 0)
local function gap(part, pos)
	local p, h = part.CFrame:PointToObjectSpace(pos), part.Size / 2
	return Vector3.new(math.max(math.abs(p.X) - h.X, 0), math.max(math.abs(p.Y) - h.Y, 0), math.max(math.abs(p.Z) - h.Z, 0)).Magnitude
end
-- Díl postavy, který zakrývá střed obrazovky
local function covers()
	for _, p in char:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 1 and not p:FindFirstAncestorOfClass("Tool") then
			for d = 0, 18, 0.1 do
				if gap(p, cam.CFrame.Position + cam.CFrame.LookVector * d) <= 0 then return p.Name end
			end
		end
	end
	return nil
end
local function angle(a, b) return math.deg(math.acos(math.clamp(a.Unit:Dot(b.Unit), -1, 1))) end
local function ringOff()
	local ring = player.PlayerGui.WaterAimGui.Dopad
	return (ring.Position.X.Offset - cam.ViewportSize.X / 2) / cam.ViewportSize.X, (ring.Position.Y.Offset - cam.ViewportSize.Y / 2) / cam.ViewportSize.Y
end

local function run()
	remotes.SelectScenario:FireServer("Car", "EV")
	task.wait(2.5)
	char = player.Character or player.CharacterAdded:Wait()
	hrp = char:WaitForChild("HumanoidRootPart")
	srv:InvokeServer("heal")
	car = workspace.ActiveScenario.ScenarioCar
	srv:InvokeServer("set", car, "EvChargerOn", false) -- bez úrazu proudem
	local cabin = car.CabinFire
	local spot = cabin.Position + Vector3.new(-14, 0, 0)

	-- 3. osoba
	hold(nil) zoom(12.5) face(spot, cabin.Position, 15)
	check("bez proudnice je kamera uprostred", math.abs(headX() - 0.5) < 0.03, string.format("hlava na %.2f sirky", headX()))
	local noz = hold("Proudnice") face(spot, cabin.Position, 15)
	srv:InvokeServer("set", noz, "Pattern", "Fog")
	check("hasic nezakryva stred obrazovky", covers() == nil and headX() < 0.48, string.format("hlava na %.2f sirky, zakryva %s", headX(), tostring(covers())))
	local ring = player.PlayerGui.WaterAimGui
	check("krouzek je videt a u stredu", waitFor(1, function() local x, y = ringOff() return ring.Enabled and math.abs(x) < 0.04 and math.abs(y) < 0.06 end), string.format("%.3f %.3f", ringOff()))
	check("zavrena proudnice miri dopredu", angle(noz.Handle.CFrame.LookVector, cabin.Position - noz.Handle.Position) < 15, string.format("%.0f stupnu od kabiny", angle(noz.Handle.CFrame.LookVector, cabin.Position - noz.Handle.Position)))
	log("FOTO 3. osoba, zavrena proudnice") task.wait(PHOTO)
	for _, pattern in { "Fog", "Compact" } do
		srv:InvokeServer("set", noz, "Pattern", pattern)
		water:InvokeServer(true)
		check("bez dorovnani pohledu voda zasahne kabinu: " .. pattern, waitFor(2, function() return (cabin:GetAttribute("WaterLpm") or 0) > 0 and cabin:GetAttribute("WaterPattern") == pattern end))
		log("FOTO 3. osoba, " .. pattern) task.wait(PHOTO)
		water:InvokeServer(false) task.wait(0.6)
		srv:InvokeServer("set", cabin, "Active", true) srv:InvokeServer("set", cabin, "Heat", 500) srv:InvokeServer("set", cabin, "Fuel", 85)
	end
	-- Kamera těsně u boku auta vpravo od hasiče nesmí proudnici stočit do boku
	local along = Vector3.new(0.2, 0, car.CarBody.Position.Z + 5)
	local look = face(along, along + Vector3.new(0, 0, -20), 8)
	water:InvokeServer(true) task.wait(0.8)
	check("podel auta proudnice neuhyba do boku", angle(noz.Handle.CFrame.LookVector * Vector3.new(1, 0, 1), look * Vector3.new(1, 0, 1)) < 27, string.format("%.0f stupnu", angle(noz.Handle.CFrame.LookVector * Vector3.new(1, 0, 1), look * Vector3.new(1, 0, 1))))
	water:InvokeServer(false)

	-- Pohled se sám nestáčí: posun kamery se nesmí snímek po snímku sčítat
	local before = face(spot, cabin.Position, 15)
	local start = cam.CFrame.LookVector
	task.wait(3)
	check("pohled se sam nestaci", angle(start, cam.CFrame.LookVector) < 0.5 and angle(before, start) < 9, string.format("%.2f za 3 s, %.1f od vychoziho", angle(start, cam.CFrame.LookVector), angle(before, start)))

	-- Kout ze dvou zdí a strop těsně u hasiče: kamera nesmí být při žádném natočení ve zdi ani za ní
	face(Vector3.new(-40, 0, -10), Vector3.new(-40, 0, -30), 15)
	local at = hrp.Position
	local walls = {}
	for _, w in { { Vector3.new(0.5, 14, 30), Vector3.new(2.25, 0, 0) }, { Vector3.new(30, 14, 0.5), Vector3.new(0, 0, 3.25) }, { Vector3.new(30, 0.5, 30), Vector3.new(0, 4.5, 0) } } do
		local p = Instance.new("Part")
		p.Name, p.Anchored, p.Size, p.Position = "ZkusebniZed", true, w[1], at + w[2]
		p.Parent = workspace
		table.insert(walls, p)
	end
	local least, worst, through = math.huge, "", 0
	for _, pitch in { -20, 0, 15, 40 } do
		for yaw = 0, 345, 15 do
			cam.CFrame = CFrame.new(cam.CFrame.Position) * CFrame.Angles(0, math.rad(yaw), 0) * CFrame.Angles(math.rad(-pitch), 0, 0)
			task.wait(0.12)
			local rc = RaycastParams.new()
			rc.FilterType = Enum.RaycastFilterType.Include
			rc.FilterDescendantsInstances = walls
			local eye = cam.CFrame.Position
			if workspace:Raycast(cam.Focus.Position, eye - cam.Focus.Position, rc) then through += 1 end
			for _, w in walls do
				if gap(w, eye) < least then least, worst = gap(w, eye), `sklon {pitch}, otoceni {yaw}` end
			end
		end
	end
	check("kamera neni ve zdi ani za ni", least > 0.4 and through == 0, string.format("nejmene %.2f studu (%s), za zdi %d", least, worst, through))
	for _, w in walls do w:Destroy() end

	-- 1. osoba: kamera na stejném místě s proudnicí i bez ní, směr přesně do středu obrazovky
	zoom(0.5) face(spot, cabin.Position, 5)
	local with = cam.CFrame.Position - char.Head.Position
	water:InvokeServer(true) task.wait(0.8)
	local rc = RaycastParams.new()
	local ignored = { char }
	for _, tag in { "FireNode", "CompartmentZone", "LpgValve", "LadderTruss" } do for _, p in game:GetService("CollectionService"):GetTagged(tag) do table.insert(ignored, p) end end
	rc.FilterDescendantsInstances = ignored
	local hit = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 80, rc)
	local handle = noz.Handle
	local point = if hit then hit.Position else cam.CFrame.Position + cam.CFrame.LookVector * 80
	check("1. osoba: proudnice miri na stred obrazovky", angle(handle.CFrame.LookVector, point - handle.Position) < 4, string.format("%.1f stupnu", angle(handle.CFrame.LookVector, point - handle.Position)))
	check("1. osoba: voda zasahne kabinu", waitFor(2, function() return (cabin:GetAttribute("WaterLpm") or 0) > 0 end))
	log("FOTO 1. osoba") task.wait(PHOTO)
	water:InvokeServer(false)
	hold(nil) face(spot, cabin.Position, 5)
	local without = cam.CFrame.Position - char.Head.Position
	check("1. osoba: kamera se s proudnici neposunula", (with - without).Magnitude < 0.3, string.format("%.2f studu", (with - without).Magnitude))

	-- Hasicí přístroj má stejný pohled i kroužek
	zoom(12.5) hold("HasiciPrasek") face(spot, cabin.Position, 15)
	check("pristroj: hasic nezakryva stred, krouzek je videt", covers() == nil and headX() < 0.48 and ring.Enabled and not ring.Popis.Visible, string.format("hlava na %.2f sirky, zakryva %s", headX(), tostring(covers())))
	log("FOTO hasici pristroj") task.wait(PHOTO)
	hold(nil) task.wait(0.5)
	check("po odlozeni se kamera vrati", math.abs(headX() - 0.5) < 0.03 and not ring.Enabled, string.format("hlava na %.2f sirky", headX()))
	player.CameraMinZoomDistance = 0.5 player.CameraMaxZoomDistance = 128
end

task.wait(4)
local ok, err = xpcall(run, debug.traceback)
if not ok then log("FAIL skript", err) end
log("HOTOVO")
