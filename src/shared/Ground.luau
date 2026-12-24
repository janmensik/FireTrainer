--!strict
-- Výška země pod bodem: hadice, kužely a rozdělovač leží na vozovce, ne na autech a vybavení

local Workspace = game:GetService("Workspace")

local Ground = {}

local SURFACES = { "RoadSurface", "CurbL", "CurbR" }

local function surfaces(): { Instance }
	local list: { Instance } = {}
	local base = Workspace:FindFirstChild("Baseplate")
	if base then
		table.insert(list, base)
	end
	local active = Workspace:FindFirstChild("ActiveScenario")
	if active then
		for _, name in ipairs(SURFACES) do
			local part = active:FindFirstChild(name)
			if part then
				table.insert(list, part)
			end
		end
		local garage = active:FindFirstChild("ScenarioGarage")
		local floor = garage and garage:FindFirstChild("GarageFloor")
		if floor then
			table.insert(list, floor)
		end
	end
	return list
end

function Ground.Params(): RaycastParams
	local rc = RaycastParams.new()
	rc.FilterType = Enum.RaycastFilterType.Include
	rc.FilterDescendantsInstances = surfaces()
	return rc
end

function Ground.Snap(pos: Vector3, params: RaycastParams?): Vector3
	local hit = Workspace:Raycast(Vector3.new(pos.X, 8, pos.Z), Vector3.new(0, -12, 0), params or Ground.Params())
	return if hit then hit.Position else Vector3.new(pos.X, 0, pos.Z)
end

return Ground
