-- Fortschritt: Welche Werkzeuge und Fähigkeiten hat ein Spieler, und was folgt daraus?
--
-- Dieses Modul merkt sich pro Spieler:
--   Werkzeuge: welche Werkzeuge freigeschaltet sind, wie viele Schläge jedes noch hält,
--              welche Upgrade-Stufe jedes hat, welches man in der Hand hat, wie viel Dynamit.
--   Skilltree: wie viele Skillpunkte man hat, wie viele man schon gekauft hat,
--              und welche Fähigkeiten gelernt sind.
--   Upgrades:  welche Stufe jedes Upgrade aus dem Upgrades-Laden hat.
--
-- Daraus berechnet es die Spieler-Werte, die die anderen Skripte lesen (als Attribute):
--   Radius, Abklingzeit, Reichweite, Halten, Tragkraft -> Abbau.server.luau
--   ZeitProStein                      -> Verarbeitung.server.luau
--   ZeitProZiegel, GoldFaktor         -> Mauer.server.luau
--   FundFaktor                        -> Abbau.server.luau (Chance auf Funde)
--   Laufen                            -> Lauftempo der Spielfigur
--   OfenPlatz                         -> Verarbeitung.server.luau (so viele Steine pro Ladung)
--   LadeplatzFaktor, FahrTempoFaktor, FahrAnzugFaktor -> Wagen (Upgrades beim Wagenhändler)
--   Level, LevelZiegel                -> Level-Anzeige (Level steigt mit gesetzten Ziegeln)
--
-- Benutzt von: Laeden.server.luau (kaufen, lernen), Abbau.server.luau (Hacke nutzt sich ab)
-- und DataStore.server.luau (speichern und laden).
--
-- Die Skilltree-Daten werden getrennt von Werkzeugen und Upgrades gespeichert, damit ein
-- späterer Rebirth Gold, Werkzeuge, Upgrades und Mauer zurücksetzen kann, der Skilltree aber bleibt.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Pruefen = require(ReplicatedStorage.Shared.Pruefen)
local Statistik = require(script.Parent.Statistik) -- zählt mit für Aufträge und Erfolge
local WerkzeugModelle = require(script.Parent.WerkzeugModelle)
local Grabmaschine = require(script.Parent.Grabmaschine) -- die fahrbare Grabmaschine

local Fortschritt = {}

local daten = {} -- [spieler] = { Werkzeuge = {...}, Skilltree = {...} }

----------------------------------------------------------------------
-- RemoteEvent, mit dem der Client seine Daten bekommt (für die Laden-Fenster)
----------------------------------------------------------------------

local remotesOrdner = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesOrdner then
	remotesOrdner = Instance.new("Folder")
	remotesOrdner.Name = "Remotes"
	remotesOrdner.Parent = ReplicatedStorage
end

local datenEvent = remotesOrdner:FindFirstChild(GameConfig.Remotes.FortschrittDaten)
if not datenEvent then
	datenEvent = Instance.new("RemoteEvent")
	datenEvent.Name = GameConfig.Remotes.FortschrittDaten
	datenEvent.Parent = remotesOrdner
end

----------------------------------------------------------------------
-- Leere Daten für einen neuen Spieler
----------------------------------------------------------------------

local ERSTES_WERKZEUG = GameConfig.Werkzeuge[1].Id -- die Faust

local function neueDaten()
	return {
		Werkzeuge = {
			Freigeschaltet = { [ERSTES_WERKZEUG] = true },
			Haltbarkeit = {}, -- [WerkzeugId] = so viele Schläge hält das Werkzeug noch
			Stufen = {}, -- [WerkzeugId] = Upgrade-Stufe dieses Werkzeugs
			Ausgeruestet = ERSTES_WERKZEUG,
			Dynamit = 0, -- so viele Stangen Dynamit hat der Spieler
			Runen = {}, -- [WerkzeugId] = { [RunenId] = Stufe } (siehe GameConfig.Runen)
		},
		Skilltree = {
			Punkte = 0, -- noch nicht ausgegebene Skillpunkte
			Gekauft = 0, -- so viele Punkte wurden früher mit Gold gekauft (geht nicht mehr)
			LevelBelohnt = 1, -- bis zu diesem Level gab es schon Skillpunkte
			Gelernt = {}, -- [FaehigkeitId] = true
		},
		Upgrades = {}, -- [UpgradeId] = Stufe
		Steinbrueche = {}, -- [SteinbruchId] = true: freigeschaltete Steinbrüche (bleiben bei Rebirth)
		Rebirths = 0, -- so oft hat der Spieler seit dem letzten Prestige neu angefangen
		Prestige = {
			Stufe = 0, -- so oft hat der Spieler Prestige gemacht (bleibt immer)
			Siegel = 0, -- Kaisersiegel zum Ausgeben im Siegel-Laden am Altar
			Boni = {}, -- [SiegelBonusId] = Stufe (bleiben bei Rebirth, weg bei Prestige)
			RebirthsGesamt = 0, -- alle Rebirths zusammen, auch vor dem letzten Prestige (bleibt immer)
			GesetztBeiRebirth = 0, -- so viele Ziegel hatte man insgesamt beim letzten Rebirth gesetzt
		},
	}
end

function Fortschritt.holen(spieler)
	if not daten[spieler] then
		daten[spieler] = neueDaten()
	end
	return daten[spieler]
end

----------------------------------------------------------------------
-- Fragen, die andere Skripte stellen
----------------------------------------------------------------------

-- Zählt die Wirkung aller gekauften Siegel-Boni zusammen, z. B. { Gold = 0.2, StartGold = 500 }
function Fortschritt.siegelWirkung(spieler)
	local summe = {}
	local boni = Fortschritt.holen(spieler).Prestige.Boni
	for _, bonus in GameConfig.SiegelBoni do
		local stufe = boni[bonus.Id] or 0
		if stufe > 0 then
			for name, wert in bonus.ProStufe do
				summe[name] = (summe[name] or 0) + wert * stufe
			end
		end
	end
	return summe
end

-- Alle Rebirths zusammen, auch die vor dem letzten Prestige.
-- Gedacht für Dinge, die nach einem Prestige nicht wieder verschlossen sein sollen
-- (z. B. Steinbrüche "ab 2 Rebirths").
function Fortschritt.rebirthsGesamt(spieler)
	return Fortschritt.holen(spieler).Prestige.RebirthsGesamt
end

function Fortschritt.hatGelernt(spieler, faehigkeitId)
	return Fortschritt.holen(spieler).Skilltree.Gelernt[faehigkeitId] == true
end

-- Zählt die Wirkung aller gelernten Fähigkeiten zusammen, z. B. { Kraft = 0.5, Tragkraft = 30 }
function Fortschritt.wirkung(spieler)
	local summe = {}
	local gelernt = Fortschritt.holen(spieler).Skilltree.Gelernt
	for _, faehigkeit in GameConfig.Skilltree.Faehigkeiten do
		if gelernt[faehigkeit.Id] then
			for name, wert in faehigkeit.Wirkung or {} do
				summe[name] = (summe[name] or 0) + wert
			end
		end
	end
	return summe
end

-- Zählt die Wirkung aller Upgrade-Stufen zusammen, z. B. { Tragkraft = 15, ZeitProStein = -0.1 }
function Fortschritt.upgradeWirkung(spieler)
	local summe = {}
	local stufen = Fortschritt.holen(spieler).Upgrades
	for _, upgrade in GameConfig.Upgrades do
		local stufe = stufen[upgrade.Id] or 0
		if stufe > 0 then
			for name, wert in upgrade.ProStufe do
				summe[name] = (summe[name] or 0) + wert * stufe
			end
		end
	end
	return summe
