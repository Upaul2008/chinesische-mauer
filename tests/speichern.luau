--!nocheck
-- Test: Spielstände gehen nicht verloren (src/server/DataStore.server.luau).
--   alter Spielstand lädt vollständig, Fehler beim Laden überschreibt nichts, kurze Störungen
--   werden wiederholt, zwei Server überschreiben sich nicht, Kasino-Gold geht nicht verloren.
-- Aufruf im Projektordner:  lune run tests/speichern
local process = require("@lune/process")
local serde = require("@lune/serde")
local M = require("./mock")
local Welt = require("./welt")

M.laut = table.find(process.args, "-v") ~= nil

local fehler = 0
local function pruefe(name, ok, info)
	if not ok then
		fehler += 1
	end
	print((if ok then "\27[32m OK \27[0m " else "\27[31mFAIL\27[0m ") .. name .. (if info ~= nil then "  (" .. tostring(info) .. ")" else ""))
end

local game, GameConfig, speicherName
local alleErfolge = {} -- sonst gibt es beim Laden Gold für neue Erfolge

local function serverStarten()
	M.speicherStoerung = nil
	game, GameConfig = Welt.serverStarten(3)
	speicherName = GameConfig.speicherName and GameConfig.speicherName(GameConfig.DataStore.Name) or "Spielstand_v2"
	M.datenspeicher[speicherName] = M.datenspeicher[speicherName] or {}
	alleErfolge = {}
	for _, erfolg in M.modul(game.ReplicatedStorage.Shared.ZieleConfig, "server").Erfolge do
		table.insert(alleErfolge, erfolg.Id)
	end
end
-- Nur der Server zählt hier. Ohne die Client-Skripte ist der Test viel schneller.
local function kommt(name, userId, sek)
	local spieler = M.spielerHinzu(name, userId)
	M.figurBauen(spieler)
	M.laufen(sek)
	return spieler
end
local function lesen(userId)
	local s = M.datenspeicher[speicherName]["Spieler_" .. userId]
	return if s then serde.decode("json", s) else nil
end
local function schreiben(userId, stand)
	M.datenspeicher[speicherName]["Spieler_" .. userId] = serde.encode("json", stand)
end
local function gold(spieler)
	return spieler.leaderstats.Gold
end
local function modul(name)
	return M.modul(game.ServerScriptService.Server[name], "server")
end
local function autosave()
	M.laufen(GameConfig.DataStore.AutoSpeichernSekunden + 5)
end

-- So sieht ein Spielstand aus, den die alte Version (ohne Sitzungssperre) gespeichert hat
local function alterStand(goldMenge)
	return {
		Version = 2,
		Gold = goldMenge,
		Rohsteine = { Rohstein = 7, Granit = 2 },
		Ziegel = { Rohstein = 5, Granit_Poliert = 3 },
		Funde = { Vase = 1 },
		Werkzeuge = { Freigeschaltet = { "Faust", "Schraubenzieher", "Schaufel" }, Haltbarkeit = {}, Stufen = { Schaufel = 2 }, Ausgeruestet = "Schaufel", Dynamit = 4, Runen = {} },
		Skilltree = { Punkte = 6, Gekauft = 0, Gelernt = { "Polieren" }, LevelBelohnt = 9 },
		Upgrades = { Rucksack = 3 },
		Rebirths = 2,
		Steinbrueche = { "Canyon" },
		Prestige = { Stufe = 1, Siegel = 4, Boni = { Kaisergold = 1 }, RebirthsGesamt = 8, GesetztBeiRebirth = 100 },
		Fahrzeuge = { Besitz = {}, Ladung = {} },
		Mauer = { Format = 2, Abschnitte = 2, Arten = { "Rohstein", "Granit" }, Aktuell = { { "Rohstein", 4 } } },
		Ziele = { Statistik = { Gesetzt = 964 }, TutorialFertig = true, Erfolge = alleErfolge },
		Automatik = { Mitarbeiter = { Steinhauer = 2 }, Steinlager = { Rohstein = 9 }, Fabriklager = {}, Ziegellager = {}, Fabrik = { Gekauft = true, Besitz = { Band = 4 }, Platziert = { { "Band", 1, 3, 0 } }, Ausbau = 1, Module = {} } },
	}
end

