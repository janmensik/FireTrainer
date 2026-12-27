--!strict
-- Nosítka nesená ve dvou: posílá serveru, kam chce nosič jít, a u všech hráčů vyhlazuje polohu nosítek
-- i nosičů, kterou počítá StretcherService. Ukotvené postavy nemají animaci chůze, nohy proto kreslí tady.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local StretcherController = {}

local SMOOTH = 14 -- 1/s
local SEND_SEC = 0.05
local STEP_LENGTH = 1.9 -- studs na radián kroku
local ENDS = { "Head", "Foot" }

local player = Players.LocalPlayer

type Smooth = { Body: CFrame, Chars: { [string]: CFrame } }
local smooth: { [BasePart]: Smooth } = {}

type Gait = { At: Vector3, Phase: number, Swing: number }
local gaits: { [Model]: Gait } = {}

local function endMode(char: Model?): boolean
	local mode = char and char:GetAttribute("CarryMode")
	return mode == "StretcherHead" or mode == "StretcherFoot"
end

-- Směr z klávesnice, páčky i mobilního ovládání vůči kameře
local controls: any = nil
local function wantedMove(): Vector3
	if not controls then
		return Vector3.zero
	end
	local v = controls:GetMoveVector() :: Vector3
	local cam = Workspace.CurrentCamera
	if not cam or v.Magnitude < 0.05 then
		return Vector3.zero
	end
	local look = cam.CFrame.LookVector * Vector3.new(1, 0, 1)
	-- Při pohledu kolmo dolů určí směr horní okraj obrazu
	look = if look.Magnitude > 0.05 then look.Unit else (cam.CFrame.UpVector * Vector3.new(1, 0, 1)).Unit
	local world = look:Cross(Vector3.yAxis) * v.X - look * v.Z
	return if world.Magnitude > 1 then world.Unit else world
end

local lastSent = Vector3.zero
local lastTime = 0.0
local function sendMove()
	if not endMode(player.Character) then
		lastSent = Vector3.zero
		return
	end
	local move = wantedMove()
	local now = os.clock()
	local stop = move == Vector3.zero and lastSent ~= Vector3.zero
	if stop or ((move - lastSent).Magnitude > 0.05 and now - lastTime > SEND_SEC) then
		lastSent, lastTime = move, now
		Remotes.Get("StretcherMove"):FireServer(move)
	end
end

local function charAt(stretcher: BasePart, e: string): Model?
	local id = stretcher:GetAttribute(e .. "By")
	local p = if typeof(id) == "number" and id ~= 0 then Players:GetPlayerByUserId(id) else nil
	return if p then p.Character else nil
end

local function follow(stretcher: BasePart, dt: number)
	local target = stretcher:GetAttribute("PoseBody")
	if typeof(target) ~= "CFrame" then
		return
	end
	local state = smooth[stretcher]
	if stretcher:GetAttribute("Active") ~= true then
		if state then
			smooth[stretcher] = nil
			if stretcher.Anchored then
				stretcher.CFrame = target
			end
		end
		return
	end
	if not state then
		state = { Body = stretcher.CFrame, Chars = {} }
		smooth[stretcher] = state
	end
	local alpha = 1 - math.exp(-SMOOTH * dt)
	state.Body = state.Body:Lerp(target, alpha)
	stretcher.CFrame = state.Body
	for _, e in ipairs(ENDS) do
		local char = charAt(stretcher, e)
		local root = char and char.PrimaryPart
		local pose = stretcher:GetAttribute("Pose" .. e)
		if root and root.Anchored and endMode(char) and typeof(pose) == "CFrame" then
			local cf = (state.Chars[e] or root.CFrame):Lerp(pose, alpha)
			state.Chars[e] = cf
			root.CFrame = cf
		else
			state.Chars[e] = nil
		end
	end
end

local function setJoint(char: Model, limb: string, joint: string, angle: number)
	local part = char:FindFirstChild(limb)
	local j = part and part:FindFirstChild(joint)
	if j and (j:IsA("Motor6D") or j:IsA("AnimationConstraint")) then
		(j :: any).Transform = CFrame.Angles(angle, 0, 0)
	end
end

-- Krok podle skutečně ujité dráhy, couvání kreslí pohyb obráceně
local function walk(char: Model, dt: number)
	local root = char.PrimaryPart
	if not root then
		return
	end
	local gait: Gait = gaits[char] or { At = root.Position, Phase = 0, Swing = 0 }
	gaits[char] = gait
	local moved = (root.Position - gait.At) * Vector3.new(1, 0, 1)
	gait.At = root.Position
	local forward = moved:Dot(root.CFrame.LookVector)
	local speed = moved.Magnitude / math.max(dt, 1e-3)
	gait.Phase += (if forward < 0 then -moved.Magnitude else moved.Magnitude) / STEP_LENGTH
	gait.Swing += (math.clamp(speed / 7, 0, 1) - gait.Swing) * math.min(dt * 10, 1)
	for _, side in ipairs({ "Right", "Left" }) do
		local a = gait.Phase + (if side == "Left" then math.pi else 0)
		setJoint(char, side .. "UpperLeg", side .. "Hip", math.sin(a) * 0.55 * gait.Swing)
		setJoint(char, side .. "LowerLeg", side .. "Knee", -math.max(math.cos(a), 0) * 0.8 * gait.Swing)
	end
end

function StretcherController.Init()
	task.spawn(function()
		local module = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 20)
		if module then
			controls = (require :: any)(module):GetControls()
		end
	end)

	CollectionService:GetInstanceRemovedSignal("Stretcher"):Connect(function(inst)
		smooth[inst :: BasePart] = nil
	end)

	-- Před kamerou, aby se s vlastní postavou nepohybovala trhaně
	RunService:BindToRenderStep("Nositka", Enum.RenderPriority.Camera.Value - 1, function(dt)
		sendMove()
		for _, inst in ipairs(CollectionService:GetTagged("Stretcher")) do
			if inst:IsA("BasePart") then
				follow(inst, dt)
			end
		end
	end)

	RunService.PreSimulation:Connect(function(dt)
		for _, p in ipairs(Players:GetPlayers()) do
			local char = p.Character
			if char and endMode(char) then
				walk(char, dt)
			end
		end
		for char in pairs(gaits) do
			if not endMode(char) then
				gaits[char] = nil
			end
		end
	end)
end

return StretcherController
