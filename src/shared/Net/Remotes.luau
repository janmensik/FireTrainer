--!strict
-- Jednotná registrace a přístup ke všem RemoteEventům aplikace FireTrainer v2

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

local REMOTE_NAMES = {
	"SelectRole",
	"SelectScenario",
	"LobbyAction",
	"ToggleCasFeature",
	"DriveAction",
	"EquipGear",
	"CasLocker",
	"DropTool",
	"ToggleScbaMask",
	"PlaceEquipment",
	"SocketAction",
	"DropHoseEnd",
	"UpdatePumpControl",
	"UpdateNozzleControl",
	"AimNozzle",
	"SetBraceTarget",
	"UseExtinguisher",
	"LayVictim",
	"StretcherMove",
	"InteractHazardPoint",
	"RadioAction",
	"BinocularsSpot",
	"InstructorToast",
	"HoseSync",
	"WaterBeamFeedback",
}

function Remotes.GetFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild("Remotes")
	if existing and existing:IsA("Folder") then
		return existing
	end
	if RunService:IsServer() then
		local folder = Instance.new("Folder")
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
		for _, name in ipairs(REMOTE_NAMES) do
			local ev = Instance.new("RemoteEvent")
			ev.Name = name
			ev.Parent = folder
		end
		return folder
	else
		return ReplicatedStorage:WaitForChild("Remotes") :: Folder
	end
end

function Remotes.Get(name: string): RemoteEvent
	local folder = Remotes.GetFolder()
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
