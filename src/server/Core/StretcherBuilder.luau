--!strict
-- Rozložená zdravotnická nosítka. Díly jsou přivařené k neviditelnému jádru, kterým hýbe StretcherService.
-- Osa -Z míří k hlavě pacienta, +Z k nohám.

local ModelKit = require(script.Parent:WaitForChild("ModelKit"))

local StretcherBuilder = {}

StretcherBuilder.HANDLE = 3.5 -- vzdálenost madel od středu
StretcherBuilder.PATIENT = CFrame.new(0, 0.58, 0.1) -- obálka osoby vůči jádru

local ALU = Color3.fromRGB(205, 210, 216)
local ORANGE = Color3.fromRGB(226, 98, 28)
local WHITE = Color3.fromRGB(240, 240, 238)
local BLACK = Color3.fromRGB(28, 28, 30)
local METAL = Enum.Material.Metal
local FABRIC = Enum.Material.Fabric
local FLAT: ModelKit.Opts = { Shadow = false }

export type Parts = { Root: Part, Head: Part, Foot: Part }

function StretcherBuilder.Build(parent: Instance, at: CFrame): Parts
	local root = Instance.new("Part")
	root.Name = "ZdravotnickaNositka"
	root.Size = Vector3.new(2.3, 0.3, 7)
	root.Transparency = 1
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.CastShadow = false
	root.Massless = true
	root.Anchored = true
	root.CFrame = at

	local k = ModelKit.new(root, nil, root)
	local h = StretcherBuilder.HANDLE
	for _, x in ipairs({ -1.12, 1.12 }) do
		k:tube("Tyc", Vector3.new(x, 0, -h), Vector3.new(x, 0, h), 0.14, ALU, METAL)
		for _, s in ipairs({ -1, 1 }) do
			k:tube("Madlo", Vector3.new(x, 0, s * (h - 0.62)), Vector3.new(x, 0, s * (h + 0.04)), 0.21, BLACK, Enum.Material.Rubber, FLAT)
			k:tube("Nozka", Vector3.new(x, 0, s * 2.3), Vector3.new(x, -0.28, s * 2.3), 0.1, ALU, METAL, FLAT)
			k:ell("Patka", Vector3.new(0.18, 0.12, 0.18), CFrame.new(x, -0.28, s * 2.3), BLACK, nil, FLAT)
		end
	end
	for _, z in ipairs({ -2.6, 2.6 }) do
		k:tube("Rozpera", Vector3.new(-1.12, -0.07, z), Vector3.new(1.12, -0.07, z), 0.1, ALU, METAL, FLAT)
	end
	k:block("Plachta", Vector3.new(2.2, 0.07, 5.7), CFrame.new(0, 0.02, 0), ORANGE, FABRIC)
	k:block("PlachtaLem", Vector3.new(2.22, 0.08, 0.16), CFrame.new(0, 0.02, -2.8), BLACK, FABRIC, FLAT)
	k:block("PlachtaLem", Vector3.new(2.22, 0.08, 0.16), CFrame.new(0, 0.02, 2.8), BLACK, FABRIC, FLAT)
	k:block("Podhlavnik", Vector3.new(1.3, 0.14, 0.9), CFrame.new(0, 0.1, -2.2), WHITE, FABRIC, FLAT)

	-- Popruhy přes hrudník a stehna jsou vidět jen s naloženou osobou
	for _, belt in ipairs({ { Z = -0.85, Top = 0.96 }, { Z = 0.95, Top = 0.84 } }) do
		k:block("Popruh", Vector3.new(1.3, 0.05, 0.24), CFrame.new(0, belt.Top, belt.Z), BLACK, FABRIC, FLAT)
		for _, s in ipairs({ -1, 1 }) do
			local a, b = Vector3.new(s * 0.63, belt.Top, belt.Z), Vector3.new(s * 1.12, 0.05, belt.Z)
			k:block("Popruh", Vector3.new(0.05, 0.24, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b, Vector3.zAxis), BLACK, FABRIC, FLAT)
		end
		k:block("PopruhPrezka", Vector3.new(0.3, 0.07, 0.3), CFrame.new(0.2, belt.Top + 0.02, belt.Z), ALU, METAL, FLAT)
	end
	StretcherBuilder.ShowBelts(root, false)

	local hidden: ModelKit.Opts = { Trans = 1, Shadow = false }
	local head = k:block("KonecHlava", Vector3.new(0.4, 0.4, 0.4), CFrame.new(0, 0.3, -h), ALU, nil, hidden)
	local foot = k:block("KonecNohy", Vector3.new(0.4, 0.4, 0.4), CFrame.new(0, 0.3, h), ALU, nil, hidden)
	root.Parent = parent
	return { Root = root, Head = head, Foot = foot }
end

function StretcherBuilder.ShowBelts(root: BasePart, on: boolean)
	for _, part in ipairs(root:GetChildren()) do
		if part:IsA("BasePart") and string.sub(part.Name, 1, 6) == "Popruh" then
			part.Transparency = if on then 0 else 1
		end
	end
end

return StretcherBuilder
