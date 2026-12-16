-- Untergrund: Worauf fährt ein Fahrzeug gerade? Straße, Gelände oder normaler fester Boden.
-- Auf Straßen (alles mit dem Tag GameConfig.Tags.Strasse: Pflaster, Brücken, Stadtplatz) fährt man
-- schneller, auf Wiese, Erde, Sand und Schnee langsamer (Faktoren in GameConfig.Fahren).
-- Benutzt von Fahrzeuge.client.luau und Grabmaschine.client.luau.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local Fahren = GameConfig.Fahren
local Untergrund = {}

local gelaende = {}
for _, name in Fahren.GelaendeMaterialien do
	gelaende[name] = true
end

local strahl = RaycastParams.new()
strahl.FilterType = Enum.RaycastFilterType.Exclude

-- Gibt "Strasse", "Gelaende" oder "Fest" zurück und den Tempo-Faktor dafür.
-- ausnahmen = was der Strahl nicht treffen soll (das Fahrzeug selbst, der Fahrer)
function Untergrund.pruefen(fahrgestell, ausnahmen)
	strahl.FilterDescendantsInstances = ausnahmen
	local treffer = workspace:Raycast(fahrgestell.Position + Vector3.new(0, 1, 0), Vector3.new(0, -10, 0), strahl)
	if not treffer then
		return "Fest", 1
	end
	if CollectionService:HasTag(treffer.Instance, GameConfig.Tags.Strasse) then
		return "Strasse", Fahren.StrassenFaktor
	end
	if gelaende[treffer.Material.Name] then
		return "Gelaende", Fahren.GelaendeFaktor
	end
	return "Fest", 1
end

-- Kurzer Text für den Tacho, z. B. "Straße +25 %"
function Untergrund.text(art, faktor)
	local prozent = math.floor((faktor - 1) * 100 + 0.5)
	if art == "Strasse" then
		return "Straße +" .. prozent .. " %"
	elseif art == "Gelaende" and prozent < 0 then
		return "Gelände " .. prozent .. " %"
	end
	return ""
end

return Untergrund
