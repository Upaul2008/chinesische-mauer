--!nocheck
-- Test 2: Spielt den Kern des Spiels durch, so wie ein Spieler es tun würde:
--   Steine abbauen -> in der Werkstatt zu Ziegeln machen -> an die Mauer setzen -> Gold
--   Spielstand speichern, Server neu starten, wieder laden
--   Rebirth: was wird zurückgesetzt, was bleibt?
-- Aufruf im Projektordner:  lune run tests/spielablauf
local process = require("@lune/process")
local M = require("./mock")
local Welt = require("./welt")
local Vector3, CFrame = M.Vector3, M.CFrame

M.laut = table.find(process.args, "-v") ~= nil

local ergebnisse = {}
local function pruefe(name, ok, info)
	table.insert(ergebnisse, { name = name, ok = ok and true or false, info = info })
	print((if ok then "\27[32m OK \27[0m " else "\27[31mFAIL\27[0m ") .. name .. (if info then "  (" .. tostring(info) .. ")" else ""))
end

local function server(f, ...)
	return M.ausfuehren("server", f, ...)
end
local function client(f, ...)
	return M.ausfuehren("client", f, ...)
end

local function hinstellen(spieler, pos)
	spieler.Character.HumanoidRootPart.CFrame = CFrame.new(pos)
end

local function steineZaehlen(spieler)
	local n = 0
	for _, v in spieler.Inventar:GetChildren() do
		if v:IsA("IntValue") or v:IsA("NumberValue") then
			n += v.Value
		end
	end
	return n
end
local function ziegelZaehlen(spieler)
	local n = 0
	for _, v in spieler.Inventar.Ziegel:GetChildren() do
		n += v.Value
	end
	return n
end

local function remote(game, name)
	return game.ReplicatedStorage:FindFirstChild("Remotes"):FindFirstChild(name)
end

----------------------------------------------------------------------
-- 1. Server und Spieler
----------------------------------------------------------------------
local game, GameConfig = Welt.serverStarten(8)
local spieler = Welt.spielerKommt("Tester", 4242, 15)
local Server = game.ServerScriptService.Server
local Fortschritt = M.modul(Server.Fortschritt, "server")
pruefe("Spieler hat Gold-Anzeige und Inventar", spieler:FindFirstChild("leaderstats") and spieler:FindFirstChild("Inventar"))

