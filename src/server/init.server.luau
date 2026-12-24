--!strict
-- Jediný serverový vstupní bod FireTrainer v2 (spravovaný přes Rojo)

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local Core = script:WaitForChild("Core")
local Simulation = script:WaitForChild("Simulation")

local InstructorService = require(Core:WaitForChild("InstructorService"))
local RoleService = require(Core:WaitForChild("RoleService"))
local EquipmentService = require(Core:WaitForChild("EquipmentService"))
local FirefighterOutfit = require(Core:WaitForChild("FirefighterOutfit"))
local ProceduralBuilder = require(Core:WaitForChild("ProceduralBuilder"))

ProceduralBuilder.EnsureBaseWorld()

local StagingService = require(Simulation:WaitForChild("StagingService"))
local HoseService = require(Simulation:WaitForChild("HoseService"))
local PumpService = require(Simulation:WaitForChild("PumpService"))
local FireService = require(Simulation:WaitForChild("FireService"))
local NozzleServerService = require(Simulation:WaitForChild("NozzleServerService"))
local HazardService = require(Simulation:WaitForChild("HazardService"))
local GasTankService = require(Simulation:WaitForChild("GasTankService"))
local GarageService = require(Simulation:WaitForChild("GarageService"))
local VentilationService = require(Simulation:WaitForChild("VentilationService"))
local PerimeterService = require(Simulation:WaitForChild("PerimeterService"))
local TrafficService = require(Simulation:WaitForChild("TrafficService"))
local ScenarioService = require(Simulation:WaitForChild("ScenarioService"))

Remotes.GetFolder()

InstructorService.Init()
RoleService.Init()
EquipmentService.Init()
FirefighterOutfit.Init()

StagingService.Init()
HoseService.Init()
PumpService.Init()
FireService.Init()
NozzleServerService.Init()
HazardService.Init()
GasTankService.Init()
GarageService.Init()
VentilationService.Init()
PerimeterService.Init()
TrafficService.Init()
ScenarioService.Init()

print("[Server] FireTrainer v2 úspěšně inicializován (100% Rojo-first).")
