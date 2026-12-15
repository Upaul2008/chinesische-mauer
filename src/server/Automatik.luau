-- Automatik: Was gehört dem Spieler an Mitarbeitern, Lagern und Fabrik-Maschinen?
--
-- Dieses Modul merkt sich die Daten pro Spieler. Die Arbeit selbst machen zwei Skripte:
--   Mitarbeiter.server.luau  Arbeiterlager, Steinhauer, Träger, Steinlager am Steinbruch
--   Fabrik.server.luau       die Fabrik-Halle mit dem Raster, den Maschinen und Fließbändern
--
-- Pro Spieler:
--   Mitarbeiter   = { Steinhauer = 2, Traeger = 1 }   so viele sind eingestellt
--   Steinlager    = { Rohstein = 40, Granit = 3 }     Steine im Lager am Steinbruch
--   Fabriklager   = { Rohstein = 120 }                Rohsteine in der Fabrik (warten auf das Band)
--   Ziegellager   = { Rohstein = 30, Granit_Poliert = 4 }   fertige Ziegel in der Fabrik
--   Fabrik        = { Gekauft = true, Besitz = { Band = 12, Ofen = 1 }, Platziert = { { "Band", x, z, richtung }, ... } }
--                   Besitz zählt ALLE gekauften Maschinen (aufgestellte und nicht aufgestellte).
--
-- Das Spiel ist (im Moment) für einen Spieler gedacht. Es gibt nur ein Arbeiterlager und eine
-- Fabrik. Sie arbeiten für den "Besitzer": den ersten Spieler auf dem Server. Geht er, wird
-- der nächste Spieler Besitzer.
--
-- Die Werte der Mitarbeiter und Maschinen kommen aus GameConfig.Mitarbeiter / GameConfig.Fabrik,
-- verbessert durch Fähigkeiten (Skilltree, Zweig "Betrieb") und Upgrades (Arbeiterlager, Fabrik).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Fortschritt = require(script.Parent.Fortschritt)

local Automatik = {}

local daten = {} -- [spieler] = { ... } wie oben beschrieben

----------------------------------------------------------------------
-- RemoteEvents
----------------------------------------------------------------------

local remotesOrdner = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesOrdner then
	remotesOrdner = Instance.new("Folder")
	remotesOrdner.Name = "Remotes"
	remotesOrdner.Parent = ReplicatedStorage
end

local function neuesRemoteEvent(name)
	local event = remotesOrdner:FindFirstChild(name)
	if not event then
		event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = remotesOrdner
	end
	return event
end

Automatik.OeffnenEvent = neuesRemoteEvent(GameConfig.Remotes.AutomatikOeffnen)
Automatik.AktionEvent = neuesRemoteEvent(GameConfig.Remotes.AutomatikAktion)
local datenEvent = neuesRemoteEvent(GameConfig.Remotes.AutomatikDaten)
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung)

function Automatik.meldung(spieler, text)
	if spieler and spieler.Parent then
		meldungEvent:FireClient(spieler, text)
	end
end

----------------------------------------------------------------------
-- Daten
----------------------------------------------------------------------

local function neueDaten()
	return {
		Mitarbeiter = {},
		Steinlager = {},
		Fabriklager = {},
		Ziegellager = {},
		Fabrik = { Gekauft = false, Besitz = {}, Platziert = {}, Ausbau = 0, Module = {} },
	}
end

function Automatik.holen(spieler)
	if not daten[spieler] then
		daten[spieler] = neueDaten()
	end
	return daten[spieler]
end

-- Feuert, wenn sich etwas Wichtiges geändert hat (z. B. Spielstand geladen, Rebirth).
-- Argument: spieler. Die Skripte bauen dann ihre Figuren und Maschinen neu auf.
Automatik.NeuAufbauen = Instance.new("BindableEvent")

----------------------------------------------------------------------
-- Der Besitzer (der Spieler, für den Arbeiterlager und Fabrik arbeiten)
----------------------------------------------------------------------

local besitzer = nil
Automatik.BesitzerGeaendert = Instance.new("BindableEvent")

function Automatik.besitzer()
	return besitzer
end

local function besitzerSetzen(spieler)
	if besitzer == spieler then
		return
	end
	besitzer = spieler
	Automatik.BesitzerGeaendert:Fire(spieler)
