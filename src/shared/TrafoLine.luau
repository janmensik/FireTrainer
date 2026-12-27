--!strict
-- Vzdálenost od spadlého vodiče vysokého napětí v půdorysu. Server podle ní hodnotí zásah, klient ji ukazuje hasiči.
-- Vodič ležící na zemi tvoří díly "VodicNaZemi" modelu ScenarioTrafo (válce s osou X).

local Workspace = game:GetService("Workspace")

local Config = require(script.Parent:WaitForChild("Config"))
local Cordon = require(script.Parent:WaitForChild("Cordon"))

local TrafoLine = {}

function TrafoLine.Scenario(): Model?
	local active = Workspace:FindFirstChild("ActiveScenario")
	local model = active and active:FindFirstChild("ScenarioTrafo")
	return if model and model:IsA("Model") then model else nil
end

function TrafoLine.Spans(model: Instance): { Cordon.Span }
	local spans: { Cordon.Span } = {}
	for _, part in ipairs(model:GetChildren()) do
		if part.Name == "VodicNaZemi" and part:IsA("BasePart") then
			local half = part.CFrame.RightVector * (part.Size.X / 2)
			table.insert(spans, { A = part.Position - half, B = part.Position + half })
		end
	end
	return spans
end

-- Nejbližší místo vodiče a vodorovná vzdálenost k němu (studs)
function TrafoLine.Nearest(model: Instance, pos: Vector3): (Vector3, number)
	local best, bestDist = pos, math.huge
	for _, span in ipairs(TrafoLine.Spans(model)) do
		local dist = Cordon.Distance(pos, span)
		if dist < bestDist then
			bestDist = dist
			local ab = (span.B - span.A) * Vector3.new(1, 0, 1)
			local t = math.clamp((pos - span.A):Dot(ab) / math.max(ab:Dot(ab), 1e-6), 0, 1)
			best = span.A:Lerp(span.B, t)
		end
	end
	return best, bestDist
end

function TrafoLine.Distance(model: Instance, pos: Vector3): number
	local _, dist = TrafoLine.Nearest(model, pos)
	return dist
end

-- Nejmenší vzdálenost pásky od vodiče
function TrafoLine.TapeDistance(model: Instance, tape: Cordon.Span): number
	local best = math.min(TrafoLine.Distance(model, tape.A), TrafoLine.Distance(model, tape.B))
	for _, span in ipairs(TrafoLine.Spans(model)) do
		best = math.min(best, Cordon.Distance(span.A, tape), Cordon.Distance(span.B, tape))
	end
	return best
end

-- Okraj prostoru se zákazem vstupu ve směru jízdy (s = Z * dir), před ním se uzavírá silnice
function TrafoLine.ZoneStart(model: Instance, dir: number): number
	local s = math.huge
	for _, span in ipairs(TrafoLine.Spans(model)) do
		s = math.min(s, span.A.Z * dir, span.B.Z * dir)
	end
	return s - Config.Trafo.ZONE_RADIUS * Config.STUDS_PER_METER
end

return TrafoLine
