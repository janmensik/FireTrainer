--!strict
-- Simulace scénáře Automobilová dopravní nehoda (BŘ ML D.1 + D.2 + D.4)

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))
local EquipmentService = require(Core:WaitForChild("EquipmentService"))
local VictimBuilder = require(Core:WaitForChild("VictimBuilder"))
local Ground = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Ground"))

local CrashService = {}

local activeRoot: Model? = nil
local seenPlayers: { [number]: boolean } = {}

local function hasTool(player: Player, name: string): boolean
	local char = player.Character
	local held = char and char:FindFirstChildOfClass("Tool")
	if held and held.Name == name then
		return true
	end
	local bp = player:FindFirstChildOfClass("Backpack")
	return bp ~= nil and bp:FindFirstChild(name) ~= nil
end

local function isVictimRescued(root: Model): boolean
	local v = root:FindFirstChild("Victim")
	if not v then
		return true
	end
	if v:GetAttribute("Rescued") == true then
		return true
	end
	local amb = Workspace:FindFirstChild("ActiveScenario") and Workspace.ActiveScenario:FindFirstChild("Ambulance")
	if amb and v:IsA("BasePart") and (v.Position - amb:GetPivot().Position).Magnitude < 18 then
		return true
	end
	return false
end

function CrashService.Bind(root: Model)
	activeRoot = root
	table.clear(seenPlayers)

	local spill = root:FindFirstChild("OilSpill")
	local spillCore = spill and spill:FindFirstChild("OilSpillCore") :: BasePart?
	local spillPrompt = spillCore and spillCore:FindFirstChildOfClass("ProximityPrompt")
	if spillCore and spillPrompt then
		spillPrompt.Triggered:Connect(function(player)
			local state = spillCore:GetAttribute("State")
			if state == "Liquid" then
				if not hasTool(player, "Sorbent") then
					InstructorService.Notify(player, "Sorbent", "Vezměte pytel sorbentu ze střešní bedny CAS (vylezte po žebříku vzadu).")
					return
				end
				spillCore:SetAttribute("State", "Absorbed")
				spillCore.Color = Color3.fromRGB(205, 198, 180)
				spillCore.Material = Enum.Material.Sand
				spillPrompt.ActionText = "Smést nasycený sorbent (smeták)"
				root:SetAttribute("CoverDone", true)
				InstructorService.LogEvent(string.format("%s zasypal uniklé provozní kapaliny sorbentem.", player.Name))
			elseif state == "Absorbed" then
				if not hasTool(player, "Smetak") then
					InstructorService.TriggerRule("CRASH_CLEANUP_EARLY", player)
					return
				end
				spillCore:SetAttribute("State", "Cleaned")
				spillCore.Transparency = 0.85
				spillCore.Color = Color3.fromRGB(115, 115, 112)
				spillPrompt.Enabled = false
				root:SetAttribute("CleanupDone", true)
				InstructorService.LogEvent(string.format("%s smetl a uklidil nasycený sorbent.", player.Name))
			end
		end)
	end

	local door = root:FindFirstChild("CrashDoor") :: BasePart?
	local doorPrompt = door and door:FindFirstChildOfClass("ProximityPrompt")
	if door and doorPrompt then
		doorPrompt.Triggered:Connect(function(player)
			local car = root:FindFirstChild("CrashCar")
			if car and car:GetAttribute("VehicleChocked") ~= true then
				InstructorService.TriggerRule("CRASH_UNSTABILIZED", player)
			end
			if not hasTool(player, "Halligan") then
				InstructorService.Notify(player, "Páčidlo Halligan", "K otevření zaseknutých dveří vezměte páčidlo Halligan z pravé rolety CAS.")
				return
			end
			door:SetAttribute("Breached", true)
			local hinge = CFrame.new(0, 0, (door:GetAttribute("HingeZ") or -1.34) :: number)
			local before = door.CFrame
			local after = before * hinge * CFrame.Angles(0, math.rad(-72), 0) * hinge:Inverse()
			for _, d in ipairs(door:GetChildren()) do
				if d:IsA("BasePart") then
					d.CFrame = after * before:ToObjectSpace(d.CFrame)
					d.CanCollide = false
				end
			end
			door.CFrame = after
			door.CanCollide = false
			doorPrompt.Enabled = false
			root:SetAttribute("DoorBreached", true)
			local victim = root:FindFirstChild("Victim")
			if victim then
				local extricate = victim:FindFirstChild("Vyprostit")
				if extricate and extricate:IsA("ProximityPrompt") then
					extricate.Enabled = true
				end
			end
			InstructorService.LogEvent(string.format("%s otevřel zaseknuté dveře řidiče Halliganem.", player.Name))
		end)
	end

	local victim = root:FindFirstChild("Victim")
	local extricate = victim and victim:FindFirstChild("Vyprostit")
	if victim and victim:IsA("BasePart") and extricate and extricate:IsA("ProximityPrompt") then
		extricate.Triggered:Connect(function(player)
			if victim:GetAttribute("Trapped") ~= true then
				return
			end
			local full = EquipmentService.HandsFull(player)
			if full then
				InstructorService.Notify(player, "Vyproštění", full .. ": na vyproštění osoby potřebujete volné ruce. Nejdřív to odložte (G).")
				return
			end
			victim:SetAttribute("Trapped", false)
			root:SetAttribute("Extricated", true)
			local car = root:FindFirstChild("CrashCar")
			local carCf = if car and car:IsA("Model") then car:GetPivot() else CFrame.new(17.5, 0, -27) * CFrame.Angles(0, math.rad(-90), 0)
			local outPos = (carCf * CFrame.new(-4.8, 0, -0.6)).Position
			local groundPos = Ground.Snap(outPos) + Vector3.new(0, 0.5, 0)
			victim.CFrame = CFrame.new(groundPos) * (carCf - carCf.Position)
			VictimBuilder.SetPose(victim, "Lying")
			extricate.Enabled = false
			for _, name in ipairs({ "Nest", "Tahnout" }) do
				local pr = victim:FindFirstChild(name)
				if pr and pr:IsA("ProximityPrompt") then
					pr.Enabled = true
				end
			end
			InstructorService.LogEvent(string.format("%s vyprostil zraněného řidiče z vozidla.", player.Name))
		end)
	end
