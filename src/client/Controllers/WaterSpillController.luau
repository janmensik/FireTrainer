--!strict
-- Voda vytékající na zem z otevřeného hrdla bez hadice (CAS, rozdělovač, hydrant, volný konec hadice).
-- Server dává na WaterSocket průtok v atributu SpillLpm a osu ústí v SpillAxis; tady se kreslí proud a louže.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local WaterSpillController = {}

local GRAVITY = 45.0
local WATER = Color3.fromRGB(190, 222, 245)
local PUDDLE_MAX = 11.0 -- studs, průměr louže
local PUDDLE_GROW_SEC = 14.0
local PUDDLE_DRY_SEC = 25.0

type Spill = {
	Socket: BasePart,
	Holder: Part,
	Beam: Beam,
	Drops: ParticleEmitter,
	Splash: ParticleEmitter,
	Puddle: Part,
	Wet: number, -- 0 až 1, jak je louže velká
	Flow: number, -- průtok, pro který je proud nakreslený
	At: CFrame, -- poloha hrdla, pro kterou je proud nakreslený
}

local folder: Folder
local spills: { [BasePart]: Spill } = {}

local function hidden(name: string, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

local function emitter(parent: Instance, name: string): ParticleEmitter
	local pe = Instance.new("ParticleEmitter")
	pe.Name = name
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(WATER)
	pe.LightInfluence = 0.5
	pe.Transparency = NumberSequence.new(0.25, 0.9)
	pe.Acceleration = Vector3.new(0, -GRAVITY, 0)
	pe.EmissionDirection = Enum.NormalId.Front
	pe.Enabled = false
	pe.Parent = parent
	return pe
end

local function create(socket: BasePart): Spill
	local holder = hidden("Vytok", Vector3.one * 0.2)
	holder.Transparency = 1
	holder.CFrame = CFrame.new(socket.Position)
	local from, to = Instance.new("Attachment"), Instance.new("Attachment")
	from.Name, to.Name = "Usti", "Dopad"
	from.Parent, to.Parent = holder, holder
	local beam = Instance.new("Beam")
	beam.Name = "Proud"
	beam.Attachment0, beam.Attachment1 = from, to
	beam.FaceCamera = true
	beam.Segments = 16
	beam.Color = ColorSequence.new(WATER)
	beam.Transparency = NumberSequence.new(0.2, 0.5)
	beam.LightInfluence = 0.8
	beam.Parent = holder
	local drops = emitter(from, "Kapky")
	drops.Size = NumberSequence.new(0.25, 0.6)
	drops.SpreadAngle = Vector2.new(5, 5)
	local splash = emitter(to, "Tristeni")
	splash.Size = NumberSequence.new(0.3, 1.1)
	splash.SpreadAngle = Vector2.new(55, 55)
	splash.Speed = NumberRange.new(4, 8)
	splash.Lifetime = NumberRange.new(0.2, 0.35)
	splash.EmissionDirection = Enum.NormalId.Top
	local puddle = hidden("Louze", Vector3.new(0.05, 0.1, 0.1))
	puddle.Shape = Enum.PartType.Cylinder
	puddle.Material = Enum.Material.SmoothPlastic
	puddle.Color = Color3.fromRGB(70, 92, 108)
	puddle.Transparency = 1
	puddle.Reflectance = 0.15
	puddle.Parent = folder
	holder.Parent = folder
	return { Socket = socket, Holder = holder, Beam = beam, Drops = drops, Splash = splash, Puddle = puddle, Wet = 0, Flow = -1, At = socket.CFrame }
end

-- Oblouk proudu: vodorovný výstřik z ústí a pád na zem
local function aim(s: Spill, flow: number)
	s.Flow = flow
	s.At = s.Socket.CFrame
	local on = flow > 0
	s.Beam.Enabled, s.Drops.Enabled, s.Splash.Enabled = on, on, on
	if not on then
		return
	end
	local axis = s.Socket:GetAttribute("SpillAxis")
	-- U neseného konce hadice je SpillFrom posun od postavy k ruce
	local from = s.Socket:GetAttribute("SpillFrom")
	local start = if typeof(from) == "Vector3" then s.Socket.CFrame:PointToWorldSpace(from) else s.Socket.Position
	local speed = 6 + flow / 55
	-- Volný konec hadice ležící na zemi osu nemá, voda z něj jen vyvěrá
	local v = if typeof(axis) == "Vector3" then s.Socket.CFrame:VectorToWorldSpace(axis).Unit * speed else Vector3.new(0, 5, 0)
	if typeof(axis) == "Vector3" then
		start += v.Unit * 0.35
	end
	local rc = RaycastParams.new()
	rc.FilterType = Enum.RaycastFilterType.Exclude
	local ignored: { Instance } = { folder }
	for _, name in ipairs({ "CAS", "ClientTraffic" }) do
		local inst = Workspace:FindFirstChild(name)
		if inst then
			table.insert(ignored, inst)
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(ignored, p.Character)
		end
	end
	rc.FilterDescendantsInstances = ignored
	local down = Workspace:Raycast(start + v.Unit * math.min(speed * 0.2, 3), Vector3.new(0, -30, 0), rc)
	local groundY = if down then math.min(down.Position.Y, start.Y - 0.05) else 0
	local t = (v.Y + math.sqrt(v.Y * v.Y + 2 * GRAVITY * (start.Y - groundY))) / GRAVITY
	local land = Vector3.new(start.X + v.X * t, groundY + 0.04, start.Z + v.Z * t)
	local vEnd = v - Vector3.new(0, GRAVITY * t, 0)

	-- Křivka Beamu vychází z osy X obou úchytů; parabola odpovídá délkám v·t/3
	local a, b = s.Beam.Attachment0 :: Attachment, s.Beam.Attachment1 :: Attachment
	local up = if math.abs(v.Unit.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
	a.WorldCFrame = CFrame.lookAt(start, start + v, up) * CFrame.Angles(0, math.rad(90), 0)
	b.WorldCFrame = CFrame.lookAt(land, land + vEnd, Vector3.xAxis) * CFrame.Angles(0, math.rad(90), 0)
	s.Beam.CurveSize0 = v.Magnitude * t / 3
	s.Beam.CurveSize1 = vEnd.Magnitude * t / 3
	local width = math.clamp(flow / 1100, 0.18, 0.55)
	s.Beam.Width0, s.Beam.Width1 = width, width * 1.7

	-- Kapky letí podél osy X úchytu, stejnou drahou jako proud
	s.Drops.EmissionDirection = Enum.NormalId.Right
	s.Drops.Speed = NumberRange.new(v.Magnitude * 0.9, v.Magnitude * 1.05)
	s.Drops.Lifetime = NumberRange.new(math.max(t * 0.9, 0.1), math.max(t, 0.12))
	s.Drops.Rate = math.clamp(flow / 3, 40, 200)
	s.Splash.Rate = math.clamp(flow / 5, 25, 120)
	s.Splash.EmissionDirection = Enum.NormalId.Left -- proti směru dopadu, tedy vzhůru
	s.Puddle:SetAttribute("Stred", land)
end

function WaterSpillController.Init()
	folder = Instance.new("Folder")
	folder.Name = "ClientWaterSpills"
	folder.Parent = Workspace

	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.1 then
			return
		end
		local step = accum
		accum = 0.0
		local sources = CollectionService:GetTagged("WaterSocket")
		for _, p in ipairs(Players:GetPlayers()) do
			local root = p.Character and p.Character.PrimaryPart
			if root then
				table.insert(sources, root)
			end
		end
		for _, socket in ipairs(sources) do
			local flow = socket:GetAttribute("SpillLpm")
			if socket:IsA("BasePart") and typeof(flow) == "number" and flow > 0 and not spills[socket] then
				spills[socket] = create(socket)
			end
		end
		for socket, s in pairs(spills) do
			local alive = socket:IsDescendantOf(Workspace)
			local value = socket:GetAttribute("SpillLpm")
			local flow = if alive and typeof(value) == "number" then value else 0
			local moved = flow > 0 and ((socket.Position - s.At.Position).Magnitude > 0.2 or socket.CFrame.LookVector:Dot(s.At.LookVector) < 0.995)
			if moved or math.abs(flow - s.Flow) > 15 or (flow > 0) ~= (s.Flow > 0) then
				aim(s, flow)
			end
			s.Wet = math.clamp(s.Wet + (if flow > 0 then step / PUDDLE_GROW_SEC else -step / PUDDLE_DRY_SEC), 0, 1)
			local center = s.Puddle:GetAttribute("Stred")
			if typeof(center) == "Vector3" and s.Wet > 0 then
				local dia = 1 + (PUDDLE_MAX - 1) * math.sqrt(s.Wet)
				s.Puddle.Size = Vector3.new(0.05, dia, dia)
				s.Puddle.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
				s.Puddle.Transparency = 0.9 - 0.3 * math.min(1, s.Wet * 4)
			end
			if flow <= 0 and (s.Wet <= 0 or not alive) then
				s.Holder:Destroy()
				s.Puddle:Destroy()
				spills[socket] = nil
			end
		end
	end)
end

return WaterSpillController
