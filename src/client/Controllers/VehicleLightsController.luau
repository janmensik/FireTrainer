--!strict
-- Blikání majáků a sváděcí rampy hasičských vozů (jen vizuálně na klientu, stav řídí atributy BeaconsOn a AlleyMode vozu)

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local VehicleLightsController = {}

local BLACK = Color3.new(0, 0, 0)

local function setLamp(part: Instance, on: boolean)
	if not part:IsA("BasePart") or part:GetAttribute("Lit") == on then
		return
	end
	local color = part:GetAttribute("OnColor") :: Color3
	part:SetAttribute("Lit", on)
	part.Material = if on then Enum.Material.Neon else Enum.Material.Glass
	part.Color = if on then color else color:Lerp(BLACK, 0.45)
end

local function findVehicleAttr(lamp: Instance, attr: string): any
	local cur: Instance? = lamp.Parent
	while cur do
		if cur:IsA("Model") then
			local value = cur:GetAttribute(attr)
			if value ~= nil then
				return value
			end
		end
		cur = cur.Parent
	end
	return nil
end

local function isActive(lamp: Instance): boolean
	return findVehicleAttr(lamp, "BeaconsOn") == true
end

-- Sváděcí rampa: světlo postupně doběhne k šipce (<<, >>) nebo od středu na obě strany (||).
-- Lampa 1 je vlevo a lampa 6 vpravo při pohledu zezadu; step běží 0 až 8, poslední kroky drží rampu rozsvícenou.
local function alleyLit(lamp: Instance, step: number): boolean
	local mode = findVehicleAttr(lamp, "AlleyMode")
	local index = lamp:GetAttribute("Index") :: number
	if mode == "Left" then
		return 7 - index <= step
	elseif mode == "Right" then
		return index <= step
	elseif mode == "Both" then
		return math.abs(index - 3.5) + 0.5 <= step / 2
	end
	return false
end

function VehicleLightsController.Init()
	RunService.Heartbeat:Connect(function()
		local cas = Workspace:FindFirstChild("CAS")
		if not cas then
			return
		end
		-- Dvojzáblesk střídavě levá / pravá polovina
		local t = os.clock() % 0.9
		local phase = if t < 0.45 then 0 else 1
		local flash = (t % 0.45) < 0.09 or ((t % 0.45) > 0.15 and (t % 0.45) < 0.26)
		for _, lamp in ipairs(CollectionService:GetTagged("CAS_Beacon")) do
			setLamp(lamp, isActive(lamp) and flash and lamp:GetAttribute("Phase") == phase)
		end
		local step = math.floor(os.clock() * 7) % 9
		for _, lamp in ipairs(CollectionService:GetTagged("CAS_Alley")) do
			setLamp(lamp, alleyLit(lamp, step))
		end
		local bar = cas:FindFirstChild("BeaconBar")
		local light = bar and bar:FindFirstChild("BeaconLight")
		if light and light:IsA("PointLight") then
			local on = cas:GetAttribute("BeaconsOn") == true and flash
			light.Enabled = on
			light.Brightness = if on then 0.6 else 0
		end
	end)
end

return VehicleLightsController
