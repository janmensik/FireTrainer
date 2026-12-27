--!strict
-- Ruční termokamera (TIC): displej zásahové termokamery s obrazem v odstínech šedi (bílá je horká),
-- barvami od 150 °C, bodovým teploměrem a teplotní stupnicí. Samotný obraz skládá UI/ThermalScene.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local ThermalScene = require(UI:WaitForChild("ThermalScene"))

local ThermalCameraController = {}

local FRAME_SEC = 1 / 20 -- zásahové termokamery mají pomalejší obraz než oko
local FOV = 50
local MEASURE_RANGE = 90.0
local NOISE_DOTS = 26
local SCALE_TOP = 600.0 -- °C na horním konci stupnice

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local ticGui: ScreenGui? = nil
local conn: RBXScriptConnection? = nil

local HIDDEN: { [string]: string } = { LpgMultivalve = "nádrž", EvBatteryFire = "baterie" }

-- Nádrž LPG a trakční baterie jsou těsně za plechem, měří se jejich plášť
local function hiddenSource(origin: Vector3, surface: Vector3, dir: Vector3): (string?, number)
	local parts = {}
	for _, part in ipairs(CollectionService:GetTagged("ThermalTarget")) do
		if HIDDEN[part.Name] then
			table.insert(parts, part)
		end
	end
	if #parts == 0 then
		return nil, 0
	end
	local rc = RaycastParams.new()
	rc.FilterType = Enum.RaycastFilterType.Include
	rc.FilterDescendantsInstances = parts
	local res = Workspace:Raycast(origin, dir * ((surface - origin).Magnitude + 3), rc)
	if not res then
		return nil, 0
	end
	local temp = res.Instance:GetAttribute("Heat") or res.Instance:GetAttribute("SurfaceTemp")
	return HIDDEN[res.Instance.Name], (temp or 22) :: number
end

-- Termokamera je v ruce hasiče, míří ale tam, kam střed obrazovky
local function sensorFrame(cam: Camera, rc: RaycastParams): CFrame
	local look = cam.CFrame.LookVector
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return cam.CFrame
	end
	local eye = head.Position
	local res = Workspace:Raycast(cam.CFrame.Position, look * 200, rc)
	local target = if res then res.Position else cam.CFrame.Position + look * 200
	local dir = target - eye
	if dir.Magnitude < 1.5 or dir:Dot(look) <= 0 then
		dir = look
	end
	return CFrame.lookAt(eye, eye + dir)
end

local function closeTic()
	if conn then
		conn:Disconnect()
		conn = nil
	end
	if ticGui then
		ticGui:Destroy()
		ticGui = nil
	end
end

local function text(parent: Instance, size: number, str: string): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.RobotoMono
	l.TextSize = size
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.35
	l.Text = str
	l.Parent = parent
	return l
end

