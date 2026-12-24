--!strict
-- Služba instruktora BŘ: spravuje cooldowny upozornění, rozesílá toasty a vede deník zásahu

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InstructorRules = require(Shared:WaitForChild("InstructorRules"))
local Remotes = require(Shared:WaitForChild("Net"):WaitForChild("Remotes"))

local InstructorService = {}

local lastTriggered: { [string]: number } = {}
local logCounter = 0

function InstructorService.Init()
	local logFolder = ReplicatedStorage:FindFirstChild("IncidentLog")
	if not logFolder then
		logFolder = Instance.new("Folder")
		logFolder.Name = "IncidentLog"
		logFolder.Parent = ReplicatedStorage
	end
end

function InstructorService.ResetLog()
	table.clear(lastTriggered)
	logCounter = 0
	local logFolder = ReplicatedStorage:FindFirstChild("IncidentLog")
	if logFolder then
		logFolder:ClearAllChildren()
	end
end

-- Spustí instruktorské upozornění podle katalogu BŘ (s ochranou proti spamu)
function InstructorService.TriggerRule(ruleId: string, targetPlayer: Player?)
	local rule = InstructorRules.Rules[ruleId]
	if not rule then
		return
	end

	local key = if targetPlayer then (ruleId .. "_" .. tostring(targetPlayer.UserId)) else ruleId
	local now = os.clock()
	if lastTriggered[key] and (now - lastTriggered[key]) < rule.CooldownSec then
		return
	end
	lastTriggered[key] = now

	local ev = Remotes.Get("InstructorToast")
	if targetPlayer then
		ev:FireClient(targetPlayer, rule.Id, rule.MlCode, rule.Message, rule.Severity)
	else
		ev:FireAllClients(rule.Id, rule.MlCode, rule.Message, rule.Severity)
	end

	-- Zápis do sdíleného deníku zásahu
	local logFolder = ReplicatedStorage:FindFirstChild("IncidentLog")
	if logFolder then
		logCounter += 1
		local entry = Instance.new("StringValue")
		entry.Name = string.format("%04d_%s", logCounter, rule.Id)
		entry.Value = string.format("[%s] %s", rule.MlCode, rule.Message)
		entry:SetAttribute("Severity", rule.Severity)
		entry:SetAttribute("Timestamp", os.time())
		entry.Parent = logFolder
	end
end

-- Krátká provozní informace jednomu hráči (např. chybějící nářadí), bez zápisu do deníku
function InstructorService.Notify(player: Player, title: string, message: string)
	local key = "NOTIFY_" .. message .. "_" .. tostring(player.UserId)
	local now = os.clock()
	if lastTriggered[key] and (now - lastTriggered[key]) < 4 then
		return
	end
	lastTriggered[key] = now
	Remotes.Get("InstructorToast"):FireClient(player, "INFO", title, message, "Info")
end

-- Zápis obecné události do deníku (např. ustavení CAS, zahájení hašení)
function InstructorService.LogEvent(message: string)
	local logFolder = ReplicatedStorage:FindFirstChild("IncidentLog")
	if logFolder then
		logCounter += 1
		local entry = Instance.new("StringValue")
		entry.Name = string.format("%04d_INFO", logCounter)
		entry.Value = message
		entry:SetAttribute("Severity", "Info")
		entry:SetAttribute("Timestamp", os.time())
		entry.Parent = logFolder
	end
end

return InstructorService