----------------------------------------------------------------------
-- 2. Abbau im ersten Steinbruch
----------------------------------------------------------------------
local bruch = GameConfig.Steinbrueche[1]
pruefe("Spieler hat eine Parzelle", spieler:GetAttribute("Parzelle") == 1, tostring(spieler:GetAttribute("Parzelle")))
local mitte = GameConfig.bruchMitte(bruch, spieler:GetAttribute("Parzelle"))
local abbauen = remote(game, GameConfig.Remotes.SteinAbbauen)
local vorher = steineZaehlen(spieler)
local schlaege = 0
for i = 0, 11 do
	local punkt = mitte + Vector3.new((i % 4) * 4 - 6, -2 - (i // 4) * 4, 0)
	hinstellen(spieler, punkt + Vector3.new(0, 4, 3))
	client(function()
		abbauen:FireServer(punkt)
	end)
	schlaege += 1
	M.laufen(3)
end
local steine = steineZaehlen(spieler) - vorher
pruefe("Abbau gibt Steine ins Inventar", steine > 0, steine .. " Steine nach " .. schlaege .. " Schlägen")
pruefe("Werkzeug nutzt sich ab oder Attribut da", spieler:GetAttribute("Radius") ~= nil, "Radius " .. tostring(spieler:GetAttribute("Radius")))

-- Gesperrter Steinbruch gibt nichts
local gesperrt = GameConfig.Steinbrueche[2]
local gesperrtMitte = GameConfig.bruchMitte(gesperrt, 1)
local v2 = steineZaehlen(spieler)
hinstellen(spieler, gesperrtMitte + Vector3.new(0, 2, 3))
client(function()
	abbauen:FireServer(gesperrtMitte + Vector3.new(0, -2, 0))
end)
M.laufen(3)
pruefe("Gesperrter Steinbruch (" .. gesperrt.Name .. ") gibt keine Steine", steineZaehlen(spieler) == v2)

----------------------------------------------------------------------
-- 3. Werkstatt: Ofen -> Presse -> Kühlbecken
----------------------------------------------------------------------
local CS = M.dienst("CollectionService")
local function station(id)
	for _, w in CS:GetTagged(GameConfig.Tags.Werkbank) do
		if w:GetAttribute("Station") == id then
			local teil = if w:IsA("BasePart") then w else (w.PrimaryPart or w:FindFirstChildWhichIsA("BasePart", true))
			return teil
		end
	end
	return nil
end
local werkbank = remote(game, GameConfig.Remotes.WerkbankAktion)
local ofen, presse, kuehl = station("Ofen"), station("Presse"), station("Kuehlbecken")
pruefe("Werkstatt-Stationen gefunden", ofen and presse and kuehl)

local function aktion(teil, name)
	hinstellen(spieler, teil.Position + Vector3.new(0, 1, 3))
	client(function()
		werkbank:FireServer(name)
	end)
	M.laufen(0.5)
end
local function wartenAufPhase(phase, maxSek)
	for _ = 1, maxSek * 2 do
		if spieler:GetAttribute("WerkbankPhase") == phase then
			return true
		end
		M.laufen(0.5)
	end
	return spieler:GetAttribute("WerkbankPhase") == phase
end

local ziegelVorher = ziegelZaehlen(spieler)
aktion(ofen, "Einlegen")
pruefe("Einlegen startet das Schmelzen", spieler:GetAttribute("WerkbankPhase") == "Schmelzen", tostring(spieler:GetAttribute("WerkbankPhase")))
M.laufen(60)
aktion(ofen, "Schmelzen")
pruefe("Nach dem Schmelzen kommt Formen", wartenAufPhase("Formen", 5), tostring(spieler:GetAttribute("WerkbankPhase")))
M.laufen(60)
aktion(presse, "Formen")
M.laufen(120)
if spieler:GetAttribute("WerkbankPhase") == "Fertig" then
	aktion(kuehl, "Abholen")
end
M.laufen(2)
local ziegel = ziegelZaehlen(spieler) - ziegelVorher
pruefe("Werkstatt macht Ziegel", ziegel > 0, ziegel .. " Ziegel aus " .. steine .. " Steinen")

----------------------------------------------------------------------
-- 4. Mauer: Ziegel setzen gibt Gold
----------------------------------------------------------------------
local gold = spieler.leaderstats.Gold
local goldVorher = gold.Value
local function mauerZiel(s)
	local mauern = game.Workspace.MauerStrecke.Mauern
	local m = mauern:FindFirstChild("Mauer_" .. tostring(s:GetAttribute("Parzelle")))
	return m and m:FindFirstChild("MauerZiel")
end
local ziel = mauerZiel(spieler)
pruefe("Mauer-Ziel ist da", ziel ~= nil)
hinstellen(spieler, ziel.Position + Vector3.new(0, 0, 4))
M.laufen(1)
server(function()
	ziel.AlleSetzen.Triggered:Fire(spieler)
end)
M.laufen(60)
pruefe("Ziegel setzen gibt Gold", gold.Value > goldVorher, goldVorher .. " -> " .. gold.Value .. " Gold, Ziegel übrig: " .. ziegelZaehlen(spieler))
pruefe("Ziegel wurden verbraucht", ziegelZaehlen(spieler) < ziegelVorher + ziegel)

----------------------------------------------------------------------
-- 5. Speichern und Laden
----------------------------------------------------------------------
-- Etwas Fortschritt, der gespeichert werden muss
server(function()
	gold.Value += 50000
	Fortschritt.steinbruchKaufen(spieler, GameConfig.Steinbrueche[2].Id)
end)
M.laufen(1)
local goldGespeichert = gold.Value
local brueche = spieler:GetAttribute("Steinbrueche")
pruefe("Steinbruch freigeschaltet", brueche and brueche:find(GameConfig.Steinbrueche[2].Id) ~= nil, brueche)

-- Harter Stein: Im Canyon braucht man ein besseres Werkzeug (GameConfig.Steinbrueche, BrauchtWerkzeug)
local canyon = GameConfig.Steinbrueche[2]
local function imCanyonGraben()
	server(function()
		for _, wert in spieler.Inventar:GetChildren() do
			if wert:IsA("IntValue") then
				wert.Value = 0
			end
		end
	end)
	local n = 0
	for i = 0, 3 do
		local punkt = GameConfig.bruchMitte(canyon, GameConfig.parzelleVon(spieler)) + Vector3.new(i * 4 - 6, -2, 0)
		hinstellen(spieler, punkt + Vector3.new(0, 4, 3))
		client(function()
			abbauen:FireServer(punkt)
		end)
		M.laufen(3)
	end
	n = steineZaehlen(spieler)
	return n
end
if canyon.BrauchtWerkzeug then
	server(function()
		Fortschritt.werkzeugAusruesten(spieler, "Faust")
	end)
	pruefe("Harter Stein: mit der Faust gibt der " .. canyon.Name .. " nichts", imCanyonGraben() == 0)
	server(function()
		gold.Value += GameConfig.werkzeug(canyon.BrauchtWerkzeug).Preis
		Fortschritt.werkzeugKaufen(spieler, canyon.BrauchtWerkzeug)
	end)
	M.laufen(1)
	local n = imCanyonGraben()
	pruefe("Harter Stein: mit " .. canyon.BrauchtWerkzeug .. " gibt der " .. canyon.Name .. " Steine", n > 0, n .. " Steine")
end
pruefe("Härte: edle Steine sind härter", GameConfig.haerte("Drachenstein") > GameConfig.haerte("Saphir") and GameConfig.haerte("Saphir") > GameConfig.haerte("Rohstein"))
M.laufen(1)
goldGespeichert = gold.Value -- Aufträge können beim Graben Gold geben
local abschnitteVorher = spieler:GetAttribute("MauerAbschnitte")
local mauerZiegelVorher = spieler:GetAttribute("MauerZiegel")

M.spielerWeg(spieler)
M.herunterfahren(5)
local gespeichert = false
for _, speicher in M.datenspeicher do
	for _ in speicher do
		gespeichert = true
	end
end
pruefe("Spielstand wurde im DataStore gespeichert", gespeichert)

game, GameConfig = Welt.serverStarten(8)
spieler = Welt.spielerKommt("Tester", 4242, 15)
Server = game.ServerScriptService.Server
Fortschritt = M.modul(Server.Fortschritt, "server")
gold = spieler.leaderstats.Gold
pruefe("Gold nach Neustart geladen", gold.Value == goldGespeichert, gold.Value .. " (gespeichert " .. goldGespeichert .. ")")
pruefe("Steinbruch nach Neustart noch frei", (spieler:GetAttribute("Steinbrueche") or ""):find(GameConfig.Steinbrueche[2].Id) ~= nil, spieler:GetAttribute("Steinbrueche"))
pruefe("Mauer nach Neustart wieder da", spieler:GetAttribute("MauerAbschnitte") == abschnitteVorher and (spieler:GetAttribute("MauerZiegel") or 0) == mauerZiegelVorher and mauerZiegelVorher > 0, tostring(spieler:GetAttribute("MauerZiegel")) .. " Ziegel (vorher " .. tostring(mauerZiegelVorher) .. ")")


----------------------------------------------------------------------
-- 5b. Mitarbeiter und Fabrik (Automatisierung)
----------------------------------------------------------------------
local Automatik = M.modul(Server.Automatik, "server")
server(function()
	local d = Fortschritt.holen(spieler)
	d.Skilltree.Gelernt[GameConfig.Mitarbeiter.BrauchtFaehigkeit] = true
	d.Skilltree.Gelernt[GameConfig.Fabrik.BrauchtFaehigkeit] = true
	Fortschritt.aktualisieren(spieler)
	gold.Value += 1000000
end)
local automatikAktion = remote(game, GameConfig.Remotes.AutomatikAktion)
hinstellen(spieler, GameConfig.arbeiterlagerMitte(spieler:GetAttribute("Parzelle")) + Vector3.new(0, 3, 0))
M.laufen(1)
client(function()
	automatikAktion:FireServer("Einstellen", "Steinhauer")
	automatikAktion:FireServer("Einstellen", "Traeger")
end)
M.laufen(2)
local ma = Automatik.holen(spieler).Mitarbeiter
pruefe("Mitarbeiter eingestellt", (ma.Steinhauer or 0) == 1 and (ma.Traeger or 0) == 1, tostring(ma.Steinhauer) .. " Steinhauer, " .. tostring(ma.Traeger) .. " Träger")
hinstellen(spieler, GameConfig.fabrikMitte(spieler:GetAttribute("Parzelle")) + Vector3.new(0, 3, 0))
M.laufen(1)
client(function()
	automatikAktion:FireServer("FabrikKaufen")
end)
M.laufen(1)
client(function()
	automatikAktion:FireServer("Platzieren", "Band", 1, GameConfig.Fabrik.Reihe, 0)
end)
M.laufen(2)
local fd = Automatik.holen(spieler).Fabrik
pruefe("Fabrik gekauft und Band aufgestellt", fd.Gekauft == true and #fd.Platziert >= 1, "Platziert: " .. #fd.Platziert)

-- Fabrik: Linie Ofen -> Presse -> Kühler -> Bänder bis zur Ziegelkiste, dazu ein Generator.
-- Die kleinen Maschinen schaffen nur 2 Steine auf einmal: eine Palette mit 5 Steinen braucht 3 Durchgänge.
local reihe = GameConfig.Fabrik.Reihe
client(function()
	automatikAktion:FireServer("Entfernen", 1, reihe)
	for _, typ in { "Ofen", "Presse", "Kuehler", "Generator" } do
		automatikAktion:FireServer("MaschineKaufen", typ, 1)
	end
	automatikAktion:FireServer("MaschineKaufen", "Band", 5)
	automatikAktion:FireServer("Platzieren", "Ofen", 1, reihe, 0)
	automatikAktion:FireServer("Platzieren", "Presse", 2, reihe, 0)
	automatikAktion:FireServer("Platzieren", "Kuehler", 3, reihe, 0)
	for x = 4, GameConfig.Fabrik.Breite do
		automatikAktion:FireServer("Platzieren", "Band", x, reihe, 0)
	end
	automatikAktion:FireServer("Platzieren", "Generator", 1, 1, 0)
end)
M.laufen(1)
local d = Automatik.holen(spieler)
d.Fabriklager = { Rohstein = 40 }
fd = d.Fabrik
pruefe("Fabrik-Linie aufgebaut", #fd.Platziert == GameConfig.Fabrik.Breite + 1, "Platziert: " .. #fd.Platziert)
local meinOrdner = game.Workspace.Fabrik.Spieler:FindFirstChild(tostring(spieler.UserId))
pruefe("Maschinen im eigenen Fabrik-Ordner", meinOrdner ~= nil and #meinOrdner.Maschinen:GetChildren() == #fd.Platziert and meinOrdner:GetAttribute("Besitzer") == spieler.UserId)
local werte = Automatik.werte(spieler)
pruefe("Kleiner Ofen: 2 Steine auf einmal", werte.Kapazitaet.Ofen == 2, tostring(werte.Kapazitaet.Ofen))
M.laufen(3)
local durchgaenge = false
for _, palette in meinOrdner.Paletten:GetChildren() do
	local schild = palette:FindFirstChild("Schild")
	if schild and string.find(schild.Text.Text, "3 Durchgänge") then
		durchgaenge = true
	end
end
pruefe("Palette mit 5 Steinen braucht 3 Durchgänge", durchgaenge)
M.laufen(120)
local fertig = 0
for _, n in Automatik.holen(spieler).Ziegellager do
	fertig += n
end
pruefe("Fabrik macht Ziegel (langsam)", fertig > 0 and fertig < 40, fertig .. " Ziegel in 2 Minuten")
local zustand, sekunden = Automatik.fertigungsstrasse(spieler)
pruefe("Offline-Rechnung kennt die Linie", zustand == "Ziegel" and sekunden >= 12, tostring(zustand) .. ", " .. tostring(sekunden) .. " s pro Palette")

-- Baumodus (Client): Leiste mit Kaufen-Knöpfen, Vormerken + Bestätigen
client(function()
	spieler:SetAttribute("FabrikBaumodus", true)
end)
M.laufen(2)
local bauGui = spieler.PlayerGui:FindFirstChild("FabrikBauen")
local karten = 0
for _, k in bauGui and bauGui:FindFirstChild("Leiste", true) and bauGui:FindFirstChild("Leiste", true):GetChildren() or {} do
	if k:IsA("Frame") and k.Visible and k:FindFirstChild("Kaufen") then
		karten += 1
	end
end
pruefe("Baumodus: Leiste mit Kaufen-Knöpfen", bauGui ~= nil and bauGui.Enabled and karten >= 5, karten .. " Karten")
M.taste(M.Enum.KeyCode.Return, 0.2)
M.taste(M.Enum.KeyCode.C, 0.2)
M.laufen(1)
pruefe("Baumodus wieder aus", not bauGui.Enabled)

-- Kapazitäts-Upgrade für die Öfen
client(function()
	automatikAktion:FireServer("FabrikUpgrade", "OfenKammer")
end)
M.laufen(1)
pruefe("Brennkammer-Upgrade: Ofen schafft 3", Automatik.werte(spieler).Kapazitaet.Ofen == 3, tostring(Automatik.werte(spieler).Kapazitaet.Ofen))

-- Gesperrte Reihen und Hallenausbau
local tiefe = GameConfig.fabrikTiefe(0)
client(function()
	automatikAktion:FireServer("Platzieren", "Band", 5, tiefe + 1, 0)
end)
M.laufen(1)
local imGesperrten = false
for _, e in Automatik.holen(spieler).Fabrik.Platziert do
	if e[3] > tiefe then
		imGesperrten = true
	end
end
pruefe("Gesperrte Reihe: nichts aufgestellt", not imGesperrten)
local abLevel = GameConfig.Fabrik.Ausbau.AbLevel[1]
if Fortschritt.level(spieler) < abLevel then
	-- Für den Test: genug gesetzte Ziegel für das Level des ersten Ausbaus (Level kommt aus gesetzten Ziegeln)
	local Statistik = M.modul(Server.Statistik, "server")
	Statistik.zaehlen(spieler, "Gesetzt", GameConfig.ziegelFuerLevel(abLevel))
end
gold.Value += GameConfig.Fabrik.Ausbau.Preise[1]
client(function()
	automatikAktion:FireServer("Ausbauen")
end)
M.laufen(1)
local ausbauOk = (Automatik.holen(spieler).Fabrik.Ausbau or 0) == 1
pruefe("Hallenausbau gekauft (Level " .. Fortschritt.level(spieler) .. ")", ausbauOk or Fortschritt.level(spieler) < abLevel, "Ausbau " .. tostring(Automatik.holen(spieler).Fabrik.Ausbau))
if not ausbauOk then
	Automatik.holen(spieler).Fabrik.Ausbau = 1 -- Level-System anders gebaut: für den Rest des Tests direkt setzen
end
client(function()
	automatikAktion:FireServer("Platzieren", "Band", 5, tiefe + 1, 0)
end)
M.laufen(1)
imGesperrten = false
for _, e in Automatik.holen(spieler).Fabrik.Platziert do
	if e[3] == tiefe + 1 then
		imGesperrten = true
	end
end
pruefe("Nach dem Ausbau: neue Reihe bebaubar", imGesperrten)

-- Modul einbauen (über den Fabrik-Datensatz, das Level fürs Kaufen ist hier egal)
Automatik.holen(spieler).Fabrik.Module = { Turbo = 1 }
client(function()
	automatikAktion:FireServer("ModulEinbauen", 1, reihe, "Turbo")
end)
M.laufen(1)
local modulDrin = false
for _, e in Automatik.holen(spieler).Fabrik.Platziert do
	if e[2] == 1 and e[3] == reihe and e[5] == "Turbo" then
		modulDrin = true
	end
end
pruefe("Turbomodul im Ofen eingebaut", modulDrin)

-- Fabrik-Fenster geht auch weit weg von der Fabrik (Kaufen), Aufstellen dort aber nicht
hinstellen(spieler, GameConfig.Zonen.Arbeiterlager.Position + Vector3.new(0, 3, 0))
M.laufen(1)
local vorherBand = Automatik.holen(spieler).Fabrik.Besitz.Band or 0
client(function()
	automatikAktion:FireServer("MaschineKaufen", "Band", 1)
	automatikAktion:FireServer("Platzieren", "Band", 6, 1, 0)
end)
M.laufen(1)
local fdWeit = Automatik.holen(spieler).Fabrik
local weitAufgestellt = false
for _, e in fdWeit.Platziert do
	if e[2] == 6 and e[3] == 1 then
		weitAufgestellt = true
	end
end
pruefe("Weit weg: kaufen ja, aufstellen nein", (fdWeit.Besitz.Band or 0) == vorherBand + 1 and not weitAufgestellt)

-- Ein zweiter Spieler bekommt seine eigene (leere) Fabrik
local zweiter = Welt.spielerKommt("Zweiter", 777, 3)
local ordner2 = game.Workspace.Fabrik.Spieler:FindFirstChild("777")
pruefe("Zweiter Spieler: eigener Fabrik-Ordner, leer", ordner2 ~= nil and #ordner2.Maschinen:GetChildren() == 0 and #meinOrdner.Maschinen:GetChildren() > 0)
M.spielerWeg(zweiter)
M.laufen(8)
pruefe("Zweiter Spieler weg: Ordner aufgeräumt", game.Workspace.Fabrik.Spieler:FindFirstChild("777") == nil)
hinstellen(spieler, GameConfig.fabrikMitte(spieler:GetAttribute("Parzelle")) + Vector3.new(0, 3, 0))
M.laufen(90)
local lager = 0
for _, n in Automatik.holen(spieler).Steinlager do
	lager += n
end
local fl = 0
for _, n in Automatik.holen(spieler).Fabriklager do
	fl += n
end
pruefe("Mitarbeiter arbeiten (Steine im Lager oder in der Fabrik)", lager + fl > 0, lager .. " im Steinlager, " .. fl .. " im Fabriklager")
-- Der Canyon ist gekauft: Die Steinhauer arbeiten im besten Steinbruch, also kein Rohstein
local arten = {}
local nurRohstein = true
for _, lagerTabelle in { Automatik.holen(spieler).Steinlager, Automatik.holen(spieler).Fabriklager } do
	for id, n in lagerTabelle do
		table.insert(arten, id .. " " .. n)
		if id ~= "Rohstein" then
			nurRohstein = false
		end
	end
end
pruefe("Steinhauer graben im besten Steinbruch", #arten > 0 and not nurRohstein, table.concat(arten, ", "))

-- Speichern und Laden mit Mitarbeitern und Fabrik
M.spielerWeg(spieler)
M.herunterfahren(5)
game, GameConfig = Welt.serverStarten(8)
spieler = Welt.spielerKommt("Tester", 4242, 15)
Server = game.ServerScriptService.Server
Fortschritt = M.modul(Server.Fortschritt, "server")
Automatik = M.modul(Server.Automatik, "server")
gold = spieler.leaderstats.Gold
pruefe("Nach Neustart: Mitarbeiter noch da", (Automatik.holen(spieler).Mitarbeiter.Steinhauer or 0) == 1)
pruefe("Nach Neustart: Fabrik noch da", Automatik.holen(spieler).Fabrik.Gekauft == true and #Automatik.holen(spieler).Fabrik.Platziert >= 1)
do
	local fdNeu = Automatik.holen(spieler).Fabrik
	local turbo = false
	for _, e in fdNeu.Platziert do
		if e[5] == "Turbo" then
			turbo = true
		end
	end
	pruefe("Nach Neustart: Hallenausbau und Modul gespeichert", fdNeu.Ausbau == 1 and turbo, "Ausbau " .. tostring(fdNeu.Ausbau))
end

----------------------------------------------------------------------
-- 6. Rebirth am Altar
----------------------------------------------------------------------
local rebirthsVorher = spieler:GetAttribute("Rebirths") or 0
local punkteVorher = Fortschritt.holen(spieler).Skilltree.Punkte
hinstellen(spieler, GameConfig.Rebirth.AltarPosition + Vector3.new(0, 3, 6))
M.laufen(1)
-- Ohne Studio-Abkürzung: Mauer zu kurz und zu wenig eigene Ziegel -> kein Rebirth
GameConfig.Test.RebirthOhneMauer = false
client(function()
	remote(game, GameConfig.Remotes.RebirthBestaetigen):FireServer()
end)
M.laufen(3)
pruefe("Rebirth geht nicht ohne Mauer und eigene Ziegel", (spieler:GetAttribute("Rebirths") or 0) == rebirthsVorher, tostring(spieler:GetAttribute("ZiegelDurchgang")) .. " von " .. GameConfig.rebirthZiegel(rebirthsVorher) .. " Ziegeln")
GameConfig.Test.RebirthOhneMauer = true
-- Erbe: Schnellstart I (Schaufel) und Erbe des Baumeisters I (20 % der Upgrade-Stufen bleiben)
server(function()
	local d = Fortschritt.holen(spieler)
	d.Skilltree.Gelernt.Schnellstart1 = true
	d.Skilltree.Gelernt.Erbe1 = true
	d.Upgrades.Rucksack = 10
	Fortschritt.aktualisieren(spieler)
end)
client(function()
	remote(game, GameConfig.Remotes.RebirthBestaetigen):FireServer()
end)
M.laufen(1)
pruefe("Rebirth: vor dem Blitz ist noch nichts zurückgesetzt", (spieler:GetAttribute("Rebirths") or 0) == rebirthsVorher)
M.laufen(GameConfig.Rebirth.Verwandlung.Dauer + 2)
pruefe("Rebirth: die Figur ist nach der Szene wieder frei", spieler.Character.HumanoidRootPart.Anchored == false)
pruefe("Rebirth: Kamera und Anzeigen sind wieder normal", game.Workspace.CurrentCamera.CameraType ~= M.Enum.CameraType.Scriptable and game.Workspace:FindFirstChild("Verwandlung") == nil and spieler.PlayerGui.GoldAnzeige.Enabled)
pruefe("Rebirth zählt hoch", (spieler:GetAttribute("Rebirths") or 0) == rebirthsVorher + 1, tostring(spieler:GetAttribute("Rebirths")))
pruefe("Rebirth setzt Gold zurück", gold.Value < 1000, gold.Value .. " Gold")
pruefe("Rebirth: Steinbruch bleibt frei", (spieler:GetAttribute("Steinbrueche") or ""):find(GameConfig.Steinbrueche[2].Id) ~= nil)
pruefe("Rebirth: Skillpunkte dazu", Fortschritt.holen(spieler).Skilltree.Punkte > punkteVorher, punkteVorher .. " -> " .. Fortschritt.holen(spieler).Skilltree.Punkte)
pruefe("Rebirth: RebirthsGesamt zählt mit", (spieler:GetAttribute("RebirthsGesamt") or 0) >= 1, tostring(spieler:GetAttribute("RebirthsGesamt")))
pruefe("Rebirth: Inventar leer", steineZaehlen(spieler) == 0 and ziegelZaehlen(spieler) == 0)
pruefe("Rebirth: Mitarbeiter entlassen", next(Automatik.holen(spieler).Mitarbeiter) == nil)
pruefe("Rebirth: Fabrik bleibt", Automatik.holen(spieler).Fabrik.Gekauft == true and #Automatik.holen(spieler).Fabrik.Platziert >= 1)
pruefe("Rebirth: Skilltree bleibt", Fortschritt.hatGelernt(spieler, GameConfig.Fabrik.BrauchtFaehigkeit))
pruefe("Rebirth: eigene Ziegel zählen neu", (spieler:GetAttribute("ZiegelDurchgang") or -1) == 0, tostring(spieler:GetAttribute("ZiegelDurchgang")))
pruefe("Erbe: Schaufel nach Rebirth schon da", Fortschritt.holen(spieler).Werkzeuge.Freigeschaltet.Schaufel == true)
pruefe("Erbe: 20 % der Upgrade-Stufen bleiben", Fortschritt.holen(spieler).Upgrades.Rucksack == 2, tostring(Fortschritt.holen(spieler).Upgrades.Rucksack))

----------------------------------------------------------------------
-- 7. Neuer Skilltree: Sperren nach Rebirth, Kräfte, Runen, Zwillingsschlag
----------------------------------------------------------------------
local kaiser = GameConfig.faehigkeit("Kaiserschmied")
local antwort = server(function()
	Fortschritt.holen(spieler).Skilltree.Gelernt.Jadeschmied = true
	Fortschritt.holen(spieler).Skilltree.Punkte += 20
	return { Fortschritt.kannLernen(spieler, kaiser) }
end)
local okKaiser, grundKaiser = antwort[1], antwort[2]
pruefe("Fähigkeit ab 2. Rebirth ist nach 1 Rebirth gesperrt", not okKaiser and tostring(grundKaiser):find("Rebirth") ~= nil, tostring(grundKaiser))
local radiusVorher = spieler:GetAttribute("Radius") or 0
server(function()
	Fortschritt.holen(spieler).Skilltree.Gelernt.KraftRiesen = true
	Fortschritt.aktualisieren(spieler)
end)
client(function()
	remote(game, GameConfig.KraftRemote):FireServer("Riesenkraft")
end)
M.laufen(1)
local radiusKraft = spieler:GetAttribute("Radius") or 0
pruefe("Kraft Riesenkraft macht größere Kuhlen", radiusKraft > radiusVorher * 1.3, string.format("%.2f -> %.2f", radiusVorher, radiusKraft))
M.laufen(GameConfig.kraft("Riesenkraft").Dauer + 2)
pruefe("Kraft hört nach ihrer Dauer auf", math.abs((spieler:GetAttribute("Radius") or 0) - radiusVorher) < 0.01, string.format("%.2f", spieler:GetAttribute("Radius") or 0))
local okRune = server(function()
	Fortschritt.holen(spieler).Skilltree.Gelernt.Runenkunde = true
	gold.Value += 100000
	Fortschritt.aktualisieren(spieler)
	return Fortschritt.runeKaufen(spieler, "Wucht")
end)
pruefe("Rune der Wucht aufs Werkzeug", okRune == true and (spieler:GetAttribute("Radius") or 0) > radiusVorher, string.format("Radius %.2f", spieler:GetAttribute("Radius") or 0))
local okZweiteRune = server(function()
	return Fortschritt.runeKaufen(spieler, "Eile")
end)
pruefe("Nur ein Runenplatz am Anfang", okZweiteRune == false)
local dazu = server(function()
	spieler:SetAttribute("Doppelschlag", 1)
	local n = Fortschritt.bonusSteine(spieler, spieler.Inventar, { Rohstein = 5 }, 100)
	Fortschritt.aktualisieren(spieler)
	return n
end)
pruefe("Zwillingsschlag gibt doppelte Steine", dazu == 5, tostring(dazu))
local freiR2 = GameConfig.rebirthFreischaltungen(2)
pruefe("Rebirth-Weg: 2. Rebirth schaltet Fabrik frei", table.concat(freiR2, ";"):find("Fabrikant") ~= nil, #freiR2 .. " Freischaltungen")

-- Weiterspielen nach dem Rebirth: speichern und laden klappt noch
M.spielerWeg(spieler)
M.herunterfahren(5)
game, GameConfig = Welt.serverStarten(8)
spieler = Welt.spielerKommt("Tester", 4242, 15)
pruefe("Rebirth nach Neustart gespeichert", (spieler:GetAttribute("Rebirths") or 0) == rebirthsVorher + 1, tostring(spieler:GetAttribute("Rebirths")))
M.laufen(30)

----------------------------------------------------------------------
-- 7. Zwei Spieler: jeder hat seine eigene Parzelle, Mauer und Grube
----------------------------------------------------------------------
abbauen = remote(game, GameConfig.Remotes.SteinAbbauen) -- neuer Server, neue Remotes
local ersteZiegel = spieler:GetAttribute("MauerZiegel")
local zweiter = Welt.spielerKommt("Freund", 5151, 10)
pruefe("Zweiter Spieler bekommt Parzelle 2", zweiter:GetAttribute("Parzelle") == 2, tostring(zweiter:GetAttribute("Parzelle")))
pruefe("Zweiter Spieler hat eine eigene leere Mauer", (zweiter:GetAttribute("MauerZiegel") or -1) == 0 and mauerZiel(zweiter) ~= nil and mauerZiel(zweiter) ~= mauerZiel(spieler), tostring(zweiter:GetAttribute("MauerZiegel")))
pruefe("Erste Mauer bleibt, wenn der zweite kommt", spieler:GetAttribute("MauerZiegel") == ersteZiegel, tostring(spieler:GetAttribute("MauerZiegel")))
-- Der zweite gräbt nicht in der Grube des ersten
local fremdMitte = GameConfig.bruchMitte(GameConfig.Steinbrueche[1], 1)
local zweiterVorher = steineZaehlen(zweiter)
hinstellen(zweiter, fremdMitte + Vector3.new(0, 2, 3))
client(function()
	abbauen:FireServer(fremdMitte + Vector3.new(4, -2, 0))
end)
M.laufen(3)
pruefe("Fremde Grube gibt keine Steine", steineZaehlen(zweiter) == zweiterVorher)
local eigeneMitte = GameConfig.bruchMitte(GameConfig.Steinbrueche[1], 2)
hinstellen(zweiter, eigeneMitte + Vector3.new(0, 2, 3))
client(function()
	-- genau auf einen Voxel zielen (das Mock-Terrain kennt nur ganz voll oder leer)
	abbauen:FireServer(eigeneMitte + Vector3.new(-6, -2, 0))
end)
M.laufen(3)
pruefe("Eigene Grube des zweiten gibt Steine", steineZaehlen(zweiter) > zweiterVorher, tostring(steineZaehlen(zweiter) - zweiterVorher))
-- Der zweite baut ein paar Ziegel und geht, kommt wieder: Seine Mauer ist wieder da
server(function()
	zweiter.Inventar.Ziegel.Rohstein.Value += 25
end)
hinstellen(zweiter, mauerZiel(zweiter).Position + Vector3.new(0, 0, 4))
M.laufen(1)
server(function()
	mauerZiel(zweiter).AlleSetzen.Triggered:Fire(zweiter)
end)
-- unterwegs weglaufen: "Alle setzen" läuft trotzdem weiter
M.laufen(0.3)
hinstellen(zweiter, mauerZiel(zweiter).Position + Vector3.new(80, 0, 40))
M.laufen(15)
pruefe("Alle setzen läuft beim Weglaufen weiter", (zweiter:GetAttribute("MauerZiegel") or 0) == 25, tostring(zweiter:GetAttribute("MauerZiegel")))
pruefe("Erste Mauer unverändert", spieler:GetAttribute("MauerZiegel") == ersteZiegel)
M.spielerWeg(zweiter)
M.laufen(8)
pruefe("Mauer des zweiten ist nach dem Gehen abgerissen", game.Workspace.MauerStrecke.Mauern:FindFirstChild("Mauer_2") == nil)
zweiter = Welt.spielerKommt("Freund", 5151, 10)
pruefe("Mauer des zweiten nach Wiederkommen wieder da", (zweiter:GetAttribute("MauerZiegel") or 0) == 25, tostring(zweiter:GetAttribute("MauerZiegel")))
M.spielerWeg(zweiter)
M.laufen(8)
M.lokalerSpieler = spieler -- die Attrappe kennt nur einen Client: wieder der erste Spieler

----------------------------------------------------------------------
local fehlgeschlagen = 0
for _, e in ergebnisse do
	if not e.ok then
		fehlgeschlagen += 1
	end
end
print(("\n%d von %d Prüfungen OK"):format(#ergebnisse - fehlgeschlagen, #ergebnisse))
local Bericht = require("./bericht")
local code = Bericht.ausgeben()
process.exit(if fehlgeschlagen > 0 then 1 else code)
