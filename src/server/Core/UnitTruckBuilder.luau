--!strict
-- Vůz předurčené jednotky: stejná stavba jako CAS, ale bez napojení vody, rolet a ovládání.
-- Díly jsou přivařené k ukotvenému podvozku, za jízdy se tak posouvá jediný díl.

local CollectionService = game:GetService("CollectionService")

local CasBuilder = require(script.Parent:WaitForChild("CasBuilder"))

local UnitTruckBuilder = {}

local KEEP_TAGS = { CAS_Beacon = true, CAS_Alley = true }

function UnitTruckBuilder.Build(parent: Instance, pivot: CFrame): (Model, BasePart)
	local truck = CasBuilder.Build(pivot, function() end)
	truck.Name = "SpecialUnit"
	truck.Parent = nil
	for name in pairs(truck:GetAttributes()) do
		truck:SetAttribute(name, nil)
	end
	truck:SetAttribute("BeaconsOn", true)
	truck:SetAttribute("AlleyMode", "Both")
	local chassis = truck.PrimaryPart :: BasePart
	for _, d in ipairs(truck:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			d:Destroy()
		elseif d.Name == "WheelChockSpot" or d.Name == "ZakladaciKlin" then
			d:Destroy()
		elseif d:IsA("BasePart") then
			for _, tag in ipairs(CollectionService:GetTags(d)) do
				if not KEEP_TAGS[tag] then
					CollectionService:RemoveTag(d, tag)
				end
			end
			if d ~= chassis then
				local weld = Instance.new("Weld")
				weld.Part0 = chassis
				weld.Part1 = d
				weld.C0 = chassis.CFrame:ToObjectSpace(d.CFrame)
				weld.Parent = d
				d.Massless = true
				d.Anchored = false
			end
		end
	end
	local light = truck:FindFirstChild("BeaconLight", true)
	if light and light:IsA("PointLight") then
		light.Enabled = true
	end
	truck.Parent = parent
	return truck, chassis
end

-- Po dobu jízdy vůz do ničeho nenaráží, po zastavení je zase pevný
function UnitTruckBuilder.SetSolid(truck: Model, solid: boolean)
	for _, d in ipairs(truck:GetDescendants()) do
		if d:IsA("BasePart") then
			if solid then
				d.CanCollide = d:GetAttribute("Solid") == true
			else
				d:SetAttribute("Solid", d.CanCollide)
				d.CanCollide = false
			end
		end
	end
end

return UnitTruckBuilder
