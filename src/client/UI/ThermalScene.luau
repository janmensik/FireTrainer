--!strict
-- Obraz termokamery: kopie okolních dílů obarvené podle teploty, ne podle skutečné barvy.
-- Kouř v něm chybí (termokamera přes něj vidí), sklo je naopak neprůhledné.

local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local FireLook = require(Shared:WaitForChild("FireLook"))
local Zones = require(Shared:WaitForChild("Zones"))

local ThermalScene = {}
ThermalScene.__index = ThermalScene

local RANGE = 110.0 -- studs
local MAX_PARTS = 1200
local MIN_ANGLE = 0.018 -- menší díly (velikost / vzdálenost) by na displeji nebyly vidět
local ADD_PER_STEP = 160
local RESCAN_SEC = 1.5
local COLOR_SEC = 0.25
local FLAME_BLOBS = 7
local STEAM_BLOBS = 4

ThermalScene.YELLOW = 150.0 -- °C, od kdy displej barví
ThermalScene.ORANGE = 320.0
ThermalScene.RED = 430.0

-- Stupně šedi: bílá je horká. Nejvíc odstínů připadá na běžné teploty, aby vynikli lidé
local GRAY = { { -5, 0.05 }, { 10, 0.16 }, { 20, 0.3 }, { 28, 0.5 }, { 36, 0.74 }, { 60, 0.84 }, { 150, 0.97 } }
local YELLOW = Color3.fromRGB(255, 226, 70)
local ORANGE = Color3.fromRGB(255, 142, 28)
local RED = Color3.fromRGB(226, 30, 22)

function ThermalScene.Color(temp: number): Color3
	if temp >= ThermalScene.RED then
		return RED
	elseif temp >= ThermalScene.ORANGE then
		return ORANGE:Lerp(RED, (temp - ThermalScene.ORANGE) / (ThermalScene.RED - ThermalScene.ORANGE))
	elseif temp >= ThermalScene.YELLOW then
		return YELLOW:Lerp(ORANGE, (temp - ThermalScene.YELLOW) / (ThermalScene.ORANGE - ThermalScene.YELLOW))
	end
	local v = GRAY[1][2]
	for i = 1, #GRAY - 1 do
		local a, b = GRAY[i], GRAY[i + 1]
		if temp >= a[1] then
			v = a[2] + (b[2] - a[2]) * math.clamp((temp - a[1]) / (b[1] - a[1]), 0, 1)
		end
	end
	return Color3.new(v, v, v)
end

-- Zdánlivá teplota nezahřátého povrchu venku
local COLD: { [Enum.Material]: number } = {
	[Enum.Material.Grass] = 11,
	[Enum.Material.Asphalt] = 17,
	[Enum.Material.Concrete] = 15,
	[Enum.Material.Brick] = 18,
	[Enum.Material.Metal] = 12,
	[Enum.Material.Glass] = 8,
	[Enum.Material.WoodPlanks] = 19,
	[Enum.Material.Wood] = 19,
	[Enum.Material.Fabric] = 20,
	[Enum.Material.Neon] = 30,
}

-- Lidé: kůže a oděv. Oheň poblíž je na obraze zahřeje jen trochu, nikdy ne do barev od 150 °C
local BODY, SUIT = 35, 27
local PERSON_MAX: { [number]: number } = { [BODY] = 45, [SUIT] = 60 }

type Source = { Part: BasePart, Temp: number, Factor: number }
type Found = { Part: BasePart, Score: number }
type Entry = { Clone: BasePart, Cold: number, Temp: number }

local function num(inst: Instance, name: string): number?
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else nil
end

