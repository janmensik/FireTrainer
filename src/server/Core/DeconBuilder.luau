--!strict
-- Improvizované dekontaminační stanoviště z prostředků CAS: záchytná vana z hadic a plachty,
-- sprcha ze dvou stojek s proudnicí, kartáče a pytle na odložené věci.
-- Místní souřadnice: -Z míří k nebezpečné zóně (špinavá strana), y = 0 na zemi.

local CollectionService = game:GetService("CollectionService")

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))

local DeconBuilder = {}

local TARP = Color3.fromRGB(38, 92, 62)
local FOIL = Color3.fromRGB(52, 104, 160)
local HOSE = Color3.fromRGB(226, 226, 220)
local HOSE_C = Color3.fromRGB(236, 206, 70)
local STEEL = Color3.fromRGB(176, 180, 186)
local DARK = Color3.fromRGB(26, 27, 30)
local WHITE = Color3.fromRGB(240, 241, 242)
local RED = Color3.fromRGB(196, 28, 30)
local GREEN = Color3.fromRGB(34, 140, 66)
local WATER = Color3.fromRGB(150, 196, 216)
local METAL = Enum.Material.Metal
local FABRIC = Enum.Material.Fabric
local FLAT: ModelKit.Opts = { Shadow = false }

local function board(k: ModelKit.Kit, at: CFrame, text: string, color: Color3, width: number)
	k:post("TabuleStojka", 3.4, 0.14, at * CFrame.new(0, 1.7, 0.08), STEEL, METAL)
	local plate = k:block("Tabule", Vector3.new(width, 0.8, 0.08), at * CFrame.new(0, 3.2, 0), color, nil, FLAT)
	ModelKit.label(plate, Enum.NormalId.Front, text, WHITE)
	ModelKit.label(plate, Enum.NormalId.Back, text, WHITE)
end

