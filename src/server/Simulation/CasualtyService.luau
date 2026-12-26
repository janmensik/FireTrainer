--!strict
-- Padlí hasiči: kdo přijde o zdraví, zůstane ležet na místě. Když padne celé družstvo,
-- nastaví SimulationState.GameOver a o dalším postupu rozhodne velitel (LobbyService).

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Ground = require(Shared:WaitForChild("Ground"))

local Core = script.Parent.Parent:WaitForChild("Core")
local InstructorService = require(Core:WaitForChild("InstructorService"))
local EquipmentService = require(Core:WaitForChild("EquipmentService"))
local RoleService = require(Core:WaitForChild("RoleService"))

local CasualtyService = {}

local BODY_GROUP = "Padli" -- padlý nepřekáží kolegům, vozidlům ani proudu vody
local FALL_SEC = 0.5
local BODY_REACH = 3.2 -- studs od pánve k hlavě a k nohám ležícího
local LOBBY_RESPAWN_SEC = 3.0
local WATCH_SEC = 1.0

local team: { [Player]: boolean } = {} -- kdo je v běžícím zásahu
local missing: { [Player]: number } = {}

-- Klouby postavy a jejich natočení vleže na břiše (na zádech bývá láhev IDP)
local LIE_JOINTS: { { Child: string, Parent: string, Rig: string, Turn: CFrame } } = {
	{ Child = "LowerTorso", Parent = "HumanoidRootPart", Rig = "RootRigAttachment", Turn = CFrame.identity },
	{ Child = "UpperTorso", Parent = "LowerTorso", Rig = "WaistRigAttachment", Turn = CFrame.identity },
	{ Child = "Head", Parent = "UpperTorso", Rig = "NeckRigAttachment", Turn = CFrame.Angles(0, math.rad(62), 0) },
	{ Child = "RightUpperArm", Parent = "UpperTorso", Rig = "RightShoulderRigAttachment", Turn = CFrame.Angles(0, 0, math.rad(118)) },
	{ Child = "RightLowerArm", Parent = "RightUpperArm", Rig = "RightElbowRigAttachment", Turn = CFrame.Angles(0, 0, math.rad(48)) },
	{ Child = "RightHand", Parent = "RightLowerArm", Rig = "RightWristRigAttachment", Turn = CFrame.identity },
	{ Child = "LeftUpperArm", Parent = "UpperTorso", Rig = "LeftShoulderRigAttachment", Turn = CFrame.Angles(0, 0, math.rad(-38)) },
	{ Child = "LeftLowerArm", Parent = "LeftUpperArm", Rig = "LeftElbowRigAttachment", Turn = CFrame.Angles(0, 0, math.rad(-22)) },
	{ Child = "LeftHand", Parent = "LeftLowerArm", Rig = "LeftWristRigAttachment", Turn = CFrame.identity },
	{ Child = "RightUpperLeg", Parent = "LowerTorso", Rig = "RightHipRigAttachment", Turn = CFrame.Angles(0, 0, math.rad(10)) },
	{ Child = "RightLowerLeg", Parent = "RightUpperLeg", Rig = "RightKneeRigAttachment", Turn = CFrame.identity },
	{ Child = "RightFoot", Parent = "RightLowerLeg", Rig = "RightAnkleRigAttachment", Turn = CFrame.Angles(math.rad(-62), 0, 0) },
	{ Child = "LeftUpperLeg", Parent = "LowerTorso", Rig = "LeftHipRigAttachment", Turn = CFrame.Angles(0, 0, math.rad(-30)) },
	{ Child = "LeftLowerLeg", Parent = "LeftUpperLeg", Rig = "LeftKneeRigAttachment", Turn = CFrame.Angles(0, 0, math.rad(34)) },
	{ Child = "LeftFoot", Parent = "LeftLowerLeg", Rig = "LeftAnkleRigAttachment", Turn = CFrame.Angles(math.rad(-62), 0, 0) },
}

local function simState(): Instance?
	return ReplicatedStorage:FindFirstChild("SimulationState")
end

local function isRunning(): boolean
	local state = simState()
	return state ~= nil and state:GetAttribute("Phase") == "Running"
