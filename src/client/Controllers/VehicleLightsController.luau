--!strict
-- Blikání majáků a oranžové aleje CAS (jen vizuálně na klientu, stav řídí atribut BeaconsOn)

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

function VehicleLightsController.Init()
	RunService.Heartbeat:Connect(function()
		local cas = Workspace:FindFirstChild("CAS")
		if not cas then
			return
		end
		local active = cas:GetAttribute("BeaconsOn") == true
		-- Dvojzáblesk střídavě levá / pravá polovina
		local t = os.clock() % 0.9
		local phase = if t < 0.45 then 0 else 1
		local flash = (t % 0.45) < 0.09 or ((t % 0.45) > 0.15 and (t % 0.45) < 0.26)
		for _, lamp in ipairs(CollectionService:GetTagged("CAS_Beacon")) do
			setLamp(lamp, active and flash and lamp:GetAttribute("Phase") == phase)
		end
		local step = math.floor(os.clock() * 7) % 9
		for _, lamp in ipairs(CollectionService:GetTagged("CAS_Alley")) do
			setLamp(lamp, active and (lamp:GetAttribute("Index") :: number) <= step)
		end
		local bar = cas:FindFirstChild("BeaconBar")
		local light = bar and bar:FindFirstChild("BeaconLight")
		if light and light:IsA("PointLight") then
			light.Brightness = if flash then 0.5 else 0
		end
	end)
end

return VehicleLightsController