local function bar(parent: Instance, pos: UDim2, size: UDim2, color: Color3?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = pos
	f.Size = size
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color or Color3.new(1, 1, 1)
	f.Parent = parent
	return f
end

-- Záměrný čtverec: čtyři rohy a střed
local function buildReticle(parent: Instance)
	local half, len = 17, 9
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			bar(parent, UDim2.new(0.5, sx * (half - len / 2), 0.5, sy * half), UDim2.fromOffset(len, 2))
			bar(parent, UDim2.new(0.5, sx * half, 0.5, sy * (half - len / 2)), UDim2.fromOffset(2, len))
		end
	end
	bar(parent, UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(3, 3))
end

-- Stupnice vpravo: šedá, žlutá, oranžová, červená a ukazatel měřené teploty
local function buildScale(parent: Instance): Frame
	local scale = Instance.new("Frame")
	scale.AnchorPoint = Vector2.new(1, 0.5)
	scale.Position = UDim2.new(1, -10, 0.46, 0)
	scale.Size = UDim2.new(0, 9, 0.62, 0)
	scale.BorderSizePixel = 0
	scale.BackgroundColor3 = Color3.new(1, 1, 1)
	scale.Parent = parent
	local keys = {}
	for i = 0, 12 do
		table.insert(keys, ColorSequenceKeypoint.new(i / 12, ThermalScene.Color(SCALE_TOP * (1 - i / 12))))
	end
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(keys)
	gradient.Parent = scale
	for _, t in ipairs({ ThermalScene.YELLOW, ThermalScene.ORANGE, ThermalScene.RED }) do
		local l = text(parent, 11, string.format("%d", t))
		l.AnchorPoint = Vector2.new(1, 0.5)
		l.TextXAlignment = Enum.TextXAlignment.Right
		l.Size = UDim2.fromOffset(34, 12)
		l.Position = UDim2.new(1, -30, 0.46 + 0.62 * (0.5 - t / SCALE_TOP), 0)
	end
	local pointer = bar(scale, UDim2.fromScale(0.5, 1), UDim2.fromOffset(17, 3))
	Theme.Stroke(pointer, Color3.new(0, 0, 0), 1)
	return pointer
end

local function openTic()
	closeTic()

	local sg = Instance.new("ScreenGui")
	sg.Name = "ThermalCameraGui"
	sg.ResetOnSpawn = false
	sg.Parent = playerGui
	ticGui = sg

	-- Pouzdro přístroje
	local body = Instance.new("Frame")
	body.AnchorPoint = Vector2.new(0, 1)
	body.Position = UDim2.new(0, 14, 1, -14)
	body.Size = UDim2.fromScale(0.6, 0.4)
	body.BackgroundColor3 = Color3.fromRGB(20, 21, 23)
	body.Parent = sg
	Theme.Corner(body, 16)
	Theme.Stroke(body, Color3.fromRGB(214, 98, 22), 3)
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = 1.25
	ratio.Parent = body
	local limit = Instance.new("UISizeConstraint")
	limit.Parent = body
	-- Přístroj se zmenší, aby nezakryl přehled kroků nad ním
	local function fit()
		local steps = playerGui:FindFirstChild("ObjectiveGui")
		local panel = steps and steps:FindFirstChildOfClass("Frame")
		local height = 380
		if panel and panel.Visible then
			local bottom = sg.AbsolutePosition.Y + sg.AbsoluteSize.Y - 14
			height = math.clamp(bottom - 8 - (panel.AbsolutePosition.Y + panel.AbsoluteSize.Y), 150, 380)
		end
		limit.MinSize = Vector2.new(1.25, 1) * math.min(240, height)
		limit.MaxSize = Vector2.new(1.25, 1) * height
	end
	fit()

	local vp = Instance.new("ViewportFrame")
	vp.Name = "Displej"
	vp.Position = UDim2.fromOffset(12, 12)
	vp.Size = UDim2.new(1, -24, 1, -40)
	vp.BorderSizePixel = 0
	vp.BackgroundColor3 = Color3.fromRGB(9, 9, 10) -- obloha je pro termokameru studená
	vp.Ambient = Color3.fromRGB(196, 196, 196)
	vp.LightColor = Color3.fromRGB(70, 70, 70)
	vp.ClipsDescendants = true
	vp.Parent = body
	Theme.Corner(vp, 5)

	local world = Instance.new("WorldModel")
	world.Parent = vp
	local vpCam = Instance.new("Camera")
	vpCam.FieldOfView = FOV
	vpCam.Parent = vp
	vp.CurrentCamera = vpCam

	-- Řádkování a šum čipu
	for i = 1, 72 do
		local line = bar(vp, UDim2.fromScale(0.5, i / 73), UDim2.new(1, 0, 0, 1), Color3.new(0, 0, 0))
		line.BackgroundTransparency = 0.86
	end
	local dots: { Frame } = {}
	for _ = 1, NOISE_DOTS do
		local dot = bar(vp, UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(3, 3))
		dot.BackgroundTransparency = 0.82
		table.insert(dots, dot)
	end

	buildReticle(vp)
	local pointer = buildScale(vp)
	local spot = text(vp, 24, "-- °C")
	spot.Name = "Teplota"
	spot.AnchorPoint = Vector2.new(1, 1)
	spot.Position = UDim2.new(1, -10, 1, -6)
	spot.Size = UDim2.new(0.6, 0, 0, 26)
	spot.TextXAlignment = Enum.TextXAlignment.Right
	local what = text(vp, 14, "")
	what.Name = "Popis"
	what.AnchorPoint = Vector2.new(0, 1)
	what.Position = UDim2.new(0, 10, 1, -8)
	what.Size = UDim2.new(0.4, 0, 0, 18)
	what.TextXAlignment = Enum.TextXAlignment.Left

	local brand = text(body, 13, "TERMOKAMERA")
	brand.TextColor3 = Color3.fromRGB(170, 174, 180)
	brand.TextStrokeTransparency = 1
	brand.Position = UDim2.new(0, 14, 1, -25)
	brand.Size = UDim2.new(0.6, 0, 0, 20)
	brand.TextXAlignment = Enum.TextXAlignment.Left
	local led = bar(body, UDim2.new(1, -22, 1, -14), UDim2.fromOffset(8, 8), Color3.fromRGB(70, 220, 90))
	Theme.Corner(led, 4)

	local scene = ThermalScene.new(world)
	local accum = FRAME_SEC
	conn = RunService.RenderStepped:Connect(function(dt)
		accum += dt
		local cam = Workspace.CurrentCamera
		if accum < FRAME_SEC or not cam then
			return
		end
		local stepDt = accum
		accum = 0.0
		fit()

		local rc = RaycastParams.new()
		rc.FilterType = Enum.RaycastFilterType.Exclude
		local ignored: { Instance } = CollectionService:GetTagged("CompartmentZone")
		if player.Character then
			table.insert(ignored, player.Character)
		end
		rc.FilterDescendantsInstances = ignored

		local view = sensorFrame(cam, rc)
		local eye, look = view.Position, view.LookVector
		vpCam.CFrame = view
		vp.LightDirection = (view * CFrame.Angles(math.rad(-35), math.rad(25), 0)).LookVector
		scene:Step(stepDt, eye, player.Character)

		for _, dot in ipairs(dots) do
			dot.Position = UDim2.fromScale(math.random(), math.random())
		end

		-- Bodové měření ve středu displeje
		local hit = Workspace:Raycast(eye, look * MEASURE_RANGE, rc)
		if hit and hit.Instance:IsA("BasePart") then
			local name, temp = hiddenSource(eye, hit.Position, look)
			if not name then
				temp = ThermalScene.Measure(hit.Instance, hit.Position, eye)
			end
			what.Text = name or ""
			spot.Text = string.format("%.0f °C", temp)
			spot.TextColor3 = if temp >= ThermalScene.YELLOW then ThermalScene.Color(temp) else Color3.new(1, 1, 1)
			pointer.Position = UDim2.fromScale(0.5, 1 - math.clamp(temp / SCALE_TOP, 0, 1))
		else
			what.Text = ""
			spot.Text = "-- °C"
			spot.TextColor3 = Color3.new(1, 1, 1)
			pointer.Position = UDim2.fromScale(0.5, 1)
		end
	end)
end

function ThermalCameraController.Init()
	local function bindChar(char: Model)
		closeTic() -- termokamera z ruky předchozí postavy
		char.ChildAdded:Connect(function(child)
			if child:IsA("Tool") and child.Name == "Termokamera" then
				openTic()
			end
		end)
		char.ChildRemoved:Connect(function(child)
			if child:IsA("Tool") and child.Name == "Termokamera" then
				closeTic()
			end
		end)
	end

	if player.Character then
		bindChar(player.Character)
	end
	player.CharacterAdded:Connect(bindChar)
end

return ThermalCameraController
