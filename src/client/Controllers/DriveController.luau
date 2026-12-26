--!strict
-- Kabina CAS: řízení na místo zásahu, výstražné zařízení (VRZ), sváděcí rampa a zařazení P.
-- Pohyb vozu počítá klient řidiče, ostatní ho vidí přes síťovou fyziku. Pravidla hlídá DriveService.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arrival = require(Shared:WaitForChild("Arrival"))
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local Parts = require(UI:WaitForChild("PanelParts"))
local StagingController = require(script.Parent:WaitForChild("StagingController"))
local StartMenuController = require(script.Parent:WaitForChild("StartMenuController"))

local DriveController = {}

local WIDTH, HEIGHT = 760, 156
local DRIVER = "SedadloRidic"
local CAMERA_STEP = "KabinaCasKamera"
local KMH = 3.6 / Config.STUDS_PER_METER
local LAMP_OFF = Theme.Colors.BgButton
local WHITE = Color3.new(1, 1, 1)
local BLUE = Color3.fromRGB(35, 105, 235)

local player = Players.LocalPlayer

type View = "Chase" | "Cab" | "Rear"
local VIEWS: { View } = { "Chase", "Cab", "Rear" }
local VIEW_NAMES: { [View]: string } = { Chase = "za vozem", Cab = "z kabiny", Rear = "couvací" }

local gui: ScreenGui
local refreshHud: () -> ()
local riding: Seat? = nil
local viewIndex = 1
local orbit = Vector2.zero -- rozhlížení pravým tlačítkem myši, rad
local viewYaw: number? = nil

-- Stav řízení (jen u řidiče)
local speed = 0.0 -- studs/s, záporná při couvání
local steer = 0.0 -- -1 vlevo až 1 vpravo
local parking = false -- P je zvolené, vůz dobrzďuje
local parkSent = 0.0

local function currentCas(): Model?
	local cas = Workspace:FindFirstChild("CAS")
	return if cas and cas:IsA("Model") then cas else nil
end

local function mySeat(): Seat?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.Health > 0 and hum.SeatPart
	if seat and seat:IsA("Seat") and seat.Parent == currentCas() then
		return seat
	end
	return nil
end

local function isDriver(): boolean
	return riding ~= nil and riding.Name == DRIVER
end

local function gear(): string
	local cas = currentCas()
	return ((cas and cas:GetAttribute("Gear")) or "P") :: string
end

local function send(action: string)
	Remotes.Get("DriveAction"):FireServer(action)
end

local function setAlley(mode: string)
	local cas = currentCas()
	if cas then
		-- Druhé stisknutí téhož směru rampu zhasne
		Remotes.Get("ToggleCasFeature"):FireServer("Alley", if cas:GetAttribute("AlleyMode") == mode then "Off" else mode)
	end
end

local function togglePark()
	if not isDriver() then
		return
	end
	if gear() == "P" then
		send("Release")
	else
		parking = not parking
	end
end

-- Otevřené menu, náhled ustavení nebo psaní do chatu: vůz nesmí dostávat povely
local function inputBlocked(): boolean
	return StagingController.IsActive() or StartMenuController.IsOpen() or UserInputService:GetFocusedTextBox() ~= nil
end

-- Test ve Studiu si čtení kláves nahradí vlastním
function DriveController.KeyDown(key: Enum.KeyCode): boolean
	return UserInputService:IsKeyDown(key)
end

local function held(...: Enum.KeyCode): boolean
	for _, key in ipairs({ ... }) do
		if DriveController.KeyDown(key) then
			return true
		end
	end
	return false
end

local function approach(value: number, target: number, delta: number): number
	return if value < target then math.min(target, value + delta) else math.max(target, value - delta)
end

