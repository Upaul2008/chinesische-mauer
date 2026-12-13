-- TestBefehle: Die Liste aller Befehle im Test-Modus (Cheat-Fenster).
--
-- Jedes Modul kann hier eigene Befehle anmelden. So kommt jede neue Spielfunktion
-- mit ihren eigenen Cheats, ohne dass man das Fenster selbst ändern muss:
--
--   local TestBefehle = require(script.Parent.TestBefehle)
--   TestBefehle.neu({
--       Id = "GoldGeben",              -- eindeutiger Name (ohne Leerzeichen)
--       Kategorie = "Geld",            -- in welchem Reiter er steht (siehe KATEGORIEN unten)
--       Name = "Gold geben",           -- so steht er im Fenster
--       Text = "Gibt dir Gold.",       -- darf fehlen: kleine Erklärung darunter
--       Zahl = 100000,                 -- darf fehlen: dann gibt es ein Zahlenfeld mit diesem Startwert
--       Optionen = { { Id = "A", Name = "Knopf A" } }, -- darf fehlen: dann ein Knopf pro Option
--                                        (oder eine Funktion(spieler), die so eine Liste zurückgibt)
--       Schalter = "TestTurbo",        -- darf fehlen: An/Aus-Schalter, der dieses Spieler-Attribut umschaltet
--       Gefaehrlich = true,            -- darf fehlen: man muss zweimal drücken
--       Alles = 10,                    -- darf fehlen: gehört zu "ALLES freischalten" (kleinere Zahl = früher)
--       Ausfuehren = function(spieler, zahl, optionId)
--           return "Text, der im Fenster erscheint"
--       end,
--   })
--
-- Wer die Befehle benutzen darf, prüft src/server/TestModus.server.luau.

local TestBefehle = {}

-- Reihenfolge der Reiter im Fenster. Unbekannte Kategorien kommen ans Ende.
TestBefehle.KATEGORIEN = {
	"Schnell",
	"Geld",
	"Freischalten",
	"Werkstatt",
	"Mauer",
	"Rebirth",
	"Teleport",
	"Welt",
	"Ziele",
	"Automatik",
	"Spielstand",
}

local liste = {} -- in der Reihenfolge, in der sie angemeldet wurden
local nachId = {}

function TestBefehle.neu(befehl)
	assert(type(befehl.Id) == "string", "TestBefehle.neu: Id fehlt")
	assert(type(befehl.Ausfuehren) == "function" or befehl.Schalter, "TestBefehle.neu: Ausfuehren fehlt bei " .. befehl.Id)
	if nachId[befehl.Id] then
		warn("[TestModus] Befehl doppelt angemeldet: " .. befehl.Id)
		return
	end
	befehl.Kategorie = befehl.Kategorie or "Sonstiges"
	table.insert(liste, befehl)
	nachId[befehl.Id] = befehl
end

function TestBefehle.holen(id)
	return nachId[id]
end

function TestBefehle.alle()
	return liste
end

----------------------------------------------------------------------
-- Kleine Helfer für die Befehle
----------------------------------------------------------------------

-- Gold-Wert des Spielers (IntValue in leaderstats), oder nil
function TestBefehle.gold(spieler)
	local leaderstats = spieler:FindFirstChild("leaderstats")
	return leaderstats and leaderstats:FindFirstChild("Gold")
end

-- Eine Zahl in einem Inventar-Ordner erhöhen (legt den Eintrag an, wenn er fehlt)
function TestBefehle.dazu(ordner, name, anzahl)
	if not ordner then
		return
	end
	local wert = ordner:FindFirstChild(name)
	if not wert then
		wert = Instance.new("IntValue")
		wert.Name = name
		wert.Parent = ordner
	end
	wert.Value = math.max(0, wert.Value + anzahl)
end

-- 1234567 -> "1.234.567"
function TestBefehle.zahlText(zahl)
	local text = tostring(math.floor(zahl))
	while true do
		local neu, anzahl = text:gsub("^(-?%d+)(%d%d%d)", "%1.%2")
		text = neu
		if anzahl == 0 then
			break
		end
	end
	return text
end

-- Ein Modul aus ServerScriptService.Server laden, falls es das gibt (sonst nil).
-- So funktionieren Befehle für Funktionen, die erst in anderen Zweigen dazukommen.
function TestBefehle.modul(eltern, name)
	local modul = eltern:FindFirstChild(name)
	if not modul or not modul:IsA("ModuleScript") then
		return nil
	end
	local ok, ergebnis = pcall(require, modul)
	if not ok then
		warn("[TestModus] Konnte " .. name .. " nicht laden: " .. tostring(ergebnis))
		return nil
	end
	return ergebnis
end

return TestBefehle
