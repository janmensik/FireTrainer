--!strict
-- Nastavovací žebřík: ustavení pod okno v patře, odnesení a zásady bezpečnosti (BŘ ML P.2, CŘ DR5/14)

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Zones = require(Shared:WaitForChild("Zones"))

local Core = script.Parent.Parent:WaitForChild("Core")
local ModelKit = require(Core:WaitForChild("ModelKit"))
local EquipmentService = require(Core:WaitForChild("EquipmentService"))
local InstructorService = require(Core:WaitForChild("InstructorService"))

local LadderService = {}

local ALU = Color3.fromRGB(200, 204, 210)
local METAL = Enum.Material.Metal

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Okno v patře, pod kterým bod leží (nejbližší do daného dosahu)
local function targetNear(pos: Vector3): BasePart?
	local best: BasePart? = nil
	local bestDist = Config.Ladder.SNAP_DISTANCE
	for _, win in ipairs(CollectionService:GetTagged("LadderTarget")) do
		if win:IsA("BasePart") and win:IsDescendantOf(Workspace) then
			local d = (flat(win.Position) - flat(pos)).Magnitude
			if d < bestDist then
				best, bestDist = win, d
			end
		end
	end
	return best
end

-- Je na žebříku nebo v patře ještě někdo, komu by se vzala cesta zpět?
local function inUse(house: Instance, ladder: Model): boolean
	local upper = house:FindFirstChild("ZoneUpper")
	for _, p in ipairs(Players:GetPlayers()) do
		local root = p.Character and p.Character.PrimaryPart
		if root then
			if upper and upper:IsA("BasePart") and Zones.Contains(upper, root.Position, 0.5) then
				return true
			end
			if LadderService.IsOn(ladder, root.Position) then
				return true
			end
		end
	end
	return false
end

-- Stojí hasič na žebříku (ne na zemi pod ním)?
function LadderService.IsOn(ladder: Model, pos: Vector3): boolean
	local foot = ladder.PrimaryPart
	if not foot then
		return false
	end
	local rel = foot.CFrame:PointToObjectSpace(pos)
	return pos.Y > Config.Ladder.CLIMB_HEIGHT and math.abs(rel.X) < 2 and rel.Z < 2.5 and rel.Z > -3.9
end

local function build(house: Instance, win: BasePart)
	local outward = win.CFrame.ZVector * ((win:GetAttribute("OutZ") or 1) :: number)
	local face = flat(win.Position) + outward * 0.4 -- líc zdi
	local sill = win.Position.Y - win.Size.Y / 2
	local top = sill + 0.3
	local lean = math.rad(Config.Ladder.LEAN_DEG)

	local ladder = Instance.new("Model")
	ladder.Name = "PlacedLadder"

	-- Neviditelný TrussPart, po kterém postava leze; spodek končí pod zemí
	local side = Vector3.yAxis:Cross(outward)
	local up = (Vector3.yAxis * math.cos(lean) - outward * math.sin(lean)).Unit
	local length = math.ceil(top / math.cos(lean) / 2) * 2
	local truss = Instance.new("TrussPart")
	truss.Name = "LadderTruss"
	truss.Size = Vector3.new(2, length, 2)
	truss.CFrame = CFrame.fromMatrix(face + outward * 0.1 + Vector3.yAxis * top - up * (length / 2), side, up)
	truss.Transparency = 1
	truss.CastShadow = false
	truss.Anchored = true
	truss.Parent = ladder
	CollectionService:AddTag(truss, "LadderTruss")

	-- Viditelný žebřík: dva štěříny opřené o zeď a příčle, s přesahem nad parapet
	local base = face + outward * (1.1 + top * math.tan(lean))
	local tip = face + outward * 0.2 + Vector3.yAxis * (sill + Config.Ladder.OVERLAP)
	local k = ModelKit.new(ladder, CFrame.new())
	local foot = k:block("LadderFoot", Vector3.new(1.9, 0.3, 0.5), CFrame.fromMatrix(base + Vector3.new(0, 0.15, 0), side, Vector3.yAxis), Color3.fromRGB(30, 30, 32), Enum.Material.Rubber, { Query = true })
	ladder.PrimaryPart = foot
	for _, s in ipairs({ -1, 1 }) do
		k:tube("Sterin", base + side * (0.75 * s), tip + side * (0.6 * s), 0.2, ALU, METAL)
	end
	local count = math.floor((tip - base).Magnitude / 0.85)
	for i = 1, count - 1 do
		local p = base:Lerp(tip, i / count)
		k:tube("Pricle", p - side * 0.7, p + side * 0.7, 0.13, ALU, METAL, { Shadow = false })
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Odnést žebřík"
	prompt.ObjectText = "Nastavovací žebřík"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 5
	prompt.RequiresLineOfSight = false
	prompt.Parent = foot
	prompt.Triggered:Connect(function(player)
		if inUse(house, ladder) then
			InstructorService.TriggerRule("LADDER_IN_USE", player)
			return
		end
		if not EquipmentService.GiveTool(player, "Zebrik") then
			InstructorService.Notify(player, "Žebřík", "Máte plné ruce. Nejdřív odložte, co nesete (G).")
			return
		end
		ladder:Destroy()
		win:SetAttribute("Ladder", false)
	end)
	ladder.Parent = house
end

local function place(player: Player, pos: Vector3)
	local win = targetNear(pos)
	local house = win and win.Parent
	if not win or not house then
		InstructorService.Notify(player, "Žebřík", "Žebřík se staví pod okno v patře. Klikněte na zem u zdi přímo pod oknem.")
		return
	end
	if win:GetAttribute("Ladder") == true then
		InstructorService.Notify(player, "Žebřík", "Pod tímto oknem už žebřík stojí.")
		return
	end
	local tool = player.Character and player.Character:FindFirstChild("Zebrik")
	if not tool then
		return
	end
	tool:Destroy()
	win:SetAttribute("Ladder", true)
	build(house, win)
	local fire = house:FindFirstChild("KitchenFire")
	if win:GetAttribute("AboveFire") == true and fire and fire:GetAttribute("Active") == true then
		InstructorService.TriggerRule("LADDER_OVER_FIRE")
	end
	InstructorService.LogEvent(string.format("%s ustavil žebřík pod okno v patře.", player.Name))
end

function LadderService.Init()
	Remotes.Get("PlaceEquipment").OnServerEvent:Connect(function(player, kind, cf)
		if kind ~= "Zebrik" or typeof(cf) ~= "CFrame" then
			return
		end
		local root = player.Character and player.Character.PrimaryPart
		if not root or (root.Position - cf.Position).Magnitude > 18 then
			return
		end
		place(player, cf.Position)
	end)
end

return LadderService
