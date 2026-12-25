--!strict
-- Úvodní menu na serveru: sestavení družstva 1+5, volba scénáře a společné zahájení zásahu

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ScenarioCatalog = require(Shared:WaitForChild("ScenarioCatalog"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local RoleService = require(Core:WaitForChild("RoleService"))
local EquipmentService = require(Core:WaitForChild("EquipmentService"))

local ScenarioService = require(script.Parent:WaitForChild("ScenarioService"))

local LobbyService = {}

local RESTART_COOLDOWN = 3.0
local lastStart = -RESTART_COOLDOWN

-- Nová postava bez vybavení z minulého zásahu; hasiči nastoupí vedle sebe u místa příjezdu
local function deploy(player: Player, index: number)
	EquipmentService.SetScba(player, false)
	player:LoadCharacterAsync()
	local char = player.Character
	local spawnPad = Workspace:FindFirstChildOfClass("SpawnLocation")
	if char and spawnPad then
		local column, row = (index - 1) % 3, (index - 1) // 3
		char:PivotTo(spawnPad.CFrame * CFrame.new((column - 1) * 2.6, 3.5, row * 3 - 1.5))
	end
end

local function start()
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	local info = simState and ScenarioCatalog.Find(simState:GetAttribute("PickedId"), simState:GetAttribute("PickedVariant"))
	if not info or os.clock() - lastStart < RESTART_COOLDOWN then
		return
	end
	lastStart = os.clock()
	local team = Players:GetPlayers()
	for _, player in ipairs(team) do
		RoleService.AutoFill(player)
	end
	ScenarioService.Begin(info)
	for i, player in ipairs(team) do
		task.spawn(deploy, player, i)
	end
end

function LobbyService.Init()
	Remotes.Get("LobbyAction").OnServerEvent:Connect(function(player, action, id, variant)
		if action == "LeaveRole" then
			RoleService.Release(player)
		elseif action == "Join" then
			-- Připojení k už běžícímu zásahu
			RoleService.AutoFill(player)
		elseif action == "Pick" and RoleService.CanCommand(player) then
			local simState = ReplicatedStorage:FindFirstChild("SimulationState")
			local info = ScenarioCatalog.Find(id, variant)
			if simState and info then
				simState:SetAttribute("PickedId", info.Id)
				simState:SetAttribute("PickedVariant", info.Variant)
			end
		elseif action == "Start" and RoleService.CanCommand(player) then
			start()
		end
	end)
end

return LobbyService