-- Vrátí model a díl s výzvou k oplachu
function DeconBuilder.Build(parent: Instance, base: CFrame): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "DeconStation"
	local k = ModelKit.new(model, base)
	k:block("Plachta", Vector3.new(7.6, 0.06, 13), CFrame.new(0, 0.05, 0), TARP, FABRIC, FLAT)

	-- Záchytná vana: fólie přes dokola položené naplněné hadice
	local basin = k:block("Vana", Vector3.new(5.4, 0.08, 5.4), CFrame.new(0, 0.12, 0), FOIL, FABRIC, FLAT)
	model.PrimaryPart = basin
	k:block("VanaVoda", Vector3.new(5.0, 0.05, 5.0), CFrame.new(0, 0.2, 0), WATER, nil, { Trans = 0.45, Refl = 0.15, Shadow = false })
	local corners = { Vector3.new(-2.7, 0.35, -2.7), Vector3.new(2.7, 0.35, -2.7), Vector3.new(2.7, 0.35, 2.7), Vector3.new(-2.7, 0.35, 2.7) }
	for i, corner in ipairs(corners) do
		k:tube("VanaOkraj", corner, corners[i % 4 + 1], 0.55, HOSE, FABRIC)
		k:ell("VanaRoh", Vector3.one * 0.55, CFrame.new(corner), HOSE, FABRIC)
	end

	-- Sprcha: dvě stojky, příčka z hadice C a tři trysky
	for _, s in ipairs({ -1, 1 }) do
		k:post("SprchaStojka", 8, 0.22, CFrame.new(s * 3.2, 4, 0), STEEL, METAL)
		k:tube("SprchaVzpera", Vector3.new(s * 3.2, 3.2, 0), Vector3.new(s * 3.2, 0.1, 2.2), 0.14, STEEL, METAL)
		k:tube("SprchaVzpera", Vector3.new(s * 3.2, 3.2, 0), Vector3.new(s * 3.2, 0.1, -2.2), 0.14, STEEL, METAL)
	end
	k:tube("SprchaPricka", Vector3.new(-3.3, 7.8, 0), Vector3.new(3.3, 7.8, 0), 0.34, HOSE_C, FABRIC)
	k:hose("SprchaPrivod", { Vector3.new(3.3, 7.8, 0), Vector3.new(3.7, 6.8, 0.2), Vector3.new(3.75, 1, 0.5), Vector3.new(4.4, 0.25, 1.8), Vector3.new(4.6, 0.25, 6) }, 0.3, HOSE_C, FABRIC)
	for _, x in ipairs({ -1.5, 0, 1.5 }) do
		local jet = k:post("Tryska", 0.3, 0.3, CFrame.new(x, 7.5, 0), STEEL, METAL)
		local spray = Instance.new("ParticleEmitter")
		spray.Name = "Sprcha"
		spray.Texture = "rbxasset://textures/particles/smoke_main.dds"
		spray.Color = ColorSequence.new(Color3.fromRGB(214, 234, 244))
		spray.Size = NumberSequence.new(0.25, 1.1)
		spray.Transparency = NumberSequence.new(0.35, 0.95)
		-- Tryska je válec postavený na výšku, její osa X míří svisle
		spray.EmissionDirection = Enum.NormalId.Left
		spray.SpreadAngle = Vector2.new(14, 14)
		spray.Speed = NumberRange.new(11, 14)
		spray.Lifetime = NumberRange.new(0.5, 0.6)
		spray.Rate = 60
		spray.Enabled = false
		spray.Parent = jet
	end

	-- Špinavá strana: kbelíky s kartáči a pytle na odložené věci
	for i, x in ipairs({ -2.6, -1.6 }) do
		k:post("Kbelik", 0.95, 0.85, CFrame.new(x, 0.55, -4.4), if i == 1 then RED else WHITE)
		k:tube("Kartac", Vector3.new(x, 0.7, -4.4), Vector3.new(x + 0.35, 2.3, -4.7), 0.1, Color3.fromRGB(170, 126, 78), Enum.Material.Wood)
	end
	for _, spot in ipairs({ Vector3.new(2.3, 0.6, -4.6), Vector3.new(3.2, 0.5, -3.9) }) do
		k:ell("Pytel", Vector3.new(1.3, 1.2, 1.2), CFrame.new(spot), DARK)
		k:ell("PytelUzel", Vector3.new(0.35, 0.4, 0.35), CFrame.new(spot + Vector3.new(0, 0.65, 0)), DARK)
	end
	board(k, CFrame.new(-3.3, 0, -6), "ŠPINAVÁ STRANA", RED, 2.8)
	-- Čistá strana: bedna s ručníky
	k:block("Bedna", Vector3.new(1.8, 1.1, 1.2), CFrame.new(-2.6, 0.65, 4.8), Color3.fromRGB(70, 78, 90))
	k:block("Rucniky", Vector3.new(1.5, 0.3, 0.9), CFrame.new(-2.6, 1.32, 4.8), WHITE, FABRIC)
	board(k, CFrame.new(3.0, 0, 6), "ČISTÁ STRANA", GREEN, 2.5)

	-- Přívod vody C do sprchy (WaterSocket)
	local inlet = k:block("DeconInlet", Vector3.new(0.85, 0.85, 0.85), CFrame.new(4.6, 0.45, 6.2), STEEL, METAL, FLAT)
	CollectionService:AddTag(inlet, "WaterSocket")
	inlet:SetAttribute("SocketId", "DECON_IN")
	inlet:SetAttribute("SocketKind", "C_In")
	inlet:SetAttribute("ParentEquipmentId", "DeconStation")
	inlet:SetAttribute("ValveOpen", true)
	inlet:SetAttribute("ConnectedHoseId", "")
	inlet:SetAttribute("HasNozzle", false)
	inlet:SetAttribute("PressureBar", 0)
	local attach = Instance.new("Attachment")
	attach.Name = "SocketAttach"
	attach.Parent = inlet
	local inletPrompt = Instance.new("ProximityPrompt")
	inletPrompt.ActionText = "Připojit hadici C (přívod vody)"
	inletPrompt.ObjectText = "Přívod dekontaminace"
	inletPrompt.HoldDuration = 0.2
	inletPrompt.MaxActivationDistance = 8
	inletPrompt.RequiresLineOfSight = false
	inletPrompt.Parent = inlet

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Opláchnout se"
	prompt.ObjectText = "Dekontaminační stanoviště"
	prompt.HoldDuration = 2.5
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = basin
	model.Parent = parent
	return model, basin
end

function DeconBuilder.Spray(model: Model, on: boolean)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("ParticleEmitter") and d.Name == "Sprcha" then
			d.Enabled = on
		end
	end
end

return DeconBuilder
