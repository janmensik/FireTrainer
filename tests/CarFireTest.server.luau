-- Serverová část testu CarFireTest (jen v testovacím sestavení): drží v proudnici vodu bez stavby vedení
local RS = game:GetService("ReplicatedStorage")
local f = Instance.new("RemoteFunction")
f.Name = "CarFireTestServer"
f.Parent = RS
local held: { RBXScriptConnection } = {}
f.OnServerInvoke = function(player, on)
	for _, c in held do c:Disconnect() end
	table.clear(held)
	local tool = player.Character and player.Character:FindFirstChild("Proudnice")
	if not tool then return false end
	-- PumpService nepřipojené proudnici vodu pravidelně nuluje, test ji hned vrátí
	for name, value in { EffectivePressure = 6, EffectiveFlow = 150 } do
		tool:SetAttribute(name, if on then value else 0)
		if on then
			table.insert(held, tool:GetAttributeChangedSignal(name):Connect(function()
				if tool:GetAttribute(name) ~= value then tool:SetAttribute(name, value) end
			end))
		end
	end
	tool:SetAttribute("NozzleOpen", on)
	return true
end