end

-- Ist diese Fähigkeit (oder dieses Upgrade) für den Spieler schon freigeschaltet?
-- Prüft AbLevel und AbRebirth. Gibt true oder false und einen Grund zurück.
function Fortschritt.freiNachStand(spieler, eintrag)
	if eintrag.AbRebirth and Fortschritt.rebirthsGesamt(spieler) < eintrag.AbRebirth then
		return false, eintrag.Name .. " gibt es erst ab dem " .. eintrag.AbRebirth .. ". Rebirth."
	end
	if eintrag.AbLevel and Fortschritt.level(spieler) < eintrag.AbLevel then
		return false, eintrag.Name .. " gibt es erst ab Level " .. eintrag.AbLevel .. "."
	end
	return true, nil
end

-- Wirkung der Runen auf dem Werkzeug in der Hand, z. B. { Kraft = 0.5 }
function Fortschritt.runenWirkung(spieler)
	local summe = {}
	local w = Fortschritt.holen(spieler).Werkzeuge
	for id, stufe in (w.Runen or {})[w.Ausgeruestet] or {} do
		local rune = GameConfig.rune(id)
		if rune and stufe > 0 then
			for name, wert in rune.ProStufe do
				summe[name] = (summe[name] or 0) + wert * stufe
			end
		end
	end
	return summe
end

-- Aktive Kräfte: [spieler] = { [KraftId] = { Ende = Serverzeit, Bereit = Serverzeit } }
-- (nicht gespeichert: nach dem Neustart sind alle Kräfte wieder bereit)
local kraefte = {}

local function jetzt()
	return workspace:GetServerTimeNow()
end

-- Wirkung aller gerade laufenden Kräfte
function Fortschritt.kraftWirkung(spieler)
	local summe = {}
	local zeit = jetzt()
	for id, zustand in kraefte[spieler] or {} do
		local kraft = GameConfig.kraft(id)
		if kraft and zustand.Ende > zeit then
			for name, wert in kraft.Wirkung do
				summe[name] = (summe[name] or 0) + wert
			end
		end
	end
	return summe
end

-- Hat der Spieler diese Kraft im Skilltree freigeschaltet?
function Fortschritt.hatKraft(spieler, kraftId)
	local gelernt = Fortschritt.holen(spieler).Skilltree.Gelernt
	for _, faehigkeit in GameConfig.Skilltree.Faehigkeiten do
		if faehigkeit.Kraft == kraftId and gelernt[faehigkeit.Id] then
			return true
		end
	end
	return false
end

-- Hat der Spieler diese Rune im Skilltree freigeschaltet?
function Fortschritt.hatRune(spieler, runenId)
	local gelernt = Fortschritt.holen(spieler).Skilltree.Gelernt
	for _, faehigkeit in GameConfig.Skilltree.Faehigkeiten do
		if faehigkeit.Runen and gelernt[faehigkeit.Id] and table.find(faehigkeit.Runen, runenId) then
			return true
		end
	end
	return false
end

-- Größter Wert einer Wirkung unter den gelernten Fähigkeiten (z. B. StartWerkzeug)
local function hoechsteWirkung(spieler, name)
	local beste = 0
	local gelernt = Fortschritt.holen(spieler).Skilltree.Gelernt
	for _, faehigkeit in GameConfig.Skilltree.Faehigkeiten do
		if gelernt[faehigkeit.Id] and faehigkeit.Wirkung and faehigkeit.Wirkung[name] then
			beste = math.max(beste, faehigkeit.Wirkung[name])
		end
	end
	return beste
end

-- Ziegel, die der Spieler seit seinem letzten Rebirth (oder Prestige) selbst gesetzt hat
function Fortschritt.ziegelDurchgang(spieler)
	local p = Fortschritt.holen(spieler).Prestige
	return math.max(0, Statistik.wert(spieler, "Gesetzt") - (p.GesetztBeiRebirth or 0))
end

-- Startgold nach einem Rebirth: Siegel-Bonus "Startkapital" plus Skilltree "Reiche Ahnen"
function Fortschritt.startGold(spieler)
	return (Fortschritt.siegelWirkung(spieler).StartGold or 0) + (Fortschritt.wirkung(spieler).StartGold or 0)
end

-- Hat die Hacke noch Schläge übrig? (Die Faust hält immer.)
function Fortschritt.werkzeugHeil(spieler, werkzeugId)
	local werkzeug = GameConfig.werkzeug(werkzeugId)
	local w = Fortschritt.holen(spieler).Werkzeuge
	if not werkzeug or not w.Freigeschaltet[werkzeugId] then
		return false
	end
	return GameConfig.werkzeugEwig(werkzeug) or (w.Haltbarkeit[werkzeugId] or 0) > 0
end

-- Upgrade-Stufe eines Werkzeugs (0 = nicht verbessert)
function Fortschritt.stufe(spieler, werkzeugId)
	return Fortschritt.holen(spieler).Werkzeuge.Stufen[werkzeugId] or 0
end

-- So viele Schläge hält ein neues Werkzeug dieser Sorte für diesen Spieler (mit Upgrades)
function Fortschritt.maxHaltbarkeit(spieler, werkzeug)
	return GameConfig.werkzeugHaltbarkeit(werkzeug, Fortschritt.stufe(spieler, werkzeug.Id))
end

