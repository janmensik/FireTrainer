--!strict
-- Klientské ovládání proudnice C52: HUD, míření kamerou, částice s okluzí, kamerový ráz a jištění (B)

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local WaterJet = require(Shared:WaitForChild("WaterJet"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local NozzleController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local activeTool: Tool? = nil
local hudGui: ScreenGui? = nil
local renderConn: RBXScriptConnection? = nil
local aimAccum = 0.0
local lastHitDistByUser: { [number]: number } = {}
local lastAimByUser: { [number]: Vector3 } = {}

local function sendControl(ctrl: string, val: any)
	Remotes.Get("UpdateNozzleControl"):FireServer(ctrl, val)
end

local function destroyHud()
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
	if hudGui then
		hudGui:Destroy()
		hudGui = nil
	end
end

local function cyclePattern(cur: string): string
	if cur == Config.NozzlePatterns.COMPACT then
		return Config.NozzlePatterns.FOG
	elseif cur == Config.NozzlePatterns.FOG then
		return Config.NozzlePatterns.SHIELD
	else
		return Config.NozzlePatterns.COMPACT
	end
end

local function cycleFlow(cur: number): number
	local rates = Config.Water.FLOW_RATES
	for i, v in ipairs(rates) do
		if v == cur then
			return rates[(i % #rates) + 1]
		end
	end
	return Config.Water.DEFAULT_FLOW
end

local function patternCzech(p: string): string
	if p == Config.NozzlePatterns.FOG then
		return "Roztříštěný (45°)"
	elseif p == Config.NozzlePatterns.SHIELD then
		return "Vodní clona (120°)"
	end
	return "Kompaktní (0°)"
end

local THIRD_PERSON_DIST = 2.0 -- studs kamery od hlavy, dál už je to pohled ve 3. osobě
local MAX_TURN = math.cos(math.rad(25))

local function isThirdPerson(cam: Camera): boolean
	local head = player.Character and player.Character:FindFirstChild("Head")
	return head ~= nil and head:IsA("BasePart") and (cam.CFrame.Position - head.Position).Magnitude > THIRD_PERSON_DIST
end

-- Směr k bodu, na který míří střed kamery; proudnice se do něj natočí. Plný proud cestou klesá, na dálku se míří výš
local function getAimDirection(origin: Vector3): Vector3?
	local cam = Workspace.CurrentCamera
	if not cam then
		return nil
	end
	local ignored: { Instance } = {}
	if player.Character then
		table.insert(ignored, player.Character)
	end
	for _, tag in ipairs({ "FireNode", "CompartmentZone", "LpgValve", "LadderTruss" }) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			table.insert(ignored, inst)
		end
	end
	local rc = RaycastParams.new()
	rc.FilterType = Enum.RaycastFilterType.Exclude
	rc.FilterDescendantsInstances = ignored
	local look = cam.CFrame.LookVector
	-- Paprsek začíná až na úrovni proudnice, ať se nemíří na věci mezi kamerou a hasičem
	local from = cam.CFrame.Position + look * math.max(0, (origin - cam.CFrame.Position):Dot(look))
	local res = Workspace:Raycast(from, look * 80, rc)
	local point = if res then res.Position else from + look * 80
	local dir = point - origin
	-- Bod těsně u hasiče by proudnici stočil do strany: použijeme přímo směr kamery
	if dir.Magnitude < 2 or dir:Dot(look) <= 0 then
		return look
	end
	-- Kamera ve 3. osobě je stranou: zeď nebo futra těsně vedle hasiče by proudnici stočily do boku
	if dir.Unit:Dot(look) < MAX_TURN and isThirdPerson(cam) then
		return look
	end
	return dir.Unit
end

-- Osa proudnice u ruky: odtud server měří dostřik
local function streamOrigin(tool: Tool, handle: BasePart): Vector3
	return (handle.CFrame * CFrame.new(0, 0, tool.Grip.Position.Z)).Position
end

-- Úchop proudnice v ruce; jen místní úprava, na server se nepřenáší
local function findGrip(tool: Tool, handle: BasePart): Weld?
	local char = tool.Parent
	local hand = char and (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm"))
	local grip = hand and hand:FindFirstChild("RightGrip")
	return if grip and grip:IsA("Weld") and grip.Part1 == handle then grip else nil
end

-- Natočí proudnici v ruce do směru míření (nil = zpět do běžného držení)
local function pointNozzle(tool: Tool, handle: BasePart, dir: Vector3?)
	local grip = findGrip(tool, handle)
	if not grip or not grip.Part0 then
		return
	end
	if not dir then
		if grip.C1 ~= tool.Grip then
			grip.C1 = tool.Grip
		end
		return
	end
	local palm = grip.Part0.CFrame * grip.C0
	local up = if math.abs(dir.Y) > 0.98 then palm.UpVector else Vector3.yAxis
	local wanted = CFrame.lookAt(palm.Position, palm.Position + dir, up) * CFrame.new(-tool.Grip.Position)
	grip.C1 = wanted:Inverse() * palm
end

local function isSpraying(tool: Instance): boolean
	return tool:GetAttribute("NozzleOpen") == true and ((tool:GetAttribute("EffectiveFlow") or 0) :: number) > 0
end

-- Hasič se při stříkání otáčí tam, kam míří, jinak by voda šla přes něj
local turning: Humanoid? = nil
local function faceAim(dir: Vector3?, dt: number)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = hum and hum.RootPart
	local flat = if dir then dir * Vector3.new(1, 0, 1) else Vector3.zero
	if not hum or not root or flat.Magnitude < 0.05 or hum.Sit or hum.PlatformStand or root.Anchored then
		if turning then
			turning.AutoRotate = true
			turning = nil
		end
		return
	end
	hum.AutoRotate = false
	turning = hum
	local goal = CFrame.lookAt(root.Position, root.Position + flat)
	root.CFrame = root.CFrame:Lerp(goal, math.min(1, dt * 14))
end

-- Zavřená proudnice ve 3. osobě ukazuje, kam bude stříkat, pokud tam hasič aspoň zhruba stojí čelem
local function restingAim(tool: Tool, handle: BasePart): Vector3?
	local cam = Workspace.CurrentCamera
	local root = player.Character and player.Character.PrimaryPart
	if not cam or not root or not isThirdPerson(cam) then
		return nil
	end
	local dir = getAimDirection(streamOrigin(tool, handle))
	return if dir and dir:Dot(root.CFrame.LookVector) > 0.5 then dir else nil
end

local MUZZLE = CFrame.new(0, 0, -1) -- ústí hlavice v modelu proudnice
local MUZZLE_AHEAD = 1.4 -- studs, o kolik je ústí před rukou, od které měří server

local function setSplash(jet: Beam, on: boolean)
	local finish = jet.Attachment1
	local splash = finish and finish:FindFirstChild("Tristeni")
	if splash and splash:IsA("ParticleEmitter") then
		splash.Enabled = on
	end
end

-- Plný proud: ohnutý Beam a částice po stejné dráze, jakou počítá server
local function drawJet(handle: BasePart, jet: Beam, pe: ParticleEmitter, flow: number, bar: number, hitDist: number?)
	local muzzle = handle.CFrame * MUZZLE
	local launch = WaterJet.Launch(muzzle.Position, muzzle.LookVector, bar, flow)
	local trace = WaterJet.Trace(launch)
	local full = trace.Lengths[#trace.Lengths]
	local length = math.clamp((hitDist or full) - MUZZLE_AHEAD, 0.5, full)
	local t = WaterJet.TimeAt(trace, length)
	local v0, v1 = launch.Velocity, WaterJet.VelocityAt(launch, t)
	local stop = WaterJet.Position(launch, t)
	-- Beam vychází z osy X úchytů; dráha je skoro parabola, té odpovídají délky v·t/3
	local a, b = jet.Attachment0, jet.Attachment1
	if a and b then
		local right = muzzle.RightVector
		a.WorldCFrame = CFrame.fromMatrix(muzzle.Position, v0.Unit, right:Cross(v0.Unit))
		b.WorldCFrame = CFrame.fromMatrix(stop, v1.Unit, right:Cross(v1.Unit))
		local splash = b:FindFirstChild("Tristeni")
		if splash and splash:IsA("ParticleEmitter") then
			splash.Enabled = length < full - 1
			splash.Rate = math.clamp(flow / 3, 20, 80)
		end
	end
	jet.CurveSize0 = v0.Magnitude * t / 3
	jet.CurveSize1 = v1.Magnitude * t / 3
	jet.Width1 = math.clamp(0.16 + length * 0.018, 0.2, 1.3)
	pe.Acceleration = Vector3.new(0, -9.81 * Config.STUDS_PER_METER, 0)
	pe.Drag = launch.Drag / math.log(2) -- Roblox udává, kolikrát za sekundu se rychlost zmenší na polovinu
	pe.Speed = NumberRange.new(v0.Magnitude * 0.97, v0.Magnitude)
	pe.Lifetime = NumberRange.new(math.max(t * 0.95, 0.05), math.max(t, 0.06))
	pe.SpreadAngle = Vector2.new(1.2, 1.2)
	pe.Size = NumberSequence.new(0.18, math.clamp(0.3 + length * 0.02, 0.35, 1.5))
end

-- Proud vody z ústí proudnice v její ose, zkrácený podle překážky zjištěné serverem
local function drawWater(tool: Instance, handle: BasePart, hitDist: number?)
	local isOpen = tool:GetAttribute("NozzleOpen") == true
	local pat = (tool:GetAttribute("Pattern") or Config.NozzlePatterns.COMPACT) :: string
	local flow = (tool:GetAttribute("EffectiveFlow") or 0) :: number
	local tip = handle:FindFirstChild("WaterTip") :: Attachment?
	if not tip then
		tip = Instance.new("Attachment")
		tip.Name = "WaterTip"
		tip.CFrame = MUZZLE
		tip.Parent = handle
	end
	local jet = handle:FindFirstChild("WaterJet") :: Beam?
	if not jet then
		-- Souvislé jádro plného proudu
		local start, finish = Instance.new("Attachment"), Instance.new("Attachment")
		start.Name, finish.Name = "WaterStart", "WaterEnd"
		start.Parent, finish.Parent = handle, handle
		-- Tříštění vody v místě dopadu
		local splash = Instance.new("ParticleEmitter")
		splash.Name = "Tristeni"
		splash.Texture = "rbxasset://textures/particles/smoke_main.dds"
		splash.Color = ColorSequence.new(Color3.fromRGB(214, 236, 255))
		splash.Transparency = NumberSequence.new(0.35, 1)
		splash.LightInfluence = 0.6
		splash.Size = NumberSequence.new(0.4, 1.6)
		splash.EmissionDirection = Enum.NormalId.Left -- proti směru letu
		splash.SpreadAngle = Vector2.new(70, 70)
		splash.Speed = NumberRange.new(4, 9)
		splash.Acceleration = Vector3.new(0, -20, 0)
		splash.Lifetime = NumberRange.new(0.25, 0.5)
		splash.Enabled = false
		splash.Parent = finish
		jet = Instance.new("Beam")
		jet.Name = "WaterJet"
		jet.Attachment0 = start
		jet.Attachment1 = finish
		jet.FaceCamera = true
		jet.Segments = 24
		jet.Width0 = 0.16
		jet.Width1 = 0.5
		jet.Color = ColorSequence.new(Color3.fromRGB(214, 236, 255))
		jet.Transparency = NumberSequence.new(0.25, 0.7)
		jet.LightInfluence = 0.6
		jet.Enabled = false
		jet.Parent = handle
	end
	local pe = tip:FindFirstChild("WaterEmitter") :: ParticleEmitter?
	if not pe then
		pe = Instance.new("ParticleEmitter")
		pe.Name = "WaterEmitter"
		pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(205, 232, 255))
		pe.Transparency = NumberSequence.new(0.15, 0.75)
		pe.LightInfluence = 0.4
		pe.EmissionDirection = Enum.NormalId.Front
		pe.Parent = tip
	end
	if not isOpen or flow <= 0 then
		pe.Enabled = false
		jet.Enabled = false
		setSplash(jet, false)
		return
	end
	pe.Enabled = true
	pe.Rate = math.clamp(flow, 30, 220)
	jet.Enabled = pat == Config.NozzlePatterns.COMPACT
	if jet.Enabled then
		drawJet(handle, jet, pe, flow, (tool:GetAttribute("EffectivePressure") or 0) :: number, hitDist)
		return
	end
	setSplash(jet, false)
	pe.Acceleration = Vector3.zero
	pe.Drag = 0
	-- Po přepnutí tvaru může být poslední změřená délka ještě od plného proudu
	local reach = Config.Fire.COOLING[pat :: any].Distance
	local dist = math.max(0.5, math.min(hitDist or reach, reach) - MUZZLE_AHEAD)
	local speed = math.clamp(dist * 2.2, 8, 42)
	pe.Speed = NumberRange.new(speed * 0.85, speed * 1.1)
	pe.Lifetime = NumberRange.new(math.clamp(dist / speed, 0.15, 0.9))
	if pat == Config.NozzlePatterns.FOG then
		pe.SpreadAngle = Vector2.new(25, 25)
		pe.Size = NumberSequence.new(0.3, math.clamp(dist * 0.13, 1.4, 3.2))
	else
		pe.SpreadAngle = Vector2.new(60, 60)
		pe.Size = NumberSequence.new(0.6, 2.8)
	end
end

-- Odpojí proudnici v ruce; hadice zůstane ležet na zemi
local function detachNozzle(tool: Tool)
	local socketId = tool:GetAttribute("AttachedSocketId")
	if typeof(socketId) == "string" and socketId ~= "" then
		Remotes.Get("SocketAction"):FireServer(socketId, "DetachNozzle")
	end
end

local function startHud(tool: Tool)
	destroyHud()

	local sg = Instance.new("ScreenGui")
	sg.Name = "NozzleHud"
	sg.ResetOnSpawn = false
	sg.Parent = playerGui
	hudGui = sg

	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(0, 265, 0, 252)
	frame.Position = UDim2.new(1, -280, 1, -267)
	frame.BackgroundColor3 = Theme.Colors.BgDark
	frame.BackgroundTransparency = 0.1
	frame.Parent = sg
	Theme.Corner(frame, 10)
	Theme.Stroke(frame, Theme.Colors.AccentBlue, 2)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 28)
	title.BackgroundColor3 = Theme.Colors.BgPanel
	title.Font = Enum.Font.SourceSansBold
	title.TextSize = 15
	title.TextColor3 = Theme.Colors.TextMain
	title.Text = "KOMBINOVANÁ PROUDNICE C52"
	title.Parent = frame
	Theme.Corner(title, 10)

	local status = Instance.new("TextLabel")
	status.Size = UDim2.new(1, -16, 0, 74)
	status.Position = UDim2.new(0, 8, 0, 34)
	status.BackgroundTransparency = 1
	status.Font = Enum.Font.SourceSans
	status.TextSize = 14
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextColor3 = Theme.Colors.TextMain
	status.Parent = frame

	local valveBtn = Instance.new("TextButton")
	valveBtn.Size = UDim2.new(1, -16, 0, 36)
	valveBtn.Position = UDim2.new(0, 8, 0, 114)
	valveBtn.Font = Enum.Font.SourceSansBold
	valveBtn.TextSize = 14
	valveBtn.TextColor3 = Theme.Colors.TextMain
	valveBtn.Parent = frame
	Theme.Corner(valveBtn, 6)

	local flowBtn = Instance.new("TextButton")
	flowBtn.Size = UDim2.new(0, 120, 0, 40)
	flowBtn.Position = UDim2.new(0, 8, 0, 158)
	flowBtn.BackgroundColor3 = Theme.Colors.BgButton
	flowBtn.Font = Enum.Font.SourceSansBold
	flowBtn.TextSize = 13
	flowBtn.TextColor3 = Theme.Colors.TextMain
	flowBtn.Parent = frame
	Theme.Corner(flowBtn, 6)

	local patBtn = Instance.new("TextButton")
	patBtn.Size = UDim2.new(0, 122, 0, 40)
	patBtn.Position = UDim2.new(1, -130, 0, 158)
	patBtn.BackgroundColor3 = Theme.Colors.BgButton
	patBtn.Font = Enum.Font.SourceSansBold
	patBtn.TextSize = 12
	patBtn.TextColor3 = Theme.Colors.TextMain
	patBtn.Parent = frame
	Theme.Corner(patBtn, 6)

	local detachBtn = Instance.new("TextButton")
	detachBtn.Name = "Odpojit"
	detachBtn.Size = UDim2.new(1, -16, 0, 32)
	detachBtn.Position = UDim2.new(0, 8, 0, 208)
	detachBtn.BackgroundColor3 = Theme.Colors.BgButton
	detachBtn.Font = Enum.Font.SourceSansBold
	detachBtn.TextSize = 13
	detachBtn.TextColor3 = Theme.Colors.TextMain
	detachBtn.Text = "Odpojit od hadice (X)"
	detachBtn.Parent = frame
	Theme.Corner(detachBtn, 6)

	detachBtn.MouseButton1Click:Connect(function()
		detachNozzle(tool)
	end)
	valveBtn.MouseButton1Click:Connect(function()
		sendControl("Open", not (tool:GetAttribute("NozzleOpen") == true))
	end)
	flowBtn.MouseButton1Click:Connect(function()
		local cur = (tool:GetAttribute("FlowSetting") or Config.Water.DEFAULT_FLOW) :: number
		sendControl("Flow", cycleFlow(cur))
	end)
	patBtn.MouseButton1Click:Connect(function()
		local cur = (tool:GetAttribute("Pattern") or Config.NozzlePatterns.COMPACT) :: string
		sendControl("Pattern", cyclePattern(cur))
	end)

	renderConn = RunService.RenderStepped:Connect(function(dt)
		if not activeTool or activeTool ~= tool then
			return
		end
		local isOpen = tool:GetAttribute("NozzleOpen") == true
		local flowSet = (tool:GetAttribute("FlowSetting") or Config.Water.DEFAULT_FLOW) :: number
		local pat = (tool:GetAttribute("Pattern") or Config.NozzlePatterns.COMPACT) :: string
		local press = (tool:GetAttribute("EffectivePressure") or 0) :: number
		local flow = (tool:GetAttribute("EffectiveFlow") or 0) :: number
		local recoil = (tool:GetAttribute("RecoilForce") or 0) :: number
		local attached = (tool:GetAttribute("AttachedSocketId") or "") :: string

		status.Text = string.format(
			"Připojení: %s\nTlak: %.1f bar  |  Průtok: %.0f l/min\nZpětný ráz: %.1f N",
			if attached ~= "" then "na hadici" else "NEZAPOJENO (jdi k hadici C)",
			press,
			flow,
			recoil
		)
		valveBtn.Text = if isOpen then "ZAVŘÍT VENTIL (LMB)" else "OTEVŘÍT VENTIL (LMB)"
		valveBtn.BackgroundColor3 = if isOpen then Theme.Colors.AccentGreen else Theme.Colors.AccentRed
		flowBtn.Text = string.format("Průtok (Q): %d l/m", flowSet)
		patBtn.Text = "Tvar (R): " .. patternCzech(pat)

		detachBtn.Visible = attached ~= ""

		-- Vizuální proud vody z ústí proudnice (zkrácený podle okluze ze serveru)
		local handle = tool:FindFirstChild("Handle") :: BasePart?
		local aim = if handle and isSpraying(tool) then getAimDirection(streamOrigin(tool, handle)) else nil
		faceAim(aim, dt)
		if handle then
			pointNozzle(tool, handle, aim or restingAim(tool, handle))
			drawWater(tool, handle, lastHitDistByUser[player.UserId])
		end

		-- Odesílání směru míření ze středu kamery (15 Hz)
		aimAccum += dt
		if isOpen and flow > 0 and aimAccum >= 0.066 then
			aimAccum = 0.0
			if handle and aim then
				Remotes.Get("AimNozzle"):FireServer(streamOrigin(tool, handle), aim)
			end
		end

		-- Kamerové kymácení při zpětném rázu (pokud není jištěno H2)
		local braced = (tool:GetAttribute("BracedByUserId") or 0) :: number
		if isOpen and flow > 0 and recoil > 12 and braced == 0 then
			local cam = Workspace.CurrentCamera
			if cam then
				local sx = (math.random() - 0.5) * (recoil / 140)
				local sy = (math.random() - 0.5) * (recoil / 140)
				cam.CFrame = cam.CFrame * CFrame.Angles(math.rad(sy), math.rad(sx), 0)
			end
		end
	end)
end

-- Míření středem kamery a natočení hasiče používá i hasicí přístroj, osu proudu WaterAimController
NozzleController.StreamOrigin = streamOrigin
NozzleController.AimDirection = getAimDirection
NozzleController.FaceAim = faceAim

function NozzleController.Init()
	Remotes.Get("WaterBeamFeedback").OnClientEvent:Connect(function(uid, dist, dir)
		if typeof(uid) == "number" and typeof(dist) == "number" then
			lastHitDistByUser[uid] = dist
			if typeof(dir) == "Vector3" then
				lastAimByUser[uid] = dir
			end
		end
	end)

	-- Voda ostatních hasičů; vlastní proud kreslí HUD proudnice
	RunService.RenderStepped:Connect(function()
		for _, other in ipairs(Players:GetPlayers()) do
			local nozzle = other ~= player and other.Character and other.Character:FindFirstChild("Proudnice")
			local handle = nozzle and nozzle:FindFirstChild("Handle")
			if nozzle and nozzle:IsA("Tool") and handle and handle:IsA("BasePart") then
				pointNozzle(nozzle, handle, if isSpraying(nozzle) then lastAimByUser[other.UserId] else nil)
				drawWater(nozzle, handle, lastHitDistByUser[other.UserId])
			end
		end
		-- Proudnice položené na zemi: otevřená stříká dál tam, kam leží
		for _, nozzle in ipairs(CollectionService:GetTagged("LaidNozzle")) do
			local handle = nozzle:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") then
				drawWater(nozzle, handle, nozzle:GetAttribute("HitDist") :: number?)
			end
		end
	end)

	local function bindChar(char: Model)
		char.ChildAdded:Connect(function(child)
			if child:IsA("Tool") and child.Name == "Proudnice" then
				activeTool = child
				startHud(child)
				child.Activated:Connect(function()
					sendControl("Open", not (child:GetAttribute("NozzleOpen") == true))
				end)
			end
		end)
		char.ChildRemoved:Connect(function(child)
			if child == activeTool then
				activeTool = nil
				faceAim(nil, 0)
				destroyHud()
			end
		end)
	end

	if player.Character then
		bindChar(player.Character)
	end
	player.CharacterAdded:Connect(bindChar)

	-- Klávesové zkratky pro proudnici (Q průtok, R tvar) a jištění spoluhráče (B)
	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then
			return
		end
		if activeTool then
			if input.KeyCode == Enum.KeyCode.X then
				detachNozzle(activeTool)
			elseif input.KeyCode == Enum.KeyCode.Q then
				local cur = (activeTool:GetAttribute("FlowSetting") or Config.Water.DEFAULT_FLOW) :: number
				sendControl("Flow", cycleFlow(cur))
			elseif input.KeyCode == Enum.KeyCode.R then
				local cur = (activeTool:GetAttribute("Pattern") or Config.NozzlePatterns.COMPACT) :: string
				sendControl("Pattern", cyclePattern(cur))
			end
		elseif input.KeyCode == Enum.KeyCode.B then
			-- Najdeme nejbližšího spoluhráče s proudnicí k jištění
			local myHrp = player.Character and player.Character.PrimaryPart
			if myHrp then
				for _, p in ipairs(Players:GetPlayers()) do
					if p ~= player and p.Character and p.Character.PrimaryPart then
						if (p.Character.PrimaryPart.Position - myHrp.Position).Magnitude <= 5.5 then
							Remotes.Get("SetBraceTarget"):FireServer(p.UserId)
							return
						end
					end
				end
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.B then
			Remotes.Get("SetBraceTarget"):FireServer(nil)
		end
	end)
end

return NozzleController
