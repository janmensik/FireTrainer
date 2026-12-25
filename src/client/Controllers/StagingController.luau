--!strict
-- Taktické umístění CAS z ptačího náhledu (bez jízdní fyziky) se živou vzdáleností a větrem

local Workspace = game:GetService("Workspace")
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

local function createGhost(): Model
	local m = Instance.new("Model")
	m.Name = "CasStagingGhost"
	local p = Instance.new("Part")
	p.Size = Vector3.new(7.0, 8.4, 21.1)
	p.PivotOffset = CFrame.new(0, 0, 1.5) -- kabina přesahuje před střed CAS
	p.Anchored = true
	p.CanCollide = false
	p.Transparency = 0.45
	p.Color = Color3.fromRGB(45, 200, 110)
	p.Material = Enum.Material.Neon
	p.Parent = m
	m.PrimaryPart = p
	m.Parent = Workspace
	return m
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
	if cam then
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.new(Vector3.new(0, 58, 22), Vector3.new(0, 0, -14))
	end

	hudGui = Instance.new("ScreenGui")
	hudGui.Name = "StagingHud"
	hudGui.Parent = player:WaitForChild("PlayerGui")

	local infoLabel = Instance.new("TextLabel")
	infoLabel.Size = UDim2.new(0, 480, 0, 56)
	infoLabel.Position = UDim2.new(0.5, -240, 1, -78)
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

	conn = RunService.RenderStepped:Connect(function()
		if not ghost or not ghost.PrimaryPart then
			return
		end
		local hitPos = mouse.Hit.Position
		local cf = CFrame.new(hitPos.X, 4.3, hitPos.Z) * CFrame.Angles(0, math.rad(yawDeg), 0)
		ghost:PivotTo(cf)

		local dist = (Vector3.new(hitPos.X, 0, hitPos.Z) - getFireOrigin()).Magnitude / Config.STUDS_PER_METER
		local safeColor = if dist >= Config.Tactics.CAS_MIN_SAFE_DISTANCE then Color3.fromRGB(45, 200, 110) else Color3.fromRGB(220, 60, 50)
		ghost.PrimaryPart.Color = safeColor
		infoLabel.Text = string.format(
			"Vzdálenost CAS od požáru: %.1f m (min. 10 m) | Q/E otočení | LMB potvrdit",
			dist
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
