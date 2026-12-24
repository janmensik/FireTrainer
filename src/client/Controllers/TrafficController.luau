--!strict
-- Projíždějící auta: server posílá polohu a rychlost, klient plynule posouvá modely

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrafficController = {}

type View = {
	Root: BasePart,
	Lamps: { BasePart },
	Braking: boolean,
	Z: number,
}

local BRAKE_ON = Color3.fromRGB(255, 45, 40)
local BRAKE_OFF = Color3.fromRGB(140, 10, 14)

local views: { [Instance]: View } = {}

function TrafficController.Init()
	local folder = ReplicatedStorage:WaitForChild("Traffic")
	local templates = ReplicatedStorage:WaitForChild("TrafficCars")
	local visual = Instance.new("Folder")
	visual.Name = "ClientTraffic"
	visual.Parent = Workspace

	local function add(state: Instance)
		local template = templates:WaitForChild(state:GetAttribute("Model") :: string) :: Model
		local model = template:Clone()
		local root = model:WaitForChild("CarBody") :: BasePart
		local lamps = {}
		for _, d in ipairs(model:GetChildren()) do
			if (d.Name == "TaillightL" or d.Name == "TaillightR") and d:IsA("BasePart") then
				table.insert(lamps, d)
			end
		end
		root.Name = "TrafficCar"
		model.Name = state.Name
		model.Parent = visual
		views[state] = { Root = root, Lamps = lamps, Braking = false, Z = state:GetAttribute("Z") :: number }
	end
	for _, state in ipairs(folder:GetChildren()) do
		task.spawn(add, state)
	end
	folder.ChildAdded:Connect(add)
	folder.ChildRemoved:Connect(function(state)
		local v = views[state]
		if v then
			views[state] = nil;
			(v.Root.Parent :: Instance):Destroy()
		end
	end)

	RunService.PreSimulation:Connect(function(dt)
		for state, v in pairs(views) do
			local dir = state:GetAttribute("Dir") :: number
			local speed = state:GetAttribute("V") :: number
			local target = state:GetAttribute("Z") :: number
			-- Mezi zprávami ze serveru auto jede dál svou rychlostí a jemně se dorovnává
			v.Z += speed * dir * dt
			v.Z += (target - v.Z) * math.min(1, dt * 5)
			v.Root.CFrame = CFrame.new(state:GetAttribute("X") :: number, 1.8, v.Z) * CFrame.Angles(0, if dir > 0 then math.pi else 0, 0)
			-- Stojící auto je pevná překážka, jedoucí jen projede (zásah řeší server)
			v.Root.CanCollide = speed < 1
			local braking = state:GetAttribute("Braking") == true
			if braking ~= v.Braking then
				v.Braking = braking
				for _, lamp in ipairs(v.Lamps) do
					lamp.Color = if braking then BRAKE_ON else BRAKE_OFF
					lamp.Material = if braking then Enum.Material.Neon else Enum.Material.SmoothPlastic
				end
			end
		end
	end)
end

return TrafficController
