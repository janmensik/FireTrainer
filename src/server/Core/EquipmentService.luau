--!strict
-- Vybavení CAS po jednotlivých kusech (sklad v roletách, odložení na zem), výroba nástrojů a výstroj OOP/IDP

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local EquipmentCatalog = require(Shared:WaitForChild("EquipmentCatalog"))
local Ground = require(Shared:WaitForChild("Ground"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local InstructorService = require(script.Parent:WaitForChild("InstructorService"))
local DistributorBuilder = require(script.Parent:WaitForChild("DistributorBuilder"))
local HandToolBuilder = require(script.Parent:WaitForChild("HandToolBuilder"))

local EquipmentService = {}

-- Nese hráč konec hadice? Doplní HoseService, i konec hadice je jedna věc v rukou
EquipmentService.CarriesHose = nil :: ((player: Player) -> boolean)?

-- Vybavení, které na zemi hned funguje (rozdělovač se spojkami, ventilátor s vypínačem).
-- Doplní ho služba, která ho staví; ostatní kusy leží jako obyčejný předmět
EquipmentService.Placers = {} :: { [string]: (cf: CFrame) -> () }

local SHUTTER_REACH = 14 -- studs od rolety, odkud lze brát a vracet vybavení
local ROOF_HEIGHT = 9.5 -- studs nad vozovkou, výš než tohle je tělo hasiče jen na střeše CAS

local TOOL_DEFS: { [string]: { Color: Color3, Size: Vector3, Desc: string } } = {
	HadiceB = { Color = Color3.fromRGB(235, 235, 235), Size = Vector3.new(0.38, 1.3, 1.3), Desc = "Požární hadice B75, 20 m" },
	HadiceC = { Color = Color3.fromRGB(245, 215, 70), Size = Vector3.new(0.29, 1.12, 1.12), Desc = "Požární hadice C52, 20 m" },
	Rozdelovac = { Color = Color3.fromRGB(190, 35, 35), Size = Vector3.new(0.4, 0.4, 0.4), Desc = "Rozdělovač B-CBC (klikněte na zem a položte)" },
	Proudnice = { Color = Color3.fromRGB(45, 48, 55), Size = Vector3.new(0.45, 0.45, 2.0), Desc = "Kombinovaná proudnice C52" },
	Prechod = { Color = Color3.fromRGB(196, 200, 205), Size = Vector3.new(0.6, 0.6, 0.8), Desc = "Přechod B-C (připojte na konec hadice B)" },
	HasiciPrasek = { Color = Color3.fromRGB(200, 24, 24), Size = Vector3.new(0.65, 1.95, 0.65), Desc = "Práškový hasicí přístroj 6 kg (držte levé tlačítko a miřte na spodek plamenů)" },
	HasiciCO2 = { Color = Color3.fromRGB(200, 24, 24), Size = Vector3.new(0.55, 2.28, 0.55), Desc = "Hasicí přístroj CO2 5 kg (držte levé tlačítko a miřte na spodek plamenů)" },
	Termokamera = { Color = Color3.fromRGB(230, 110, 20), Size = Vector3.new(0.6, 0.8, 0.9), Desc = "Termokamera (TIC)" },
	Dalekohled = { Color = Color3.fromRGB(34, 36, 40), Size = Vector3.new(0.9, 0.4, 0.7), Desc = "Dalekohled (držte LMB nebo Q pro přiblížení)" },
	DetektorPlynu = { Color = Color3.fromRGB(235, 190, 25), Size = Vector3.new(0.45, 0.85, 0.25), Desc = "Detektor plynů (% DMV / LEL)" },
	Halligan = { Color = Color3.fromRGB(150, 155, 165), Size = Vector3.new(0.3, 0.3, 2.6), Desc = "Páčidlo Halligan" },
	Kuzel = { Color = Color3.fromRGB(245, 105, 20), Size = Vector3.new(1.1, 1.6, 1.1), Desc = "Výstražný kužel (klikněte na zem a položte)" },
	Klin = { Color = Color3.fromRGB(240, 195, 25), Size = Vector3.new(0.8, 0.5, 0.9), Desc = "Zakládací klíny pod kola CAS i dalších vozidel (U u kola)" },
	Paska = { Color = Color3.fromRGB(230, 40, 40), Size = Vector3.new(0.6, 0.6, 0.6), Desc = "Vytyčovací páska (klikněte na zem, kde má stát sloupek)" },
	PPV = { Color = Color3.fromRGB(220, 175, 30), Size = Vector3.new(1.6, 1.6, 1.2), Desc = "Přetlakový ventilátor" },
	Ucpavka = { Color = Color3.fromRGB(190, 40, 36), Size = Vector3.new(1.8, 0.16, 1.4), Desc = "Rychloucpávka kanálové vpusti (použijte přímo u vpusti)" },
	TesniciKlin = { Color = Color3.fromRGB(220, 160, 25), Size = Vector3.new(0.9, 0.5, 0.6), Desc = "Těsnicí klín / bandáž (provizorní zastavení úniku)" },
	Dekontaminace = { Color = Color3.fromRGB(235, 195, 25), Size = Vector3.new(2.2, 1.3, 1.5), Desc = "Improvizované dekontaminační stanoviště (klikněte na zem na hranici zóny)" },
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
		HandToolBuilder.Proudnice(handle)
	elseif toolName == "HadiceB" or toolName == "HadiceC" then
		HandToolBuilder.HadiceVKotouci(handle, if toolName == "HadiceB" then 0.27 else 0.2)
	elseif toolName == "Kuzel" then
		handle.Transparency = 1
		addToolPart(handle, Vector3.new(1.0, 0.12, 1.0), CFrame.new(0, -0.68, 0), Color3.fromRGB(26, 26, 28), Enum.Material.Rubber)
		addToolPart(handle, Vector3.new(0.5, 0.75, 0.75), CFrame.new(0, -0.35, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 98, 15), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(0.32, 0.56, 0.56), CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(245, 248, 255), Enum.Material.Neon, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(0.45, 0.38, 0.38), CFrame.new(0, 0.42, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 98, 15), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	elseif toolName == "Klin" then
		-- Dva žluté zakládací klíny s černou gumovou základnou
		handle.Transparency = 1
		local yellow = Color3.fromRGB(240, 195, 25)
		local dark = Color3.fromRGB(26, 27, 30)
		for _, x in ipairs({ -0.24, 0.24 }) do
			addToolPart(handle, Vector3.new(0.36, 0.08, 0.72), CFrame.new(x, -0.18, 0), dark, Enum.Material.Rubber)
			addToolPart(handle, Vector3.new(0.34, 0.16, 0.52), CFrame.new(x, -0.06, -0.08), yellow, Enum.Material.SmoothPlastic)
			addToolPart(handle, Vector3.new(0.34, 0.16, 0.30), CFrame.new(x, 0.08, -0.18), yellow, Enum.Material.SmoothPlastic)
		end
		addToolPart(handle, Vector3.new(0.56, 0.08, 0.08), CFrame.new(0, 0.2, -0.22), dark, Enum.Material.Metal)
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
		handle.Transparency = 1
		HandToolBuilder.Halligan(handle)
	elseif toolName == "HasiciPrasek" or toolName == "HasiciCO2" then
		handle.Transparency = 1
		HandToolBuilder.HasiciPristroj(handle, toolName == "HasiciCO2")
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
	elseif toolName == "Ucpavka" then
		-- Pružná deska s madlem
		handle.Material = Enum.Material.Rubber
		addToolPart(handle, Vector3.new(0.8, 0.12, 0.12), CFrame.new(0, 0.2, 0), Color3.fromRGB(30, 31, 34), Enum.Material.SmoothPlastic)
	elseif toolName == "Dekontaminace" then
		-- Velká žlutočervená bedna dekontaminační soupravy
		handle.Transparency = 1
		local yellow = Color3.fromRGB(235, 195, 25)
		local red = Color3.fromRGB(205, 34, 30)
		local dark = Color3.fromRGB(34, 36, 40)
		addToolPart(handle, Vector3.new(2.2, 0.95, 1.45), CFrame.new(0, -0.15, 0), yellow, Enum.Material.SmoothPlastic)
		addToolPart(handle, Vector3.new(2.3, 0.28, 1.55), CFrame.new(0, 0.45, 0), red, Enum.Material.SmoothPlastic)
		for _, x in ipairs({ -0.7, 0.7 }) do
			addToolPart(handle, Vector3.new(0.18, 0.96, 1.5), CFrame.new(x, -0.15, 0), red, Enum.Material.SmoothPlastic)
		end
		for _, s in ipairs({ -1, 1 }) do
			addToolPart(handle, Vector3.new(0.1, 0.2, 0.6), CFrame.new(s * 1.15, 0.05, 0), dark, Enum.Material.Metal)
		end
	elseif toolName == "Prechod" then
		-- Hliníková redukce Storz: vzadu spojka B, vpředu (-Z) menší spojka C
		handle.Transparency = 1
		local alu, steel = Color3.fromRGB(196, 200, 205), Color3.fromRGB(150, 155, 163)
		local axis = CFrame.Angles(0, math.rad(90), 0)
		for _, r in ipairs({ { 0.27, 0.22, 0.6, steel }, { 0.08, 0.2, 0.46, alu }, { -0.1, 0.2, 0.36, alu }, { -0.28, 0.2, 0.44, steel } }) do
			addToolPart(handle, Vector3.new(r[2] :: number, r[3] :: number, r[3] :: number), CFrame.new(0, 0, r[1] :: number) * axis, r[4] :: Color3, Enum.Material.Metal, Enum.PartType.Cylinder)
		end
	elseif toolName == "PPV" then
		-- Kolo ventilátoru v rámu s madlem
		handle.Transparency = 1
		local frame = Color3.fromRGB(32, 34, 38)
		addToolPart(handle, Vector3.new(0.7, 1.4, 1.4), CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(235, 180, 25), Enum.Material.Metal, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(0.74, 0.44, 0.44), CFrame.Angles(0, math.rad(90), 0), frame, Enum.Material.Metal, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(1.6, 0.12, 1.1), CFrame.new(0, -0.74, 0), frame, Enum.Material.Metal)
		addToolPart(handle, Vector3.new(1.6, 0.12, 0.12), CFrame.new(0, 0.76, 0), frame, Enum.Material.Metal)
		for _, x in ipairs({ -0.76, 0.76 }) do
			addToolPart(handle, Vector3.new(0.1, 1.5, 0.12), CFrame.new(x, 0, 0), frame, Enum.Material.Metal)
		end
	elseif toolName == "Termokamera" then
		-- Ruční termokamera s pistolovou rukojetí
		handle.Transparency = 1
		local body = Color3.fromRGB(230, 115, 22)
		local dark = Color3.fromRGB(28, 30, 34)
		addToolPart(handle, Vector3.new(0.52, 0.44, 0.58), CFrame.new(0, 0.18, 0), body, Enum.Material.SmoothPlastic)
		addToolPart(handle, Vector3.new(0.46, 0.36, 0.04), CFrame.new(0, 0.18, 0.31), dark, Enum.Material.SmoothPlastic)
		addToolPart(handle, Vector3.new(0.38, 0.28, 0.03), CFrame.new(0, 0.18, 0.33), Color3.fromRGB(40, 88, 130), Enum.Material.Neon)
		addToolPart(handle, Vector3.new(0.24, 0.32, 0.32), CFrame.new(0, 0.18, -0.36) * CFrame.Angles(0, math.rad(90), 0), dark, Enum.Material.Metal, Enum.PartType.Cylinder)
		addToolPart(handle, Vector3.new(0.22, 0.52, 0.26), CFrame.new(0, -0.24, 0.12) * CFrame.Angles(math.rad(-15), 0, 0), dark, Enum.Material.Rubber)
	elseif toolName == "Dalekohled" then
		handle.Transparency = 1
		local dark, lens = Color3.fromRGB(30, 32, 36), Color3.fromRGB(60, 120, 160)
		local axis = CFrame.Angles(0, math.rad(90), 0)
		for _, x in ipairs({ -0.24, 0.24 }) do
			addToolPart(handle, Vector3.new(0.65, 0.28, 0.28), CFrame.new(x, 0, 0) * axis, dark, Enum.Material.Metal, Enum.PartType.Cylinder)
			addToolPart(handle, Vector3.new(0.06, 0.24, 0.24), CFrame.new(x, 0, -0.34) * axis, lens, Enum.Material.Glass, Enum.PartType.Cylinder)
		end
		addToolPart(handle, Vector3.new(0.28, 0.1, 0.14), CFrame.new(0, 0.04, 0.05), dark, Enum.Material.Metal)
	elseif toolName == "DetektorPlynu" then
		handle.Transparency = 1
		addToolPart(handle, Vector3.new(0.44, 0.82, 0.24), CFrame.identity, Color3.fromRGB(235, 190, 25), Enum.Material.SmoothPlastic)
		addToolPart(handle, Vector3.new(0.32, 0.28, 0.04), CFrame.new(0, 0.16, 0.13), Color3.fromRGB(30, 52, 42), Enum.Material.Neon)
		addToolPart(handle, Vector3.new(0.34, 0.14, 0.26), CFrame.new(0, 0.46, 0), Color3.fromRGB(32, 34, 38), Enum.Material.Metal)
	elseif toolName == "TesniciKlin" then
		-- Zkosený gumový těsnicí klín s červeným upínacím popruhem (bez překrývajících se ploch)
		handle.Transparency = 1
		local yellow = Color3.fromRGB(228, 178, 28)
		local red = Color3.fromRGB(196, 32, 28)
		local dark = Color3.fromRGB(30, 32, 36)
		addToolPart(handle, Vector3.new(0.9, 0.16, 0.68), CFrame.new(0, -0.08, 0), yellow, Enum.Material.Rubber)
		addToolPart(handle, Vector3.new(0.62, 0.14, 0.68), CFrame.new(-0.14, 0.07, 0), yellow, Enum.Material.Rubber)
		addToolPart(handle, Vector3.new(0.32, 0.12, 0.68), CFrame.new(-0.29, 0.20, 0), yellow, Enum.Material.Rubber)
		addToolPart(handle, Vector3.new(0.18, 0.44, 0.76), CFrame.new(-0.1, 0.02, 0), red, Enum.Material.Fabric)
		addToolPart(handle, Vector3.new(0.12, 0.14, 0.44), CFrame.new(-0.52, 0.05, 0), dark, Enum.Material.Metal)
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
	tool.Grip = HandToolBuilder.Grips[toolName] or tool.Grip

	if Config.Extinguisher.Agents[toolName] then
		tool:SetAttribute("Charge", 100) -- zbývající náplň v %
		tool:SetAttribute("Spraying", false)
	end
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
		-- Třmen uzávěru se přestaví podle toho, jestli je proudnice otevřená
		tool:GetAttributeChangedSignal("NozzleOpen"):Connect(function()
			HandToolBuilder.SetBail(handle, tool:GetAttribute("NozzleOpen") == true)
		end)
	end

	return tool
end

-- Nástroje daného druhu, které má hráč u sebe (v ruce i v batohu)
local function carriedTools(player: Player, toolName: string): { Tool }
	local list: { Tool } = {}
	for _, holder in ipairs({ (player.Character :: any) or false, (player:FindFirstChildOfClass("Backpack") :: any) or false }) do
		if holder then
			for _, child in ipairs((holder :: Instance):GetChildren()) do
				if child:IsA("Tool") and child.Name == toolName then
					table.insert(list, child)
				end
			end
		end
	end
	return list
end

-- Jediný kus, který hasič nese
local function carried(player: Player): Tool?
	for _, item in ipairs(EquipmentCatalog.Items) do
		local tool = carriedTools(player, item.Id)[1]
		if tool then
			return tool
		end
	end
	return nil
end

-- Čím má hasič plné ruce; nil, když je má volné
function EquipmentService.HandsFull(player: Player): string?
	local tool = carried(player)
	if tool then
		local item = EquipmentCatalog.Find(tool.Name)
		return if item then item.Title else tool.Name
	end
	if EquipmentService.CarriesHose and EquipmentService.CarriesHose(player) then
		return "Konec hadice"
	end
	local mode = player.Character and player.Character:GetAttribute("CarryMode")
	if typeof(mode) == "string" then
		return if string.sub(mode, 1, 9) == "Stretcher" then "Nosítka" else "Zraněná osoba"
	end
	return nil
end

local function notifyFull(player: Player, full: string)
	InstructorService.Notify(player, "Plné ruce", full .. ": hasič nese jen jednu věc. Nejdřív ji odložte na zem (G) nebo vraťte do CAS.")
end

-- Nesený kus je vždy v ruce, schovat ho nejde. V kabině a při nošení osoby ruka počká
local function holdCarried(player: Player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local tool = carried(player)
	if char and hum and tool and tool.Parent ~= char and hum.Health > 0 and not hum.SeatPart and not char:GetAttribute("CarryMode") then
		hum:EquipTool(tool)
	end
end

-- Dá hráči nástroj mimo sklad CAS (ze země, po smotání hadice); false, když má plné ruce.
-- charge je zbývající náplň hasicího přístroje sebraného ze země
function EquipmentService.GiveTool(player: Player, toolName: string, charge: number?): boolean
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not EquipmentCatalog.Find(toolName) or not TOOL_DEFS[toolName] or not backpack or EquipmentService.HandsFull(player) then
		return false
	end
	local tool = buildToolInstance(toolName)
	if charge then
		tool:SetAttribute("Charge", charge)
	end
	tool.Parent = backpack
	-- Volající ještě může nástroji nastavit atributy
	task.defer(holdCarried, player)
	return true
end

local function stockFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild("CasStock")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "CasStock"
		folder.Parent = ReplicatedStorage
	end
	return folder :: Folder
end

local function changeStock(toolName: string, by: number)
	local item = EquipmentCatalog.Find(toolName)
	if item and item.Count then
		local now = (stockFolder():GetAttribute(toolName) or 0) :: number
		stockFolder():SetAttribute(toolName, math.clamp(now + by, 0, item.Count))
	end
end

-- Nový zásah: všechno vybavení je zase v CAS
function EquipmentService.ResetStock()
	for _, item in ipairs(EquipmentCatalog.Items) do
		stockFolder():SetAttribute(item.Id, item.Count or EquipmentCatalog.UNLIMITED)
		for _, player in ipairs(Players:GetPlayers()) do
			for _, tool in ipairs(carriedTools(player, item.Id)) do
				tool:Destroy()
			end
		end
	end
end

-- Vezme jeden kus z CAS
function EquipmentService.Take(player: Player, toolName: string): boolean
	local item = EquipmentCatalog.Find(toolName)
	if not item or not EquipmentCatalog.IsAvailable(item, Workspace:FindFirstChild("ActiveScenario")) then
		return false
	end
	if stockFolder():GetAttribute(toolName) == 0 then
		InstructorService.Notify(player, "Vybavení", item.Title .. ": v CAS už žádný kus není. Musí ho někdo vrátit nebo odložit na zem.")
		return false
	end
	local full = EquipmentService.HandsFull(player)
	if full then
		notifyFull(player, full)
		return false
	end
	if not EquipmentService.GiveTool(player, toolName) then
		return false
	end
	changeStock(toolName, -1)
	return true
end

-- Vrátí nesený kus do CAS. Hasicí přístroj se tím vymění za plný, stejně jako tlaková láhev IDP
function EquipmentService.Return(player: Player, toolName: string): boolean
	local tool = carriedTools(player, toolName)[1]
	if not tool then
		return false
	end
	if tool.Name == "Proudnice" and tool:GetAttribute("AttachedSocketId") ~= "" then
		InstructorService.Notify(player, "Proudnice", "Nejdřív proudnici odpojte od hadice.")
		return false
	end
	tool:Destroy()
	changeStock(toolName, 1)
	return true
end

-- Model vybavení bez nástroje: pro odložení na zem a pro přehled v roletě
local function buildModel(toolName: string): Model
	local tool = buildToolInstance(toolName)
	local body = tool:FindFirstChild("Handle") :: BasePart
	local model = Instance.new("Model")
	model.Name = toolName
	body.Parent = model
	model.PrimaryPart = body
	tool:Destroy()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		elseif d:IsA("WeldConstraint") or d:IsA("JointInstance") then
			d:Destroy()
		end
	end
	return model
end

EquipmentService.BuildModel = buildModel

-- Smotaná hadice a cívka pásky leží naplocho, ostatní tak, jak se drží
local LYING: { [string]: CFrame } = {
	HadiceB = CFrame.Angles(0, 0, math.rad(90)),
	HadiceC = CFrame.Angles(0, 0, math.rad(90)),
	Paska = CFrame.Angles(0, 0, math.rad(90)),
}

-- Položí kus vybavení na zem; sebrat ho může kdokoli. Hasicímu přístroji zůstane zbývající náplň (charge)
function EquipmentService.LayOnGround(toolName: string, pos: Vector3, yaw: number, charge: number?)
	local item = EquipmentCatalog.Find(toolName)
	if not item then
		return
	end
	local placer = EquipmentService.Placers[toolName]
	if placer then
		placer(CFrame.new(Ground.Snap(pos)) * CFrame.Angles(0, yaw, 0))
		return
	end
	local model = buildModel(toolName)
	model.Name = "DroppedEquipment"
	model:SetAttribute("Item", toolName)
	model:SetAttribute("Charge", charge)
	local ground = Ground.Snap(pos)
	model:PivotTo(CFrame.new(ground) * CFrame.Angles(0, yaw, 0) * (LYING[toolName] or CFrame.identity))
	-- Nejnižší viditelný bod dosedne na zem
	local lowest = math.huge
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 then
			local cf, size = d.CFrame, d.Size
			local half = (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z) / 2
			lowest = math.min(lowest, cf.Position.Y - half)
		end
	end
	if lowest < math.huge then
		model:PivotTo(model:GetPivot() + Vector3.new(0, ground.Y - lowest + 0.02, 0))
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Sebrat"
	prompt.ObjectText = if charge then string.format("%s, náplň %d %%", item.Title, math.ceil(charge)) else item.Title
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 6
	prompt.RequiresLineOfSight = false
	prompt.Parent = model.PrimaryPart
	prompt.Triggered:Connect(function(player)
		if not model.Parent then
			return -- mezitím ho sebral někdo jiný
		end
		local full = EquipmentService.HandsFull(player)
		if full then
			notifyFull(player, full)
		elseif EquipmentService.GiveTool(player, toolName, charge) then
			model:Destroy()
		end
	end)
	model.Parent = Workspace:FindFirstChild("ActiveScenario") or Workspace
end

-- Hasič odloží nástroj, který nese
local function dropHeld(player: Player)
	local char = player.Character
	local root = char and char.PrimaryPart
	local tool = char and char:FindFirstChildOfClass("Tool")
	if not root or not tool or not EquipmentCatalog.Find(tool.Name) then
		return
	end
	if tool.Name == "Proudnice" and tool:GetAttribute("AttachedSocketId") ~= "" then
		return -- proudnice připojená na hadici se pokládá i s ní
	end
	local name, charge = tool.Name, tool:GetAttribute("Charge") :: number?
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local ahead = look.Unit * 2.2
	-- Těsně u zdi by kus skončil za ní
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { char :: Instance }
	params.RespectCanCollide = true
	if Workspace:Raycast(root.Position, ahead, params) then
		ahead = Vector3.zero
	end
	tool:Destroy()
	EquipmentService.LayOnGround(name, root.Position + ahead, math.atan2(-look.X, -look.Z), charge)
end

-- Vybavení padlého nebo odpojeného hasiče zůstane na zemi, aby se nikomu neztratilo
local function dropAll(player: Player)
	local root = player.Character and player.Character.PrimaryPart
	local n = 0
	for _, item in ipairs(EquipmentCatalog.Items) do
		for _, tool in ipairs(carriedTools(player, item.Id)) do
			local charge = tool:GetAttribute("Charge") :: number?
			tool:Destroy()
			if not item.Count then
				continue
			end
			if root and root.Position.Y > -20 then
				local a = n * 1.1
				n += 1
				EquipmentService.LayOnGround(item.Id, root.Position + Vector3.new(math.cos(a), 0, math.sin(a)) * 2, a, charge)
			else
				changeStock(item.Id, 1)
			end
		end
	end
end

local function nearShutter(player: Player, side: EquipmentCatalog.Side): boolean
	local cas = Workspace:FindFirstChild("CAS")
	local root = player.Character and player.Character.PrimaryPart
	if not cas or not root then
		return false
	end
	-- Přes vůz se nebere: hráč musí stát na té straně CAS, kde je roleta
	local x = cas:GetPivot():PointToObjectSpace(root.Position).X
	if (side == "Left" and x > 0) or (side == "Right" and x < 0) then
		return false
	end
	for _, desc in ipairs(cas:GetDescendants()) do
		if desc:IsA("BasePart") and desc:GetAttribute("Side") == side and (desc.Position - root.Position).Magnitude <= SHUTTER_REACH then
			return true
		end
	end
	return false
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
		EquipmentService.Take(player, gearType)
	end
end

-- Žebřík na střeše CAS je vidět, jen dokud tam opravdu je
local function showRoofLadder(casModel: Instance)
	local there = stockFolder():GetAttribute("Zebrik") ~= 0
	for _, part in ipairs(casModel:GetChildren()) do
		if part:IsA("BasePart") and (part.Name == "RoofLadder" or part.Name == "Pricka") then
			part.Transparency = if there then 0 else 1
		end
	end
end

local function bindRoofLadder(casModel: Model)
	showRoofLadder(casModel)
	local spot = casModel:FindFirstChild("ZebrikStrecha")
	local prompt = spot and spot:FindFirstChildOfClass("ProximityPrompt")
	if not prompt then
		return
	end
	prompt.Triggered:Connect(function(player)
		local root = player.Character and player.Character.PrimaryPart
		if not root or casModel:GetPivot():PointToObjectSpace(root.Position).Y < ROOF_HEIGHT then
			InstructorService.Notify(player, "Žebřík", "Žebřík je na střeše CAS. Vylezte k němu po žebříku na zádi vozu.")
			return
		end
		if not EquipmentService.Return(player, "Zebrik") then
			EquipmentService.Take(player, "Zebrik")
		end
	end)
end

-- Výstrojní skříň CAS: IDP a výměna lahve. Rolety s vybavením otevírá klient (EquipmentController)
function EquipmentService.BindCasShutters(casModel: Model)
	bindRoofLadder(casModel)
	for _, desc in ipairs(casModel:GetDescendants()) do
		if CollectionService:HasTag(desc, "CAS_LockerPPE") then
			local prompt = desc:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt.Name = "VystrojIDP"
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

			-- Klient výzvu skryje tomu, kdo IDP nemá na sobě (CasPromptController)
			local bottle = Instance.new("ProximityPrompt")
			bottle.Name = "VymenaLahve"
			bottle.ActionText = "Vyměnit tlakovou láhev za plnou"
			bottle.ObjectText = "IDP"
			bottle.KeyboardKeyCode = Enum.KeyCode.F
			bottle.HoldDuration = 1.5
			bottle.MaxActivationDistance = 7
			bottle.RequiresLineOfSight = false
			bottle.UIOffset = Vector2.new(0, 80)
			bottle.Parent = desc
			bottle.Triggered:Connect(function(player)
				if player:GetAttribute("HasSCBA") ~= true then
					return
				end
				player:SetAttribute("ScbaAirBar", Config.SCBA.MAX_PRESSURE_BAR)
				InstructorService.Notify(player, "IDP", string.format("Láhev vyměněna, máte plných %.0f bar.", Config.SCBA.MAX_PRESSURE_BAR))
			end)
		end
	end
end

function EquipmentService.Init()
	EquipmentService.ResetStock()
	stockFolder():GetAttributeChangedSignal("Zebrik"):Connect(function()
		local cas = Workspace:FindFirstChild("CAS")
		if cas then
			showRoofLadder(cas)
		end
	end)

	-- Vzory pro přehled v roletě
	local models = Instance.new("Folder")
	models.Name = "EquipmentModels"
	for _, item in ipairs(EquipmentCatalog.Items) do
		buildModel(item.Id).Parent = models
	end
	models.Parent = ReplicatedStorage

	local function onPlayer(player: Player)
		player:SetAttribute("HasPPE", true) -- výchozí základní zásahový oděv
		player:SetAttribute("HasSCBA", false)
		player:SetAttribute("ScbaMaskOn", false)
		player:SetAttribute("ScbaAirBar", Config.SCBA.MAX_PRESSURE_BAR)
		player:SetAttribute("HasVest", false)
		local function onCharacter(char: Model)
			local hum = char:WaitForChild("Humanoid", 10)
			if hum and hum:IsA("Humanoid") then
				hum.Died:Once(function()
					dropAll(player)
				end)
				hum:GetPropertyChangedSignal("SeatPart"):Connect(function()
					task.defer(holdCarried, player)
				end)
			end
		end
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			task.spawn(onCharacter, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(dropAll)

	Remotes.Get("CasLocker").OnServerEvent:Connect(function(player, action, toolName)
		local item = if typeof(toolName) == "string" then EquipmentCatalog.Find(toolName) else nil
		if not item or not nearShutter(player, item.Side) then
			return
		end
		if action == "Take" then
			EquipmentService.Take(player, item.Id)
		elseif action == "Return" then
			EquipmentService.Return(player, item.Id)
		end
	end)

	Remotes.Get("DropTool").OnServerEvent:Connect(dropHeld)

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
