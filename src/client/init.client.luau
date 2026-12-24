--!strict
-- Jediný klientský vstupní bod FireTrainer v2 (spravovaný přes Rojo)

local Controllers = script:WaitForChild("Controllers")

local ToastController = require(Controllers:WaitForChild("ToastController"))
local StagingController = require(Controllers:WaitForChild("StagingController"))
local RoleMenuController = require(Controllers:WaitForChild("RoleMenuController"))
local HoseVisualController = require(Controllers:WaitForChild("HoseVisualController"))
local HoseCarryController = require(Controllers:WaitForChild("HoseCarryController"))
local PumpPanelController = require(Controllers:WaitForChild("PumpPanelController"))
local NozzleController = require(Controllers:WaitForChild("NozzleController"))
local ThermalCameraController = require(Controllers:WaitForChild("ThermalCameraController"))
local ScbaController = require(Controllers:WaitForChild("ScbaController"))
local HandToolController = require(Controllers:WaitForChild("HandToolController"))

ToastController.Init()
StagingController.Init()
RoleMenuController.Init()
HoseVisualController.Init()
HoseCarryController.Init()
PumpPanelController.Init()
NozzleController.Init()
ThermalCameraController.Init()
ScbaController.Init()
HandToolController.Init()

print("[Client] FireTrainer v2 úspěšně inicializován.")
