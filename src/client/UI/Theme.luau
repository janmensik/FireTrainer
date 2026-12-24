--!strict
-- Jednotný vizuální styl uživatelského rozhraní FireTrainer v2

local Theme = {}

Theme.Colors = {
	BgDark = Color3.fromRGB(22, 24, 30),
	BgPanel = Color3.fromRGB(34, 37, 46),
	BgButton = Color3.fromRGB(52, 57, 70),
	AccentRed = Color3.fromRGB(205, 45, 45),
	AccentGreen = Color3.fromRGB(45, 155, 80),
	AccentAmber = Color3.fromRGB(225, 155, 35),
	AccentBlue = Color3.fromRGB(45, 130, 215),
	TextMain = Color3.fromRGB(240, 242, 248),
	TextMuted = Color3.fromRGB(175, 182, 198),
}

function Theme.Corner(parent: Instance, radius: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = parent
end

function Theme.Stroke(parent: Instance, color: Color3?, thickness: number?)
	local s = Instance.new("UIStroke")
	s.Color = color or Color3.fromRGB(70, 76, 92)
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border -- obrys rámečku, ne písmen
	s.Parent = parent
end

return Theme