end

----------------------------------------------------------------------
-- Werte: Was können die Mitarbeiter und Maschinen dieses Spielers?
----------------------------------------------------------------------

-- Der beste Steinbruch, den der Spieler freigeschaltet hat (der letzte in GameConfig.Steinbrueche).
-- Dort holen die Steinhauer ihre Steine: Mit jedem neuen Steinbruch werden die Mitarbeiter mehr wert.
function Automatik.besterBruch(spieler)
	local frei = Fortschritt.holen(spieler).Steinbrueche or {}
	local beste = GameConfig.Steinbrueche[1]
	for _, bruch in GameConfig.Steinbrueche do
		if (bruch.Preis or 0) <= 0 or frei[bruch.Id] then
			beste = bruch
		end
	end
	return beste
end

function Automatik.werte(spieler)
	local bruch = Automatik.besterBruch(spieler)
	local skill = Fortschritt.wirkung(spieler)
	local upgrade = Fortschritt.upgradeWirkung(spieler)
	local function faktor(name)
		return math.max(0.05, (1 + (skill[name] or 0)) * (1 + (upgrade[name] or 0)))
	end
	local function plus(name)
		return (skill[name] or 0) + (upgrade[name] or 0)
	end
	local m, f = GameConfig.Mitarbeiter, GameConfig.Fabrik
	-- Fabrik-Upgrades wirken exponentiell: jede Stufe verdoppelt Palette und Lager,
	-- und macht Bänder und Maschinen um einen festen Anteil schneller (siehe GameConfig.FabrikWachstum)
	local stufen = Fortschritt.holen(spieler).Upgrades
	local w = GameConfig.FabrikWachstum
	-- Strom: was die aufgestellten Maschinen brauchen und die Generatoren erzeugen
	local d = Automatik.holen(spieler)
	local bedarf, erzeugt = 0, 0
	for _, eintrag in d.Fabrik.Platziert do
		local maschine = GameConfig.maschine(eintrag[1])
		if maschine then
			bedarf += (maschine.Strom or 0) * GameConfig.modulWirkung(eintrag[5]).Strom
			erzeugt += maschine.Erzeugt or 0
		end
	end
	bedarf = math.ceil(bedarf)
	local strom = if bedarf == 0 then 1 else math.min(1, erzeugt / bedarf)
	-- Wie viele Steine schafft jede Maschine auf einmal? (Kapazitäts-Upgrades der Gruppen)
	local kapazitaet = {}
	for _, maschine in GameConfig.Fabrik.Maschinen do
		if maschine.Kapazitaet then
			kapazitaet[maschine.Id] = GameConfig.maschinenKapazitaet(maschine, stufen)
		end
	end
	local hauerLage = math.clamp(1 + math.floor(plus("HauerLage")), 1, #bruch.Lagen)
	return {
		-- Harter Stein (GameConfig.Steinarten, Haerte) dauert auch für Steinhauer länger
		SteineProMinute = m.SteineProMinute * faktor("HauerTempo") / GameConfig.lagenHaerte(bruch, hauerLage),
		Bruch = bruch.Id,
		HauerLage = hauerLage,
		TraegerLadung = m.TraegerLadung + plus("TraegerLadung"),
		TraegerTempo = m.TraegerTempo * faktor("TraegerTempo"),
		LagerGroesse = m.LagerGroesse + plus("LagerGroesse"),
		FabrikLager = (f.LagerGroesse + (skill.FabrikLager or 0)) * w.Lager ^ (stufen.Fabriklager or 0),
		BandZeit = math.max(0.1, f.BandZeit * (1 + (skill.BandZeit or 0)) * w.Baender ^ (stufen.Baender or 0)),
		MaschinenFaktor = math.max(0.02, (1 + (skill.MaschinenZeit or 0)) * w.Motoren ^ (stufen.Motoren or 0)),
		Stapel = f.Stapel * w.Paletten ^ (stufen.Paletten or 0),
		StromBedarf = bedarf,
		StromErzeugt = erzeugt,
		Strom = strom, -- 1 = genug Strom, 0.5 = Maschinen halb so schnell, 0 = stehen still
		Kapazitaet = kapazitaet, -- [MaschinenId] = Steine auf einmal
		Tiefe = GameConfig.fabrikTiefe(d.Fabrik.Ausbau), -- so viele Reihen sind frei
	}
end

----------------------------------------------------------------------
-- Lager: Zahlen-Tabellen { Steinart = Anzahl }
----------------------------------------------------------------------

function Automatik.summe(lager)
	local s = 0
	for _, anzahl in lager do
		s += anzahl
	end
	return s
end

function Automatik.dazu(lager, name, anzahl)
	if anzahl > 0 then
		lager[name] = (lager[name] or 0) + anzahl
	end
end

-- Nimmt bis zu "anzahl" Steine aus dem Lager, die wertvollsten zuerst.
-- Gibt eine Tabelle { Steinart = Anzahl } und die Gesamtzahl zurück.
function Automatik.nehmen(lager, anzahl)
	local genommen, gesamt = {}, 0
	for i = #GameConfig.Steinarten, 1, -1 do
		local id = GameConfig.Steinarten[i].Id
		local da = lager[id] or 0
		local nimm = math.min(da, anzahl - gesamt)
		if nimm > 0 then
			lager[id] = if da - nimm > 0 then da - nimm else nil
			genommen[id] = nimm
			gesamt += nimm
		end
		if gesamt >= anzahl then
			break
		end
	end
	return genommen, gesamt
end

-- Wie viele Rohsteine hat der Spieler gerade dabei?
function Automatik.steineDabei(spieler)
	local inventar = spieler:FindFirstChild("Inventar")
	local s = 0
	for _, art in GameConfig.Steinarten do
		local wert = inventar and inventar:FindFirstChild(art.Id)
		if wert then
			s += wert.Value
		end
	end
	return s
end

-- Legt Steine aus einem Lager ins Inventar (so viele, wie in den Rucksack passen)
function Automatik.insInventar(spieler, lager)
	local inventar = spieler:FindFirstChild("Inventar")
	if not inventar then
		return 0
	end
	local platz = math.max(0, (spieler:GetAttribute("Tragkraft") or GameConfig.Abbau.Tragkraft) - Automatik.steineDabei(spieler))
	local genommen, gesamt = Automatik.nehmen(lager, platz)
	for id, anzahl in genommen do
		local wert = inventar:FindFirstChild(id)
		if wert then
			wert.Value += anzahl
		end
	end
	return gesamt
end

----------------------------------------------------------------------
-- Daten an den Client schicken (für die Fenster). Höchstens ein paar Mal pro Sekunde.
----------------------------------------------------------------------

local geaendert = {} -- [spieler] = true, wenn neue Daten geschickt werden sollen

function Automatik.geaendert(spieler)
	if spieler then
		geaendert[spieler] = true
	end
end

-- Darf der Spieler die Fabrik kaufen? Gibt true zurück oder false und einen Text, warum nicht.
-- (Die eine Stelle für die Freischaltung: Wer die Fabrik später z. B. erst nach einem Rebirth
-- freischalten will, ändert nur diese Funktion. Fenster und Kauf fragen beide hier nach.)
function Automatik.fabrikErlaubt(spieler)
	local f = GameConfig.Fabrik
	if not Fortschritt.hatGelernt(spieler, f.BrauchtFaehigkeit) then
		local faehigkeit = GameConfig.faehigkeit(f.BrauchtFaehigkeit)
		local ab = if faehigkeit and faehigkeit.AbRebirth then " (gibt es ab dem " .. faehigkeit.AbRebirth .. ". Rebirth)" else ""
		return false, "Lerne zuerst \"" .. (faehigkeit and faehigkeit.Name or f.BrauchtFaehigkeit) .. "\" im Skilltree (Zweig Betrieb)" .. ab .. "."
	end
	return true, nil
end

-- Wie viele Module dieser Sorte stecken gerade in aufgestellten Maschinen?
function Automatik.modulBenutzt(d, id)
	local n = 0
	for _, eintrag in d.Fabrik.Platziert do
		for _, m in GameConfig.modulListe(eintrag[5]) do
			if m == id then
				n += 1
			end
		end
	end
	return n
end

-- Wie viele Maschinen dieser Sorte stehen gerade auf dem Raster?
function Automatik.platziertAnzahl(d, typ)
	local n = 0
	for _, eintrag in d.Fabrik.Platziert do
		if eintrag[1] == typ then
			n += 1
		end
	end
	return n
end

local function datenBauen(spieler)
	local d = Automatik.holen(spieler)
	local upgradeStufen = Fortschritt.holen(spieler).Upgrades
	local stufen = {}
	for _, upgrade in GameConfig.Upgrades do
		if upgrade.Station == "Arbeiterlager" or upgrade.Station == "Fabrik" then
			stufen[upgrade.Id] = upgradeStufen[upgrade.Id] or 0
		end
	end
	local platziert = {}
	for _, maschine in GameConfig.Fabrik.Maschinen do
		platziert[maschine.Id] = Automatik.platziertAnzahl(d, maschine.Id)
	end
	local gelernt = {}
	for _, id in { GameConfig.Mitarbeiter.BrauchtFaehigkeit, GameConfig.Fabrik.BrauchtFaehigkeit, "Polieren", "Verzaubern" } do
		gelernt[id] = Fortschritt.hatGelernt(spieler, id)
	end
	for _, maschine in GameConfig.Fabrik.Maschinen do
		if maschine.BrauchtFaehigkeit then
			gelernt[maschine.BrauchtFaehigkeit] = Fortschritt.hatGelernt(spieler, maschine.BrauchtFaehigkeit)
		end
	end
	local module = {}
	for _, modul in GameConfig.Fabrik.Module do
		module[modul.Id] = { Besitz = d.Fabrik.Module[modul.Id] or 0, Benutzt = Automatik.modulBenutzt(d, modul.Id) }
	end
	local erlaubt, erlaubtText = Automatik.fabrikErlaubt(spieler)
	return {
		FabrikErlaubt = erlaubt,
		FabrikErlaubtText = erlaubtText,
		Module = module,
		IstBesitzer = besitzer == spieler,
		Besitzer = besitzer and besitzer.DisplayName,
		Gelernt = gelernt,
		Mitarbeiter = table.clone(d.Mitarbeiter),
		Steinlager = table.clone(d.Steinlager),
		Fabriklager = table.clone(d.Fabriklager),
		Ziegellager = table.clone(d.Ziegellager),
		Fabrik = { Gekauft = d.Fabrik.Gekauft, Besitz = table.clone(d.Fabrik.Besitz), Platziert = platziert, Ausbau = d.Fabrik.Ausbau or 0 },
		Level = Fortschritt.level(spieler),
		Stufen = stufen,
		Werte = Automatik.werte(spieler),
	}
end

function Automatik.senden(spieler)
	if spieler.Parent then
		datenEvent:FireClient(spieler, datenBauen(spieler))
	end
	geaendert[spieler] = nil
end

task.spawn(function()
	while true do
		task.wait(0.4)
		for spieler in geaendert do
			Automatik.senden(spieler)
		end
	end
end)

-- Wenn der Spieler etwas im Skilltree lernt oder ein Upgrade kauft, ändern sich die Werte
Fortschritt.RebirthPassiert.Event:Connect(function(spieler)
	local d = Automatik.holen(spieler)
	d.Mitarbeiter = {}
	d.Steinlager = {}
	d.Fabriklager = {}
	d.Ziegellager = {}
	-- Die Fabrik und ihre Maschinen bleiben (die hast du selbst gebaut)
	Automatik.NeuAufbauen:Fire(spieler)
	Automatik.geaendert(spieler)
end)

----------------------------------------------------------------------
-- Speichern und Laden (benutzt von DataStore.server.luau)
----------------------------------------------------------------------

-- Paletten, die beim Speichern gerade auf dem Band liegen, setzt Fabrik.server.luau hier ein
-- (sie kommen als Rohsteine zurück ins Fabriklager). Gibt { Steinart = Anzahl } zurück.
Automatik.palettenAufBand = function(_spieler)
	return {}
end
-- Dasselbe für die Steine in den Körben der Träger (setzt Mitarbeiter.server.luau),
-- die kommen zurück ins Steinlager.
Automatik.karrenLadung = function(_spieler)
	return {}
end

local function zahlenKopie(tabelle, gueltig)
	local kopie = {}
	if type(tabelle) == "table" then
		for name, anzahl in tabelle do
			if type(name) == "string" and type(anzahl) == "number" and anzahl > 0 and (not gueltig or gueltig(name)) then
				kopie[name] = math.floor(anzahl)
			end
		end
	end
	return kopie
end

local function istSteinart(name)
	return GameConfig.steinart(name) ~= nil
end

local function istZiegel(name)
	local art, veredelung = string.match(name, "^([^_]+)_?(.*)$")
	return GameConfig.steinart(art or "") ~= nil and (veredelung == "" or GameConfig.veredelung(veredelung) ~= nil)
end

function Automatik.speichern(spieler)
	local d = Automatik.holen(spieler)
	local fabriklager = table.clone(d.Fabriklager)
	for id, anzahl in Automatik.palettenAufBand(spieler) do
		Automatik.dazu(fabriklager, id, anzahl)
	end
	local steinlager = table.clone(d.Steinlager)
	for id, anzahl in Automatik.karrenLadung(spieler) do
		Automatik.dazu(steinlager, id, anzahl)
	end
	local platziert = {}
	for _, eintrag in d.Fabrik.Platziert do
		local kopie = { eintrag[1], eintrag[2], eintrag[3], eintrag[4] }
		if eintrag[5] and eintrag[5] ~= "" then
			kopie[5] = eintrag[5]
		end
		table.insert(platziert, kopie)
	end
	return {
		Mitarbeiter = table.clone(d.Mitarbeiter),
		Steinlager = steinlager,
		Fabriklager = fabriklager,
		Ziegellager = table.clone(d.Ziegellager),
		Fabrik = { Gekauft = d.Fabrik.Gekauft, Besitz = table.clone(d.Fabrik.Besitz), Platziert = platziert, Ausbau = d.Fabrik.Ausbau or 0, Module = table.clone(d.Fabrik.Module) },
		Zeit = os.time(), -- für die Arbeit, während der Spieler weg ist
	}
end

-- Was die Mitarbeiter geschafft haben, während der Spieler nicht da war.
-- Grob gerechnet: Steinhauer füllen das Steinlager, Träger bringen davon so viel in die Fabrik,
-- wie sie in der Zeit schaffen, und die Fabrik macht daraus so viele Ziegel, wie ihre
-- langsamste Maschine schafft (nur wenn die Straße bis zur Ziegelkiste fertig ist).
-- Die Funktion für die Fahrtdauer der Träger setzt Mitarbeiter.server.luau.
Automatik.fahrtDauer = function()
	return 120
end

local function offlineArbeit(spieler, d, sekunden)
	local werte = Automatik.werte(spieler)
	local hauer = d.Mitarbeiter.Steinhauer or 0
	local traeger = d.Mitarbeiter.Traeger or 0
	if sekunden < 30 or (hauer == 0 and traeger == 0) then
		return 0, 0
	end

	-- Steinhauer: Steine nach den Chancen der Lage, in der sie graben
	local gehauen = 0
	if hauer > 0 then
		local platz = math.max(0, werte.LagerGroesse - Automatik.summe(d.Steinlager))
		local anzahl = math.min(platz, math.floor(hauer * werte.SteineProMinute / 60 * sekunden))
		local zaehler = {}
		for _ = 1, math.min(anzahl, 2000) do
			local id = Automatik.zufallsStein(werte.HauerLage, werte.Bruch)
			zaehler[id] = (zaehler[id] or 0) + 1
		end
		-- sehr viele Steine: den Rest wie die ersten 2000 aufteilen
		local faktor = if anzahl > 2000 then anzahl / 2000 else 1
		for id, n in zaehler do
			local menge = math.floor(n * faktor + 0.5)
			Automatik.dazu(d.Steinlager, id, menge)
			gehauen += menge
		end
	end

	-- Träger: so viele Fahrten, wie in die Zeit passen
	local getragen = 0
	if traeger > 0 then
		local fahrten = sekunden / math.max(10, Automatik.fahrtDauer(werte)) * traeger
		local platz = math.max(0, werte.FabrikLager - Automatik.summe(d.Fabriklager))
		local menge = math.min(platz, math.floor(fahrten * werte.TraegerLadung))
		local genommen, gesamt = Automatik.nehmen(d.Steinlager, menge)
		for id, n in genommen do
			Automatik.dazu(d.Fabriklager, id, n)
		end
		getragen = gesamt
	end
	return gehauen, getragen
end

-- Wie schafft die Fertigungsstraße eine Palette? Folgt den Pfeilen von der Steinannahme bis
-- zur Ziegelkiste. Gibt zurück: Endzustand der Paletten (z. B. "Ziegel") und Sekunden pro Palette
-- an der langsamsten Stelle. nil, wenn die Straße nicht bis zur Ziegelkiste reicht.
function Automatik.fertigungsstrasse(spieler)
	local d = Automatik.holen(spieler)
	local f = GameConfig.Fabrik
	if not d.Fabrik.Gekauft then
		return nil
	end
	local werte = Automatik.werte(spieler)
	if werte.Strom <= 0 then
		return nil -- ohne Strom steht alles still
	end
	local felder = {}
	for _, eintrag in d.Fabrik.Platziert do
		felder[eintrag[2] .. "," .. eintrag[3]] = eintrag
	end
	local x, z = 1, f.Reihe
	local zustand = "Stein"
	local langsamste = werte.BandZeit
	local besucht = {}
	while true do
		local feld = felder[x .. "," .. z]
		if not feld or besucht[x .. "," .. z] then
			return nil -- Lücke oder Kreis
		end
		besucht[x .. "," .. z] = true
		local maschine = GameConfig.maschine(feld[1])
		local zeit = werte.BandZeit
		if maschine.Von == zustand then
			zustand = maschine.Zu
			-- eine volle Palette braucht so viele Durchgänge, wie die Kapazität verlangt (mit den Modulen der Maschine)
			local modul = GameConfig.modulWirkung(feld[5])
			zeit += GameConfig.paletteZeit(maschine, werte.Stapel, werte.Kapazitaet[maschine.Id] * modul.Kapazitaet, werte.MaschinenFaktor * modul.Zeit) / werte.Strom
		end
		langsamste = math.max(langsamste, zeit)
		local r = GameConfig.FabrikRichtungen[feld[4]]
		x, z = x + r[1], z + r[2]
		if x == f.Breite + 1 and z == f.Reihe then
			return zustand, langsamste
		end
	end
end

-- Die Fabrik arbeitet offline weiter: so viele Paletten, wie die langsamste Maschine schafft
local function offlineFabrik(spieler, d, sekunden)
	local zustand, sekundenProPalette = Automatik.fertigungsstrasse(spieler)
	local einstellung = zustand and GameConfig.Fabrik.Zustaende[zustand]
	if not einstellung or not (zustand == "Ziegel" or einstellung.Veredelung) then
		return {} -- Straße unfertig: offline passiert nichts
	end
	local werte = Automatik.werte(spieler)
	local moeglich = math.floor(sekunden / sekundenProPalette) * werte.Stapel
	local genommen = Automatik.nehmen(d.Fabriklager, moeglich)
	local ziegel = {}
	for id, n in genommen do
		local name = GameConfig.ziegelName(id, einstellung.Veredelung)
		local menge = n * GameConfig.ziegelProStein(id)
		Automatik.dazu(d.Ziegellager, name, menge)
		Automatik.dazu(ziegel, name, menge)
	end
	return ziegel
end

-- Würfelt die Steinart für einen Stein aus dieser Lage eines Steinbruchs (wie beim Graben)
function Automatik.zufallsStein(lage, bruchId)
	local bruch = GameConfig.steinbruch(bruchId or "") or GameConfig.Steinbrueche[1]
	local einstellung = bruch.Lagen[math.clamp(lage or 1, 1, #bruch.Lagen)]
	local wurf = math.random()
	for id, chance in einstellung and einstellung.Seltene or {} do
		if wurf < chance then
			return id
		end
		wurf -= chance
	end
	local grundstein = einstellung and GameConfig.steinartVonMaterial(einstellung.Material)
	return if grundstein then grundstein.Id else GameConfig.Steinarten[1].Id
end

function Automatik.laden(spieler, stand)
	local d = Automatik.holen(spieler)
	if type(stand) ~= "table" then
		return
	end
	for name, anzahl in zahlenKopie(stand.Mitarbeiter, GameConfig.mitarbeiterArt) do
		d.Mitarbeiter[name] = math.min(anzahl, GameConfig.mitarbeiterArt(name).Max)
	end
	d.Steinlager = zahlenKopie(stand.Steinlager, istSteinart)
	d.Fabriklager = zahlenKopie(stand.Fabriklager, istSteinart)
	d.Ziegellager = zahlenKopie(stand.Ziegellager, istZiegel)

	local fabrik = if type(stand.Fabrik) == "table" then stand.Fabrik else {}
	d.Fabrik.Gekauft = fabrik.Gekauft == true
	d.Fabrik.Besitz = zahlenKopie(fabrik.Besitz, GameConfig.maschine)
	d.Fabrik.Module = zahlenKopie(fabrik.Module, GameConfig.fabrikModul)
	d.Fabrik.Platziert = {}
	d.Fabrik.Ausbau = if type(fabrik.Ausbau) == "number" then math.clamp(math.floor(fabrik.Ausbau), 0, #GameConfig.Fabrik.Ausbau.Preise) else 0
	local f = GameConfig.Fabrik
	local tiefe = GameConfig.fabrikTiefe(d.Fabrik.Ausbau)
	local belegt = {}
	for _, eintrag in if type(fabrik.Platziert) == "table" then fabrik.Platziert else {} do
		local typ, x, z, r = eintrag[1], eintrag[2], eintrag[3], eintrag[4]
		if GameConfig.maschine(typ) and type(x) == "number" and type(z) == "number" and type(r) == "number"
			and x >= 1 and x <= f.Breite and z >= 1 and z <= tiefe and not belegt[x .. "," .. z]
			and Automatik.platziertAnzahl(d, typ) < (d.Fabrik.Besitz[typ] or 0) then
			belegt[x .. "," .. z] = true
			local neu = { typ, x, z, r % 4 }
			-- Module nur, wenn die Maschine etwas verarbeitet und man so viele besitzt
			if GameConfig.maschine(typ).Von then
				local erlaubt = {}
				for _, id in GameConfig.modulListe(eintrag[5]) do
					local schon = 0
					for _, e in erlaubt do
						if e == id then
							schon += 1
						end
					end
					if Automatik.modulBenutzt(d, id) + schon < (d.Fabrik.Module[id] or 0) then
						table.insert(erlaubt, id)
					end
				end
				if #erlaubt > 0 then
					neu[5] = table.concat(erlaubt, ",")
				end
			end
			table.insert(d.Fabrik.Platziert, neu)
		end
	end

	-- Arbeit, während der Spieler weg war
	if type(stand.Zeit) == "number" then
		local sekunden = math.clamp(os.time() - stand.Zeit, 0, GameConfig.Mitarbeiter.OfflineMaxSekunden)
		local gehauen, getragen = offlineArbeit(spieler, d, sekunden)
		local ziegel = if sekunden >= 30 then offlineFabrik(spieler, d, sekunden) else {}
		if gehauen > 0 or getragen > 0 or next(ziegel) then
			-- Fenster "Während du weg warst..." (src/client/Automatik.client.luau)
			task.delay(4, function()
				if spieler.Parent then
					Automatik.OeffnenEvent:FireClient(spieler, "Offline", {
						Sekunden = sekunden,
						Gekappt = os.time() - stand.Zeit > GameConfig.Mitarbeiter.OfflineMaxSekunden,
						Gehauen = gehauen,
						Getragen = getragen,
						Ziegel = ziegel,
					})
				end
			end)
		end
	end

	Automatik.NeuAufbauen:Fire(spieler)
	Automatik.geaendert(spieler)
end

----------------------------------------------------------------------
-- Spieler kommt und geht
----------------------------------------------------------------------

local function spielerKommt(spieler)
	Automatik.holen(spieler)
	if not besitzer then
		besitzerSetzen(spieler)
	end
	Automatik.geaendert(spieler)
end

Players.PlayerAdded:Connect(spielerKommt)
for _, spieler in Players:GetPlayers() do
	spielerKommt(spieler)
end

Players.PlayerRemoving:Connect(function(spieler)
	geaendert[spieler] = nil
	if besitzer == spieler then
		local naechster = nil
		for _, anderer in Players:GetPlayers() do
			if anderer ~= spieler then
				naechster = anderer
				break
			end
		end
		besitzerSetzen(naechster)
	end
	-- Erst nach dem Speichern vergessen (DataStore liest beim Verlassen noch einmal)
	task.delay(5, function()
		daten[spieler] = nil
	end)
end)

return Automatik
