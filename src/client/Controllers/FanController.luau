--!strict
-- Otáčení vrtule přetlakového ventilátoru; rozběh a doběh jsou pozvolné

local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local FanController = {}

local FULL_SPEED = 26 -- rad/s; rychlejší vrtule by na obrazovce vypadala, že stojí
local SPIN_TIME = 1.5 -- s do plných otáček

type Blade = { Part: BasePart, Body: BasePart, Offset: CFrame }

local blades: { [Instance]: Blade } = {}
local speeds: { [Model]: number } = {}
local angles: { [Model]: number } = {}

local function add(part: Instance)
	local fan = part.Parent
	if not part:IsA("BasePart") or not fan or not fan:IsA("Model") then
		return
	end
	-- Díly modelu nemusí dorazit všechny najednou
	local body = fan:WaitForChild("FanBody", 5)
	if body and body:IsA("BasePart") then
		blades[part] = { Part = part, Body = body, Offset = body.CFrame:ToObjectSpace(part.CFrame) }
	end
end

function FanController.Init()
	CollectionService:GetInstanceAddedSignal("PPV_Vrtule"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("PPV_Vrtule"):Connect(function(part)
		blades[part] = nil
	end)
	for _, part in ipairs(CollectionService:GetTagged("PPV_Vrtule")) do
		task.spawn(add, part)
	end

	RunService.RenderStepped:Connect(function(dt)
		local seen: { [Model]: boolean } = {}
		for _, blade in pairs(blades) do
			local fan = blade.Part.Parent
			if not fan or not fan:IsA("Model") then
				continue
			end
			if not seen[fan] then
				seen[fan] = true
				local goal = if fan:GetAttribute("FanRunning") == true then FULL_SPEED else 0
				local step = FULL_SPEED / SPIN_TIME * dt
				local now = speeds[fan] or 0
				speeds[fan] = now + math.clamp(goal - now, -step, step)
				angles[fan] = ((angles[fan] or 0) + speeds[fan] * dt) % (2 * math.pi)
			end
			if speeds[fan] > 0 then
				-- Osa těla ventilátoru je X
				blade.Part.CFrame = blade.Body.CFrame * CFrame.Angles(angles[fan], 0, 0) * blade.Offset
			end
		end
		for fan in pairs(speeds) do
			if not seen[fan] then
				speeds[fan] = nil
				angles[fan] = nil
			end
		end
	end)
end

return FanController