-- Rychlost po jednom kroku: W zrychluje, S brzdí a po zastavení couvá, mezerník a P brzdí
local function nextSpeed(v: number, gas: boolean, back: boolean, brake: boolean, dt: number): number
	local cfg = Config.Drive
	if brake or (gas and back) then
		return approach(v, 0, cfg.BRAKE * dt)
	elseif gas then
		return if v < 0 then approach(v, 0, cfg.BRAKE * dt) else approach(v, cfg.MAX_SPEED, cfg.ACCEL * dt)
	elseif back then
		return if v > 0 then approach(v, 0, cfg.BRAKE * dt) else approach(v, -cfg.MAX_REVERSE, cfg.ACCEL * 0.6 * dt)
	end
	return approach(v, 0, cfg.COAST * dt)
end

-- Rychlost otáčení vozu (kladná vlevo); za rychlé jízdy omezí rejd, aby vůz nezatáčel nereálně prudce
local function yawRate(v: number, wheel: number): number
	local cfg = Config.Drive
	local rate = v / cfg.WHEELBASE * math.tan(math.rad(cfg.STEER_DEG) * wheel)
	local limit = cfg.LATERAL / math.max(math.abs(v), 1)
	return -math.clamp(rate, -limit, limit)
end

DriveController.TogglePark = togglePark

local function stepDriving(chassis: BasePart, dt: number)
	local cfg = Config.Drive
	local blocked = inputBlocked()
	local gas = not blocked and not parking and held(Enum.KeyCode.W, Enum.KeyCode.Up)
	local back = not blocked and not parking and held(Enum.KeyCode.S, Enum.KeyCode.Down)
	local brake = blocked or parking or held(Enum.KeyCode.Space)
	local wheel = 0
	if not blocked then
		wheel = (if held(Enum.KeyCode.D, Enum.KeyCode.Right) then 1 else 0) - (if held(Enum.KeyCode.A, Enum.KeyCode.Left) then 1 else 0)
	end

	local frame = chassis.CFrame
	local flat = frame.LookVector * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.01 then
		return
	end
	local forward = flat.Unit
	-- Po nárazu pokračuje skutečnou rychlostí, ne tou, kterou měl vůz před překážkou
	local real = chassis.AssemblyLinearVelocity:Dot(forward)
	if math.abs(real) < math.abs(speed) - 4 then
		speed = real
	end
	speed = nextSpeed(speed, gas, back, brake, dt)
	steer = approach(steer, wheel, cfg.STEER_RATE * dt * (if wheel == 0 then 1.6 else 1))

	-- Na okraji mapy vůz dál nepustíme
	local edge = cfg.EDGE
	local at = chassis.Position
	local ahead = forward * speed
	if (math.abs(at.X) > edge and ahead.X * at.X > 0) or (math.abs(at.Z) > edge and ahead.Z * at.Z > 0) then
		speed = 0
		ahead = Vector3.zero
	end

	-- Vůz se otáčí kolem zadní nápravy, podvozek (těžiště) je před ní a opisuje širší oblouk
	local yaw = yawRate(speed, steer)
	local sideways = Vector3.yAxis:Cross(forward) * yaw * cfg.REAR_AXLE
	local upright = frame.UpVector:Cross(Vector3.yAxis) * 8
	chassis.AssemblyLinearVelocity = ahead + sideways + Vector3.new(0, math.clamp((cfg.CHASSIS_Y - at.Y) * 10, -20, 20), 0)
	chassis.AssemblyAngularVelocity = Vector3.new(upright.X, yaw, upright.Z)

	local lift = chassis:FindFirstChild("Nadlehceni")
	if lift and lift:IsA("VectorForce") then
		lift.Force = Vector3.new(0, chassis.AssemblyMass * Workspace.Gravity, 0) -- hmotnost se mění s posádkou
	end

	if parking and math.abs(speed) < 0.05 and os.clock() - parkSent > 0.5 then
		parkSent = os.clock()
		send("Park")
	end
end

