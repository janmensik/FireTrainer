--!strict
-- Nošení zraněné osoby: paže hasiče v náruči nebo při tažení (u všech hráčů) a klávesa G pro položení.
-- Způsob nošení určuje server atributem CarryMode na postavě (GarageService).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local CarryController = {}

type ArmPose = { Shoulder: CFrame, Elbow: CFrame }

-- Natočení pravé paže, levá je zrcadlová
local function pose(shoulderX: number, inward: number, elbowX: number): { [string]: ArmPose }
	local result: { [string]: ArmPose } = {}
	for side, s in pairs({ Right = 1, Left = -1 }) do
		result[side] = {
			Shoulder = CFrame.Angles(math.rad(shoulderX), 0, math.rad(-inward * s)),
			Elbow = CFrame.Angles(math.rad(elbowX), 0, 0),
		}
	end
	return result
end

local POSES: { [string]: { [string]: ArmPose } } = {
	Arms = pose(28, 0, 62), -- předloktí vodorovně před tělem
	Drag = pose(-42, 18, 8), -- paže natažené dozadu k zápěstím tažené osoby
}

-- Hlava a záda osoby jsou v pravé ruce, ta je proto zvednutá výš
POSES.Arms.Right.Elbow = CFrame.Angles(math.rad(90), 0, 0)

local player = Players.LocalPlayer

local function carryMode(p: Player): string?
	local mode = p.Character and p.Character:GetAttribute("CarryMode")
	return if typeof(mode) == "string" then mode else nil
end

-- Kloub paže: starší postavy mají Motor6D, novější AnimationConstraint. Animace oba každý snímek přepíše
local function setJoint(char: Model, limb: string, joint: string, turn: CFrame)
	local part = char:FindFirstChild(limb)
	local j = part and part:FindFirstChild(joint)
	if j and (j:IsA("Motor6D") or j:IsA("AnimationConstraint")) then
		(j :: any).Transform = turn
	end
end

function CarryController.Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CarryGui"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -78)
	hint.Size = UDim2.fromOffset(430, 30)
	hint.BackgroundColor3 = Theme.Colors.BgDark
	hint.BackgroundTransparency = 0.2
	hint.Font = Enum.Font.SourceSansBold
	hint.TextSize = 16
	hint.TextColor3 = Theme.Colors.TextMain
	hint.Visible = false
	hint.Parent = gui
	Theme.Corner(hint, 6)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.G and carryMode(player) then
			Remotes.Get("LayVictim"):FireServer()
		end
	end)

	RunService.PreSimulation:Connect(function()
		for _, p in ipairs(Players:GetPlayers()) do
			local char, mode = p.Character, carryMode(p)
			local arms = if mode then POSES[mode] else nil
			if char and arms then
				for side, arm in pairs(arms) do
					setJoint(char, side .. "UpperArm", side .. "Shoulder", arm.Shoulder)
					setJoint(char, side .. "LowerArm", side .. "Elbow", arm.Elbow)
				end
			end
		end
		local mine = carryMode(player)
		hint.Visible = mine ~= nil
		if mine then
			hint.Text = (if mine == "Drag" then "Táhnete osobu" else "Nesete osobu") .. " k vozu záchranné služby  |  G položit na zem"
		end
	end)
end

return CarryController
