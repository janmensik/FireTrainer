--!strict
-- Klientem vykreslované hadice: leží na zemi, volná délka se vlní a na každém konci
-- 20m hadice je vidět spojka. Server posílá jen trasu, díly se používají opakovaně.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Ground = require(Shared:WaitForChild("Ground"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local HoseVisualController = {}

local ALU = Color3.fromRGB(196, 200, 206)
local RUBBER = Color3.fromRGB(22, 22, 24)
local STEP = 1.5 -- studs mezi body vykreslené hadice
local WAVE = 9.0 -- délka vlny volně ležící hadice

type Visual = {
	Model: Model,
	Pool: { Part },
	Used: number,
	Signature: string,
	HeldAdapter: { Part }, -- přechod B-C na neseném konci
	Tail: Part?, -- úsek od země k ruce/proudnici, posouvá se každý snímek
	TailElbow: Part?, -- krátký rovný úsek napojený souose do zadní spojky proudnice
	TailKnee: Part?, -- koleno mezi Tail a TailElbow
	TailFrom: Vector3?,
	Hose: Types.HoseRecord,
	Diameter: number,
}

local visuals: { [string]: Visual } = {}
local visualFolder: Folder

local function takePart(v: Visual, shape: Enum.PartType, color: Color3, material: Enum.Material): Part
	v.Used += 1
	local p = v.Pool[v.Used]
	if not p then
		p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = v.Model
		v.Pool[v.Used] = p
	end
	p.Shape = shape
	p.Color = color
	p.Material = material
	p.Transparency = 0
	return p
end

local function cylinderBetween(p: Part, a: Vector3, b: Vector3, dia: number)
	local len = (b - a).Magnitude
	p.Size = Vector3.new(math.max(len, 0.05), dia, dia)
	if len > 0.01 then
		p.CFrame = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0)
	end
end

-- Spojka Storz; joint = dvě spojené hadice, tedy dvojitá s černým těsněním uprostřed
local function coupling(v: Visual, pos: Vector3, dir: Vector3, dia: number, joint: boolean)
	local half = if joint then 0.42 else 0.24
	cylinderBetween(takePart(v, Enum.PartType.Cylinder, ALU, Enum.Material.Metal), pos - dir * half, pos + dir * half, dia * 1.35)
	cylinderBetween(takePart(v, Enum.PartType.Cylinder, ALU, Enum.Material.Metal), pos - dir * 0.13, pos + dir * 0.13, dia * 1.75)
	if joint then
		cylinderBetween(takePart(v, Enum.PartType.Cylinder, RUBBER, Enum.Material.Rubber), pos - dir * 0.03, pos + dir * 0.03, dia * 1.8)
	end
end

-- Přechod B-C: širší spojka B, kužel a menší spojka C ve směru dir
local ADAPTER_RINGS = { { 0, 0.22, 0.62 }, { 0.22, 0.4, 0.46 }, { 0.4, 0.62, 0.44 } }

local function placeAdapter(parts: { Part }, pos: Vector3, dir: Vector3)
	for i, r in ipairs(ADAPTER_RINGS) do
		cylinderBetween(parts[i], pos + dir * r[1], pos + dir * r[2], r[3])
	end
end

local function adapterParts(v: Visual): { Part }
	local parts = {}
	for i in ipairs(ADAPTER_RINGS) do
		parts[i] = takePart(v, Enum.PartType.Cylinder, if i == 2 then ALU else ALU:Lerp(RUBBER, 0.25), Enum.Material.Metal)
	end
	return parts
end

-- Směr, kterým výtlak / hrdlo míří ven z vozu nebo rozdělovače
local function socketOutDir(socketId: string?): Vector3?
	if not socketId or socketId == "" then
		return nil
	end
	for _, part in ipairs(CollectionService:GetTagged("WaterSocket")) do
		if part:IsA("BasePart") and part:GetAttribute("SocketId") == socketId then
			local axis = (part:GetAttribute("SpillAxis") :: Vector3?) or -Vector3.xAxis
			return part.CFrame:VectorToWorldSpace(axis).Unit
		end
	end
	return nil
end

-- Hasič, který drží konec hadice nebo proudnici na něm (poloha + směr dozadu z proudnice)
local function holderPose(hose: Types.HoseRecord): (Vector3?, Vector3?)
	if hose.CarrierUserId then
		local carrier = Players:GetPlayerByUserId(hose.CarrierUserId)
		local root = carrier and carrier.Character and carrier.Character.PrimaryPart
		return if root then root.Position - Vector3.new(0, 0.9, 0) + root.CFrame.RightVector * 1.2 else nil, nil
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local nozzle = p.Character and p.Character:FindFirstChild("Proudnice")
		if nozzle and nozzle:GetAttribute("AttachedSocketId") == hose.EndSocketId then
			local handle = nozzle:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") then
				return (handle.CFrame * CFrame.new(0, 0, 0.98)).Position, -handle.CFrame.LookVector
			end
		end
	end
	return nil, nil
end

-- Bod ve vzdálenosti s po lomené čáře
local function walkPath(pts: { Vector3 }, s: number): (Vector3, Vector3)
	for i = 1, #pts - 1 do
		local seg = pts[i + 1] - pts[i]
		local len = seg.Magnitude
		if len > 1e-3 and (s <= len or i == #pts - 1) then
			return pts[i] + seg.Unit * math.min(s, len), seg.Unit
		end
		s -= len
	end
	return pts[#pts], Vector3.zAxis
end

local function draw(v: Visual)
	local hose = v.Hose
	v.Used = 0
	local params = Ground.Params()
	local flat: { Vector3 } = {}
	for _, p in ipairs(hose.ControlPoints) do
		-- Výška se drží jen v patře domu, jinde hadici na zem položí Ground.Snap
		local q = Vector3.new(p.X, if p.Y > Ground.UPSTAIRS then p.Y else 0, p.Z)
		if #flat == 0 or (q - flat[#flat]).Magnitude > 0.05 then
			table.insert(flat, q)
		end
	end
	local length = 0.0
	for i = 2, #flat do
		length += (flat[i] - flat[i - 1]).Magnitude
	end

	local dia = v.Diameter
	local color = if hose.Burst
		then Color3.fromRGB(220, 50, 50)
		elseif hose.HoseType == "B" then Color3.fromRGB(235, 236, 240)
		else Color3.fromRGB(245, 210, 55)
	local first = hose.ControlPoints[1]
	local last = hose.ControlPoints[#hose.ControlPoints]
	local heldPos = holderPose(hose)
	local held = heldPos ~= nil
	v.TailFrom = nil

	-- Volná délka položené hadice: vlny kolem trasy (natažená hadice je rovná)
	local slack = if hose.EndSocketId and length > 4 then math.clamp(hose.MaxLength / length, 1, 1.2) else 1
	local amp = WAVE / math.pi * math.sqrt(slack - 1)
	local function at(s: number): (Vector3, Vector3)
		local p, dir = walkPath(flat, s)
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local taper = math.clamp(math.min(s, length - s) / 5, 0, 1)
		local q = p + side * (amp * taper * math.sin(2 * math.pi * s / WAVE))
		return Ground.Snap(q, params) + Vector3.new(0, dia / 2, 0), dir
	end

	local line: { Vector3 } = { first }
	local rise = first.Y - Ground.Snap(first, params).Y
	local startOut = socketOutDir(hose.StartSocketId)
	local from = math.clamp(rise * 0.7, 0.4, 2)
	if rise > 0.6 and startOut then
		-- Od výtlaku hadice vychází rovně kolmo na bok vozu a teprve potom klesá k zemi
		table.insert(line, first + startOut * 0.65)
		table.insert(line, first + startOut * 1.35 - Vector3.new(0, rise * 0.35, 0))
	elseif rise > 1 and length > from then
		local _, dir = walkPath(flat, 0)
		table.insert(line, first + dir * 0.45 - Vector3.new(0, 0.05, 0))
	end
	local n = math.max(1, math.floor((length - from) / STEP))
	if length > from then
		for i = 0, n do
			table.insert(line, (at(from + (length - from) * i / n)))
		end
	end
	if hose.EndSocketId and not held then
		-- Konec v hrdle rozdělovače nebo nádrže sedí přesně na spojce
		if last.Y - Ground.Snap(last, params).Y > 0.4 then
			line[#line] = last
		end
	end

	for i = 1, #line - 1 do
		cylinderBetween(takePart(v, Enum.PartType.Cylinder, color, Enum.Material.Fabric), line[i], line[i + 1], dia)
		if i > 1 then
			local ball = takePart(v, Enum.PartType.Ball, color, Enum.Material.Fabric)
			ball.Size = Vector3.one * dia
			ball.CFrame = CFrame.new(line[i])
		end
	end
	if #line > 1 then
		coupling(v, line[1], startOut or (line[2] - line[1]).Unit, dia, false)
		local tip = line[#line] - line[#line - 1]
		if not held and tip.Magnitude > 0.01 then
			coupling(v, line[#line], tip.Unit, dia, false)
			if hose.Adapter then
				placeAdapter(adapterParts(v), line[#line] + tip.Unit * 0.2, tip.Unit)
			end
		end
	end
	for _, joint in ipairs(hose.Joints) do
		if length > 1 then
			local s = math.min(joint, length)
			local p0, p1 = (at(math.max(s - 0.4, 0))), (at(math.min(s + 0.4, length)))
			if (p1 - p0).Magnitude > 0.05 then
				coupling(v, (p0 + p1) / 2, (p1 - p0).Unit, dia, true)
			end
		end
	end
	if held then
		v.TailFrom = line[#line]
		v.Tail = takePart(v, Enum.PartType.Cylinder, color, Enum.Material.Fabric)
		v.TailKnee = takePart(v, Enum.PartType.Ball, color, Enum.Material.Fabric)
		v.TailElbow = takePart(v, Enum.PartType.Cylinder, color, Enum.Material.Fabric)
		v.HeldAdapter = if hose.Adapter then adapterParts(v) else {}
	else
		v.HeldAdapter = {}
		v.Tail = nil
		v.TailKnee = nil
		v.TailElbow = nil
	end

	local spray = v.Model:FindFirstChild("Trhlina")
	if hose.Burst and not spray then
		local anchor = Instance.new("Part")
		anchor.Name = "Trhlina"
		anchor.Size = Vector3.one * 0.2
		anchor.Position = line[math.ceil(#line / 2)]
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.Transparency = 1
		local pe = Instance.new("ParticleEmitter")
		pe.Rate = 95
		pe.Speed = NumberRange.new(12, 18)
		pe.SpreadAngle = Vector2.new(35, 35)
		pe.Lifetime = NumberRange.new(0.4, 0.8)
		pe.Parent = anchor
		anchor.Parent = v.Model
	end
	for i = v.Used + 1, #v.Pool do
		v.Pool[i].Transparency = 1
	end
end

local function sync(list: { Types.HoseRecord })
	local alive: { [string]: boolean } = {}
	for _, hose in ipairs(list) do
		alive[hose.Id] = true
		local v = visuals[hose.Id]
		if not v then
			local model = Instance.new("Model")
			model.Name = hose.Id
			model.Parent = visualFolder
			v = { Model = model, Pool = {}, Used = 0, Signature = "", HeldAdapter = {}, Tail = nil, TailElbow = nil, TailKnee = nil, TailFrom = nil, Hose = hose, Diameter = 0 }
			visuals[hose.Id] = v
		end
		v.Hose = hose
		v.Diameter = (if hose.HoseType == "B" then 0.36 else 0.25) * (if hose.Pressure > 1 then 1.25 else 1)
		local pts = hose.ControlPoints
		local signature = string.format(
			"%d|%s|%s|%d|%.2f|%s|%s|%s|%s",
			#pts, tostring(pts[2]), tostring(pts[#pts]), hose.Sections, v.Diameter,
			tostring(hose.Burst), tostring(hose.EndSocketId), tostring(holderPose(hose) ~= nil), tostring(hose.Adapter)
		)
		if signature ~= v.Signature then
			v.Signature = signature
			draw(v)
		end
	end
	for id, v in pairs(visuals) do
		if not alive[id] then
			v.Model:Destroy()
			visuals[id] = nil
		end
	end
end

function HoseVisualController.Init()
	visualFolder = Instance.new("Folder")
	visualFolder.Name = "ClientHoseVisuals"
	visualFolder.Parent = Workspace

	Remotes.Get("HoseSync").OnClientEvent:Connect(function(hoseList)
		if typeof(hoseList) == "table" then
			sync(hoseList)
		end
	end)

	RunService.RenderStepped:Connect(function()
		for _, v in pairs(visuals) do
			local held, backDir = holderPose(v.Hose)
			if v.Tail and v.TailFrom and held then
				if backDir and v.TailElbow and v.TailKnee then
					local knee = held + backDir * 0.85 - Vector3.new(0, 0.25, 0)
					cylinderBetween(v.Tail, v.TailFrom, knee, v.Diameter)
					v.TailKnee.Size = Vector3.one * v.Diameter
					v.TailKnee.CFrame = CFrame.new(knee)
					v.TailKnee.Transparency = 0
					cylinderBetween(v.TailElbow, knee, held, v.Diameter)
					v.TailElbow.Transparency = 0
				else
					cylinderBetween(v.Tail, v.TailFrom, held, v.Diameter)
					if v.TailKnee then v.TailKnee.Transparency = 1 end
					if v.TailElbow then v.TailElbow.Transparency = 1 end
				end
				local along = held - v.TailFrom
				if #v.HeldAdapter > 0 and along.Magnitude > 0.05 then
					placeAdapter(v.HeldAdapter, held - along.Unit * 0.62, backDir and -backDir or along.Unit)
				end
			elseif (held ~= nil) ~= (v.Tail ~= nil) then
				-- Proudnici někdo zvedl nebo schoval, aniž by se trasa změnila
				draw(v)
			end
		end
	end)
end

return HoseVisualController
