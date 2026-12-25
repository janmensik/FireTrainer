--!strict
-- Správa vybavení, rolet CAS, generování standardizovaných Toolů a výstroje OOP/IDP

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local InstructorService = require(script.Parent:WaitForChild("InstructorService"))
local DistributorBuilder = require(script.Parent:WaitForChild("DistributorBuilder"))

local EquipmentService = {}

local TOOL_DEFS: { [string]: { Color: Color3, Size: Vector3, Desc: string } } = {
	HadiceB = { Color = Color3.fromRGB(235, 235, 235), Size = Vector3.new(1.2, 1.2, 0.6), Desc = "Požární hadice B75, 20 m" },
	HadiceC = { Color = Color3.fromRGB(245, 215, 70), Size = Vector3.new(1.0, 1.0, 0.5), Desc = "Požární hadice C52, 20 m" },
	Rozdelovac = { Color = Color3.fromRGB(190, 35, 35), Size = Vector3.new(0.4, 0.4, 0.4), Desc = "Rozdělovač B-CBC (klikněte na zem a položte)" },
	Proudnice = { Color = Color3.fromRGB(45, 48, 55), Size = Vector3.new(0.45, 0.45, 2.0), Desc = "Kombinovaná proudnice C52" },
	Termokamera = { Color = Color3.fromRGB(230, 110, 20), Size = Vector3.new(0.6, 0.8, 0.9), Desc = "Termokamera (TIC)" },
	Halligan = { Color = Color3.fromRGB(150, 155, 165), Size = Vector3.new(0.3, 0.3, 2.6), Desc = "Páčidlo Halligan" },
	Kuzel = { Color = Color3.fromRGB(245, 105, 20), Size = Vector3.new(1.1, 1.6, 1.1), Desc = "Výstražný kužel (klikněte na zem a položte)" },
	Paska = { Color = Color3.fromRGB(230, 40, 40), Size = Vector3.new(0.6, 0.6, 0.6), Desc = "Vytyčovací páska (klikněte na zem, kde má stát sloupek)" },
	PPV = { Color = Color3.fromRGB(220, 175, 30), Size = Vector3.new(1.6, 1.6, 1.2), Desc = "Přetlakový ventilátor" },
	Zebrik = { Color = Color3.fromRGB(200, 204, 210), Size = Vector3.new(0.3, 0.3, 1.0), Desc = "Nastavovací žebřík (klikněte na zem pod oknem v patře)" },
}

local function addToolPart(
	handle: BasePart,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
)
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = handle.CFrame * offset
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.CanCollide = false
	p.Massless = true
	p.Parent = handle

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = p
	weld.Parent = p
end