local function updateCamera(dt: number)
	local cas = currentCas()
	local chassis = cas and cas.PrimaryPart
	local cam = Workspace.CurrentCamera
	if not riding or not chassis or not cam or StagingController.IsActive() then
		return
	end
	cam.CameraType = Enum.CameraType.Scriptable
	local looking = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	if looking then
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
		local delta = UserInputService:GetMouseDelta() * 0.006
		orbit = Vector2.new(orbit.X - delta.X, math.clamp(orbit.Y - delta.Y, -0.5, 0.9))
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		if chassis.AssemblyLinearVelocity.Magnitude > 3 then
			orbit *= math.exp(-3 * dt) -- za jízdy se pohled vrátí za vůz
		end
	end

	local look = chassis.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local at = chassis.Position
	local view = VIEWS[viewIndex]
	if view == "Chase" then
		local from = viewYaw or yaw
		local diff = (yaw - from + math.pi) % (2 * math.pi) - math.pi
		local smooth = from + diff * (1 - math.exp(-5 * dt))
		viewYaw = smooth
		local turn = CFrame.new(at + Vector3.new(0, 5, 0)) * CFrame.Angles(0, smooth + orbit.X, 0) * CFrame.Angles(-0.3 + orbit.Y * 0.8, 0, 0)
		local eye = (turn * CFrame.new(0, 0, 36)).Position
		cam.CFrame = CFrame.lookAt(Vector3.new(eye.X, math.max(eye.Y, 2), eye.Z), at + Vector3.new(0, 5, 0))
	else
		viewYaw = nil
		local base = CFrame.new(at) * CFrame.Angles(0, yaw, 0)
		if view == "Cab" then
			-- Těsně před čelním sklem ve výšce očí řidiče
			cam.CFrame = base * CFrame.new(-1.2, 5.2, -10.8) * CFrame.Angles(0, orbit.X, 0) * CFrame.Angles(-0.05 + orbit.Y, 0, 0)
		else
			cam.CFrame = base * CFrame.new(0, 7.2, 11.2) * CFrame.Angles(0, math.pi + orbit.X, 0) * CFrame.Angles(-0.42 + orbit.Y, 0, 0)
		end
	end
end

local function setJumping(enabled: boolean)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, enabled) -- mezerník v kabině brzdí, nevystupuje
	end
end

local function onEnter()
	speed, steer, parking = 0, 0, false
	orbit, viewYaw = Vector2.zero, nil
	setJumping(false)
	ProximityPromptService.Enabled = false -- rolety a hrdla vozu zevnitř ovládat nejde
	RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value + 1, updateCamera)
	gui.Enabled = true
end

local function onLeave()
	setJumping(true)
	ProximityPromptService.Enabled = true
	RunService:UnbindFromRenderStep(CAMERA_STEP)
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	gui.Enabled = false
	local cam = Workspace.CurrentCamera
	if cam and not StagingController.IsActive() then
		cam.CameraType = Enum.CameraType.Custom
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			cam.CameraSubject = hum
		end
	end
end