end

function CrashService.Init()
	local accum = 0.0
	RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < 0.35 then
			return
		end
		accum = 0.0
		local root = activeRoot
		if not root or not root:IsDescendantOf(Workspace) then
			activeRoot = nil
			return
		end

		local car = root:FindFirstChild("CrashCar")
		local cas = Workspace:FindFirstChild("CAS")
		local casSecured = false
		local casBlocksRightLane = false
		if cas then
			local chocked = cas:GetAttribute("ChocksPlaced") == true
			local handbrake = cas:GetAttribute("HandbrakeSet") == true
			local beacons = cas:GetAttribute("BeaconsOn") == true
			casSecured = chocked and handbrake and beacons
			local casPos = cas:GetPivot().Position
			casBlocksRightLane = casSecured and casPos.X > -1 and casPos.Z > -21
		end
		root:SetAttribute("CasDone", casSecured)
		root:SetAttribute("CasBlocksLane", casBlocksRightLane)

		local traffic = ReplicatedStorage:FindFirstChild("Traffic")
		local closedRight = traffic ~= nil and traffic:GetAttribute("ClosedMinus") == true
		local closedBoth = closedRight and traffic:GetAttribute("ClosedPlus") == true
		root:SetAttribute("ClosedRight", closedRight)
		root:SetAttribute("RoadDone", (closedRight and casBlocksRightLane) or (closedBoth and casSecured))

		-- Průzkum: hráč přišel na dohled k havarovanému vozu
		if car then
			local carPos = car:GetPivot().Position
			for _, player in ipairs(Players:GetPlayers()) do
				local hrp = player.Character and player.Character.PrimaryPart
				if hrp and (hrp.Position - carPos).Magnitude < 18 then
					seenPlayers[player.UserId] = true
					if root:GetAttribute("SurveyDone") ~= true then
						root:SetAttribute("SurveyDone", true)
					end
				end
			end
			root:SetAttribute("ChockDone", car:GetAttribute("VehicleChocked") == true)
		end

		local batt = root:FindFirstChild("CarBattery12v")
		root:SetAttribute("BatteryDone", root:GetAttribute("Battery12vOff") == true or (batt ~= nil and batt:GetAttribute("Disconnected") == true))

		local rescued = isVictimRescued(root)
		root:SetAttribute("RescueDone", rescued)

		local done = root:GetAttribute("RoadDone") == true
			and root:GetAttribute("SurveyDone") == true
			and root:GetAttribute("ChockDone") == true
			and root:GetAttribute("BatteryDone") == true
			and root:GetAttribute("CoverDone") == true
			and root:GetAttribute("CleanupDone") == true
			and root:GetAttribute("RescueDone") == true
		root:SetAttribute("AllDone", done)
	end)
end

return CrashService