local function decorateTool(toolName: string, handle: BasePart)
	if toolName == "Proudnice" then
		handle.Transparency = 1
		-- Hlaveň, pistolová rukojeť, páka uzávěru a spojka Storz
		addToolPart(handle, Vector3.new(1.5, 0.34, 0.34), CFrame.new(0, 0.1, -0.15) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(35, 38, 44), Enum.Material.Metal, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(0.24, 0.6, 0.3), CFrame.new(0, -0.3, 0.1) * CFrame.Angles(math.rad(-15), 0, 0), Color3.fromRGB(28, 30, 34), Enum.Material.Rubber)
		addToolPart(handle, Vector3.new(0.32, 0.44, 0.44), CFrame.new(0, 0.1, -0.82) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(215, 65, 25), Enum.Material.Rubber, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(0.26, 0.42, 0.42), CFrame.new(0, 0.1, 0.72) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(190, 195, 205), Enum.Material.Metal, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(0.36, 0.12, 0.42), CFrame.new(0, 0.35, -0.1), Color3.fromRGB(210, 35, 35), Enum.Material.Metal)
	elseif toolName == "HadiceB" or toolName == "HadiceC" then
		handle.Shape = Enum.PartType.Cylinder
		handle.Material = Enum.Material.Fabric
		addToolPart(handle, Vector3.new(0.62, 0.4, 0.4), CFrame.new(0, 0, 0), Color3.fromRGB(185, 190, 200), Enum.Material.Metal, Enum.PartType.Cylinder)
	elseif toolName == "Kuzel" then
		handle.Transparency = 1
		addToolPart(handle, Vector3.new(1.0, 0.12, 1.0), CFrame.new(0, -0.68, 0), Color3.fromRGB(26, 26, 28), Enum.Material.Rubber)
		addToolPart(handle, Vector3.new(0.5, 0.75, 0.75), CFrame.new(0, -0.35, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 98, 15), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(0.32, 0.56, 0.56), CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(245, 248, 255), Enum.Material.Neon, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(0.45, 0.38, 0.38), CFrame.new(0, 0.42, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 98, 15), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	elseif toolName == "Rozdelovac" then
		handle.Transparency = 1
		DistributorBuilder.Build(handle, CFrame.new(), handle)
	elseif toolName == "Paska" then
		-- Cívka pásky s volným koncem
		handle.Transparency = 1
		addToolPart(handle, Vector3.new(0.3, 0.7, 0.7), CFrame.identity, Color3.fromRGB(214, 34, 34), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(0.31, 0.46, 0.46), CFrame.identity, Color3.fromRGB(245, 245, 245), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(0.33, 0.24, 0.24), CFrame.identity, Color3.fromRGB(40, 42, 46), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(0.28, 0.02, 0.6), CFrame.new(0, 0.34, -0.3), Color3.fromRGB(245, 245, 245), Enum.Material.SmoothPlastic)
	elseif toolName == "Halligan" then
		handle.Material = Enum.Material.Metal
		addToolPart(handle, Vector3.new(0.75, 0.22, 0.22), CFrame.new(0, 0.1, -1.2), Color3.fromRGB(175, 180, 190), Enum.Material.Metal)
		addToolPart(handle, Vector3.new(0.24, 0.55, 0.3), CFrame.new(0, -0.2, 1.2), Color3.fromRGB(175, 180, 190), Enum.Material.Metal)
	elseif toolName == "Zebrik" then
		-- Složené díly žebříku nesené na boku ve směru chůze
		handle.Transparency = 1
		local alu = Color3.fromRGB(200, 204, 210)
		for _, x in ipairs({ -0.6, 0.6 }) do
			addToolPart(handle, Vector3.new(0.18, 0.3, 8), CFrame.new(x, 0, 0), alu, Enum.Material.Metal)
		end
		for z = -3.6, 3.6, 0.9 do
			addToolPart(handle, Vector3.new(1.2, 0.12, 0.12), CFrame.new(0, 0, z), alu, Enum.Material.Metal, Enum.PartType.Cylinder)
		end
	elseif toolName == "Termokamera" then
		addToolPart(handle, Vector3.new(0.44, 0.5, 0.06), CFrame.new(0, 0.05, 0.46), Color3.fromRGB(25, 35, 50), Enum.Material.Neon)
		addToolPart(handle, Vector3.new(0.32, 0.32, 0.2), CFrame.new(0, 0.05, -0.48) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(30, 32, 36), Enum.Material.Metal, Enum.PartType.Cylinder)
	end
end

local function buildToolInstance(toolName: string): Tool
	local def = TOOL_DEFS[toolName]
	local tool = Instance.new("Tool")
	tool.Name = toolName
	tool.ToolTip = def.Desc
	tool.CanBeDropped = false

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = def.Size
	handle.Color = def.Color
	handle.Material = Enum.Material.SmoothPlastic
	handle.CanCollide = false
	handle.Parent = tool

	decorateTool(toolName, handle)

	if toolName == "Proudnice" then
		local tip = Instance.new("Attachment")
		tip.Name = "TipAttachment"
		tip.Position = Vector3.new(0, 0, -def.Size.Z / 2)
		tip.Parent = handle

		tool:SetAttribute("AttachedSocketId", "")
		tool:SetAttribute("NozzleOpen", false)
		tool:SetAttribute("FlowSetting", Config.Water.DEFAULT_FLOW)
		tool:SetAttribute("Pattern", Config.NozzlePatterns.COMPACT)
		tool:SetAttribute("EffectivePressure", 0)
		tool:SetAttribute("EffectiveFlow", 0)
		tool:SetAttribute("RecoilForce", 0)
		tool:SetAttribute("BracedByUserId", 0)
	end

	return tool
end

function EquipmentService.GiveTool(player: Player, toolName: string)
	if not TOOL_DEFS[toolName] then
		return
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	local char = player.Character
	if not backpack then
		return
	end
	if backpack:FindFirstChild(toolName) or (char and char:FindFirstChild(toolName)) then
		return
	end

	local tool = buildToolInstance(toolName)
	tool.Parent = backpack
end

-- IDP na záda (plná láhev, maska zatím visí na prsou) nebo jeho odložení
function EquipmentService.SetScba(player: Player, worn: boolean)
	player:SetAttribute("ScbaMaskOn", false)
	player:SetAttribute("HasSCBA", worn)
	if worn then
		player:SetAttribute("ScbaAirBar", Config.SCBA.MAX_PRESSURE_BAR)
	end
end

function EquipmentService.ApplyGear(player: Player, gearType: string)
	if gearType == "PPE" then
		local current = player:GetAttribute("HasPPE") == true
		player:SetAttribute("HasPPE", not current)
	elseif gearType == "SCBA" then
		local current = player:GetAttribute("HasSCBA") == true
		EquipmentService.SetScba(player, not current)
	elseif gearType == "Vest" then
		local current = player:GetAttribute("HasVest") == true
		player:SetAttribute("HasVest", not current)
	else
		EquipmentService.GiveTool(player, gearType)
	end
end

-- Propojí ProximityPrompty na roletách CAS
function EquipmentService.BindCasShutters(casModel: Model)
	for _, desc in ipairs(casModel:GetDescendants()) do
		if CollectionService:HasTag(desc, "CAS_Shutter") then
			local prompt = desc:FindFirstChildOfClass("ProximityPrompt")
			local cat = desc:GetAttribute("Category")
			if prompt then
				prompt.Triggered:Connect(function(player)
					if cat == "Hoses" then
						EquipmentService.GiveTool(player, "HadiceB")
						EquipmentService.GiveTool(player, "HadiceC")
						EquipmentService.GiveTool(player, "Rozdelovac")
						EquipmentService.GiveTool(player, "Proudnice")
					elseif cat == "Tech" then
						EquipmentService.GiveTool(player, "Termokamera")
						EquipmentService.GiveTool(player, "Halligan")
						EquipmentService.GiveTool(player, "Kuzel")
						EquipmentService.GiveTool(player, "Paska")
						EquipmentService.GiveTool(player, "PPV")
						local active = Workspace:FindFirstChild("ActiveScenario")
						if active and active:FindFirstChild("ScenarioHouse") then
							EquipmentService.GiveTool(player, "Zebrik")
						end
					end
				end)
			end
		elseif CollectionService:HasTag(desc, "CAS_LockerPPE") then
			local prompt = desc:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt.Triggered:Connect(function(player)
					player:SetAttribute("HasPPE", true)
					player:SetAttribute("HasVest", true)
					local worn = player:GetAttribute("HasSCBA") == true
					EquipmentService.SetScba(player, not worn)
					InstructorService.Notify(
						player,
						"Výstroj",
						if worn
							then "IDP odložen do skříně CAS."
							else "IDP je na zádech, maska visí na prsou. Klávesou M ji nasadíte a začnete dýchat z přístroje."
					)
				end)
			end
		end
	end
end

function EquipmentService.Init()
	Players.PlayerAdded:Connect(function(player)
		player:SetAttribute("HasPPE", true) -- výchozí základní zásahový oděv
		player:SetAttribute("HasSCBA", false)
		player:SetAttribute("ScbaMaskOn", false)
		player:SetAttribute("ScbaAirBar", Config.SCBA.MAX_PRESSURE_BAR)
		player:SetAttribute("HasVest", false)
	end)

	Remotes.Get("ToggleScbaMask").OnServerEvent:Connect(function(player)
		if player:GetAttribute("HasSCBA") ~= true then
			InstructorService.Notify(player, "IDP", "Nejdřív si vezměte IDP z výstrojní skříně CAS.")
			return
		end
		player:SetAttribute("ScbaMaskOn", player:GetAttribute("ScbaMaskOn") ~= true)
	end)

	Remotes.Get("EquipGear").OnServerEvent:Connect(function(player, gearType)
		if typeof(gearType) ~= "string" then
			return
		end
		EquipmentService.ApplyGear(player, gearType)
	end)
end

return EquipmentService
