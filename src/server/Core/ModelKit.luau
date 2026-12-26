--!strict
-- Stavebnice detailních modelů z běžných Partů (bez externích assetů).
-- Stejné funkce umí stavět ukotvené modely (vozidla) i díly přivařené k postavě (výstroj).

local ModelKit = {}
ModelKit.__index = ModelKit

export type Opts = {
	Trans: number?,
	Refl: number?,
	Collide: boolean?, -- výchozí false: detaily nebrání v pohybu
	Query: boolean?, -- výchozí false: detaily nezastavují vodu ani termokameru
	Shadow: boolean?,
}

export type Kit = typeof(setmetatable({} :: {
	Parent: Instance,
	Base: CFrame,
	WeldTo: BasePart?,
}, ModelKit))

local FLIP = CFrame.Angles(0, 0, math.rad(90)) -- válec (osa X) postavený na výšku

function ModelKit.new(parent: Instance, base: CFrame?, weldTo: BasePart?): Kit
	return setmetatable({ Parent = parent, Base = base or CFrame.new(), WeldTo = weldTo }, ModelKit)
end

local function finish(
	self: Kit,
	p: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	opts: Opts?
)
	local o: Opts = opts or {}
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Transparency = o.Trans or 0
	p.Reflectance = o.Refl or 0
	p.CanCollide = o.Collide == true
	p.CanQuery = o.Query == true or o.Collide == true
	p.CanTouch = false
	p.CastShadow = o.Shadow ~= false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local limb = self.WeldTo
	if limb then
		p.Anchored = false
		p.Massless = true
		p.CFrame = limb.CFrame * offset
		local w = Instance.new("Weld")
		w.Part0 = limb
		w.Part1 = p
		w.C0 = offset
		w.Parent = p
	else
		p.Anchored = true
		p.CFrame = self.Base * offset
	end
	p.Parent = self.Parent
end

function ModelKit.block(self: Kit, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, opts: Opts?): Part
	local p = Instance.new("Part")
	finish(self, p, name, size, offset, color, material, opts)
	return p
end

-- Válec s osou X
function ModelKit.cyl(self: Kit, name: string, length: number, dia: number, offset: CFrame, color: Color3, material: Enum.Material?, opts: Opts?): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	finish(self, p, name, Vector3.new(length, dia, dia), offset, color, material, opts)
	return p
end

-- Svislý válec
function ModelKit.post(self: Kit, name: string, height: number, dia: number, offset: CFrame, color: Color3, material: Enum.Material?, opts: Opts?): Part
	return self:cyl(name, height, dia, offset * FLIP, color, material, opts)
end

-- Klín: šikmá plocha stoupá od -Z k +Z
function ModelKit.wedge(self: Kit, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, opts: Opts?): WedgePart
	local p = Instance.new("WedgePart")
	finish(self, p, name, size, offset, color, material, opts)
	return p
end

-- Elipsoid
function ModelKit.ell(self: Kit, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, opts: Opts?): Part
	local p = Instance.new("Part")
	finish(self, p, name, size, offset, color, material, opts)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

-- Trubka mezi dvěma body
function ModelKit.tube(self: Kit, name: string, a: Vector3, b: Vector3, dia: number, color: Color3, material: Enum.Material?, opts: Opts?): Part
	local cf = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0)
	return self:cyl(name, (b - a).Magnitude, dia, cf, color, material, opts)
end

-- Ohnutá hadice z několika úseků s koulemi v ohybech
function ModelKit.hose(self: Kit, name: string, points: { Vector3 }, dia: number, color: Color3, material: Enum.Material?)
	for i = 1, #points - 1 do
		self:tube(name, points[i], points[i + 1], dia, color, material)
		if i > 1 then
			self:ell(name, Vector3.one * dia, CFrame.new(points[i]), color, material)
		end
	end
end

-- Svislý hranol s oválným půdorysem (trup kabátu, pásy kolem trupu)
function ModelKit.oval(self: Kit, name: string, w: number, h: number, d: number, offset: CFrame, color: Color3, material: Enum.Material?, opts: Opts?)
	self:block(name, Vector3.new(math.max(w - d, 0.05), h, d), offset, color, material, opts)
	for _, s in ipairs({ -1, 1 }) do
		self:post(name, h, d, offset * CFrame.new(s * (w - d) / 2, 0, 0), color, material, opts)
	end
end

local function triangle(self: Kit, name: string, a: Vector2, b: Vector2, c: Vector2, thick: number, offset: CFrame, color: Color3, material: Enum.Material?, opts: Opts?)
	-- Nejdelší strana je b–c
	local ab, bc, ca = (a - b).Magnitude, (b - c).Magnitude, (c - a).Magnitude
	if ab >= bc and ab >= ca then
		a, b, c = c, a, b
	elseif ca >= bc and ca >= ab then
		a, b, c = b, c, a
	end
	local e = (c - b)
	if e.Magnitude < 1e-4 then
		return
	end
	local dir = e.Unit
	local foot = b + dir * (a - b):Dot(dir)
	local up = a - foot
	if up.Magnitude < 0.004 then
		return
	end
	for _, v in ipairs({ b, c }) do
		local run = foot - v
		if run.Magnitude > 0.004 then
			local upV = Vector3.new(up.X, up.Y, 0).Unit
			local backV = Vector3.new(run.X, run.Y, 0).Unit
			local mid = (a + v) / 2
			local w = Instance.new("WedgePart")
			finish(self, w, name, Vector3.new(thick, up.Magnitude, run.Magnitude),
				offset * CFrame.fromMatrix(Vector3.new(mid.X, mid.Y, 0), upV:Cross(backV), upV, backV),
				color, material, opts)
		end
	end