-- Was kostet eine neue Hacke dieser Sorte für diesen Spieler? (Fähigkeit "Feilschen" macht's billiger)
function Fortschritt.nachkaufPreis(spieler, werkzeug)
	local rabatt = Fortschritt.wirkung(spieler).Nachkauf or 0
	return math.max(1, math.floor(werkzeug.NachkaufPreis * (1 + rabatt) + 0.5))
end

----------------------------------------------------------------------
-- Das Werkzeug in der Hand (nur zum Anschauen, das Graben läuft über die Maus)
----------------------------------------------------------------------

local function werkzeugInDieHand(spieler)
	local figur = spieler.Character
	local wurzel = figur and figur:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return
	end
	local w = Fortschritt.holen(spieler).Werkzeuge
	local werkzeug = GameConfig.werkzeug(w.Ausgeruestet) or GameConfig.Werkzeuge[1]
	-- Die Grabmaschine ist ein Fahrzeug (src/server/Grabmaschine.luau). Sie bleibt nur, solange
	-- sie ausgerüstet und nicht weggepackt ist. Geholt wird sie mit X oder einem Klick in die Grube.
	if w.Weggepackt or werkzeug.Art ~= "Maschine" then
		Grabmaschine.entfernen(spieler)
	end
	if w.Weggepackt then
		WerkzeugModelle.entfernen(figur) -- weggepackt: nichts in der Hand
		return
	end
	if WerkzeugModelle.hatSchon(figur, werkzeug.Id) then
		return
	end
	WerkzeugModelle.entfernen(figur)
	if werkzeug.Art == "Maschine" then
		return -- in der Hand ist nichts, man sitzt in der Maschine (oder läuft ganz normal)
	else
		local tool = WerkzeugModelle.toolBauen(werkzeug) -- die Faust hat kein Modell
		if tool then
			tool.Parent = figur
		end
	end
end

----------------------------------------------------------------------
-- Werte berechnen und an den Client schicken
----------------------------------------------------------------------

-- Was der Client für die Laden-Fenster braucht
local function datenSenden(spieler)
	local d = Fortschritt.holen(spieler)
	local preise = {}
	for _, werkzeug in GameConfig.Werkzeuge do
		preise[werkzeug.Id] = Fortschritt.nachkaufPreis(spieler, werkzeug)
	end
	datenEvent:FireClient(spieler, {
		Werkzeuge = d.Werkzeuge,
		Skilltree = d.Skilltree,
		Upgrades = d.Upgrades,
		NachkaufPreise = preise,
		Kraefte = kraefte[spieler] or {},
	})
end

-- Rechnet alle Spieler-Werte neu aus (nach jedem Kauf, Lernen, Laden oder Kaputtgehen)
function Fortschritt.aktualisieren(spieler)
	if not spieler.Parent then
		return
	end
	local d = Fortschritt.holen(spieler)
	local skill = Fortschritt.wirkung(spieler)
	local upgrade = Fortschritt.upgradeWirkung(spieler)
	local siegel = Fortschritt.siegelWirkung(spieler)
	local rune = Fortschritt.runenWirkung(spieler) -- Runen auf dem Werkzeug in der Hand
	local kraft = Fortschritt.kraftWirkung(spieler) -- gerade laufende Kräfte
	-- Kaiserlicher Segen aus den Rebirths (seit dem letzten Prestige) zählt wie eine Fähigkeit
	for name, wert in GameConfig.rebirthWirkung(d.Rebirths) do
		if name == "Tragkraft" or name == "Laufen" then
			skill[name] = (skill[name] or 0) + wert
		else
			skill[name] = (1 + (skill[name] or 0)) * (1 + wert) - 1
		end
	end
	local werkzeug = GameConfig.werkzeug(d.Werkzeuge.Ausgeruestet) or GameConfig.Werkzeuge[1]

	-- Skilltree, Upgrades, Siegel-Boni, Runen und Kräfte zusammen:
	-- Prozente werden malgenommen (so kann nichts unter 0 fallen) ...
	local function faktor(name)
		return math.max(0.05, (1 + (skill[name] or 0)) * (1 + (upgrade[name] or 0)) * (1 + (siegel[name] or 0))
			* (1 + (rune[name] or 0)) * (1 + (kraft[name] or 0)))
	end
	-- ... und feste Zahlen (Tragkraft, Laufen) und Chancen addiert
	local function plus(name)
		return (skill[name] or 0) + (upgrade[name] or 0) + (siegel[name] or 0) + (rune[name] or 0) + (kraft[name] or 0)
	end

	spieler:SetAttribute("Werkzeug", werkzeug.Id)
	spieler:SetAttribute("WerkzeugHaltbarkeit", if not GameConfig.werkzeugEwig(werkzeug) then d.Werkzeuge.Haltbarkeit[werkzeug.Id] or 0 else nil)
	-- Werkzeug-Werte mit seiner Upgrade-Stufe
	local stufe = d.Werkzeuge.Stufen[werkzeug.Id] or 0
	local up = GameConfig.WerkzeugUpgrade
	-- "Kraft" aus Skilltree und Upgrades heißt: so viel mehr Stein pro Schlag (Volumen).
	-- Doppeltes Volumen = Radius mal Kubikwurzel aus 2.
	local radius = werkzeug.Radius * (1 + up.Radius * stufe) * faktor("Kraft") ^ (1 / 3)
	spieler:SetAttribute("Radius", radius)
	spieler:SetAttribute("Kraft", (radius / GameConfig.Abbau.Radius) ^ 3) -- für die Anzeige und ältere Skripte
	spieler:SetAttribute("Abklingzeit", math.max(0.08, werkzeug.Abklingzeit * math.max(0.3, 1 + up.Abklingzeit * stufe) * faktor("Abklingzeit")))
	spieler:SetAttribute("Reichweite", werkzeug.Reichweite)
	spieler:SetAttribute("Halten", werkzeug.Halten == true)
	spieler:SetAttribute("WerkzeugStufe", stufe)
	spieler:SetAttribute("Dynamit", d.Werkzeuge.Dynamit)

	local tragkraft = GameConfig.Abbau.Tragkraft + plus("Tragkraft")
	if RunService:IsStudio() and GameConfig.Test.UnendlichTragen then
		tragkraft = 999999 -- Testmodus in Studio: unendlich großer Rucksack
	end
	spieler:SetAttribute("Tragkraft", tragkraft)

	spieler:SetAttribute("ZeitProStein", math.max(0.1, GameConfig.Verarbeitung.ZeitProStein * faktor("ZeitProStein")))
	spieler:SetAttribute("ZeitProZiegel", math.max(0.02, GameConfig.Mauer.ZeitProZiegel * faktor("ZeitProZiegel")))
	-- Werkstatt: Upgrades an den einzelnen Stationen (siehe Verarbeitung.server.luau)
	spieler:SetAttribute("TempoSchmelzen", faktor("ZeitSchmelzen"))
	spieler:SetAttribute("TempoFormen", faktor("ZeitFormen"))
	spieler:SetAttribute("TempoAbkuehlen", faktor("ZeitAbkuehlen"))
	spieler:SetAttribute("TempoVeredeln", faktor("ZeitVeredeln"))
	spieler:SetAttribute("Blasebalg", faktor("Blasebalg"))
	spieler:SetAttribute("VeredelGold", plus("VeredelGold"))
	-- Verzauberte Steine: jeder Rebirth und jedes Prestige gibt mehr Gold pro Ziegel
	local p = d.Prestige
	local verzauberung = GameConfig.verzauberungsFaktor(d.Rebirths, p.Stufe)
	-- Bessere Werkzeuge = wertvollere Ziegel (das beste Werkzeug, das man besitzt)
	local werkzeugGold = GameConfig.werkzeugGold(d.Werkzeuge.Freigeschaltet, d.Werkzeuge.Stufen)
	spieler:SetAttribute("WerkzeugGold", werkzeugGold)
	spieler:SetAttribute("GoldFaktor", faktor("Gold") * verzauberung * werkzeugGold)
	spieler:SetAttribute("Rebirths", d.Rebirths)
	spieler:SetAttribute("Verzauberung", verzauberung) -- Rebirths und Prestige zusammen
	spieler:SetAttribute("Prestige", p.Stufe)
	spieler:SetAttribute("Kaisersiegel", p.Siegel)
	spieler:SetAttribute("RebirthsGesamt", p.RebirthsGesamt)
	spieler:SetAttribute("FundFaktor", faktor("Funde"))
	spieler:SetAttribute("Abnutzung", math.max(0.1, faktor("Abnutzung")))
	spieler:SetAttribute("Laufen", GameConfig.Laufen + plus("Laufen"))
	spieler:SetAttribute("Skillpunkte", d.Skilltree.Punkte)
	spieler:SetAttribute("OfenPlatz", GameConfig.ofenPlatz((d.Upgrades.Ofen or 0) + plus("OfenStufe")))
	-- Neue Wirkungen aus Skilltree, Upgrades, Runen und Kräften (siehe src/shared/SkilltreeConfig.luau)
	spieler:SetAttribute("Springen", plus("Springen"))
	spieler:SetAttribute("Doppelschlag", math.min(1, plus("Doppelschlag")))
	spieler:SetAttribute("Edelader", math.min(1, plus("Edelader")))
	spieler:SetAttribute("Glueckskelle", math.min(1, plus("Glueckskelle")))
	spieler:SetAttribute("DynamitRadius", faktor("DynamitRadius"))
	spieler:SetAttribute("FundWert", faktor("FundWert"))
	spieler:SetAttribute("KraftDauer", faktor("KraftDauer"))
	spieler:SetAttribute("KraftAbklingzeit", math.max(0.2, faktor("KraftAbklingzeit")))
	local runen = GameConfig.Runen
	spieler:SetAttribute("RunenPlaetze", runen.Plaetze + plus("RunenPlaetze"))
	spieler:SetAttribute("RunenMax", runen.MaxStufe + plus("RunenMax"))
	spieler:SetAttribute("RunenRabatt", math.max(0.1, faktor("RunenPreis")))
	spieler:SetAttribute("ZiegelDurchgang", Fortschritt.ziegelDurchgang(spieler))
	spieler:SetAttribute("LadeplatzFaktor", faktor("Ladeplatz"))
	spieler:SetAttribute("FahrTempoFaktor", faktor("FahrTempo"))
	spieler:SetAttribute("FahrAnzugFaktor", faktor("FahrAnzug"))
	local ziegel = Statistik.wert(spieler, "Gesetzt")
	spieler:SetAttribute("LevelZiegel", ziegel)
	spieler:SetAttribute("Level", GameConfig.levelAus(ziegel))
	-- Freigeschaltete Steinbrüche als ",Canyon,Gletscher," (liest GameConfig.steinbruchFrei)
	local frei = {}
	for _, bruch in GameConfig.Steinbrueche do
		if d.Steinbrueche[bruch.Id] then
			table.insert(frei, bruch.Id)
		end
	end
	spieler:SetAttribute("Steinbrueche", "," .. table.concat(frei, ",") .. ",")

	local humanoid = spieler.Character and spieler.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.WalkSpeed < 50 then -- nicht stören, wenn der Testmodus gerade schnell läuft
		humanoid.WalkSpeed = spieler:GetAttribute("Laufen")
	end
	-- Sprunghöhe (Fähigkeit "Bergziege", Kraft "Sturmschritt"). Roblox-Standard: 7,2 Studs.
	if humanoid and humanoid.JumpHeight < 30 then -- nicht stören, wenn der Testmodus gerade super springt
		humanoid.JumpHeight = 7.2 + plus("Springen")
	end

	werkzeugInDieHand(spieler)
	datenSenden(spieler)
end

----------------------------------------------------------------------
-- Werkzeuge kaufen, ausrüsten, abnutzen
----------------------------------------------------------------------

-- Gibt zurück: ok (true/false), Text für den Hinweis
function Fortschritt.werkzeugKaufen(spieler, werkzeugId)
	local werkzeug = GameConfig.werkzeug(werkzeugId)
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if not werkzeug or not gold or werkzeug.Haltbarkeit == 0 and werkzeug.Preis == 0 then
		return false, nil
	end
	local w = Fortschritt.holen(spieler).Werkzeuge

	if werkzeug.BrauchtFaehigkeit and not Fortschritt.hatGelernt(spieler, werkzeug.BrauchtFaehigkeit) then
		local faehigkeit = GameConfig.faehigkeit(werkzeug.BrauchtFaehigkeit)
		return false, "Dafür brauchst du erst die Fähigkeit \"" .. (if faehigkeit then faehigkeit.Name else werkzeug.BrauchtFaehigkeit) .. "\"."
	end

	local schonFrei = w.Freigeschaltet[werkzeugId] == true
	local preis = if schonFrei then Fortschritt.nachkaufPreis(spieler, werkzeug) else werkzeug.Preis
	local voll = Fortschritt.maxHaltbarkeit(spieler, werkzeug)
	if schonFrei and (not GameConfig.WerkzeugAbnutzung or (w.Haltbarkeit[werkzeugId] or 0) >= voll) then
		return false, werkzeug.Name .. ": noch ganz neu."
	end
	if gold.Value < preis then
		return false, "Zu wenig Gold! Du brauchst " .. preis .. " Gold."
	end

	gold.Value -= preis
	w.Freigeschaltet[werkzeugId] = true
	w.Haltbarkeit[werkzeugId] = voll
	w.Ausgeruestet = werkzeugId -- neues Werkzeug gleich in die Hand
	Fortschritt.aktualisieren(spieler)
	if schonFrei then
		return true, werkzeug.Name .. " ist wieder wie neu!"
	end
	Statistik.zaehlen(spieler, "Werkzeuge", 1)
	return true, werkzeug.Name .. " freigeschaltet! Jeder Ziegel bringt jetzt x" .. string.format("%.1f", spieler:GetAttribute("WerkzeugGold") or 1) .. " Gold."
end

function Fortschritt.werkzeugAusruesten(spieler, werkzeugId)
	local werkzeug = GameConfig.werkzeug(werkzeugId)
	if not werkzeug or not Fortschritt.werkzeugHeil(spieler, werkzeugId) then
		return false, "Diese Hacke hast du nicht (oder sie ist kaputt)."
	end
	Fortschritt.holen(spieler).Werkzeuge.Ausgeruestet = werkzeugId
	Fortschritt.holen(spieler).Werkzeuge.Weggepackt = false
	Fortschritt.aktualisieren(spieler)
	if werkzeug.Art == "Maschine" then
		return true, werkzeug.Name .. " ausgerüstet! Drück X oder klick in die Grube, dann steigst du ein."
	end
	return true, werkzeug.Name .. " ist jetzt in deiner Hand."
end

-- Werkzeug wegpacken oder wieder in die Hand nehmen (Taste X). weg = nil heißt umschalten.
-- Weggepackt hat man nichts in der Hand (auch die Grabmaschine ist weg). Wer in der Grube
-- gräbt, nimmt es automatisch wieder in die Hand. Wird nicht gespeichert.
function Fortschritt.wegpacken(spieler, weg)
	local w = Fortschritt.holen(spieler).Werkzeuge
	local maschine = GameConfig.werkzeug(w.Ausgeruestet)
	if maschine and maschine.Art == "Maschine" then
		-- Grabmaschine: X heißt einsteigen (sie kommt zu dir) oder, wenn du drin sitzt, wegpacken
		if weg == nil then
			weg = Grabmaschine.sitztDrin(spieler)
		end
		w.Weggepackt = weg == true
		spieler:SetAttribute("WerkzeugWeg", w.Weggepackt or nil)
		werkzeugInDieHand(spieler)
		if w.Weggepackt then
			return true, maschine.Name .. " weggepackt."
		end
		local ok, text = Grabmaschine.rufen(spieler, maschine)
		return ok, text
	end
	if weg == nil then
		weg = not w.Weggepackt
	end
	w.Weggepackt = weg == true
	spieler:SetAttribute("WerkzeugWeg", w.Weggepackt or nil)
	werkzeugInDieHand(spieler)
	local werkzeug = GameConfig.werkzeug(w.Ausgeruestet)
	local name = if werkzeug then werkzeug.Name else "Werkzeug"
	return true, if w.Weggepackt then name .. " weggepackt." else name .. " wieder in der Hand."
end

-- Die beste Hacke, die der Spieler hat und die noch heil ist
local function besteHeileHacke(spieler)
	local beste = GameConfig.Werkzeuge[1].Id
	for _, werkzeug in GameConfig.Werkzeuge do
		if Fortschritt.werkzeugHeil(spieler, werkzeug.Id) then
			beste = werkzeug.Id -- die Liste ist von schwach nach stark sortiert
		end
	end
	return beste
end

-- Nach jedem Schlag: Die Hacke nutzt sich ab. Gibt einen Hinweis-Text zurück, wenn sie kaputtgeht.
function Fortschritt.abnutzen(spieler)
	local w = Fortschritt.holen(spieler).Werkzeuge
	local werkzeug = GameConfig.werkzeug(w.Ausgeruestet)
	if not werkzeug or GameConfig.werkzeugEwig(werkzeug) then
		return nil -- die Faust hält ewig
	end
	local rest = (w.Haltbarkeit[werkzeug.Id] or 0) - (spieler:GetAttribute("Abnutzung") or 1)
	w.Haltbarkeit[werkzeug.Id] = math.max(0, rest)

	if rest > 0 then
		-- Nur die Anzeige anpassen (alles neu zu berechnen wäre bei jedem Schlag zu viel)
		spieler:SetAttribute("WerkzeugHaltbarkeit", w.Haltbarkeit[werkzeug.Id])
		return nil
	end

	w.Ausgeruestet = besteHeileHacke(spieler)
	Fortschritt.aktualisieren(spieler)
	local ersatz = GameConfig.werkzeug(w.Ausgeruestet)
	return werkzeug.Name .. " ist kaputt! Du nimmst jetzt: " .. ersatz.Name
		.. ". Ersatz gibt's im Werkzeugladen."
end

-- Ein Werkzeug eine Upgrade-Stufe höher (Werkzeugladen)
function Fortschritt.werkzeugUpgraden(spieler, werkzeugId)
	local werkzeug = GameConfig.werkzeug(werkzeugId)
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	local w = Fortschritt.holen(spieler).Werkzeuge
	if not werkzeug or not gold then
		return false, nil
	end
	if not w.Freigeschaltet[werkzeugId] then
		return false, "Schalte " .. werkzeug.Name .. " erst frei."
	end
	local stufe = w.Stufen[werkzeugId] or 0
	if stufe >= GameConfig.WerkzeugUpgrade.MaxStufe then
		return false, werkzeug.Name .. " ist schon ganz verbessert."
	end
	local preis = GameConfig.werkzeugUpgradePreis(werkzeug, stufe)
	if gold.Value < preis then
		return false, "Zu wenig Gold! Du brauchst " .. preis .. " Gold."
	end
	gold.Value -= preis
	-- Das Werkzeug hält danach auch länger: Der Unterschied kommt gleich dazu
	local vorher = Fortschritt.maxHaltbarkeit(spieler, werkzeug)
	w.Stufen[werkzeugId] = stufe + 1
	if werkzeug.Haltbarkeit > 0 and (w.Haltbarkeit[werkzeugId] or 0) > 0 then
		w.Haltbarkeit[werkzeugId] += Fortschritt.maxHaltbarkeit(spieler, werkzeug) - vorher
	end
	Fortschritt.aktualisieren(spieler)
	Statistik.zaehlen(spieler, "WerkzeugUpgrades", 1)
	return true, werkzeug.Name .. " ist jetzt auf Stufe " .. stufe + 1 .. "!"
end

-- Dynamit kaufen (anzahl Stangen)
function Fortschritt.dynamitKaufen(spieler, anzahl)
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	anzahl = Pruefen.ganzeZahl(anzahl, 1, 100)
	if not gold or not anzahl then
		return false, nil
	end
	local preis = GameConfig.Dynamit.Preis * anzahl
	if gold.Value < preis then
		return false, "Zu wenig Gold! " .. anzahl .. " Dynamit kosten " .. preis .. " Gold."
	end
	gold.Value -= preis
	local w = Fortschritt.holen(spieler).Werkzeuge
	w.Dynamit += anzahl
	Fortschritt.aktualisieren(spieler)
	return true, anzahl .. " Dynamit gekauft! Wirf es in der Grube mit T."
end

-- Eine Stange Dynamit verbrauchen. Gibt true zurück, wenn noch eine da war.
function Fortschritt.dynamitNehmen(spieler)
	local w = Fortschritt.holen(spieler).Werkzeuge
	if w.Dynamit <= 0 then
		return false
	end
	w.Dynamit -= 1
	spieler:SetAttribute("Dynamit", w.Dynamit)
	Statistik.zaehlen(spieler, "Dynamit", 1)
	return true
end

----------------------------------------------------------------------
-- Skilltree: Punkte kaufen, Fähigkeiten lernen
----------------------------------------------------------------------

-- Skillpunkte gibt es nicht mehr für Gold, sondern für Level-Aufstiege (siehe levelPruefen)
function Fortschritt.skillpunktKaufen(_spieler)
	return false, "Skillpunkte bekommst du jetzt für jedes neue Level. Setz Ziegel in die Mauer!"
end

-- Level des Spielers (aus den gesetzten Ziegeln)
function Fortschritt.level(spieler)
	return GameConfig.levelAus(Statistik.wert(spieler, "Gesetzt"))
end

-- Feuert mit (spieler, neuesLevel, punkte), wenn ein Spieler aufsteigt
Fortschritt.LevelAufstieg = Instance.new("BindableEvent")

-- Neues Level erreicht? Dann Skillpunkte geben.
-- start = true beim Laden: Alte Spielstände ohne Level bekommen keine Punkte nachträglich
-- (die haben ihre Punkte früher mit Gold gekauft).
function Fortschritt.levelPruefen(spieler, start)
	if not spieler.Parent then
		return
	end
	local baum = Fortschritt.holen(spieler).Skilltree
	local level = Fortschritt.level(spieler)
	if baum.LevelBelohnt == nil then
		baum.LevelBelohnt = level
	end
	local punkte = 0
	while baum.LevelBelohnt < level do
		baum.LevelBelohnt += 1
		punkte += GameConfig.punkteFuerLevel(baum.LevelBelohnt)
	end
	if punkte > 0 then
		baum.Punkte += punkte
		Statistik.zaehlen(spieler, "Skillpunkte", punkte)
		if not start then
			Fortschritt.LevelAufstieg:Fire(spieler, level, punkte)
		end
	end
	Fortschritt.aktualisieren(spieler)
end

Statistik.Geaendert.Event:Connect(function(spieler, name)
	if name == "Gesetzt" then
		local alt = spieler:GetAttribute("Level") or 1
		if GameConfig.levelAus(Statistik.wert(spieler, "Gesetzt")) > alt then
			Fortschritt.levelPruefen(spieler, false)
		else
			spieler:SetAttribute("LevelZiegel", Statistik.wert(spieler, "Gesetzt"))
		end
		spieler:SetAttribute("ZiegelDurchgang", Fortschritt.ziegelDurchgang(spieler))
	end
end)

-- Kann der Spieler diese Fähigkeit gerade lernen? Gibt true oder false und einen Grund zurück.
function Fortschritt.kannLernen(spieler, faehigkeit)
	local baum = Fortschritt.holen(spieler).Skilltree
	if baum.Gelernt[faehigkeit.Id] then
		return false, "Das kannst du schon."
	end
	for _, vorher in faehigkeit.Braucht or {} do
		if not baum.Gelernt[vorher] then
			local andere = GameConfig.faehigkeit(vorher)
			return false, "Lern zuerst \"" .. (if andere then andere.Name else vorher) .. "\"."
		end
	end
	local frei, grund = Fortschritt.freiNachStand(spieler, faehigkeit)
	if not frei then
		return false, grund
	end
	if baum.Punkte < faehigkeit.Kosten then
		return false, "Dafür brauchst du " .. faehigkeit.Kosten .. " Skillpunkte. Die gibt es für jedes neue Level!"
	end
	return true, nil
end

function Fortschritt.faehigkeitLernen(spieler, faehigkeitId)
	local faehigkeit = GameConfig.faehigkeit(faehigkeitId)
	if not faehigkeit then
		return false, nil
	end
	local ok, grund = Fortschritt.kannLernen(spieler, faehigkeit)
	if not ok then
		return false, grund
	end
	local baum = Fortschritt.holen(spieler).Skilltree
	baum.Punkte -= faehigkeit.Kosten
	baum.Gelernt[faehigkeit.Id] = true
	Fortschritt.aktualisieren(spieler)
	Statistik.zaehlen(spieler, "Faehigkeiten", 1)
	return true, faehigkeit.Name .. " gelernt!"
end

----------------------------------------------------------------------
-- Upgrades: eine Stufe höher für Gold
----------------------------------------------------------------------

function Fortschritt.upgradeKaufen(spieler, upgradeId)
	local upgrade = GameConfig.upgrade(upgradeId)
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if not upgrade or not gold then
		return false, nil
	end
	local stufen = Fortschritt.holen(spieler).Upgrades
	local stufe = stufen[upgrade.Id] or 0
	if stufe >= upgrade.MaxStufe then
		return false, upgrade.Name .. " ist schon ganz ausgebaut."
	end
	local frei, grund = Fortschritt.freiNachStand(spieler, upgrade)
	if not frei then
		return false, grund
	end
	local preis = GameConfig.upgradePreis(upgrade, stufe)
	if gold.Value < preis then
		return false, "Zu wenig Gold! Du brauchst " .. preis .. " Gold."
	end
	gold.Value -= preis
	stufen[upgrade.Id] = stufe + 1
	Fortschritt.aktualisieren(spieler)
	Statistik.zaehlen(spieler, "Upgrades", 1)
	return true, upgrade.Name .. " ist jetzt auf Stufe " .. stufe + 1 .. "!"
end

----------------------------------------------------------------------
-- Rebirth: Werkzeuge und Upgrades zurücksetzen, Skilltree behalten
-- (Gold, Inventar und Mauer setzt Rebirth.server.luau zurück)
----------------------------------------------------------------------

-- Feuert nach jedem Rebirth mit dem Spieler. Werkbank, Abbau, Automatik und DataStore hören darauf.
-- Auch ein Prestige feuert dieses Event (es setzt ja alles zurück, was ein Rebirth zurücksetzt),
-- danach zusätzlich PrestigePassiert.
Fortschritt.RebirthPassiert = Instance.new("BindableEvent")
Fortschritt.PrestigePassiert = Instance.new("BindableEvent")

-- Werkzeuge und Upgrades zurück. Mit dem Siegel-Bonus "Werkzeug-Erbe" bleiben die
-- freigeschalteten Werkzeuge (wieder ganz neu, aber ohne ihre Upgrade-Stufen).
local function werkzeugeZuruecksetzen(spieler, erbeErlaubt)
	local d = Fortschritt.holen(spieler)
	local alt = d.Werkzeuge
	d.Werkzeuge = neueDaten().Werkzeuge
	-- Skilltree "Erbe des Baumeisters": ein Teil jeder Upgrade-Stufe bleibt
	local behalten = math.clamp(Fortschritt.wirkung(spieler).UpgradesBehalten or 0, 0, 0.9)
	local alteUpgrades = d.Upgrades
	d.Upgrades = {}
	if behalten > 0 then
		for id, stufe in alteUpgrades do
			local rest = math.floor(stufe * behalten)
			if rest > 0 then
				d.Upgrades[id] = rest
			end
		end
	end
	-- Skilltree "Schnellstart": die ersten Werkzeuge gibt es gleich wieder (auch nach einem Prestige)
	local start = math.min(#GameConfig.Werkzeuge, hoechsteWirkung(spieler, "StartWerkzeug"))
	for i = 1, start do
		local werkzeug = GameConfig.Werkzeuge[i]
		d.Werkzeuge.Freigeschaltet[werkzeug.Id] = true
		d.Werkzeuge.Haltbarkeit[werkzeug.Id] = Fortschritt.maxHaltbarkeit(spieler, werkzeug)
		d.Werkzeuge.Ausgeruestet = werkzeug.Id
	end
	if erbeErlaubt and (Fortschritt.siegelWirkung(spieler).WerkzeugeBehalten or 0) > 0 then
		for id in alt.Freigeschaltet do
			local werkzeug = GameConfig.werkzeug(id)
			if werkzeug then
				d.Werkzeuge.Freigeschaltet[id] = true
				d.Werkzeuge.Haltbarkeit[id] = Fortschritt.maxHaltbarkeit(spieler, werkzeug)
			end
		end
		if Fortschritt.werkzeugHeil(spieler, alt.Ausgeruestet) then
			d.Werkzeuge.Ausgeruestet = alt.Ausgeruestet
		end
	end
end

-- So viele Skillpunkte gibt der Rebirth Nummer "nummer" (mit Skilltree "Kaiserlicher Lehrer")
function Fortschritt.rebirthPunkte(spieler, nummer)
	return GameConfig.rebirthSkillpunkte(nummer) + (Fortschritt.wirkung(spieler).RebirthPunkte or 0)
end

-- siegel = so viele Kaisersiegel gibt es dafür (rechnet Rebirth.server.luau aus)
function Fortschritt.rebirth(spieler, siegel)
	local d = Fortschritt.holen(spieler)
	d.Rebirths += 1
	d.Prestige.RebirthsGesamt += 1
	d.Prestige.Siegel += math.max(0, math.floor(siegel or 0))
	d.Prestige.GesetztBeiRebirth = Statistik.wert(spieler, "Gesetzt")
	werkzeugeZuruecksetzen(spieler, true)
	d.Skilltree.Punkte += Fortschritt.rebirthPunkte(spieler, d.Rebirths)
	Fortschritt.aktualisieren(spieler)
	Fortschritt.RebirthPassiert:Fire(spieler)
end

----------------------------------------------------------------------
-- Steinbrüche freischalten (Zaun am Steinbruch, siehe Steinbrueche.server.luau)
----------------------------------------------------------------------

-- Gibt zurück: ok (true/false), Text für den Hinweis
function Fortschritt.steinbruchKaufen(spieler, bruchId)
	local bruch = GameConfig.steinbruch(bruchId)
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if not bruch or not gold or bruch.Preis == 0 then
		return false, nil
	end
	local d = Fortschritt.holen(spieler)
	if d.Steinbrueche[bruch.Id] then
		return false, bruch.Name .. " gehört dir schon."
	end
	local braucht = bruch.BrauchtRebirths or 0
	if d.Prestige.RebirthsGesamt < braucht then
		return false, bruch.Name .. " gibt es erst ab " .. braucht .. " Rebirth" .. (if braucht > 1 then "s" else "") .. "."
	end
	if gold.Value < bruch.Preis then
		return false, "Zu wenig Gold! " .. bruch.Name .. " kostet " .. bruch.Preis .. " Gold."
	end
	gold.Value -= bruch.Preis
	d.Steinbrueche[bruch.Id] = true
	Fortschritt.aktualisieren(spieler)
	return true, bruch.Name .. " freigeschaltet! Viel Spaß beim Graben."
end

function Fortschritt.steinbruecheSpeichern(spieler)
	local liste = {}
	for id in Fortschritt.holen(spieler).Steinbrueche do
		table.insert(liste, id)
	end
	return liste
end

function Fortschritt.steinbruecheLaden(spieler, liste)
	if type(liste) ~= "table" then
		return
	end
	local d = Fortschritt.holen(spieler)
	for _, id in liste do
		if GameConfig.steinbruch(id) then
			d.Steinbrueche[id] = true
		end
	end
	Fortschritt.aktualisieren(spieler)
end

-- Prestige: Rebirths, Siegel und Siegel-Boni auf 0, Prestige-Stufe hoch.
-- (Gold, Inventar und Mauer setzt Rebirth.server.luau zurück, genau wie beim Rebirth)
function Fortschritt.prestige(spieler)
	local d = Fortschritt.holen(spieler)
	d.Prestige.Stufe += 1
	d.Rebirths = 0
	d.Prestige.Siegel = 0
	d.Prestige.Boni = {}
	d.Prestige.GesetztBeiRebirth = Statistik.wert(spieler, "Gesetzt")
	werkzeugeZuruecksetzen(spieler, false)
	d.Skilltree.Punkte += GameConfig.Prestige.SkillpunkteProPrestige
	Fortschritt.aktualisieren(spieler)
	Fortschritt.RebirthPassiert:Fire(spieler)
	Fortschritt.PrestigePassiert:Fire(spieler)
end

-- Einen Siegel-Bonus eine Stufe höher kaufen. Gibt zurück: ok, Text für den Hinweis
function Fortschritt.siegelKaufen(spieler, bonusId)
	local bonus = GameConfig.siegelBonus(bonusId)
	if not bonus then
		return false, nil
	end
	local p = Fortschritt.holen(spieler).Prestige
	local stufe = p.Boni[bonus.Id] or 0
	if stufe >= bonus.MaxStufe then
		return false, bonus.Name .. " ist schon ganz ausgebaut."
	end
	local preis = GameConfig.siegelPreis(bonus, stufe)
	if p.Siegel < preis then
		return false, "Zu wenig Kaisersiegel! Du brauchst " .. preis .. "."
	end
	p.Siegel -= preis
	p.Boni[bonus.Id] = stufe + 1
	Fortschritt.aktualisieren(spieler)
	return true, bonus.Name .. " ist jetzt auf Stufe " .. stufe + 1 .. "!"
end

function Fortschritt.prestigeSpeichern(spieler)
	local p = Fortschritt.holen(spieler).Prestige
	return { Stufe = p.Stufe, Siegel = p.Siegel, Boni = table.clone(p.Boni), RebirthsGesamt = p.RebirthsGesamt, GesetztBeiRebirth = p.GesetztBeiRebirth }
end

-- Alte Spielstände ohne diesen Eintrag: RebirthsGesamt = bisherige Rebirths
function Fortschritt.prestigeLaden(spieler, gespeichert)
	local d = Fortschritt.holen(spieler)
	local p = d.Prestige
	if type(gespeichert) == "table" then
		local function zahl(wert)
			return if type(wert) == "number" and wert >= 0 then math.floor(wert) else 0
		end
		p.Stufe = zahl(gespeichert.Stufe)
		p.Siegel = zahl(gespeichert.Siegel)
		p.RebirthsGesamt = zahl(gespeichert.RebirthsGesamt)
		p.GesetztBeiRebirth = zahl(gespeichert.GesetztBeiRebirth)
		p.Boni = {}
		for id, stufe in if type(gespeichert.Boni) == "table" then gespeichert.Boni else {} do
			local bonus = GameConfig.siegelBonus(id)
			if bonus and type(stufe) == "number" then
				p.Boni[id] = math.clamp(math.floor(stufe), 0, bonus.MaxStufe)
			end
		end
	end
	p.RebirthsGesamt = math.max(p.RebirthsGesamt, d.Rebirths)
	Fortschritt.aktualisieren(spieler)
end

function Fortschritt.rebirthsSpeichern(spieler)
	return Fortschritt.holen(spieler).Rebirths
end

function Fortschritt.rebirthsLaden(spieler, anzahl)
	if type(anzahl) == "number" and anzahl >= 0 then
		Fortschritt.holen(spieler).Rebirths = math.floor(anzahl)
		Fortschritt.aktualisieren(spieler)
	end
end

----------------------------------------------------------------------
-- Speichern und Laden (benutzt von DataStore.server.luau)
----------------------------------------------------------------------

-- Werkzeug-Daten zum Speichern (setzt ein Rebirth später zurück)
function Fortschritt.werkzeugeSpeichern(spieler)
	local w = Fortschritt.holen(spieler).Werkzeuge
	local frei = {}
	for id in w.Freigeschaltet do
		table.insert(frei, id)
	end
	local haltbarkeit = {}
	for id, rest in w.Haltbarkeit do
		haltbarkeit[id] = math.floor(rest * 10 + 0.5) / 10
	end
	local runen = {}
	for id, liste in w.Runen or {} do
		if next(liste) then
			runen[id] = table.clone(liste)
		end
	end
	return {
		Freigeschaltet = frei,
		Haltbarkeit = haltbarkeit,
		Stufen = table.clone(w.Stufen),
		Ausgeruestet = w.Ausgeruestet,
		Dynamit = w.Dynamit,
		Runen = runen,
	}
end

-- Skilltree-Daten zum Speichern (bleiben bei einem Rebirth erhalten)
function Fortschritt.skilltreeSpeichern(spieler)
	local baum = Fortschritt.holen(spieler).Skilltree
	local gelernt = {}
	for id in baum.Gelernt do
		table.insert(gelernt, id)
	end
	return { Punkte = baum.Punkte, Gekauft = baum.Gekauft, Gelernt = gelernt, LevelBelohnt = baum.LevelBelohnt }
end

-- Upgrade-Stufen zum Speichern (setzt ein Rebirth später zurück)
function Fortschritt.upgradesSpeichern(spieler)
	return table.clone(Fortschritt.holen(spieler).Upgrades)
end

-- Gespeicherte Daten übernehmen. Unbekannte Werkzeuge, Fähigkeiten oder Upgrades
-- (z. B. umbenannt) werden übersprungen.
function Fortschritt.laden(spieler, werkzeuge, skilltree, upgrades)
	local d = Fortschritt.holen(spieler)

	if type(upgrades) == "table" then
		for id, stufe in upgrades do
			local upgrade = GameConfig.upgrade(id)
			if upgrade and type(stufe) == "number" then
				d.Upgrades[id] = math.clamp(math.floor(stufe), 0, upgrade.MaxStufe)
			end
		end
	end

	if type(werkzeuge) == "table" then
		for _, id in if type(werkzeuge.Freigeschaltet) == "table" then werkzeuge.Freigeschaltet else {} do
			if GameConfig.werkzeug(id) then
				d.Werkzeuge.Freigeschaltet[id] = true
			end
		end
		for id, rest in if type(werkzeuge.Haltbarkeit) == "table" then werkzeuge.Haltbarkeit else {} do
			if GameConfig.werkzeug(id) and type(rest) == "number" then
				d.Werkzeuge.Haltbarkeit[id] = rest
			end
		end
		for id, stufe in if type(werkzeuge.Stufen) == "table" then werkzeuge.Stufen else {} do
			if GameConfig.werkzeug(id) and type(stufe) == "number" then
				d.Werkzeuge.Stufen[id] = math.clamp(math.floor(stufe), 0, GameConfig.WerkzeugUpgrade.MaxStufe)
			end
		end
		for id, liste in if type(werkzeuge.Runen) == "table" then werkzeuge.Runen else {} do
			if GameConfig.werkzeug(id) and type(liste) == "table" then
				local runen = {}
				for runenId, stufe in liste do
					if GameConfig.rune(runenId) and type(stufe) == "number" and stufe > 0 then
						runen[runenId] = math.floor(stufe)
					end
				end
				d.Werkzeuge.Runen[id] = runen
			end
		end
		if type(werkzeuge.Dynamit) == "number" and werkzeuge.Dynamit >= 0 then
			d.Werkzeuge.Dynamit = math.floor(werkzeuge.Dynamit)
		end
		if Fortschritt.werkzeugHeil(spieler, werkzeuge.Ausgeruestet) then
			d.Werkzeuge.Ausgeruestet = werkzeuge.Ausgeruestet
		end
	end

	if type(skilltree) == "table" then
		if type(skilltree.Punkte) == "number" then
			d.Skilltree.Punkte = skilltree.Punkte
		end
		if type(skilltree.Gekauft) == "number" then
			d.Skilltree.Gekauft = skilltree.Gekauft
		end
		-- Alte Spielstände ohne Level: levelPruefen setzt es beim ersten Mal ohne Belohnung
		d.Skilltree.LevelBelohnt = if type(skilltree.LevelBelohnt) == "number" then skilltree.LevelBelohnt else nil
		for _, id in if type(skilltree.Gelernt) == "table" then skilltree.Gelernt else {} do
			if GameConfig.faehigkeit(id) then
				d.Skilltree.Gelernt[id] = true
			end
		end
	end

	Fortschritt.aktualisieren(spieler)
end

----------------------------------------------------------------------
-- Runen: das Werkzeug in der Hand verzaubern (Werkzeugladen, Knopf "Runen")
----------------------------------------------------------------------

-- Eine Rune auf dem Werkzeug in der Hand eine Stufe höher (oder neu aufbringen)
function Fortschritt.runeKaufen(spieler, runenId)
	local rune = GameConfig.rune(runenId)
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if not rune or not gold then
		return false, nil
	end
	if not Fortschritt.hatRune(spieler, rune.Id) then
		return false, rune.Name .. ": Schalte sie erst im Skilltree frei (Reiter Runen)."
	end
	local w = Fortschritt.holen(spieler).Werkzeuge
	local werkzeug = GameConfig.werkzeug(w.Ausgeruestet)
	if not werkzeug then
		return false, nil
	end
	w.Runen = w.Runen or {}
	local runen = w.Runen[werkzeug.Id] or {}
	local stufe = runen[rune.Id] or 0
	if stufe == 0 then
		local belegt = 0
		for _ in runen do
			belegt += 1
		end
		if belegt >= (spieler:GetAttribute("RunenPlaetze") or GameConfig.Runen.Plaetze) then
			return false, werkzeug.Name .. " hat keinen freien Runenplatz mehr. Mehr Plätze gibt es im Skilltree."
		end
	end
	if stufe >= (spieler:GetAttribute("RunenMax") or GameConfig.Runen.MaxStufe) then
		return false, rune.Name .. " ist auf " .. werkzeug.Name .. " schon ganz stark."
	end
	local preis = GameConfig.runenPreis(werkzeug, rune, stufe, spieler:GetAttribute("RunenRabatt") or 1)
	if gold.Value < preis then
		return false, "Zu wenig Gold! Du brauchst " .. preis .. " Gold."
	end
	gold.Value -= preis
	runen[rune.Id] = stufe + 1
	w.Runen[werkzeug.Id] = runen
	Fortschritt.aktualisieren(spieler)
	Statistik.zaehlen(spieler, "Runen", 1)
	return true, werkzeug.Name .. ": " .. rune.Name .. " Stufe " .. stufe + 1 .. "!"
end

----------------------------------------------------------------------
-- Kräfte: aktive Fähigkeiten (Taste 1-6, siehe Kraefte.server.luau)
----------------------------------------------------------------------

-- Feuert mit (spieler, kraftId, dauer), wenn eine Kraft ausgelöst wird
Fortschritt.KraftAusgeloest = Instance.new("BindableEvent")

function Fortschritt.kraftNutzen(spieler, kraftId)
	local kraft = GameConfig.kraft(kraftId)
	if not kraft then
		return false, nil
	end
	if not Fortschritt.hatKraft(spieler, kraft.Id) then
		return false, kraft.Name .. ": Schalte die Kraft erst im Skilltree frei (Reiter Kräfte)."
	end
	kraefte[spieler] = kraefte[spieler] or {}
	local zustand = kraefte[spieler][kraft.Id]
	local zeit = jetzt()
	if zustand and zustand.Bereit > zeit then
		return false, kraft.Name .. " ist noch nicht bereit (" .. math.ceil(zustand.Bereit - zeit) .. " s)."
	end
	local dauer = kraft.Dauer * (spieler:GetAttribute("KraftDauer") or 1)
	local pause = math.max(dauer + 5, kraft.Abklingzeit * (spieler:GetAttribute("KraftAbklingzeit") or 1))
	kraefte[spieler][kraft.Id] = { Ende = zeit + dauer, Bereit = zeit + pause }
	Fortschritt.aktualisieren(spieler)
	Statistik.zaehlen(spieler, "Kraefte", 1)
	Fortschritt.KraftAusgeloest:Fire(spieler, kraft.Id, dauer)
	task.delay(dauer + 0.05, function()
		if spieler.Parent then
			Fortschritt.aktualisieren(spieler) -- Kraft vorbei: Werte wieder normal
		end
	end)
	return true, kraft.Name .. "! " .. kraft.Text
end

-- Nur für den Testmodus: alle Kräfte sofort wieder bereit
function Fortschritt.kraefteBereit(spieler)
	for _, zustand in kraefte[spieler] or {} do
		zustand.Bereit = math.min(zustand.Bereit, jetzt())
	end
	Fortschritt.aktualisieren(spieler)
end

----------------------------------------------------------------------
-- Glück beim Graben: Zwillingsschlag (doppelte Steine) und Steinkenner (bessere Steine)
-- Abbau.server.luau ruft das nach jedem Schlag auf.
--   erhalten = { [SteinartId] = so viele Steine gab es gerade }, platz = so viel passt noch rein
-- Gibt zurück: so viele Steine kamen dazu
----------------------------------------------------------------------

function Fortschritt.bonusSteine(spieler, inventar, erhalten, platz)
	local doppelt = spieler:GetAttribute("Doppelschlag") or 0
	local edel = spieler:GetAttribute("Edelader") or 0
	if (doppelt <= 0 and edel <= 0) or not inventar then
		return 0
	end
	local dazu = 0
	for id, anzahl in erhalten do
		local wert = inventar:FindFirstChild(id)
		local index = nil
		for i, art in GameConfig.Steinarten do
			if art.Id == id then
				index = i
			end
		end
		local besser = index and GameConfig.Steinarten[index + 1]
		local besserWert = besser and inventar:FindFirstChild(besser.Id)
		for _ = 1, math.min(anzahl, 200) do
			-- Steinkenner: Dieser Stein ist eine Sorte besser
			if besserWert and wert and wert.Value > 0 and math.random() < edel then
				wert.Value -= 1
				besserWert.Value += 1
			end
			-- Zwillingsschlag: Dieser Stein ist doppelt
			if wert and platz - dazu > 0 and math.random() < doppelt then
				wert.Value += 1
				dazu += 1
			end
		end
	end
	if dazu > 0 then
		Statistik.zaehlen(spieler, "Steine", dazu)
	end
	return dazu
end

----------------------------------------------------------------------
-- Spieler kommt und geht
----------------------------------------------------------------------

local function spielerKommt(spieler)
	Fortschritt.holen(spieler)
	Fortschritt.aktualisieren(spieler)
	spieler.CharacterAdded:Connect(function(figur)
		figur:WaitForChild("Humanoid", 10)
		Fortschritt.aktualisieren(spieler) -- Lauftempo und Hacke nach jedem Wiederauftauchen
	end)
	if spieler.Character then
		Fortschritt.aktualisieren(spieler)
	end
end

-- Wird von Laeden.server.luau einmal aufgerufen
function Fortschritt.starten()
	Players.PlayerAdded:Connect(spielerKommt)
	for _, spieler in Players:GetPlayers() do
		spielerKommt(spieler)
	end
	Players.PlayerRemoving:Connect(function(spieler)
		-- Erst nach dem Speichern vergessen (DataStore liest beim Verlassen noch einmal)
		task.delay(5, function()
			daten[spieler] = nil
			kraefte[spieler] = nil
		end)
	end)
end

-- Der Client fragt nach seinen Daten, wenn sein Skript startet (falls er die erste Nachricht verpasst hat)
function Fortschritt.senden(spieler)
	datenSenden(spieler)
end

return Fortschritt
