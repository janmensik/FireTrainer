--!strict
-- Taktické umístění CAS z ptačího náhledu (bez jízdní fyziky) se živou vzdáleností a větrem

local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local StagingController = {}

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local active = false
local ghost: Model? = nil
local yawDeg = 0
local conn: RBXScriptConnection? = nil
local keyConn: RBXScriptConnection? = nil
local clickConn: RBXScriptConnection? = nil
local hudGui: ScreenGui? = nil

local function isIncident(): boolean
	local scene = Workspace:FindFirstChild("ActiveScenario")
	return scene ~= nil and scene:FindFirstChild("ScenarioIncident") ~= nil
end

local function getFireOrigin(): Vector3
	local activeScen = Workspace:FindFirstChild("ActiveScenario")
	if activeScen then
		local car = activeScen:FindFirstChild("ScenarioCar") :: Model?
		if car and car.PrimaryPart then
			return car.PrimaryPart.Position
		end
		local house = activeScen:FindFirstChild("ScenarioHouse")
		local front = house and house:FindFirstChild("FireFront")
		if front and front:IsA("BasePart") then
			return front.Position
		end
		local incident = activeScen:FindFirstChild("ScenarioIncident")
		if incident and incident:IsA("Model") and incident.PrimaryPart then
			local p = incident.PrimaryPart.Position
			return Vector3.new(p.X, 0, p.Z)
		end
		local g = activeScen:FindFirstChild("ScenarioGarage") :: Model?
		if g then
			local fl = g:FindFirstChild("GarageFloor") :: BasePart?
			if fl then
				return fl.Position
			end
		end
	end
	return Vector3.new(0, 0, -24)
end

local FRONT_COLOR = Color3.fromRGB(255, 214, 40)
local CHASSIS_OFFSET = CFrame.new(0, 1.6, -1.4) -- podvozek vůči středu vozu, viz CasBuilder.Build

local function ghostPart(class: string, size: Vector3, cf: CFrame, parent: Instance): BasePart
	local p = Instance.new(class) :: BasePart
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = FRONT_COLOR
	p.Parent = parent
	return p
end

local function addSign(parent: Instance, text: string, color: Color3, z: number)
	local anchor = ghostPart("Part", Vector3.new(0.2, 0.2, 0.2), CFrame.new(0, 1, z), parent)
	anchor.Name = "Popisek"
	anchor.Transparency = 1
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(124, 28)
	gui.AlwaysOnTop = true
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Theme.Colors.BgDark
	label.BackgroundTransparency = 0.1
	label.Font = Enum.Font.SourceSansBold
	label.TextSize = 17
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	Theme.Corner(label, 6)
end

-- Průhledná kopie skutečné CAS; když vůz na klientovi není, zůstane jen kvádr
local function createTruck(): Model
	local cas = Workspace:FindFirstChild("CAS")
	local chassis = cas and cas:IsA("Model") and cas.PrimaryPart
	if cas and chassis then
		local truck = cas:Clone() :: Model
		for _, d in ipairs(truck:GetDescendants()) do
			if d:IsA("BasePart") then
				if d ~= truck.PrimaryPart and (d.Transparency >= 1 or d.Name == "WheelChockSpot") then
					d:Destroy()
					continue
				end
				-- Náhled nesmí patřit mezi hrdla, majáky ani další označené díly
				for _, tag in ipairs(CollectionService:GetTags(d)) do
					CollectionService:RemoveTag(d, tag)
				end
				d.Transparency = math.max(d.Transparency, 0.2)
				d.Anchored = true
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
				d.CastShadow = false
			elseif d:IsA("ProximityPrompt") or d:IsA("Light") or d:IsA("Sound") or d:IsA("Constraint") then
				d:Destroy()
			end
		end
		truck:PivotTo(CHASSIS_OFFSET)
		return truck
	end
	local truck = Instance.new("Model")
	local box = ghostPart("Part", Vector3.new(7.0, 8.4, 21.1), CFrame.new(0, 4.3, -1.5), truck)
	box.Material = Enum.Material.SmoothPlastic
	box.Color = Color3.fromRGB(200, 200, 200)
	box.Transparency = 0.45
	truck.PrimaryPart = box
	return truck
end

-- Předek vozu míří k -Z: ukazuje ho žlutá šipka na zemi a popisky
local function createGhost(): Model
	local m = Instance.new("Model")
	m.Name = "CasStagingGhost"
	local center = ghostPart("Part", Vector3.new(0.2, 0.2, 0.2), CFrame.new(), m)
	center.Name = "Stred"
	center.Transparency = 1
	m.PrimaryPart = center

	local truck = createTruck()
	truck.Name = "Vuz"
	truck.Parent = m
	local outline = Instance.new("Highlight")
	outline.Name = "Obrys"
	outline.FillTransparency = 0.75
	outline.OutlineTransparency = 0
	outline.Adornee = truck
	outline.Parent = m

	ghostPart("Part", Vector3.new(2.2, 0.2, 3.4), CFrame.new(0, 0.35, -14.7), m).Name = "Sipka"
	for _, side in ipairs({ -1, 1 }) do
		-- Dva ležící klíny tvoří špičku šipky
		local wedge = ghostPart(
			"WedgePart",
			Vector3.new(0.2, 3.6, 3.0),
			CFrame.fromMatrix(Vector3.new(side * 1.5, 0.35, -18.2), Vector3.new(0, side, 0), Vector3.new(0, 0, -1), Vector3.new(-side, 0, 0)),
			m
		)
		wedge.Name = "Sipka"
	end
	addSign(m, "PŘEDEK", FRONT_COLOR, -22)
	addSign(m, "ZADEK (čerpadlo)", Color3.new(1, 1, 1), 12.5)
	m.Parent = Workspace
	return m
