-- Aufenthalt: Wo stand der Spieler zuletzt?
--
-- Früher kam man nach dem Ausloggen (oder nach einem Reset) immer am Spawn neben dem
-- Steinbruch heraus. Das war eine Abkürzung: Wer an der Mauer stand, war mit einem Neustart
-- sofort wieder an der Grube, ohne Transport. Jetzt merkt sich das Spiel alle paar Sekunden,
-- wo der Spieler steht, speichert das mit dem Spielstand und setzt ihn dort wieder ab.
--
-- Benutzt von Rueckkehr.server.luau (merken und absetzen) und DataStore.server.luau (speichern/laden).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local Aufenthalt = {}

-- Steinbrüche (Westen) und Mauerspuren (Osten) gehören zu einer Parzelle. Wer beim nächsten
-- Mal eine andere Parzelle bekommt, wird um den Abstand der Parzellen verschoben.
local function inParzellenGebiet(p)
	local P = GameConfig.Parzellen
	return p.X < P.SammelStrasseWestX + 20 or p.X > P.SammelStrasseOstX - 10
end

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
	return { math.floor(p.X * 10) / 10, math.floor(p.Y * 10) / 10, math.floor(p.Z * 10) / 10, GameConfig.parzelleVon(spieler) }
end

function Aufenthalt.laden(spieler, daten)
	if type(daten) == "table" and type(daten[1]) == "number" and type(daten[2]) == "number" and type(daten[3]) == "number" then
		local p = Vector3.new(daten[1], daten[2], daten[3])
		if inParzellenGebiet(p) then
			local jetzt = GameConfig.parzelleZ(GameConfig.parzelleVon(spieler))
			if type(daten[4]) == "number" then
				p += Vector3.new(0, 0, jetzt - GameConfig.parzelleZ(daten[4]))
			elseif p.X > GameConfig.Parzellen.SammelStrasseOstX - 10 then
				p += Vector3.new(0, 0, jetzt) -- alter Spielstand: es gab nur eine Mauer bei Z = 0
			else
				return -- alter Spielstand am alten Steinbruch: dort ist jetzt etwas anderes
			end
		end
		letzte[spieler] = p
		spieler:SetAttribute("AufenthaltGeladen", true) -- Rueckkehr.server.luau setzt den Spieler dann dorthin
	end
end

return Aufenthalt
