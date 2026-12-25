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

-- Bod, na který míří střed kamery; proud jde z proudnice přesně do něj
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
	local res = Workspace:Raycast(cam.CFrame.Position, look * 80, rc)
	local point = if res then res.Position else cam.CFrame.Position + look * 80
	local dir = point - origin
	-- Bod za hasičem nebo těsně u něj: použijeme přímo směr kamery
	if dir.Magnitude < 1 or dir:Dot(look) <= 0 then
		return look
	end
	return dir.Unit
end

-- Proud vody z ústí proudnice, zkrácený podle překážky zjištěné serverem
local function drawWater(tool: Instance, handle: BasePart, aimDir: Vector3?, hitDist: number?)
	local isOpen = tool:GetAttribute("NozzleOpen") == true
	local pat = (tool:GetAttribute("Pattern") or Config.NozzlePatterns.COMPACT) :: string
	local flow = (tool:GetAttribute("EffectiveFlow") or 0) :: number
	local tip = handle:FindFirstChild("WaterTip") :: Attachment?
	if not tip then
		tip = Instance.new("Attachment")
		tip.Name = "WaterTip"
		tip.Parent = handle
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
	if aimDir then
		tip.WorldCFrame = CFrame.lookAt(handle.Position + aimDir * 1.1, handle.Position + aimDir * 2.1)
	end
	if not isOpen or flow <= 0 then
		pe.Enabled = false
		return
	end
	pe.Enabled = true
	pe.Rate = math.clamp(flow, 30, 220)
	local dist = hitDist or Config.Fire.COOLING[pat :: any].Distance
	local speed = math.clamp(dist * 2.2, 8, 42)
	pe.Speed = NumberRange.new(speed * 0.85, speed * 1.1)
	pe.Lifetime = NumberRange.new(math.clamp(dist / speed, 0.15, 0.9))
	if pat == Config.NozzlePatterns.COMPACT then
		pe.SpreadAngle = Vector2.new(2, 2)
		pe.Size = NumberSequence.new(0.18, 0.45)
	elseif pat == Config.NozzlePatterns.FOG then
		pe.SpreadAngle = Vector2.new(25, 25)
		pe.Size = NumberSequence.new(0.3, 1.4)
	else
		pe.SpreadAngle = Vector2.new(60, 60)
		pe.Size = NumberSequence.new(0.6, 2.8)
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
	frame.Size = UDim2.new(0, 265, 0, 210)
	frame.Position = UDim2.new(1, -280, 1, -225)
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
			if attached ~= "" then attached else "NEZAPOJENO (jdi k hadici C)",
			press,
			flow,
			recoil
		)
		valveBtn.Text = if isOpen then "ZAVŘÍT VENTIL (LMB)" else "OTEVŘÍT VENTIL (LMB)"
		valveBtn.BackgroundColor3 = if isOpen then Theme.Colors.AccentGreen else Theme.Colors.AccentRed
		flowBtn.Text = string.format("Průtok (Q): %d l/m", flowSet)
		patBtn.Text = "Tvar (R): " .. patternCzech(pat)

		-- Vizuální proud vody z ústí proudnice (zkrácený podle okluze ze serveru)
		local handle = tool:FindFirstChild("Handle") :: BasePart?
		if handle then
			drawWater(tool, handle, getAimDirection(handle.Position), lastHitDistByUser[player.UserId])
		end

		-- Odesílání směru míření ze středu kamery (15 Hz)
		aimAccum += dt
		if isOpen and flow > 0 and aimAccum >= 0.066 then
			aimAccum = 0.0
			if handle then
				-- Dostřik se měří od ruky, aby nezávisel na tom, jak je model proudnice uchopený
				local origin = (handle.CFrame * (tool :: Tool).Grip).Position
				local dir = getAimDirection(origin)
				if not dir then
					return
				end
				Remotes.Get("AimNozzle"):FireServer(origin, dir)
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
			if nozzle and handle and handle:IsA("BasePart") then
				drawWater(nozzle, handle, lastAimByUser[other.UserId] or handle.CFrame.LookVector, lastHitDistByUser[other.UserId])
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
			if input.KeyCode == Enum.KeyCode.Q then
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
