--!strict
-- Dynamická správa rolí 1+5 (VZ, S, H1, H2, H3, H4)
-- Neobsazené role automaticky odemykají své funkce všem hráčům (funguje 1 až 6 hráčů)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RoleCatalog = require(Shared:WaitForChild("RoleCatalog"))
local Types = require(Shared:WaitForChild("Types"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local RoleService = {}

local assignedRoles: { [Types.RoleId]: Player? } = {}

local function syncRoleFolder()
	local folder = ReplicatedStorage:FindFirstChild("RoleAssignments")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "RoleAssignments"
		folder.Parent = ReplicatedStorage
	end
	for _, roleId in ipairs(RoleCatalog.Order) do
		local holder = assignedRoles[roleId]
		folder:SetAttribute(roleId, if holder then holder.Name else "")
	end
end

function RoleService.GetPlayerRole(player: Player): Types.RoleId?
	local r = player:GetAttribute("Role")
	if typeof(r) == "string" and RoleCatalog.Roles[r :: Types.RoleId] then
		return r :: Types.RoleId
	end
	return nil
end

function RoleService.AssignRole(player: Player, roleId: Types.RoleId): boolean
	if not RoleCatalog.Roles[roleId] then
		return false
	end

	-- Zkontrolujeme, zda roli už nedrží jiný aktivní hráč
	local currentHolder = assignedRoles[roleId]
	if currentHolder and currentHolder ~= player and currentHolder.Parent == Players then
		return false
	end

	-- Uvolníme předchozí roli hráče
	local prev = RoleService.GetPlayerRole(player)
	if prev and assignedRoles[prev] == player then
		assignedRoles[prev] = nil
	end

	assignedRoles[roleId] = player
	player:SetAttribute("Role", roleId)
	syncRoleFolder()
	if player.Character then
		RoleService.UpdateCharacterBillboard(player, player.Character)
	end
	return true
end

-- Hráč se vzdá funkce v družstvu (úvodní menu)
function RoleService.Release(player: Player)
	local prev = RoleService.GetPlayerRole(player)
	if prev and assignedRoles[prev] == player then
		assignedRoles[prev] = nil
	end
	player:SetAttribute("Role", nil)
	syncRoleFolder()
	if player.Character then
		RoleService.UpdateCharacterBillboard(player, player.Character)
	end
end

-- Kdo si funkci nevybral, dostane první volnou. V družstvu 1+5 jich je šest, další hráči jsou záloha.
function RoleService.AutoFill(player: Player)
	if RoleService.GetPlayerRole(player) then
		return
	end
	for _, roleId in ipairs(RoleCatalog.Order) do
		if not assignedRoles[roleId] then
			RoleService.AssignRole(player, roleId)
			return
		end
	end
end

-- Scénář volí a spouští velitel zásahu; dokud družstvo velitele nemá, může to kdokoli
function RoleService.CanCommand(player: Player): boolean
	local commander = assignedRoles.VZ
	return commander == nil or commander == player
end

function RoleService.UpdateCharacterBillboard(player: Player, char: Model)
	local head = char:FindFirstChild("Head") or char:WaitForChild("Head", 5)
	if not head or not head:IsA("BasePart") then
		return
	end

	local existing = head:FindFirstChild("RoleBillboard")
	if existing then
		existing:Destroy()
	end

	local roleId = RoleService.GetPlayerRole(player)
	local info = if roleId then RoleCatalog.Roles[roleId] else nil
	local title = if info then info.Title else "Hasič (nepřiřazeno)"
	if player:GetAttribute("Down") == true then
		title ..= " (padl)"
	end
	local accentColor = if info then info.Color else Color3.fromRGB(160, 165, 175)

	local bb = Instance.new("BillboardGui")
	bb.Name = "RoleBillboard"
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(220, 38)
	bb.StudsOffset = Vector3.new(0, 2.8, 0)
	bb.MaxDistance = 80
	bb.AlwaysOnTop = false
	bb.Parent = head

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(20, 23, 28)
	bg.BackgroundTransparency = 0.2
	bg.BorderSizePixel = 0
	bg.Parent = bb

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = accentColor
	stroke.Thickness = 2
	stroke.Parent = bg

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -12, 1, -6)
	label.Position = UDim2.fromOffset(6, 3)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = title
	label.TextColor3 = Color3.fromRGB(245, 247, 250)
	label.TextScaled = true
	label.Parent = bg
end

-- Každá role smí vykonávat všechny úkoly (role slouží jen pro přehlednost v družstvu)
function RoleService.CanPerform(_player: Player, _domain: string): boolean
	return true
end

function RoleService.Init()
	syncRoleFolder()

	Remotes.Get("SelectRole").OnServerEvent:Connect(function(player, roleId)
		if typeof(roleId) ~= "string" then
			return
		end
		RoleService.AssignRole(player, roleId :: Types.RoleId)
	end)

	local function onPlayerAdded(player: Player)
		player.CharacterAdded:Connect(function(char)
			task.defer(RoleService.UpdateCharacterBillboard, player, char)
		end)
		player.CharacterAppearanceLoaded:Connect(function(char)
			RoleService.UpdateCharacterBillboard(player, char)
		end)
		if player.Character then
			RoleService.UpdateCharacterBillboard(player, player.Character)
		end
	end

	for _, existingPlayer in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, existingPlayer)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)

	Players.PlayerRemoving:Connect(function(player)
		local prev = RoleService.GetPlayerRole(player)
		if prev and assignedRoles[prev] == player then
			assignedRoles[prev] = nil
			syncRoleFolder()
		end
	end)
end

return RoleService