-- Teplota dílu bez vlivu požáru: lidé jsou teplejší než okolí, zásahový oblek teplo tlumí
local function coldTemp(part: BasePart): number
	if part:FindFirstAncestor("Victim") then
		return BODY
	end
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") then
			if string.sub(part.Name, 1, 3) == "IDP" then
				return 17
			end
			return if part.Name == "Head" or string.find(part.Name, "Hand") then BODY else SUIT
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	-- Drobný rozdíl podle polohy, aby se sousední díly neslily v jednu plochu
	local p = part.Position
	return (COLD[part.Material] or 15) + 2.5 * math.noise(p.X * 0.37 + 0.1, p.Y * 0.53 + 0.2, p.Z * 0.37 + 0.3)
end

local function closest(part: BasePart, pos: Vector3): Vector3
	local p, h = part.CFrame:PointToObjectSpace(pos), part.Size / 2
	local near = Vector3.new(math.clamp(p.X, -h.X, h.X), math.clamp(p.Y, -h.Y, h.Y), math.clamp(p.Z, -h.Z, h.Z))
	return part.CFrame * near
end

local function heatSources(): { Source }
	local list: { Source } = {}
	for _, tag in ipairs({ "FireNode", "LpgValve", "ThermalHeatSource" }) do
		for _, part in ipairs(CollectionService:GetTagged(tag)) do
			local temp = num(part, "Heat") or num(part, "SurfaceTemp") or 22
			if part:IsA("BasePart") and temp > 40 then
				table.insert(list, { Part = part, Temp = temp, Factor = num(part, "HeatFactor") or 0.36 })
			end
		end
	end
	return list
end

-- at je měřený bod; bez něj se počítá průměrná teplota celého dílu
local function apparentTemp(part: BasePart, cold: number, sources: { Source }, eye: Vector3, at: Vector3?): number
	local known = num(part, "Heat") or num(part, "SurfaceTemp")
	if known then
		return known
	end
	local temp = cold
	-- Velká stěna se od ohniska ohřeje jen místně, celá proto nezezloutne
	local share = if at then 1 else math.min(1, 7 / math.max(part.Size.X, part.Size.Y, part.Size.Z))
	for _, s in ipairs(sources) do
		local target = at or closest(part, s.Part.Position)
		local d = (closest(s.Part, target) - target).Magnitude
		if d < 16 then
			temp = math.max(temp, cold + (s.Temp - 22) * s.Factor * share / (1 + (d / 2.4) ^ 2))
		end
	end
	-- Horká vrstva pod stropem ohřívá horní část místnosti, zvenku je to na zdi sotva znát
	for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
		if zone:IsA("BasePart") then
			local p = at or part.Position
			if Zones.Contains(zone, p, 1.5) then
				local height = math.clamp((p.Y - zone.Position.Y) / zone.Size.Y + 0.5, 0, 1)
				local seen = if Zones.Contains(zone, p) or Zones.Contains(zone, eye) then 0.4 else 0.05
				temp = math.max(temp, cold + ((num(zone, "CeilingGasTemp") or 22) - 22) * seen * height * height)
			end
		end
	end
	return math.min(temp, PERSON_MAX[cold] or math.huge)
end

function ThermalScene.Measure(part: BasePart, at: Vector3, eye: Vector3): number
	return apparentTemp(part, coldTemp(part), heatSources(), eye, at)
end

local function paint(part: BasePart, temp: number)
	part.Color = ThermalScene.Color(temp)
	part.Material = if temp >= ThermalScene.YELLOW then Enum.Material.Neon else Enum.Material.SmoothPlastic
end

local function cloneFor(src: BasePart): BasePart?
	if not src.Archivable then
		return nil
	end
	local c = src:Clone()
	for _, tag in ipairs(c:GetTags()) do
		c:RemoveTag(tag) -- kopie se nesmí plést do seznamů ohnisek a spojek
	end
	for _, child in ipairs(c:GetChildren()) do
		if child:IsA("SpecialMesh") then
			child.TextureId = ""
			child.VertexColor = Vector3.one
		elseif not child:IsA("DataModelMesh") then
			child:Destroy()
		end
	end
	if c:IsA("MeshPart") then
		c.TextureID = ""
	elseif c:IsA("PartOperation") then
		c.UsePartColor = true
	end
	c.Anchored = true
	c.CastShadow = false
	c.Transparency = 0
	c.Reflectance = 0
	return c