----------------------------------------------------------------------
print("\n1. Alter Spielstand (Version 10 und früher) lädt vollständig")
----------------------------------------------------------------------
serverStarten()
schreiben(1, alterStand(1234))
local a = kommt("Alt", 1, 8)
local function altPruefen(wann, spieler)
	local d = modul("Fortschritt").holen(spieler)
	local auto = modul("Automatik").holen(spieler)
	pruefe(wann .. ": Gold", gold(spieler).Value == 1234, gold(spieler).Value)
	pruefe(wann .. ": Steine, Ziegel und Funde", spieler.Inventar.Granit.Value == 2 and spieler.Inventar.Ziegel.Granit_Poliert.Value == 3 and spieler.Inventar.Funde.Vase.Value == 1)
	pruefe(wann .. ": Werkzeug, Dynamit und Skilltree", d.Werkzeuge.Ausgeruestet == "Schaufel" and d.Werkzeuge.Stufen.Schaufel == 2 and d.Werkzeuge.Dynamit == 4 and d.Skilltree.Gelernt.Polieren == true and d.Skilltree.Punkte >= 6)
	pruefe(wann .. ": Rebirths und Prestige", d.Rebirths == 2 and d.Prestige.Stufe == 1 and d.Prestige.Siegel == 4 and d.Prestige.RebirthsGesamt == 8)
	pruefe(wann .. ": Mauer", spieler:GetAttribute("MauerAbschnitte") == 2 and spieler:GetAttribute("MauerGesetzt") == 4)
	pruefe(wann .. ": Mitarbeiter und Fabrik", auto.Mitarbeiter.Steinhauer == 2 and auto.Fabrik.Gekauft and #auto.Fabrik.Platziert == 1)
end
altPruefen("Aus alter Version", a)
M.spielerWeg(a)
M.laufen(2)
serverStarten()
a = kommt("Alt", 1, 8)
altPruefen("Nach neuem Speichern", a)
pruefe("Version bleibt 2", lesen(1).Version == 2)

----------------------------------------------------------------------
print("\n2. Fehler beim Laden darf den guten Spielstand nicht überschreiben")
----------------------------------------------------------------------
local kaputt = alterStand(5000)
kaputt.Automatik.Fabrik.Platziert = { 5 } -- Automatik.laden bricht hier ab, NACHDEM Gold usw. schon da sind
schreiben(2, kaputt)
local b = kommt("Bruch", 2, 8)
gold(b).Value = 1
autosave()
pruefe("Autosave überschreibt nichts", lesen(2).Gold == 5000, lesen(2).Gold)
M.spielerWeg(b)
M.laufen(2)
pruefe("Verlassen überschreibt nichts", lesen(2).Gold == 5000, lesen(2).Gold)
M.fehler = {} -- dieser Fehler war Absicht

----------------------------------------------------------------------
print("\n3. Kurze Störung bei Roblox: Laden und Speichern werden wiederholt")
----------------------------------------------------------------------
schreiben(3, alterStand(777))
local ausfaelle = 2
M.speicherStoerung = function(_, name)
	if name == speicherName and ausfaelle > 0 then
		ausfaelle -= 1
		return true
	end
	return false
end
local c = kommt("Stoerung", 3, 30)
pruefe("Laden klappt nach 2 Fehlern", gold(c).Value == 777, gold(c).Value)
gold(c).Value = 888
ausfaelle = 2
M.spielerWeg(c)
M.laufen(20)
pruefe("Speichern beim Verlassen klappt nach 2 Fehlern", lesen(3).Gold == 888, lesen(3).Gold)

ausfaelle = math.huge
schreiben(31, alterStand(4000))
local c2 = kommt("Ausfall", 31, 120)
gold(c2).Value = 5
ausfaelle = 0
autosave()
M.spielerWeg(c2)
M.laufen(5)
pruefe("Laden klappt gar nicht: der Spielstand bleibt, wie er war", lesen(31).Gold == 4000, lesen(31).Gold)

----------------------------------------------------------------------
print("\n4. Zwei Server gleichzeitig")
----------------------------------------------------------------------
-- Der andere Server hat den Spieler noch offen und speichert gleich
local offen = alterStand(100)
offen.Sperre = { Sitzung = "anderer-server", Zeit = 1765000000, Nr = 3 }
schreiben(4, offen)
local d = kommt("Wechsel", 4, 6)
pruefe("Wartet, solange der andere Server offen ist", gold(d).Value == 0, gold(d).Value)
offen.Gold = 250
offen.Sperre.Frei = true
schreiben(4, offen)
M.laufen(15)
pruefe("Lädt den neuesten Stand, sobald der andere fertig ist", gold(d).Value == 250, gold(d).Value)

-- Jetzt übernimmt ein anderer Server: dieser hier darf nichts mehr überschreiben
local fremd = alterStand(9999)
fremd.Sperre = { Sitzung = "neuer-server", Zeit = 1765000000, Nr = 1 }
schreiben(4, fremd)
autosave()
M.spielerWeg(d)
M.laufen(3)
pruefe("Überschreibt den Stand eines neueren Servers nicht", lesen(4).Gold == 9999, lesen(4).Gold)

-- Abgestürzter Server: gibt nie frei. Nach einer Weile geht es trotzdem weiter.
local tot = alterStand(321)
tot.Sperre = { Sitzung = "abgestuerzt", Zeit = 1765000000, Nr = 1 }
schreiben(41, tot)
local e = kommt("Absturz", 41, 70)
pruefe("Nach einem Absturz wird übernommen", gold(e).Value == 321, gold(e).Value)

-- Schnell raus und wieder rein, während das Speichern noch hängt
gold(e).Value = 654
local haengt = true
M.speicherStoerung = function(_, name)
	return haengt and name == speicherName
end
M.spielerWeg(e)
local e2 = kommt("Absturz", 41, 1)
haengt = false
M.laufen(30)
pruefe("Schnelles Wiederkommen lädt den neuen Stand", gold(e2).Value == 654, gold(e2).Value)

-- Schnell gehen, bevor alles geladen ist
schreiben(42, alterStand(42))
local f = kommt("Kurz", 42, 0)
M.spielerWeg(f)
M.laufen(10)
pruefe("Sofort wieder gehen lässt den Stand heil", lesen(42).Gold == 42 and #lesen(42).Mauer.Arten == 2, lesen(42).Gold)
local sperre = lesen(42).Sperre
pruefe("... und lässt ihn nicht gesperrt zurück", sperre == nil or sperre.Frei == true)

----------------------------------------------------------------------
print("\n5. Kasino: Gewinn, der noch auf die Animation wartet")
----------------------------------------------------------------------
local function kasinoRunde(userId, ende)
	M.speicherStoerung = nil
	schreiben(userId, alterStand(100000))
	local spieler = kommt("Kasino" .. userId, userId, 8)
	local platz
	for _, p in game:GetService("CollectionService"):GetTagged(GameConfig.Tags.Kasino) do
		if p:GetAttribute("Spiel") == "Muenze" then
			platz = p
		end
	end
	spieler.Character.HumanoidRootPart.CFrame = M.CFrame.new(platz.Position + M.Vector3.new(0, 0, 2))
	local remotes = game.ReplicatedStorage.Remotes
	local gewinn
	remotes[GameConfig.Remotes.KasinoErgebnis].OnClientEvent:Connect(function(e)
		if e.Spiel == "Muenze" and e.Gewinn then
			gewinn = e.Gewinn
		end
	end)
	for _ = 1, 40 do
		gewinn = nil
		local vorher = gold(spieler).Value
		M.ausfuehren("client", function()
			remotes[GameConfig.Remotes.KasinoSpielen]:FireServer("Muenze", 1000, "Kopf")
		end)
		M.laufen(0.2)
		if gewinn and gewinn > 0 then
			ende(spieler)
			local erwartet = vorher - 1000 + gewinn
			pruefe("Gewinn ist gespeichert", lesen(userId).Gold == erwartet, lesen(userId).Gold .. " erwartet " .. erwartet)
			return
		end
		M.laufen(GameConfig.Kasino.Muenze.Dauer + 1)
	end
	pruefe("Münzwurf gewonnen", false)
end
print("  beim Verlassen")
kasinoRunde(5, function(spieler)
	M.spielerWeg(spieler)
	M.laufen(3)
end)

----------------------------------------------------------------------
print("\n6. Kaputte Zahlen blockieren das Speichern nicht, Studio hat einen eigenen Speicher")
----------------------------------------------------------------------
schreiben(7, alterStand(10))
local g = kommt("Zahl", 7, 8)
modul("Automatik").holen(g).Steinlager.Rohstein = 0 / 0
gold(g).Value = 20
M.spielerWeg(g)
M.laufen(15)
pruefe("NaN im Spielstand: es wird trotzdem gespeichert", lesen(7).Gold == 20, lesen(7).Gold)
local studioName = speicherName
M.studio = false
local echterName = GameConfig.speicherName(GameConfig.DataStore.Name)
M.studio = true
pruefe("Im echten Spiel heißt der Speicher weiter Spielstand_v2", echterName == "Spielstand_v2", echterName)
pruefe("Studio benutzt einen anderen Speicher", studioName ~= echterName, studioName)

print("\n7. Server fährt herunter, während ein Kasino-Gewinn noch aussteht")
kasinoRunde(6, function()
	M.herunterfahren(5)
end)

print()
print(if fehler == 0 then "Alle Prüfungen OK" else fehler .. " Prüfungen fehlgeschlagen")
local code = require("./bericht").ausgeben()
process.exit(if fehler > 0 then 1 else code)
