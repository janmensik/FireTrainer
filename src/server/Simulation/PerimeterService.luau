--!strict
-- Uzavření místa zásahu: výstražné kužely a červenobílá páska mezi sloupky (BŘ ML O.14, N.10)
-- Kužely i sloupky mají tag SafetyPerimeter; podle nich zastavuje auta TrafficService.

local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Ground = require(Shared:WaitForChild("Ground"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local ModelKit = require(Core:WaitForChild("ModelKit"))

local PerimeterService = {}

local ORANGE = Color3.fromRGB(255, 98, 15)
local WHITE = Color3.fromRGB(245, 248, 255)
local RED = Color3.fromRGB(214, 34, 34)
local RUBBER = Color3.fromRGB(26, 26, 28)
local PLASTIC = Enum.Material.SmoothPlastic
local FLAT: ModelKit.Opts = { Shadow = false }

local lastPost: { [Player]: Model } = setmetatable({}, { __mode = "k" }) :: any

local function container(): Instance
	return Workspace:FindFirstChild("ActiveScenario") or Workspace
end

local function addPickup(part: BasePart, what: string, onTaken: (Player) -> ())
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Sebrat"
	prompt.ObjectText = what
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 5
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(onTaken)
end

local function placeCone(ground: Vector3)
	local model = Instance.new("Model")
	model.Name = "DeployedCone"
	local k = ModelKit.new(model, CFrame.new(ground))
	local base = k:block("ConeBase", Vector3.new(1.35, 0.16, 1.35), CFrame.new(0, 0.08, 0), RUBBER, Enum.Material.Rubber, { Collide = true })
	model.PrimaryPart = base
	k:post("ConeTier1", 0.42, 1.05, CFrame.new(0, 0.37, 0), ORANGE)
	k:post("ConeStripe1", 0.28, 0.88, CFrame.new(0, 0.72, 0), WHITE, Enum.Material.Neon)
	k:post("ConeTier2", 0.32, 0.74, CFrame.new(0, 1.02, 0), ORANGE)
	k:post("ConeStripe2", 0.26, 0.58, CFrame.new(0, 1.31, 0), WHITE, Enum.Material.Neon)
	k:post("ConeTip", 0.34, 0.38, CFrame.new(0, 1.61, 0), ORANGE)
	addPickup(base, "Výstražný kužel", function()
		model:Destroy()
	end)
	model.Parent = container()
	CollectionService:AddTag(model, "SafetyPerimeter")
end

-- Páska mezi dvěma sloupky: střídavě červené a bílé pole, uprostřed mírně prověšená
local function stretchTape(from: Model, to: Model)
	local a = (from.PrimaryPart :: BasePart).Position + Vector3.new(0, 2.75, 0)
	local b = (to.PrimaryPart :: BasePart).Position + Vector3.new(0, 2.75, 0)
	local tape = Instance.new("Model")
	tape.Name = "DeployedTape"
	local k = ModelKit.new(tape, CFrame.new())
	local count = math.max(2, math.ceil((b - a).Magnitude / 1.2))
	local sag = (b - a).Magnitude * 0.012
	local function at(i: number): Vector3
		local t = i / count
		return a:Lerp(b, t) - Vector3.new(0, 4 * sag * t * (1 - t), 0)
	end
	for i = 0, count - 1 do
		local p0, p1 = at(i), at(i + 1)
		k:block("Paska", Vector3.new(0.025, 0.24, (p1 - p0).Magnitude + 0.01), CFrame.lookAt((p0 + p1) / 2, p1), if i % 2 == 0 then RED else WHITE, PLASTIC, FLAT)
	end
	-- Konce pásky pro kontrolu, jestli uzavírá nebezpečnou zónu (IncidentService)
	tape:SetAttribute("From", a)
	tape:SetAttribute("To", b)
	tape.Parent = container()
	-- Bez sloupku páska spadne
	for _, post in ipairs({ from, to }) do
		post.Destroying:Connect(function()
			tape:Destroy()
		end)
	end
end

local function buildPost(ground: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "TapePost"
	local k = ModelKit.new(model, CFrame.new(ground))
	local base = k:post("PostBase", 0.2, 1.2, CFrame.new(0, 0.1, 0), RUBBER, Enum.Material.Rubber, { Collide = true })
	model.PrimaryPart = base
	for i = 0, 3 do
		k:post("PostPole", 0.72, 0.2, CFrame.new(0, 0.56 + i * 0.72, 0), if i % 2 == 0 then RED else WHITE)
	end
	k:ell("PostTop", Vector3.one * 0.26, CFrame.new(0, 3.1, 0), RED)
	addPickup(base, "Sloupek s páskou", function()
		model:Destroy()
	end)
	model.Parent = container()
	CollectionService:AddTag(model, "SafetyPerimeter")
	return model
end

local function placePost(player: Player, ground: Vector3)
	local previous = lastPost[player]
	if previous and not previous.Parent then
		previous = nil :: any
	end
	if previous then
		local span = ((previous.PrimaryPart :: BasePart).Position - ground).Magnitude
		if span < 1.5 then
			return
		end
		-- Na delší vzdálenost se sloupky mezi nimi doplní samy, páska není délkou omezená
		local start = (previous.PrimaryPart :: BasePart).Position
		local pieces = math.ceil(span / Config.Tactics.TAPE_MAX_SPAN)
		for i = 1, pieces - 1 do
			local mid = buildPost(Ground.Snap(start:Lerp(ground, i / pieces)))
			stretchTape(previous :: Model, mid)
			previous = mid
		end
	end

	local model = buildPost(ground)
	if previous then
		stretchTape(previous, model)
	end
	lastPost[player] = model
end

function PerimeterService.Init()
	Remotes.Get("PlaceEquipment").OnServerEvent:Connect(function(player, kind, cf)
		if (kind ~= "Kuzel" and kind ~= "Paska") or typeof(cf) ~= "CFrame" then
			return
		end
		local char = player.Character
		local tool = char and char:FindFirstChild(kind)
		if not char or not char.PrimaryPart or not tool then
			return
		end
		if (char.PrimaryPart.Position - cf.Position).Magnitude > 18 then
			return
		end
		local ground = Ground.Snap(cf.Position)
		if kind == "Kuzel" then
			placeCone(ground)
			return
		end
		if not tool:GetAttribute("Bound") then
			-- Schováním pásky do batohu hasič pásku ukončí
			tool:SetAttribute("Bound", true)
			tool.AncestryChanged:Connect(function()
				if tool.Parent ~= player.Character then
					lastPost[player] = nil
				end
			end)
		end
		placePost(player, ground)
	end)
end

return PerimeterService
