--!strict
-- Ovládání pokládaných nástrojů (rozdělovač, kužel, páska, ventilátor PPV, žebřík)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local HandToolController = {}

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local PLACEABLE: { [string]: boolean } = {
	Rozdelovac = true,
	Kuzel = true,
	Paska = true,
	PPV = true,
	Zebrik = true,
	Dekontaminace = true,
}

function HandToolController.Init()
	local placeEvent = Remotes.Get("PlaceEquipment")

	local function bindChar(char: Model)
		char.ChildAdded:Connect(function(child)
			if child:IsA("Tool") and PLACEABLE[child.Name] then
				child.Activated:Connect(function()
					local hit = mouse.Hit
					local hrp = char.PrimaryPart
					if hrp and (hit.Position - hrp.Position).Magnitude <= 16 then
						-- Natočíme pokládaný objekt směrem od hráče
						local look = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
						local cf = CFrame.lookAt(hit.Position, hit.Position + look)
						placeEvent:FireServer(child.Name, cf)
					end
				end)
			end
		end)
	end

	if player.Character then
		bindChar(player.Character)
	end
	player.CharacterAdded:Connect(bindChar)
end

return HandToolController
