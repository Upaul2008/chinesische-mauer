-- Auslage (Client): Die Ausstellungsstücke in den Läden drehen sich langsam auf ihren Sockeln.
-- Das passiert nur auf deinem Bildschirm (der Server muss davon nichts wissen) und nur,
-- wenn du in der Nähe bist, damit das Spiel nicht langsamer wird.
-- Die Stücke stellt src/server/Ladeneinrichtung.luau auf (Tag "Auslage").

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local TEMPO = GameConfig.LadenInnen.AuslageDrehen
local SICHTWEITE = 80 -- weiter weg dreht sich nichts

if TEMPO <= 0 then
	return
end

RunService.RenderStepped:Connect(function(dt)
	local kamera = workspace.CurrentCamera
	if not kamera then
		return
	end
	local auge = kamera.CFrame.Position
	local drehung = CFrame.Angles(0, TEMPO * dt, 0)
	for _, modell in CollectionService:GetTagged(GameConfig.Tags.Auslage) do
		if modell:IsA("Model") and modell.Parent then
			local pivot = modell:GetPivot()
			if (pivot.Position - auge).Magnitude < SICHTWEITE then
				modell:PivotTo(pivot * drehung)
			end
		end
	end
end)