end

function StagingController.IsActive(): boolean
	return active
end

StagingController.GetFireOrigin = getFireOrigin

-- Nejmenší odstup CAS od místa zásahu (m)
function StagingController.MinDistance(): number
	return if isIncident() then Config.Incident.CAS_DISTANCE else Config.Tactics.CAS_MIN_SAFE_DISTANCE
end

function StagingController.ExitStagingMode()
	active = false
	if conn then
		conn:Disconnect()
		conn = nil
	end
	if keyConn then
		keyConn:Disconnect()
		keyConn = nil
	end
	if clickConn then
		clickConn:Disconnect()
		clickConn = nil
	end
	if ghost then
		mouse.TargetFilter = nil
		ghost:Destroy()
		ghost = nil
	end
	if hudGui then
		hudGui:Destroy()
		hudGui = nil
	end
	local cam = Workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Custom
	end
end

function StagingController.EnterStagingMode()
	if active then
		return
	end
	active = true
	ghost = createGhost()
	mouse.TargetFilter = ghost -- kurzor nesmí zasahovat samotnou siluetu CAS

	local cam = Workspace.CurrentCamera
	-- U úniku látky se ustavuje daleko od nehody, náhled se proto posouvá podél silnice (W/S)
	local far = isIncident()
	local viewZ = if far then getFireOrigin().Z + Config.Incident.CAS_DISTANCE * Config.STUDS_PER_METER else 0
	local limitZ = Config.Incident.STAGING_LIMIT_Z
	local function aimCamera()
		if cam and far then
			cam.CFrame = CFrame.new(Vector3.new(0, 95, viewZ + 40), Vector3.new(0, 0, viewZ - 12))
		elseif cam then
			cam.CFrame = CFrame.new(Vector3.new(0, 58, 22), Vector3.new(0, 0, -14))
		end
	end
	if cam then
		cam.CameraType = Enum.CameraType.Scriptable
		aimCamera()
	end
	local minDist = StagingController.MinDistance()

	hudGui = Instance.new("ScreenGui")
	hudGui.Name = "StagingHud"
	hudGui.Parent = player:WaitForChild("PlayerGui")

	local infoLabel = Instance.new("TextLabel")
	infoLabel.Size = UDim2.new(0, 640, 0, 56)
	infoLabel.Position = UDim2.new(0.5, -320, 1, -78)
	infoLabel.BackgroundColor3 = Theme.Colors.BgDark
	infoLabel.Font = Enum.Font.SourceSansBold
	infoLabel.TextSize = 15
	infoLabel.TextColor3 = Theme.Colors.TextMain
	infoLabel.Text = "Ustavení CAS: Kliknutím potvrďte | Q/E otočení | Esc zrušit"
	infoLabel.Parent = hudGui
	Theme.Corner(infoLabel, 8)
	Theme.Stroke(infoLabel, Theme.Colors.AccentAmber, 2)

	keyConn = UserInputService.InputBegan:Connect(function(input, gp)
		if gp then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q then
			yawDeg += 15
		elseif input.KeyCode == Enum.KeyCode.E then
			yawDeg -= 15
		elseif input.KeyCode == Enum.KeyCode.Escape then
			StagingController.ExitStagingMode()
		end
	end)

	conn = RunService.RenderStepped:Connect(function(dt)
		if not ghost or not ghost.PrimaryPart then
			return
		end
		if far then
			local move = (if UserInputService:IsKeyDown(Enum.KeyCode.S) then 1 else 0) - (if UserInputService:IsKeyDown(Enum.KeyCode.W) then 1 else 0)
			if move ~= 0 then
				viewZ = math.clamp(viewZ + move * 90 * dt, -limitZ, limitZ)
				aimCamera()
			end
		end
		local hitPos = mouse.Hit.Position
		local cf = CFrame.new(hitPos.X, 0, hitPos.Z) * CFrame.Angles(0, math.rad(yawDeg), 0)
		ghost:PivotTo(cf)

		local dist = (Vector3.new(hitPos.X, 0, hitPos.Z) - getFireOrigin()).Magnitude / Config.STUDS_PER_METER
		local safeColor = if dist >= minDist then Color3.fromRGB(45, 200, 110) else Color3.fromRGB(220, 60, 50)
		local outline = ghost:FindFirstChild("Obrys")
		if outline and outline:IsA("Highlight") then
			outline.FillColor = safeColor
			outline.OutlineColor = safeColor
		end
		infoLabel.Text = string.format(
			"Vzdálenost CAS od %s: %.1f m (min. %d m) | šipka = předek | Q/E otočení%s | LMB potvrdit",
			if far then "místa úniku" else "požáru",
			dist,
			minDist,
			if far then " | W/S posun" else ""
		)
	end)

	clickConn = mouse.Button1Down:Connect(function()
		if not active or not ghost or not ghost.PrimaryPart then
			return
		end
		local pos = ghost:GetPivot().Position
		local finalCf = CFrame.new(pos.X, 0, pos.Z) * CFrame.Angles(0, math.rad(yawDeg), 0)
		Remotes.Get("ConfirmCasStaging"):FireServer(finalCf)
		StagingController.ExitStagingMode()
	end)
end

function StagingController.Init()
	-- Připraveno k volání z RoleMenuControlleru
end

return StagingController