end

function CasualtyService.IsDown(player: Player): boolean
	return player:GetAttribute("Down") == true
end

local function refresh()
	local state = simState()
	if not state then
		return
	end
	local total, down = 0, 0
	for player in pairs(team) do
		if player.Parent == Players then
			total += 1
			if CasualtyService.IsDown(player) then
				down += 1
			end
		end
	end
	local over = isRunning() and total > 0 and down == total
	if state:GetAttribute("GameOver") ~= over then
		state:SetAttribute("GameOver", over)
		if over then
			InstructorService.LogEvent("Celé družstvo padlo, zásah se zastavil.")
		end
	end
end

-- Hráč se připojil k běžícímu zásahu
function CasualtyService.Join(player: Player)
	if isRunning() then
		team[player] = true
		refresh()
	end
end

-- Zafixuje klouby v poloze vleže; motory i klouby s AnimationConstraint by jinak držely polohu z chůze
local function poseBody(char: Model)
	local welds: { Weld } = {}
	for _, j in ipairs(LIE_JOINTS) do
		local child, parent = char:FindFirstChild(j.Child), char:FindFirstChild(j.Parent)
		local a = parent and parent:FindFirstChild(j.Rig)
		local b = child and child:FindFirstChild(j.Rig)
		if not child or not parent or not a or not b or not a:IsA("Attachment") or not b:IsA("Attachment") then
			return -- jiná stavba postavy (R6) zůstane v poslední poloze
		end
		local weld = Instance.new("Weld")
		weld.Name = "PadlyKloub"
		weld.Part0 = parent :: BasePart
		weld.Part1 = child :: BasePart
		weld.C0 = a.CFrame * j.Turn
		weld.C1 = b.CFrame
		table.insert(welds, weld)
	end
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("Motor6D") then
			d.Enabled = false
		elseif d:IsA("AnimationConstraint") or d:IsA("BallSocketConstraint") then
			(d :: Constraint).Enabled = false
		end
	end
	for _, weld in ipairs(welds) do
		weld.Parent = weld.Part1
	end
end

