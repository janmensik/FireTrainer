--!strict
-- Ruční termokamera (TIC) s reálným FLIR náhledem ve ViewportFrame a bodovým teploměrem (°C)

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local ThermalCameraController = {}

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local ticGui: ScreenGui? = nil
local conn: RBXScriptConnection? = nil
local viewport: ViewportFrame? = nil
local worldModel: WorldModel? = nil
local spotLabel: TextLabel? = nil

local function tempToColor(tempC: number): Color3
	if tempC < 45 then
		return Color3.fromRGB(30, 45, 145) -- studená modrá
	elseif tempC < 120 then
		return Color3.fromRGB(220, 200, 35) -- teplá žlutá
	elseif tempC < 300 then
		return Color3.fromRGB(245, 95, 20) -- horká oranžová/červená
	else
		return Color3.fromRGB(255, 255, 240) -- bílá žhnoucí jádro
	end
end

local HIDDEN: { [string]: string } = { LpgMultivalve = "nádrž", EvBatteryFire = "baterie" }

local function hiddenSource(origin: Vector3, surface: Vector3, dir: Vector3): { Name: string, Temp: number }?
	local parts = {}
	for _, part in ipairs(CollectionService:GetTagged("ThermalTarget")) do
		if HIDDEN[part.Name] then
			table.insert(parts, part)
		end
	end
	if #parts == 0 then
		return nil
	end
	local rc = RaycastParams.new()
	rc.FilterType = Enum.RaycastFilterType.Include
	rc.FilterDescendantsInstances = parts
	local res = Workspace:Raycast(origin, dir * ((surface - origin).Magnitude + 3), rc)
	if not res then
		return nil
	end
	local temp = res.Instance:GetAttribute("Heat") or res.Instance:GetAttribute("SurfaceTemp")
	return { Name = HIDDEN[res.Instance.Name], Temp = (temp or 22) :: number }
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
	viewport = nil
	worldModel = nil
	spotLabel = nil
end

local function openTic()
	closeTic()

	local sg = Instance.new("ScreenGui")
	sg.Name = "ThermalCameraGui"
	sg.ResetOnSpawn = false
	sg.Parent = playerGui
	ticGui = sg

	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(0, 310, 0, 240)
	frame.Position = UDim2.new(0, 16, 1, -256)
	frame.BackgroundColor3 = Color3.fromRGB(12, 14, 24)
	frame.Parent = sg
	Theme.Corner(frame, 10)
	Theme.Stroke(frame, Theme.Colors.AccentAmber, 2)

	local header = Instance.new("TextLabel")
	header.Size = UDim2.new(1, 0, 0, 24)
	header.BackgroundColor3 = Theme.Colors.BgPanel
	header.Font = Enum.Font.SourceSansBold
	header.TextSize = 13
	header.TextColor3 = Theme.Colors.AccentAmber
	header.Text = "TERMOKAMERA (TIC) – ŽIVÝ OBRAZ"
	header.Parent = frame

	local vp = Instance.new("ViewportFrame")
	vp.Size = UDim2.new(1, -12, 1, -34)
	vp.Position = UDim2.new(0, 6, 0, 28)
	vp.BackgroundColor3 = Color3.fromRGB(16, 20, 55)
	vp.Ambient = Color3.fromRGB(220, 220, 255)
	vp.LightColor = Color3.fromRGB(255, 255, 255)
	vp.Parent = frame
	viewport = vp

	local wm = Instance.new("WorldModel")
	wm.Parent = vp
	worldModel = wm

	local vpCam = Instance.new("Camera")
	vpCam.Parent = vp
	vp.CurrentCamera = vpCam

	-- Středový zaměřovací kříž + bodový teploměr
	local cross = Instance.new("TextLabel")
	cross.Size = UDim2.new(0, 140, 0, 36)
	cross.Position = UDim2.new(0.5, -70, 0.5, -18)
	cross.BackgroundTransparency = 1
	cross.Font = Enum.Font.SourceSansBold
	cross.TextSize = 16
	cross.TextColor3 = Color3.new(1, 1, 1)
	cross.TextStrokeTransparency = 0.2
	cross.Text = "+\n-- °C"
	cross.Parent = vp
	spotLabel = cross

	local syncAccum = 0.0
	conn = RunService.RenderStepped:Connect(function(dt)
		local cam = Workspace.CurrentCamera
		if not cam or not vpCam or not wm or not spotLabel then
			return
		end
		vpCam.CFrame = cam.CFrame

		-- Bodové měření teploty pod středem kamery
		local rc = RaycastParams.new()
		rc.FilterType = Enum.RaycastFilterType.Exclude
		local ignored: { Instance } = CollectionService:GetTagged("CompartmentZone")
		if player.Character then
			table.insert(ignored, player.Character)
		end
		rc.FilterDescendantsInstances = ignored
		local hit = Workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 60, rc)
		if hit and hit.Instance then
			local t = hit.Instance:GetAttribute("Heat") or hit.Instance:GetAttribute("SurfaceTemp")
			-- Nádrž LPG a trakční baterie jsou těsně za plechem, měří se jejich plášť
			local hidden = hiddenSource(cam.CFrame.Position, hit.Position, cam.CFrame.LookVector)
			if hidden then
				spotLabel.Text = string.format("+\n%s %.0f °C", hidden.Name, hidden.Temp)
			elseif typeof(t) == "number" then
				spotLabel.Text = string.format("+\n%.0f °C", t)
			else
				spotLabel.Text = "+\n22 °C"
			end
		else
			spotLabel.Text = "+\n-- °C"
		end

		-- Obnovení termálních objektů ve ViewportFrame (5 Hz)
		syncAccum += dt
		if syncAccum < 0.2 then
			return
		end
		syncAccum = 0.0

		wm:ClearAllChildren()
		for _, target in ipairs(CollectionService:GetTagged("ThermalTarget")) do
			if target:IsA("BasePart") then
				local temp = (target:GetAttribute("Heat") or target:GetAttribute("SurfaceTemp") or 22) :: number
				local clone = Instance.new("Part")
				clone.Size = target.Size
				clone.CFrame = target.CFrame
				clone.Material = if temp > 150 then Enum.Material.Neon else Enum.Material.SmoothPlastic
				clone.Color = tempToColor(temp)
				clone.Anchored = true
				clone.Parent = wm
			end
		end
	end)
end

function ThermalCameraController.Init()
	local function bindChar(char: Model)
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
