--!strict
-- Klientem vykreslované hadice (Beam segmenty kopírující terén bez fyzických glitchů)

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local HoseVisualController = {}

local visualFolder: Folder

local function groundSnap(pos: Vector3): Vector3
	local rc = RaycastParams.new()
	rc.FilterType = Enum.RaycastFilterType.Include
	local active = Workspace:FindFirstChild("ActiveScenario")
	if active then
		rc.FilterDescendantsInstances = { active }
	end
	local res = Workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -10, 0), rc)
	if res then
		return res.Position + Vector3.new(0, 0.14, 0)
	end
	return Vector3.new(pos.X, 0.18, pos.Z)
end

local function renderAllHoses(hoseList: { Types.HoseRecord })
	visualFolder:ClearAllChildren()

	for _, hose in ipairs(hoseList) do
		local pts = table.clone(hose.ControlPoints)
		if hose.CarrierUserId then
			local carrier = Players:GetPlayerByUserId(hose.CarrierUserId)
			if carrier and carrier.Character and carrier.Character.PrimaryPart then
				table.insert(pts, carrier.Character.PrimaryPart.Position - Vector3.new(0, 1.5, 0))
			end
		end
		if #pts < 2 then
			continue
		end

		local model = Instance.new("Model")
		model.Name = hose.Id
		model.Parent = visualFolder

		local diameter = if hose.HoseType == "B" then 0.34 else 0.22
		if hose.Pressure > 1.0 then
			diameter = diameter * 1.28 -- natlakovaná hadice je kulatější/širší
		end
		local col = if hose.Burst
			then Color3.fromRGB(220, 50, 50)
			elseif hose.HoseType == "B" then Color3.fromRGB(235, 236, 240)
			else Color3.fromRGB(245, 210, 55)

		local snapped: { Vector3 } = {}
		for _, rawPos in ipairs(pts) do
			table.insert(snapped, groundSnap(rawPos))
		end

		local function makeJoint(pos: Vector3, diam: number, color: Color3, mat: Enum.Material)
			local j = Instance.new("Part")
			j.Shape = Enum.PartType.Ball
			j.Size = Vector3.new(diam, diam, diam)
			j.Position = pos
			j.Color = color
			j.Material = mat
			j.Anchored = true
			j.CanCollide = false
			j.CastShadow = false
			j.Parent = model
		end

		for i = 1, #snapped - 1 do
			local p0 = snapped[i]
			local p1 = snapped[i + 1]
			local diff = p1 - p0
			local len = diff.Magnitude
			if len < 0.05 then
				continue
			end

			local seg = Instance.new("Part")
			seg.Name = "HoseSeg_" .. i
			seg.Shape = Enum.PartType.Cylinder
			seg.Size = Vector3.new(len, diameter, diameter)
			seg.CFrame = CFrame.lookAt((p0 + p1) * 0.5, p1) * CFrame.Angles(0, math.rad(90), 0)
			seg.Color = col
			seg.Material = Enum.Material.Fabric
			seg.Anchored = true
			seg.CanCollide = false
			seg.Parent = model

			makeJoint(p0, diameter * 0.98, col, Enum.Material.Fabric)

			-- Hliníkové spojky Storz na obou koncích hadice
			if i == 1 or i == #snapped - 1 then
				local endPos = if i == 1 then p0 + diff.Unit * math.min(0.25, len * 0.4) else p1 - diff.Unit * math.min(0.25, len * 0.4)
				local coupling = Instance.new("Part")
				coupling.Name = "StorzCoupling"
				coupling.Shape = Enum.PartType.Cylinder
				coupling.Size = Vector3.new(0.32, diameter * 1.32, diameter * 1.32)
				coupling.CFrame = CFrame.lookAt(endPos, p1) * CFrame.Angles(0, math.rad(90), 0)
				coupling.Color = Color3.fromRGB(190, 195, 205)
				coupling.Material = Enum.Material.Metal
				coupling.Anchored = true
				coupling.CanCollide = false
				coupling.Parent = model
			end
		end

		makeJoint(snapped[#snapped], diameter * 0.98, col, Enum.Material.Fabric)

		-- Pokud hadice praskla, přidáme gejzír vody uprostřed
		if hose.Burst then
			local midAnchor = Instance.new("Part")
			midAnchor.Size = Vector3.new(0.2, 0.2, 0.2)
			midAnchor.Position = snapped[math.ceil(#snapped / 2)]
			midAnchor.Anchored = true
			midAnchor.CanCollide = false
			midAnchor.Transparency = 1
			midAnchor.Parent = model

			local pe = Instance.new("ParticleEmitter")
			pe.Rate = 95
			pe.Speed = NumberRange.new(12, 18)
			pe.SpreadAngle = Vector2.new(35, 35)
			pe.Lifetime = NumberRange.new(0.4, 0.8)
			pe.Parent = midAnchor
		end
	end
end

function HoseVisualController.Init()
	visualFolder = Instance.new("Folder")
	visualFolder.Name = "ClientHoseVisuals"
	visualFolder.Parent = Workspace

	Remotes.Get("HoseSync").OnClientEvent:Connect(function(hoseList)
		if typeof(hoseList) == "table" then
			renderAllHoses(hoseList)
		end
	end)
end

return HoseVisualController
