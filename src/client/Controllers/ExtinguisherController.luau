--!strict
-- Ovládání práškového a CO2 hasicího přístroje: držením levého tlačítka stříká tam, kam míří střed kamery.
-- Oblak hasiva kreslí každý klient všem hasičům podle atributů Spraying a SprayDir.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local NozzleController = require(script.Parent:WaitForChild("NozzleController"))

local ExtinguisherController = {}

local player = Players.LocalPlayer
local SEND_SEC = 0.1

type Look = { Title: string, Info: string, Color: Color3, Size: number, Rate: number, Life: number, Drag: number, Rise: number }

local LOOKS: { [string]: Look } = {
	HasiciPrasek = {
		Title = "PRÁŠKOVÝ PŘÍSTROJ ABC, 6 kg",
		Info = "Dosah asi 5 m. Sráží plamen u pevných látek, kapalin i plynů, ale nechladí: žhnoucí ohnisko dohaste vodou.",
		Color = Color3.fromRGB(238, 234, 214),
		Size = 3.6,
		Rate = 130,
		Life = 1.5,
		Drag = 1.6,
		Rise = -1.0,
	},
	HasiciCO2 = {
		Title = "PŘÍSTROJ CO2, 5 kg",
		Info = "Dosah asi 3 m. Na hořící kapaliny, elektrická zařízení a motor. Na pevné látky slabý, v uzavřeném prostoru jen s maskou.",
		Color = Color3.fromRGB(235, 244, 252),
		Size = 2.6,
		Rate = 110,
		Life = 0.8,
		Drag = 2.2,
		Rise = -3.0,
	},
}

local active: Tool? = nil
local pressed = false
local gui: ScreenGui? = nil
local sendAccum = 0.0