local function buildHud()
	gui = Instance.new("ScreenGui")
	gui.Name = "DriveHud"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	local root = Instance.new("Frame")
	root.Name = "Deska"
	root.AnchorPoint = Vector2.new(0.5, 1)
	root.Position = UDim2.new(0.5, 0, 1, -12)
	root.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	root.BackgroundColor3 = Theme.Colors.BgDark
	root.BackgroundTransparency = 0.06
	root.Active = true
	root.Parent = gui
	Theme.Corner(root, 12)
	Theme.Stroke(root, Theme.Colors.AccentRed, 2)
	local scale = Instance.new("UIScale")
	scale.Parent = root

	local setGauge = Parts.Gauge(root, 78, 78, 136, { Min = 0, Max = 60, Major = 10, Minor = 5, Unit = "km/h", Title = "", Dark = true })
	local kmh = Parts.Text(root, 78, 124, 50, 20, "0", 18, WHITE)

	local function button(name: string, x: number, y: number, w: number, h: number, label: string, onClick: () -> ()): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.Position = UDim2.fromOffset(x, y)
		b.Size = UDim2.fromOffset(w, h)
		b.BackgroundColor3 = LAMP_OFF
		b.BorderSizePixel = 0
		b.Font = Enum.Font.SourceSansBold
		b.TextSize = 15
		b.TextWrapped = true
		b.TextColor3 = WHITE
		b.Text = label
		b.Selectable = false -- mezerník a Enter nesmějí mačkat naposledy použité tlačítko
		b.Parent = root
		Theme.Corner(b, 7)
		b.MouseButton1Click:Connect(onClick)
		return b
	end
	local function heading(x: number, w: number, label: string)
		Parts.Text(root, x + w / 2, 16, w, 18, label, 13, Theme.Colors.TextMuted)
	end

	heading(160, 150, "PŘEVODOVKA")
	local gears: { [string]: TextLabel } = {}
	for i, name in ipairs({ "R", "N", "D" }) do
		gears[name] = Parts.Text(root, 160 + 22 + (i - 1) * 53, 44, 40, 34, name, 26, Theme.Colors.TextMuted)
	end
	local parkBtn = button("Parkovat", 160, 66, 150, 44, "P  zabrzdit (P)", togglePark)

	heading(326, 140, "VRZ")
	local beaconBtn = button("Majaky", 326, 30, 140, 38, "Majáky (V)", function()
		Remotes.Get("ToggleCasFeature"):FireServer("Beacons")
	end)
	local sirenBtn = button("Sirena", 326, 72, 140, 38, "Siréna (N)", function()
		send("Siren")
	end)

	heading(482, 262, "SVÁDĚCÍ RAMPA")
	local alley: { [string]: TextButton } = {}
	for i, info in ipairs({ { "Left", "<<  (Z)" }, { "Both", "||  (X)" }, { "Right", ">>  (C)" } }) do
		alley[info[1]] = button("Rampa" .. info[1], 482 + (i - 1) * 89, 30, 84, 38, info[2], function()
			setAlley(info[1])
		end)
	end
	local seatBtn = button("Misto", 482, 72, 173, 38, "", function()
		if isDriver() or gear() == "P" then
			send("Exit")
		else
			send("TakeWheel")
		end
	end)
	local viewBtn = button("Pohled", 660, 72, 84, 38, "Pohled (T)", function()
		viewIndex = viewIndex % #VIEWS + 1
	end)
	local hint = Parts.Text(root, 452, 132, 590, 34, "", 14, Theme.Colors.TextMain)

	-- Vzdálenost k místu zásahu nad deskou
	local target = Parts.Text(root, WIDTH / 2, -20, 460, 28, "", 17, WHITE)
	target.BackgroundTransparency = 0.12
	target.BackgroundColor3 = Theme.Colors.BgDark
	Theme.Corner(target, 7)

	refreshHud = function()
		local cas = currentCas()
		local chassis = cas and cas.PrimaryPart
		if not cas or not chassis then
			return
		end
		local cam = Workspace.CurrentCamera
		if cam then
			scale.Scale = math.clamp(cam.ViewportSize.X / (WIDTH + 40), 0.5, 1.1)
		end
		local driver = isDriver()
		local parked = gear() == "P"
		local v = chassis.AssemblyLinearVelocity:Dot(chassis.CFrame.LookVector)
		local shown = math.abs(v) * KMH
		setGauge(shown)
		kmh.Text = string.format("%.0f", shown)
		local now = if parked then "P" elseif v < -0.4 then "R" elseif v > 0.4 then "D" else "N"
		for name, label in pairs(gears) do
			label.TextColor3 = if name == now then Theme.Colors.AccentGreen else Theme.Colors.TextMuted
		end
		parkBtn.BackgroundColor3 = if parked then Theme.Colors.AccentRed elseif parking and driver then Theme.Colors.AccentAmber else LAMP_OFF
		parkBtn.Text = if parked then "P  zabrzděno (P)" elseif parking and driver then "P  dobrzďuje..." else "P  zabrzdit (P)"
		beaconBtn.BackgroundColor3 = if cas:GetAttribute("BeaconsOn") == true then BLUE else LAMP_OFF
		sirenBtn.BackgroundColor3 = if cas:GetAttribute("SirenOn") == true then BLUE else LAMP_OFF
		for mode, b in pairs(alley) do
			b.BackgroundColor3 = if cas:GetAttribute("AlleyMode") == mode then Theme.Colors.AccentAmber else LAMP_OFF
		end
		viewBtn.Text = "Pohled (T)\n" .. VIEW_NAMES[VIEWS[viewIndex]]
		viewBtn.TextSize = 13

		local canExit = parked and not Arrival.EnRoute()
		seatBtn.Visible = canExit or not driver
		seatBtn.Text = if canExit then "Vystoupit (E)" else "Převzít řízení (E)"
		seatBtn.BackgroundColor3 = if canExit then Theme.Colors.AccentGreen else LAMP_OFF
		hint.Text = if parked
			then (if driver then "Vozidlo je zabrzděné. E vystoupit, P znovu vyjet." else "Vozidlo je zabrzděné. E vystoupit.")
			elseif driver then "W plyn   S brzda a couvání   A/D řízení   mezerník brzda   P zaparkovat na místě"
			else "Jedete jako posádka. Pravým tlačítkem myši se rozhlédnete."

		local distance = ((chassis.Position - StagingController.GetFireOrigin()) * Vector3.new(1, 0, 1)).Magnitude / Config.STUDS_PER_METER
		local least = StagingController.MinDistance()
		target.Text = string.format("Místo zásahu: %.0f m   (CAS nejméně %d m)", distance, least)
		target.TextColor3 = if distance >= least then WHITE else Color3.fromRGB(255, 120, 105)
	end
