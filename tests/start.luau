--!nocheck
-- Test 1: Startet Server und Spieler und lässt das Spiel eine Weile laufen.
-- Meldet jeden Laufzeitfehler, jedes "Infinite yield" und jede warn()-Ausgabe.
-- Aufruf im Projektordner:  lune run tests/start
local process = require("@lune/process")
local M = require("./mock")
local Welt = require("./welt")

M.laut = table.find(process.args, "-v") ~= nil
local sekunden = tonumber(process.args[1]) or 120

local uhr = os.clock()
M.profil = {}
Welt.serverStarten(8)
print(("Server gestartet (%.1f s echte Zeit), %d Fehler bisher"):format(os.clock() - uhr, #M.fehler))
Welt.spielerKommt("Tester", 1, 10)
print(("Spieler im Spiel, %d Fehler bisher"):format(#M.fehler))
M.laufen(sekunden)
print(("%d Sekunden Spielzeit gelaufen (%.1f s echte Zeit)"):format(sekunden, os.clock() - uhr))

local liste = {}
for n, t in M.profil do
	table.insert(liste, { n, t })
end
table.sort(liste, function(a, b)
	return a[2] > b[2]
end)
for i = 1, math.min(12, #liste) do
	print(("  %6.2f s  %s"):format(liste[i][2], liste[i][1]))
end
local Bericht = require("./bericht")
process.exit(Bericht.ausgeben())
