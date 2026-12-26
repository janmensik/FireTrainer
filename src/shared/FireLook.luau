--!strict
-- Společný výpočet vzhledu plamene; používá ho herní obraz i termokamera

local FireLook = {}

local function num(inst: Instance, name: string, default: number): number
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else default
end

-- Velikost plamene podle teploty a zbývajícího paliva. Dohořívající ohnisko se zmenšuje, plyn a baterie ne
function FireLook.FlameSize(node: Instance): number
	local heat = num(node, "Heat", 22)
	local class = node:GetAttribute("FuelClass")
	local left = 1.0
	if class ~= "GasLeak" and class ~= "BatteryHV" then
		left = math.clamp(0.35 + num(node, "Fuel", 0) / 60, 0.35, 1)
	end
	return math.clamp(heat / 55 * left, 3, 16)
end

-- Jak silně právě teď na díl dopadá voda (0 až 1). WaterLpm a WaterPattern zapisuje FireService
function FireLook.WaterStrength(part: Instance): number
	local lpm = num(part, "WaterLpm", 0)
	if lpm <= 0 then
		return 0
	end
	local pattern = part:GetAttribute("WaterPattern")
	local spread = if pattern == "Fog" then 1 elseif pattern == "Shield" then 0.45 else 0.8
	return math.clamp(spread * (0.4 + 0.6 * lpm / 150), 0, 1)
end

-- Kompaktní proud do horkého kapalného paliva plamen nesráží, ale rozstřikuje
function FireLook.IsBoilover(node: Instance): boolean
	return node:GetAttribute("FuelClass") == "Liquid" and node:GetAttribute("WaterPattern") == "Compact" and num(node, "Heat", 22) > 250
end

return FireLook
