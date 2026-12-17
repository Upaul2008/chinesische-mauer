--!nocheck
-- Test: Test-Modus (Cheat-Fenster P), Befehl "Gold an anderen Spieler geben".
--   Anna darf cheaten (Studio), Bob nicht. Anna gibt Bob Gold, nimmt es wieder weg,
--   gibt "Alle anderen" Gold. Bob darf den Befehl nicht benutzen.
-- Aufruf im Projektordner:  lune run tests/testmodus
local process = require("@lune/process")
local M = require("./mock")
local Welt = require("./welt")

M.laut = table.find(process.args, "-v") ~= nil

local fehler = 0
local function pruefe(name, ok, info)
	if not ok then
		fehler += 1
	end
	print((if ok then "\27[32m OK \27[0m " else "\27[31mFAIL\27[0m ") .. name .. (if info then "  (" .. tostring(info) .. ")" else ""))
end

local game, GameConfig = Welt.serverStarten(8)
local TestModusConfig = M.modul(game.ReplicatedStorage.Shared.TestModusConfig, "server")
local anna = Welt.spielerKommt("Anna", 1001, 5)

-- Bob und Cem kommen auf einen echten Server (kein Studio): sie dürfen nicht cheaten
M.studio = false
local bob = M.spielerHinzu("Bob", 2002)
local cem = M.spielerHinzu("Cem", 3003)
M.lokalerSpieler = anna
M.laufen(5)
M.studio = true

local remote = game.ReplicatedStorage.Remotes:FindFirstChild(TestModusConfig.Remote)
pruefe("Remote für den Test-Modus da", remote ~= nil)

local function fragen(spieler, ...)
	local args = table.pack(...)
	-- wie der echte Client: InvokeServer vom Client dieses Spielers
	local vorher = M.lokalerSpieler
	M.lokalerSpieler = spieler
	local erg
	M.ausfuehren("client", function()
		erg = table.pack(remote:InvokeServer(table.unpack(args, 1, args.n)))
	end)
	M.laufen(0.2)
	M.lokalerSpieler = vorher
	return table.unpack(erg or {}, 1, erg and erg.n or 0)
end

local function gold(spieler)
	local ls = spieler:FindFirstChild("leaderstats")
	local g = ls and ls:FindFirstChild("Gold")
	return g and g.Value
end

pruefe("Anna darf cheaten", anna:GetAttribute("TestModus") == true)
pruefe("Bob darf nicht cheaten", bob:GetAttribute("TestModus") ~= true)
pruefe("Bob hat einen Gold-Zähler", gold(bob) ~= nil, gold(bob))

-- Liste: der Befehl ist da und zeigt die anderen Spieler (ohne Anna selbst)
local ok, liste = fragen(anna, "Liste")
pruefe("Anna bekommt die Befehlsliste", ok == true)
local befehl
for _, b in (ok and liste or {}) do
	if b.Id == "GoldAnSpieler" then
		befehl = b
	end
end
pruefe("Befehl 'Gold an anderen Spieler geben' in der Liste", befehl ~= nil)
local ids = {}
for _, o in (befehl and befehl.Optionen or {}) do
	ids[o.Id] = o.Name
end
pruefe("Bob steht in der Auswahl", ids["2002"] ~= nil)
pruefe("Cem steht in der Auswahl", ids["3003"] ~= nil)
pruefe("'Alle anderen' steht in der Auswahl", ids["Alle"] ~= nil)
pruefe("Anna steht nicht in ihrer eigenen Auswahl", ids["1001"] == nil)

-- Geben
local vorher = gold(bob)
local annaVorher = gold(anna)
local ok2, text = fragen(anna, "Ausfuehren", "GoldAnSpieler", 50000, "2002")
M.laufen(0.2)
pruefe("Anna gibt Bob 50.000 Gold", ok2 == true and gold(bob) == vorher + 50000, text)
pruefe("Annas Gold bleibt gleich", gold(anna) == annaVorher)

-- Wegnehmen (nie unter 0)
local ok3, text3 = fragen(anna, "Ausfuehren", "GoldAnSpieler", -1e12, "2002")
M.laufen(0.2)
pruefe("Mit Minus wird Gold weggenommen, nie unter 0", ok3 == true and gold(bob) == 0, text3)

-- Alle anderen
local cemVorher = gold(cem)
local ok4, text4 = fragen(anna, "Ausfuehren", "GoldAnSpieler", 7, "Alle")
M.laufen(0.2)
pruefe("'Alle anderen' gibt Bob und Cem Gold", ok4 == true and gold(bob) == 7 and gold(cem) == cemVorher + 7, text4)
pruefe("'Alle anderen' gibt Anna nichts", gold(anna) == annaVorher)

-- Unsinnige Eingaben
local ok5, text5 = fragen(anna, "Ausfuehren", "GoldAnSpieler", 10, "999999")
pruefe("Unbekannter Spieler: freundliche Meldung, nichts passiert", ok5 == true and gold(bob) == 7, text5)
local ok6 = fragen(anna, "Ausfuehren", "GoldAnSpieler", 0 / 0, "2002")
M.laufen(0.2)
pruefe("Ungültige Zahl (NaN) macht nichts kaputt", gold(bob) == 7 + 100000 or gold(bob) == 7, gold(bob))

-- Bob darf den Befehl nicht benutzen (auch nicht, wenn er die Nachricht selbst schickt)
local bobVorher = gold(bob)
local annaJetzt = gold(anna)
local ok7, text7 = fragen(bob, "Ausfuehren", "GoldAnSpieler", 1e9, "1001")
local ok8 = fragen(bob, "Ausfuehren", "GoldGeben", 1e9)
local ok9 = fragen(bob, "Liste")
M.laufen(0.2)
pruefe("Bob wird abgewiesen", ok7 == false and ok8 == false and ok9 == false, text7)
pruefe("Bob kann Anna kein Gold geben", gold(anna) == annaJetzt)
pruefe("Bob kann sich kein Gold geben", gold(bob) == bobVorher)

-- Spieler verlässt den Server
M.spielerWeg(cem)
M.lokalerSpieler = anna
local ok10, text10 = fragen(anna, "Ausfuehren", "GoldAnSpieler", 5, "3003")
pruefe("Gegangener Spieler: freundliche Meldung", ok10 == true and type(text10) == "string" and text10:find("nicht mehr") ~= nil, text10)

local laufzeit = 0
for _, f in M.fehler do
	laufzeit += 1
	print("  Fehler: " .. tostring(f.text))
end
pruefe("Keine Laufzeitfehler", laufzeit == 0, laufzeit)

print(if fehler == 0 then "\nAlles OK" else "\n" .. fehler .. " Prüfungen fehlgeschlagen")
process.exit(if fehler == 0 then 0 else 1)
