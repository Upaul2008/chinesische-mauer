-- Aufenthalt: Wo stand der Spieler zuletzt?
--
-- Früher kam man nach dem Ausloggen (oder nach einem Reset) immer am Spawn neben dem
-- Steinbruch heraus. Das war eine Abkürzung: Wer an der Mauer stand, war mit einem Neustart
-- sofort wieder an der Grube, ohne Transport. Jetzt merkt sich das Spiel alle paar Sekunden,
-- wo der Spieler steht, speichert das mit dem Spielstand und setzt ihn dort wieder ab.
--
-- Benutzt von Rueckkehr.server.luau (merken und absetzen) und DataStore.server.luau (speichern/laden).

local Aufenthalt = {}

local letzte = {} -- [spieler] = Vector3

function Aufenthalt.merken(spieler, position)
	letzte[spieler] = position
end

function Aufenthalt.holen(spieler)
	return letzte[spieler]
end

function Aufenthalt.vergessen(spieler)
	letzte[spieler] = nil
end

-- Für den DataStore: nur Zahlen, kein Vector3
function Aufenthalt.speichern(spieler)
	local p = letzte[spieler]
	if not p then
		return nil
	end
	return { math.floor(p.X * 10) / 10, math.floor(p.Y * 10) / 10, math.floor(p.Z * 10) / 10 }
end

function Aufenthalt.laden(spieler, daten)
	if type(daten) == "table" and type(daten[1]) == "number" and type(daten[2]) == "number" and type(daten[3]) == "number" then
		letzte[spieler] = Vector3.new(daten[1], daten[2], daten[3])
		spieler:SetAttribute("AufenthaltGeladen", true) -- Rueckkehr.server.luau setzt den Spieler dann dorthin
	end
end

return Aufenthalt