local function label(parent: Instance, y: number, h: number, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromOffset(12, y)
	l.Size = UDim2.new(1, -24, 0, h)
	l.Font = Enum.Font.SourceSansBold
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextWrapped = true
	l.Parent = parent
	return l
end

local function release()
	if pressed then
		pressed = false
		Remotes.Get("UseExtinguisher"):FireServer(nil)
	end
end

local function hide()
	if active then
		active = nil
		release()
		NozzleController.FaceAim(nil, 0)
	end
	if gui then
		gui:Destroy()
		gui = nil
	end
end

local function show(tool: Tool)
	hide()
	active = tool
	local look = LOOKS[tool.Name]
	local sg = Instance.new("ScreenGui")
	sg.Name = "ExtinguisherHud"
	sg.ResetOnSpawn = false
	gui = sg

	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.Size = UDim2.fromOffset(265, 150)
	frame.Position = UDim2.new(1, -280, 1, -165)
	frame.BackgroundColor3 = Theme.Colors.BgDark
	frame.BackgroundTransparency = 0.1
	frame.Parent = sg
	Theme.Corner(frame, 10)
	Theme.Stroke(frame, Theme.Colors.AccentRed, 2)
	label(frame, 8, 18, 15, Theme.Colors.TextMain).Text = look.Title

	local back = Instance.new("Frame")
	back.Position = UDim2.fromOffset(12, 32)
	back.Size = UDim2.new(1, -24, 0, 18)
	back.BackgroundColor3 = Theme.Colors.BgButton
	back.BorderSizePixel = 0
	back.Parent = frame
	Theme.Corner(back, 5)
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.Parent = back
	Theme.Corner(fill, 5)
	local state = label(back, 0, 18, 13, Theme.Colors.TextMain)
	state.Name = "Napln"
	state.ZIndex = 2

	label(frame, 54, 18, 14, Theme.Colors.AccentAmber).Text = "Držte levé tlačítko, miřte na spodek plamenů"
	local info = label(frame, 74, 70, 14, Theme.Colors.TextMuted)
	info.Font = Enum.Font.SourceSans
	info.TextYAlignment = Enum.TextYAlignment.Top
	info.Text = look.Info

	local function refresh()
		local charge = (tool:GetAttribute("Charge") or 0) :: number
		fill.Size = UDim2.fromScale(math.clamp(charge / 100, 0, 1), 1)
		fill.BackgroundColor3 = if charge > 30 then Theme.Colors.AccentGreen else Theme.Colors.AccentRed
		state.Text = if charge > 0 then string.format("Náplň %d %%", math.ceil(charge)) else "Prázdný, v CAS ho vyměníte za plný"
	end
	refresh()
	tool:GetAttributeChangedSignal("Charge"):Connect(refresh)
	sg.Parent = player:WaitForChild("PlayerGui")
end

local function emitter(handle: BasePart, look: Look): (Attachment?, ParticleEmitter?)
	local tip = handle:FindFirstChild("Usti")
	if not tip or not tip:IsA("Attachment") then
		return nil, nil
	end
	local pe = tip:FindFirstChild("Hasivo") :: ParticleEmitter?
	if not pe then
		local new = Instance.new("ParticleEmitter")
		new.Name = "Hasivo"
		new.Texture = "rbxasset://textures/particles/smoke_main.dds"
		new.Color = ColorSequence.new(look.Color)
		new.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(0.6, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		new.LightInfluence = 0.7
		new.EmissionDirection = Enum.NormalId.Front
		new.SpreadAngle = Vector2.new(7, 7)
		new.Rotation = NumberRange.new(0, 360)
		new.RotSpeed = NumberRange.new(-40, 40)
		new.Rate = look.Rate
		new.Drag = look.Drag
		new.Acceleration = Vector3.new(0, look.Rise, 0)
		new.Enabled = false
		new.Parent = tip
		pe = new
	end
	return tip, pe
end

-- Volná vzdálenost před hubicí, ať oblak neprojde zdí
local function freeDistance(origin: Vector3, dir: Vector3, reach: number, holder: Instance): number
	local ignored: { Instance } = { holder }
	for _, tag in ipairs({ "FireNode", "CompartmentZone", "LpgValve", "LadderTruss" }) do
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			table.insert(ignored, inst)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	local res = Workspace:Raycast(origin, dir * reach, params)
	return if res then math.max(1, res.Distance) else reach
end

local function drawAgent(char: Model, tool: Instance, dir: Vector3?)
	local look = LOOKS[tool.Name]
	local handle = tool:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return
	end
	local tip, pe = emitter(handle, look)
	if not tip or not pe then
		return
	end
	if tool:GetAttribute("Spraying") ~= true or not dir then
		pe.Enabled = false
		return
	end
	local origin = tip.WorldPosition
	tip.WorldCFrame = CFrame.lookAt(origin, origin + dir, if math.abs(dir.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis)
	local reach = Config.Extinguisher.Agents[tool.Name].Distance
	local dist = freeDistance(origin, dir, reach, char)
	-- Brzděná částice uletí za svůj život právě dosah přístroje, před překážkou skončí dřív
	local k = look.Drag * math.log(2)
	local speed = reach * k / (1 - math.exp(-k * look.Life))
	local life = -math.log(1 - math.min(dist / reach, 1) * (1 - math.exp(-k * look.Life))) / k
	pe.Speed = NumberRange.new(speed * 0.9, speed)
	pe.Lifetime = NumberRange.new(math.max(0.08, life * 0.85), math.max(0.1, life))
	pe.Size = NumberSequence.new(0.2, math.max(0.8, look.Size * dist / reach))
	pe.Enabled = true
end

local function render(dt: number)
	local tool = active
	local own: Vector3? = nil
	if tool then
		local handle = tool:FindFirstChild("Handle")
		if pressed and handle and handle:IsA("BasePart") and ((tool:GetAttribute("Charge") or 0) :: number) > 0 then
			own = NozzleController.AimDirection(handle.Position)
		end
		NozzleController.FaceAim(own, dt)
		sendAccum += dt
		if own and sendAccum >= SEND_SEC then
			sendAccum = 0
			Remotes.Get("UseExtinguisher"):FireServer(own)
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local char = p.Character
		if char then
			for id in pairs(LOOKS) do
				local bottle = char:FindFirstChild(id)
				if bottle then
					drawAgent(char, bottle, if p == player then own else bottle:GetAttribute("SprayDir") :: Vector3?)
				end
			end
		end
	end
end

function ExtinguisherController.Init()
	local function bindChar(char: Model)
		local function onTool(child: Instance)
			if child:IsA("Tool") and LOOKS[child.Name] then
				show(child)
				child.Activated:Connect(function()
					pressed = true
				end)
				child.Deactivated:Connect(release)
			end
		end
		char.ChildAdded:Connect(onTool)
		char.ChildRemoved:Connect(function(child)
			if child == active then
				hide()
			end
		end)
	end
	if player.Character then
		bindChar(player.Character)
	end
	player.CharacterAdded:Connect(bindChar)
	RunService.RenderStepped:Connect(render)
end

return ExtinguisherController
