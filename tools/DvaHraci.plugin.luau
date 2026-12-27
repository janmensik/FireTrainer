-- Plugin pro Studio: spustí otevřený test ve dvou hráčích a výsledek vypíše do Output editoru.
-- Spouští se tlačítkem „Test 2 hráči“, nebo bez klikání nastavením atributu Workspace.SpustitDvaHrace = true
-- (třeba příkazem přes MCP). Výpis zůstane i v atributech Workspace: DvaHraciStav a DvaHraciChyb.

local StudioTestService = game:GetService("StudioTestService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

if RunService:IsRunning() then
	return -- jen v editoru, ne uvnitř běžící hry
end

local START = "SpustitDvaHrace"
local running = false

local function run()
	if running then
		return
	end
	running = true
	Workspace:SetAttribute("DvaHraciStav", "bezi")
	print("DVA| start")
	local ok, result = pcall(function()
		return StudioTestService:ExecuteMultiplayerTestAsync(2, "DvaHraci")
	end)
	local fails = 0
	if ok and typeof(result) == "string" then
		for _, line in string.split(result, "\n") do
			if string.find(line, "FAIL", 1, true) then
				fails += 1
				warn("DVA| " .. line)
			else
				print("DVA| " .. line)
			end
		end
	else
		fails = -1
		warn("DVA| test se nedokoncil: " .. tostring(result))
	end
	print("DVA| konec, chyb: " .. fails)
	Workspace:SetAttribute("DvaHraciChyb", fails)
	Workspace:SetAttribute("DvaHraciStav", "hotovo")
	running = false
end

local button = plugin:CreateToolbar("FireTrainer"):CreateButton("Test 2 hráči", "Spustí otevřený test ve dvou hráčích", "")
button.ClickableWhenViewportHidden = true
button.Click:Connect(run)

Workspace:GetAttributeChangedSignal(START):Connect(function()
	if Workspace:GetAttribute(START) == true then
		Workspace:SetAttribute(START, nil)
		run()
	end
end)
