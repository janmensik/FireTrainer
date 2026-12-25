--!strict
-- Uzavřené prostory (CompartmentZone) a jejich otvory; společné pro garáž i dům

local Zones = {}

-- Leží bod uvnitř prostoru? Platí i pro natočené prostory a rozlišuje patra
function Zones.Contains(zone: BasePart, pos: Vector3, margin: number?): boolean
	local p = zone.CFrame:PointToObjectSpace(pos)
	local m = margin or 0
	return math.abs(p.X) < zone.Size.X / 2 + m and math.abs(p.Y) < zone.Size.Y / 2 + m and math.abs(p.Z) < zone.Size.Z / 2 + m
end

-- Je otevřený přiváděcí a odváděcí otvor objektu (vrata/dveře a okna)?
function Zones.Openings(building: Instance?): (boolean, boolean)
	local intake, exhaust = false, false
	if building then
		for _, part in ipairs(building:GetChildren()) do
			if part:GetAttribute("IsOpen") == true then
				local role = part:GetAttribute("OpeningRole")
				intake = intake or role == "Intake"
				exhaust = exhaust or role == "Exhaust"
			end
		end
	end
	return intake, exhaust
end

return Zones