end

local function blob(parent: Instance): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	p.Parent = parent
	return p
end

export type Scene = typeof(setmetatable({} :: {
	Root: Instance,
	Entries: { [BasePart]: Entry },
	Queue: { BasePart },
	Blobs: { BasePart },
	UsedBlobs: number,
	RescanIn: number,
	ColorIn: number,
}, ThermalScene))

function ThermalScene.new(root: Instance): Scene
	return setmetatable({ Root = root, Entries = {}, Queue = {}, Blobs = {}, UsedBlobs = 0, RescanIn = 0, ColorIn = 0 }, ThermalScene)
end

-- Vybere díly, které jsou z místa termokamery vidět dost velké
local function rescan(self: Scene, eye: Vector3, ignore: Instance?)
	local found: { Found } = {}
	for _, top in ipairs(Workspace:GetChildren()) do
		if top == ignore or top:IsA("Terrain") or top:IsA("Camera") then
			continue
		end
		local list = top:GetDescendants()
		table.insert(list, top)
		for _, inst in ipairs(list) do
			if not inst:IsA("BasePart") or inst.Transparency >= 0.9 then
				continue
			end
			if inst:HasTag("FireNode") or inst:HasTag("CompartmentZone") then
				continue
			end
			local size = inst.Size.Magnitude
			local dist = math.max((closest(inst, eye) - eye).Magnitude, 0.5)
			if dist < RANGE and size / dist > MIN_ANGLE then
				table.insert(found, { Part = inst, Score = size / dist })
			end
		end
	end
	if #found > MAX_PARTS then
		table.sort(found, function(a: Found, b: Found)
			return a.Score > b.Score
		end)
	end
	local keep: { [BasePart]: boolean } = {}
	table.clear(self.Queue)
	for i = 1, math.min(#found, MAX_PARTS) do
		local part = found[i].Part
		keep[part] = true
		if not self.Entries[part] then
			table.insert(self.Queue, part)
		end
	end
	for part, entry in pairs(self.Entries) do
		if not keep[part] then
			entry.Clone:Destroy()
			self.Entries[part] = nil
		end
	end
end

local function put(self: Scene, cf: CFrame, size: Vector3, temp: number, transparency: number)
	self.UsedBlobs += 1
	local p = self.Blobs[self.UsedBlobs]
	if not p then
		p = blob(self.Root)
		self.Blobs[self.UsedBlobs] = p
	end
	p.Size = size
	p.CFrame = cf
	p.Color = ThermalScene.Color(temp)
	p.Transparency = transparency
end

-- Plameny, pára a horká vrstva pod stropem nejsou díly, skládají se z průsvitných elipsoidů
local function drawGases(self: Scene, eye: Vector3, now: number)
	self.UsedBlobs = 0
	for n, node in ipairs(CollectionService:GetTagged("FireNode")) do
		local heat = num(node, "Heat") or 22
		if not node:IsA("BasePart") or heat < 45 then
			continue
		end
		local size = node.Size
		put(self, node.CFrame, size * 0.9, heat, 0.25)
		local wet = FireLook.WaterStrength(node)
		if node:GetAttribute("Active") == true then
			local height = FireLook.FlameSize(node) * 0.55 * (1 - 0.5 * wet)
			for i = 1, FLAME_BLOBS do
				local phase = (now * 1.1 + i / FLAME_BLOBS + n * 0.13) % 1
				local sway = Vector3.new(math.noise(now * 1.7, i, n) * size.X, 0, math.noise(now * 1.7, i + 20, n) * size.Z)
				local w = (1 - 0.75 * phase) * 0.75
				put(self, CFrame.new(node.Position + sway + Vector3.new(0, phase * height, 0)),
					Vector3.new(size.X * w, height * 0.45, size.Z * w), heat * (1 - 0.65 * phase), 0.3 + 0.6 * phase)
			end
		end
		if wet > 0 and heat > 90 then
			for i = 1, STEAM_BLOBS do
				local phase = (now * 0.55 + i / STEAM_BLOBS) % 1
				local w = 2 + 5 * phase
				put(self, CFrame.new(node.Position + Vector3.new(math.noise(now * 0.6, i, n) * 4, 1 + phase * 7, math.noise(now * 0.6, i + 9, n) * 4)),
					Vector3.new(w, w * 0.8, w), 95 - 60 * phase, 0.5 + 0.45 * phase)
			end
		end
	end
	for n, node in ipairs(CollectionService:GetTagged("ThermalHeatSource")) do
		local steamTemp = num(node, "SteamTemp") or 0
		if not node:IsA("BasePart") or steamTemp < 40 then
			continue
		end
		for i = 1, 3 do
			local phase = (now * 0.55 + i / 3 + n * 0.17) % 1
			local w = 1.6 + 3.2 * phase
			put(self, CFrame.new(node.Position + Vector3.new(math.noise(now * 0.6, i, n) * 1.4, 0.8 + phase * 5.0, math.noise(now * 0.6, i + 9, n) * 1.4)),
				Vector3.new(w, w * 0.75, w), steamTemp * (1 - 0.55 * phase), 0.55 + 0.4 * phase)
		end
	end
	for _, zone in ipairs(CollectionService:GetTagged("CompartmentZone")) do
		local gas = num(zone, "CeilingGasTemp") or 22
		if zone:IsA("BasePart") and gas > 60 and Zones.Contains(zone, eye) then
			for i = 1, 3 do
				local y = zone.Size.Y * (0.18 + 0.1 * i) + 0.12 * math.sin(now * 0.9 + i)
				put(self, zone.CFrame * CFrame.new(0, y, 0), Vector3.new(zone.Size.X * 1.3, 0.5, zone.Size.Z * 1.3), gas * (0.3 + 0.2 * i), 0.8)
			end
		end
	end
	for i = self.UsedBlobs + 1, #self.Blobs do
		self.Blobs[i].Transparency = 1
	end
end

function ThermalScene.Step(self: Scene, dt: number, eye: Vector3, ignore: Instance?)
	self.RescanIn -= dt
	self.ColorIn -= dt
	if self.RescanIn <= 0 then
		self.RescanIn = RESCAN_SEC
		rescan(self, eye, ignore)
	end
	local recolor = self.ColorIn <= 0
	if recolor then
		self.ColorIn = COLOR_SEC
	end
	local sources = if recolor or #self.Queue > 0 then heatSources() else {}
	for part, entry in pairs(self.Entries) do
		if not part.Parent then
			entry.Clone:Destroy()
			self.Entries[part] = nil
			continue
		end
		if entry.Clone.CFrame ~= part.CFrame then
			entry.Clone.CFrame = part.CFrame
		end
		if recolor then
			local temp = apparentTemp(part, entry.Cold, sources, eye)
			if math.abs(temp - entry.Temp) > 0.5 then
				entry.Temp = temp
				paint(entry.Clone, temp)
			end
		end
	end
	for _ = 1, math.min(ADD_PER_STEP, #self.Queue) do
		local part = table.remove(self.Queue) :: BasePart
		local clone = if part.Parent and not self.Entries[part] then cloneFor(part) else nil
		if clone then
			local cold = coldTemp(part)
			local temp = apparentTemp(part, cold, sources, eye)
			paint(clone, temp)
			clone.Parent = self.Root
			self.Entries[part] = { Clone = clone, Cold = cold, Temp = temp }
		end
	end
	drawGases(self, eye, os.clock())
end

return ThermalScene