end

-- Deska tvaru konvexního mnohoúhelníku (body v rovině XY offsetu, tloušťka podél Z)
function ModelKit.poly(self: Kit, name: string, pts: { Vector2 }, thick: number, offset: CFrame, color: Color3, material: Enum.Material?, opts: Opts?)
	for i = 2, #pts - 1 do
		triangle(self, name, pts[1], pts[i], pts[i + 1], thick, offset, color, material, opts)
	end
end

-- Rovina bočního profilu: X desky = osa Z vozidla, Y = výška, tloušťka = šířka vozidla
function ModelKit.sidePlane(x: number): CFrame
	return CFrame.fromMatrix(Vector3.new(x, 0, 0), Vector3.zAxis, Vector3.yAxis, -Vector3.xAxis)
end

export type Arch = { Z: number, Y: number, R: number }

local function lerpLine(line: { Vector2 }, z: number): number
	for i = 1, #line - 1 do
		local a, b = line[i], line[i + 1]
		if z <= b.X then
			return a.Y + (b.Y - a.Y) * math.clamp((z - a.X) / (b.X - a.X), 0, 1)
		end
	end
	return line[#line].Y
end

-- Bočnice vozidla: horní hrana podle křivky, dole rovná s vyříznutými blatníky
function ModelKit.sidePanel(self: Kit, name: string, top: { Vector2 }, bottomY: number, arches: { Arch }, x: number, thick: number, color: Color3, material: Enum.Material?, opts: Opts?)
	local z0, z1 = top[1].X, top[#top].X
	local cuts = {}
	for _, p in ipairs(top) do
		table.insert(cuts, p.X)
	end
	for _, a in ipairs(arches) do
		for i = 0, 8 do
			table.insert(cuts, a.Z - a.R * math.cos(math.pi * i / 8))
		end
	end
	table.sort(cuts)
	local plane = ModelKit.sidePlane(x)
	for i = 1, #cuts - 1 do
		local a, b = math.clamp(cuts[i], z0, z1), math.clamp(cuts[i + 1], z0, z1)
		if b - a > 0.01 then
			local ba, bb = bottomY, bottomY
			for _, ar in ipairs(arches) do
				if math.abs((a + b) / 2 - ar.Z) < ar.R then
					ba = math.max(bottomY, ar.Y + math.sqrt(math.max(0, ar.R ^ 2 - (a - ar.Z) ^ 2)))
					bb = math.max(bottomY, ar.Y + math.sqrt(math.max(0, ar.R ^ 2 - (b - ar.Z) ^ 2)))
				end
			end
			local ta, tb = lerpLine(top, a), lerpLine(top, b)
			local lo, hi = math.max(ba, bb), math.min(ta, tb)
			if hi - lo > 0.05 then
				self:block(name, Vector3.new(thick, hi - lo, b - a), CFrame.new(x, (hi + lo) / 2, (a + b) / 2), color, material, opts)
				if math.abs(ta - tb) > 0.004 then
					self:poly(name, if ta > tb then { Vector2.new(a, hi), Vector2.new(b, hi), Vector2.new(a, ta) } else { Vector2.new(a, hi), Vector2.new(b, hi), Vector2.new(b, tb) }, thick, plane, color, material, opts)
				end
				if math.abs(ba - bb) > 0.004 then
					self:poly(name, if ba < bb then { Vector2.new(a, lo), Vector2.new(b, lo), Vector2.new(a, ba) } else { Vector2.new(a, lo), Vector2.new(b, lo), Vector2.new(b, bb) }, thick, plane, color, material, opts)
				end
			else
				self:poly(name, { Vector2.new(a, ba), Vector2.new(b, bb), Vector2.new(b, tb), Vector2.new(a, ta) }, thick, plane, color, material, opts)
			end
		end
	end
end

-- Lem blatníku z krátkých dílů po oblouku
function ModelKit.archTrim(self: Kit, name: string, a: Arch, x: number, width: number, band: number, color: Color3)
	local n = 9
	for i = 0, n - 1 do
		local t = math.pi * (i + 0.5) / n
		local r = a.R + band / 2 - 0.03
		self:block(name, Vector3.new(width, band, 2 * (a.R + band) * math.sin(math.pi / n / 2) + 0.03),
			CFrame.new(x, a.Y + r * math.sin(t), a.Z - r * math.cos(t)) * CFrame.Angles(t - math.pi / 2, 0, 0), color, nil, { Shadow = false })
	end
end

-- Hranol se zaoblenými rohy v půdorysu (nárazníky, střechy, rampy)
function ModelKit.plan(self: Kit, name: string, w: number, h: number, d: number, r: number, offset: CFrame, color: Color3, material: Enum.Material?, opts: Opts?)
	self:block(name, Vector3.new(w - 2 * r, h, d), offset, color, material, opts)
	self:block(name, Vector3.new(w, h, d - 2 * r), offset, color, material, opts)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			self:post(name, h, 2 * r, offset * CFrame.new(sx * (w / 2 - r), 0, sz * (d / 2 - r)), color, material, opts)
		end
	end
end

-- Text na stěně dílu
function ModelKit.label(part: BasePart, face: Enum.NormalId, text: string, color: Color3, font: Enum.Font?, lit: boolean?)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Napis"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 90
	gui.LightInfluence = if lit then 0 else 1
	gui.MaxDistance = 160
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = font or Enum.Font.ArialBold
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	l.Parent = gui
	gui.Parent = part
end

return ModelKit
