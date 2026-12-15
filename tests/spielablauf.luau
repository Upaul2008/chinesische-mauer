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
-- 5a. Zwei Spieler: jeder hat seine eigene Parzelle, Mauer und Grube
----------------------------------------------------------------------
abbauen = remote(game, GameConfig.Remotes.SteinAbbauen) -- neuer Server, neue Remotes
local zweiter = Welt.spielerKommt("Freund", 5151, 10)
pruefe("Zweiter Spieler bekommt Parzelle 2", zweiter:GetAttribute("Parzelle") == 2, tostring(zweiter:GetAttribute("Parzelle")))
pruefe("Zweiter Spieler hat eine eigene leere Mauer", (zweiter:GetAttribute("MauerZiegel") or -1) == 0 and mauerZiel(zweiter) ~= nil and mauerZiel(zweiter) ~= mauerZiel(spieler), tostring(zweiter:GetAttribute("MauerZiegel")))
pruefe("Erste Mauer bleibt, wenn der zweite kommt", spieler:GetAttribute("MauerZiegel") == mauerZiegelVorher, tostring(spieler:GetAttribute("MauerZiegel")))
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
pruefe("Erste Mauer unverändert", spieler:GetAttribute("MauerZiegel") == mauerZiegelVorher)
M.spielerWeg(zweiter)
M.laufen(8)
pruefe("Mauer des zweiten ist nach dem Gehen abgerissen", game.Workspace.MauerStrecke.Mauern:FindFirstChild("Mauer_2") == nil)
zweiter = Welt.spielerKommt("Freund", 5151, 10)
pruefe("Mauer des zweiten nach Wiederkommen wieder da", (zweiter:GetAttribute("MauerZiegel") or 0) == 25, tostring(zweiter:GetAttribute("MauerZiegel")))
M.spielerWeg(zweiter)
M.laufen(8)
M.lokalerSpieler = spieler -- die Attrappe kennt nur einen Client: wieder der erste Spieler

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
hinstellen(spieler, GameConfig.Fabrik.Position + Vector3.new(0, 3, 0))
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

----------------------------------------------------------------------
-- 6. Rebirth am Altar
----------------------------------------------------------------------
local rebirthsVorher = spieler:GetAttribute("Rebirths") or 0
local punkteVorher = Fortschritt.holen(spieler).Skilltree.Punkte
hinstellen(spieler, GameConfig.Rebirth.AltarPosition + Vector3.new(0, 3, 6))
M.laufen(1)
client(function()
	remote(game, GameConfig.Remotes.RebirthBestaetigen):FireServer()
end)
M.laufen(10)
pruefe("Rebirth zählt hoch", (spieler:GetAttribute("Rebirths") or 0) == rebirthsVorher + 1, tostring(spieler:GetAttribute("Rebirths")))
pruefe("Rebirth setzt Gold zurück", gold.Value < 1000, gold.Value .. " Gold")
pruefe("Rebirth: Steinbruch bleibt frei", (spieler:GetAttribute("Steinbrueche") or ""):find(GameConfig.Steinbrueche[2].Id) ~= nil)
pruefe("Rebirth: Skillpunkte dazu", Fortschritt.holen(spieler).Skilltree.Punkte > punkteVorher, punkteVorher .. " -> " .. Fortschritt.holen(spieler).Skilltree.Punkte)
pruefe("Rebirth: RebirthsGesamt zählt mit", (spieler:GetAttribute("RebirthsGesamt") or 0) >= 1, tostring(spieler:GetAttribute("RebirthsGesamt")))
pruefe("Rebirth: Inventar leer", steineZaehlen(spieler) == 0 and ziegelZaehlen(spieler) == 0)
pruefe("Rebirth: Mitarbeiter entlassen", next(Automatik.holen(spieler).Mitarbeiter) == nil)
pruefe("Rebirth: Fabrik bleibt", Automatik.holen(spieler).Fabrik.Gekauft == true and #Automatik.holen(spieler).Fabrik.Platziert >= 1)
pruefe("Rebirth: Skilltree bleibt", Fortschritt.hatGelernt(spieler, GameConfig.Fabrik.BrauchtFaehigkeit))

-- Weiterspielen nach dem Rebirth: speichern und laden klappt noch
M.spielerWeg(spieler)
M.herunterfahren(5)
game, GameConfig = Welt.serverStarten(8)
spieler = Welt.spielerKommt("Tester", 4242, 15)
pruefe("Rebirth nach Neustart gespeichert", (spieler:GetAttribute("Rebirths") or 0) == rebirthsVorher + 1, tostring(spieler:GetAttribute("Rebirths")))
M.laufen(30)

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
