-- Privat: Dinge, die nur ein Spieler sehen soll (z. B. seine Maschinen in der gemeinsamen Fabrikhalle).
--
-- So geht's: Ein Ordner oder Modell bekommt das Attribut "Besitzer" (UserId) und den
-- CollectionService-Tag "Privat". Auf allen anderen Clients blendet
-- src/client/EigeneWelt.client.luau es aus (unsichtbar, nicht anfassbar, keine Knöpfe).
--
--   local Privat = require(script.Parent.Privat)
--   local ordner = Privat.ordner(spieler, "Maschinen_" .. spieler.UserId, workspace.Fabrik)
--   Privat.markieren(modell, spieler)

local CollectionService = game:GetService("CollectionService")

local Privat = {}
Privat.Tag = "Privat"

function Privat.markieren(instanz, spieler)
	instanz:SetAttribute("Besitzer", spieler.UserId)
	CollectionService:AddTag(instanz, Privat.Tag)
	return instanz
end

function Privat.ordner(spieler, name, eltern)
	local ordner = Instance.new("Folder")
	ordner.Name = name
	Privat.markieren(ordner, spieler)
	ordner.Parent = eltern
	return ordner
end

return Privat