end

function DriveController.Init()
	buildHud()

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not riding or inputBlocked() then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.P then
			togglePark()
		elseif key == Enum.KeyCode.V then
			Remotes.Get("ToggleCasFeature"):FireServer("Beacons")
		elseif key == Enum.KeyCode.N then
			send("Siren")
		elseif key == Enum.KeyCode.Z then
			setAlley("Left")
		elseif key == Enum.KeyCode.X then
			setAlley("Both")
		elseif key == Enum.KeyCode.C then
			setAlley("Right")
		elseif key == Enum.KeyCode.T then
			viewIndex = viewIndex % #VIEWS + 1
		elseif key == Enum.KeyCode.E then
			if gear() == "P" and not Arrival.EnRoute() then
				send("Exit")
			elseif not isDriver() then
				send("TakeWheel")
			end
		end
	end)

	local nextHud = 0.0
	RunService.PreSimulation:Connect(function(dt)
		local seat = mySeat()
		if seat ~= riding then
			local before = riding
			riding = seat
			if seat and not before then
				onEnter()
			elseif before and not seat then
				onLeave()
			else
				speed, steer, parking = 0, 0, false -- přesednutí za volant
			end
		end
		if not riding then
			return
		end
		local cas = currentCas()
		local chassis = cas and cas.PrimaryPart
		if chassis and isDriver() then
			if gear() == "P" then
				speed, steer, parking = 0, 0, false
			elseif not chassis.Anchored then
				stepDriving(chassis, dt)
			end
		end
		if os.clock() >= nextHud then
			nextHud = os.clock() + 0.08
			refreshHud()
		end
	end)

	-- Nová postava začíná mimo kabinu, stav skákání se nastaví při dalším nástupu
	player.CharacterRemoving:Connect(function()
		if riding then
			riding = nil
			onLeave()
		end
	end)
end

return DriveController