-- Směr, kterým se tělo vejde mezi zdi; přednost má směr pohledu
local function freeDirection(char: Model, from: Vector3, look: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { char :: Instance }
	params.RespectCanCollide = true
	for _, deg in ipairs({ 0, 45, -45, 90 }) do
		local dir = CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(look)
		if not Workspace:Raycast(from, dir * BODY_REACH, params) and not Workspace:Raycast(from, -dir * BODY_REACH, params) then
			return dir
		end
	end
	return look
end

local function layDown(char: Model)
	local root = char.PrimaryPart
	local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	if not root or not torso or not torso:IsA("BasePart") then
		return
	end
	-- Kdo zemře vsedě ve vozidle, vypadne ze sedadla, jinak by ukotvil i vůz
	local hum = char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local seatWeld = seat and seat:FindFirstChild("SeatWeld")
	if seatWeld then
		seatWeld:Destroy()
	end
	root.Anchored = true
	local animate = char:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CollisionGroup = BODY_GROUP
		end
	end
	poseBody(char)

	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.01 then look.Unit else -Vector3.zAxis
	local ground = Ground.Snap(root.Position)
	local dir = freeDirection(char, ground + Vector3.new(0, 1, 0), look)
	local center = ground + Vector3.new(0, torso.Size.Z * 0.62 + 0.1, 0)
	-- Obličejem k zemi, hlavou ve směru pádu
	local lying = CFrame.fromMatrix(center, dir:Cross(Vector3.yAxis), dir, Vector3.yAxis)
	TweenService:Create(root, TweenInfo.new(FALL_SEC, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = lying }):Play()
end

local function onFallen(player: Player, char: Model?)
	if CasualtyService.IsDown(player) or player.Parent ~= Players then
		return
	end
	player:SetAttribute("Down", true)
	if char then
		layDown(char)
		RoleService.UpdateCharacterBillboard(player, char)
	end
	if isRunning() then
		team[player] = true
		InstructorService.LogEvent(string.format("%s padl a zůstává ležet na místě.", player.Name))
	else
		-- Mimo zásah (úvodní menu) se postava po chvíli obnoví sama
		task.delay(LOBBY_RESPAWN_SEC, function()
			if player.Parent == Players and CasualtyService.IsDown(player) and not isRunning() then
				player:LoadCharacterAsync()
			end
		end)
	end
	refresh()
end

local function onCharacter(player: Player, char: Model)
	player:SetAttribute("Down", false)
	missing[player] = nil
	refresh()
	local hum = char:WaitForChild("Humanoid", 10)
	if hum and hum:IsA("Humanoid") then
		hum.BreakJointsOnDeath = false
		hum.Died:Once(function()
			if player.Character == char then
				onFallen(player, char)
			end
		end)
	end
end

-- Místo u výstrojní skříně CAS, kde si obnovený hasič znovu vezme IDP
local function besideCas(index: number): CFrame?
	local cas = Workspace:FindFirstChild("CAS")
	local locker = cas and cas:FindFirstChild("Locker_PPE")
	if not cas or not cas:IsA("Model") or not locker or not locker:IsA("BasePart") then
		return nil
	end
	local pivot = cas:GetPivot()
	local out = pivot.RightVector * (if pivot:PointToObjectSpace(locker.Position).X < 0 then -1 else 1)
	local column, row = (index - 1) % 3, (index - 1) // 3
	local pos = locker.Position + out * (4 + row * 3) + pivot.LookVector * ((column - 1) * 2.6)
	local feet = Ground.Snap(Vector3.new(pos.X, 0, pos.Z))
	local stand = feet + Vector3.new(0, 3.5, 0)
	return CFrame.lookAt(stand, stand - out)
end

-- Padlí hasiči znovu nastoupí u CAS bez vybavení; to zůstalo ležet tam, kde padli
function CasualtyService.ReviveFallen()
	local index = 0
	for _, player in ipairs(Players:GetPlayers()) do
		if CasualtyService.IsDown(player) then
			index += 1
			local place = index
			task.spawn(function()
				EquipmentService.SetScba(player, false)
				player:LoadCharacterAsync()
				local char, spot = player.Character, besideCas(place)
				if char and spot then
					char:PivotTo(spot)
				end
			end)
		end
	end
	if index > 0 then
		InstructorService.LogEvent("Družstvo pokračuje v zásahu, padlí hasiči znovu nastoupili u CAS.")
	end
end

-- Pád mimo svět postavu smaže dřív, než humanoid ohlásí smrt
local function watchMissing()
	while true do
		task.wait(WATCH_SEC)
		for player in pairs(team) do
			local char = player.Character
			local gone = not CasualtyService.IsDown(player) and (char == nil or char.PrimaryPart == nil)
			local count = if gone then (missing[player] or 0) + 1 else 0
			missing[player] = count
			if count >= 5 then
				missing[player] = nil
				onFallen(player, nil)
			end
		end
	end
end

function CasualtyService.Init()
	Players.CharacterAutoLoads = false
	PhysicsService:RegisterCollisionGroup(BODY_GROUP)
	PhysicsService:CollisionGroupSetCollidable(BODY_GROUP, "Default", false)
	PhysicsService:CollisionGroupSetCollidable(BODY_GROUP, BODY_GROUP, false)

	local function onPlayer(player: Player)
		player:SetAttribute("Down", false)
		player.CharacterAdded:Connect(function(char)
			onCharacter(player, char)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		else
			task.spawn(function()
				player:LoadCharacterAsync()
			end)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		team[player] = nil
		missing[player] = nil
		task.defer(refresh)
	end)

	local state = simState()
	if state then
		state:SetAttribute("GameOver", false)
		-- Nový zásah: počítá se každý, kdo je právě připojený
		state:GetAttributeChangedSignal("RunId"):Connect(function()
			for _, player in ipairs(Players:GetPlayers()) do
				team[player] = true
			end
			refresh()
		end)
		state:GetAttributeChangedSignal("Phase"):Connect(function()
			if not isRunning() then
				table.clear(team)
			end
			refresh()
		end)
	end
	task.spawn(watchMissing)
end

return CasualtyService
