--!strict
-- Pohled přes pravé rameno ve 3. osobě, když hasič drží proudnici nebo hasicí přístroj.
-- Střed obrazovky, na který se míří, by jinak zakrýval sám hasič. Kamera se zároveň stáčí k místu
-- před hasičem, takže voda jde tam, kam stojí čelem, a ne vedle. V 1. osobě se nemění nic.

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local AimCameraController = {}

local TOOLS = { "Proudnice", "HasiciPrasek", "HasiciCO2" }
local SIDE = 2.8 -- studs doprava
local UP = 1.3
local MEET = 20.0 -- studs před hasičem (asi 7 m), kde se nový střed obrazovky potká s původním
local NEAR, FULL = 2.0, 6.0 -- studs od hlavy: od kdy se kamera posouvá a kdy už celá
local BLEND_SEC = 0.25
local CLEARANCE = 0.5 -- studs, nejmenší odstup kamery od zdi
local SAME_LOOK = math.cos(math.rad(2))

local player = Players.LocalPlayer
local blend = 0.0
-- Posun z minulého snímku: výchozí kamera navazuje na svůj minulý směr, proto se před ní vrací
local applied: CFrame? = nil
local shown = CFrame.identity

local function isHolding(char: Model): boolean
	for _, name in ipairs(TOOLS) do
		if char:FindFirstChild(name) then
			return true
		end
	end
	return false
end

local function rayParams(ignored: { Instance }): RaycastParams
	local rc = RaycastParams.new()
	rc.FilterType = Enum.RaycastFilterType.Exclude
	rc.FilterDescendantsInstances = ignored
	rc.RespectCanCollide = true
	return rc
end

-- Kolik z posunu se vejde, aby kamera zůstala od překážky v odstupu
local function fit(from: Vector3, shift: Vector3, char: Model): Vector3
	if shift.Magnitude < 1e-3 then
		return Vector3.zero
	end
	local hit = Workspace:Spherecast(from, CLEARANCE, shift, rayParams({ char }))
	return if hit then shift.Unit * math.max(0, hit.Distance - 0.05) else shift
end

-- Poslední pojistka: mezi hlavou a kamerou nesmí být zeď. Neviditelné díly a postavy nevadí ani výchozí kameře
local function keepOutOfWalls(focus: Vector3, pos: Vector3, char: Model): Vector3
	local ignored: { Instance } = { char }
	local way = pos - focus
	for _ = 1, 8 do
		local rc = rayParams(ignored)
		local hit = Workspace:Spherecast(focus, CLEARANCE, way, rc)
		-- Koule nevidí zeď, které se dotýká už na začátku, paprsek ano
		local thin = Workspace:Raycast(focus, way + way.Unit * CLEARANCE, rc)
		local part = if hit then hit.Instance elseif thin then thin.Instance else nil
		if not part then
			return pos
		end
		local model = part:FindFirstAncestorOfClass("Model")
		if part:IsA("BasePart") and part.Transparency >= 0.25 then
			table.insert(ignored, part)
		elseif model and model:FindFirstChildOfClass("Humanoid") then
			table.insert(ignored, model)
		else
			local free = if hit then hit.Distance else math.huge
			if thin then
				free = math.min(free, thin.Distance - CLEARANCE)
			end
			return focus + way.Unit * math.max(0, free)
		end
	end
	return pos
end

local function restore()
	local cam = Workspace.CurrentCamera
	local offset = applied
	applied = nil
	if not cam or not offset or cam.CameraType ~= Enum.CameraType.Custom then
		return
	end
	-- Když pohled mezitím přestavil někdo jiný, nic se nevrací. Kymácení od zpětného rázu je menší
	if cam.CFrame.LookVector:Dot(shown.LookVector) > SAME_LOOK then
		cam.CFrame *= offset:Inverse()
	end
end

local function update(dt: number)
	local cam = Workspace.CurrentCamera
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not cam or not char or not hum or cam.CameraType ~= Enum.CameraType.Custom then
		blend = 0
		return
	end
	local goal = if isHolding(char) and not hum.Sit and hum.Health > 0 then 1 else 0
	local change = dt / BLEND_SEC
	blend += math.clamp(goal - blend, -change, change)
	local base = cam.CFrame
	local focus = cam.Focus.Position
	local zoom = (base.Position - focus).Magnitude
	local amount = blend * math.clamp((zoom - NEAR) / (FULL - NEAR), 0, 1)
	if amount <= 0 then
		return
	end
	local pos = base.Position
	pos += fit(pos, base.RightVector * SIDE * amount, char)
	pos += fit(pos, base.UpVector * UP * amount, char)
	pos = keepOutOfWalls(focus, pos, char)
	local meet = base.Position + base.LookVector * (zoom + MEET)
	local final = CFrame.lookAt(pos, meet, base.UpVector)
	applied = base:ToObjectSpace(final)
	shown = final
	cam.CFrame = final
end

function AimCameraController.Init()
	RunService:BindToRenderStep("MireniZpet", Enum.RenderPriority.Camera.Value - 1, restore)
	RunService:BindToRenderStep("MireniPresRameno", Enum.RenderPriority.Camera.Value + 1, update)
end

return AimCameraController
