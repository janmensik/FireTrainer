--!strict
-- Obsluha interakcí se sockety (Walk-and-Lay připojování hadic, ventily rozdělovače, položení koncovky)

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local HoseCarryController = {}

local player = Players.LocalPlayer

function HoseCarryController.Init()
	local socketAction = Remotes.Get("SocketAction")
	local dropEvent = Remotes.Get("DropHoseEnd")

	ProximityPromptService.PromptTriggered:Connect(function(prompt, triggerPlayer)
		if triggerPlayer ~= player then
			return
		end
		local part = prompt.Parent
		if not part or not CollectionService:HasTag(part, "WaterSocket") then
			return
		end
		local socketId = part:GetAttribute("SocketId")
		if typeof(socketId) ~= "string" then
			return
		end

		local char = player.Character
		local heldTool = char and char:FindFirstChildOfClass("Tool")
		local connected = (part:GetAttribute("ConnectedHoseId") or "") :: string
		local kind = part:GetAttribute("SocketKind")

		if heldTool and (heldTool.Name == "HadiceB" or heldTool.Name == "HadiceC") then
			socketAction:FireServer(socketId, "AttachHose")
		elseif
			heldTool
			and heldTool.Name == "Proudnice"
			and (kind == "C_Out" or kind == "C_In")
			-- Výtok rozdělovače s připojenou hadicí ovládá ventil i s proudnicí v ruce
			and (connected == "" or string.sub(socketId, 1, 8) == "HOSE_END")
		then
			socketAction:FireServer(socketId, "AttachNozzle")
		elseif connected ~= "" or kind == "C_Out" or kind == "B_Out" then
			-- Přepnutí ventilu na rozdělovači / hydrantu
			socketAction:FireServer(socketId, "ToggleValve")
		end
	end)

	-- Klávesa G položí volný konec právě nesené hadice na zem
	UserInputService.InputBegan:Connect(function(input, gp)
		if gp then
			return
		end
		if input.KeyCode == Enum.KeyCode.G then
			local char = player.Character
			if char and char.PrimaryPart then
				dropEvent:FireServer(char.PrimaryPart.Position)
			end
		end
	end)
end

return HoseCarryController
