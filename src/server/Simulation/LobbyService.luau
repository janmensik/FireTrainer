--!strict
-- Úvodní menu na serveru: sestavení družstva 1+5, volba scénáře a společné zahájení zásahu

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arrival = require(Shared:WaitForChild("Arrival"))
local ScenarioCatalog = require(Shared:WaitForChild("ScenarioCatalog"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script.Parent.Parent:WaitForChild("Core")
local RoleService = require(Core:WaitForChild("RoleService"))
local EquipmentService = require(Core:WaitForChild("EquipmentService"))

local DriveService = require(script.Parent:WaitForChild("DriveService"))
local ScenarioService = require(script.Parent:WaitForChild("ScenarioService"))
local CasualtyService = require(script.Parent:WaitForChild("CasualtyService"))

local LobbyService = {}

local RESTART_COOLDOWN = 3.0
local lastStart = -RESTART_COOLDOWN

-- Nová postava bez vybavení z minulého zásahu sedí v kabině CAS; na koho nezbylo místo, čeká u místa zásahu
local function deploy(player: Player, index: number)
	EquipmentService.SetScba(player, false)
	player:LoadCharacterAsync()
	local char = player.Character
	local spawnPad = Workspace:FindFirstChildOfClass("SpawnLocation")
	if char and spawnPad then
		local column, row = (index - 1) % 3, (index - 1) // 3
		char:PivotTo(spawnPad.CFrame * CFrame.new((column - 1) * 2.6, 3.5, row * 3 - 1.5))
	end
	DriveService.Board(player, DriveService.IsPlannedDriver(player, index))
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
	ScenarioService.Begin(info, true)
	for i, player in ipairs(team) do
		task.spawn(deploy, player, i)
	end
end

-- Po Game Over: pokračovat ve stejném zásahu, nebo zpět na výběr scénáře
local function afterGameOver(player: Player, action: string)
	local simState = ReplicatedStorage:FindFirstChild("SimulationState")
	if not simState or simState:GetAttribute("GameOver") ~= true or not RoleService.CanCommand(player) then
		return
	end
	if action == "ToLobby" then
		ScenarioService.ReturnToLobby()
		-- Nová postava stojí na běžném místě nástupu, scéna už je jen kulisa za menu
		for _, member in ipairs(Players:GetPlayers()) do
			EquipmentService.SetScba(member, false)
			task.spawn(function()
				member:LoadCharacterAsync()
			end)
		end
	else
		simState:SetAttribute("GameOver", false)
		CasualtyService.ReviveFallen()
	end
end

function LobbyService.Init()
	Remotes.Get("LobbyAction").OnServerEvent:Connect(function(player, action, id, variant)
		if action == "LeaveRole" then
			RoleService.Release(player)
		elseif action == "Join" then
			-- Připojení k už běžícímu zásahu
			RoleService.AutoFill(player)
			CasualtyService.Join(player)
			if Arrival.EnRoute() then
				DriveService.Board(player, false)
			end
		elseif action == "Continue" or action == "ToLobby" then
			afterGameOver(player, action)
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
