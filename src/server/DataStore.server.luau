-- DataStore: Spielstand speichern und beim nächsten Besuch wiederherstellen.
--
-- Was gespeichert wird:
--   Gold          player.leaderstats.Gold
--   Rohsteine     player.Inventar.<Steinart>   (dazu die Steine, die noch in der Werkbank liegen)
--   Ziegel        player.Inventar.Ziegel.<Steinart>
--   Funde         player.Inventar.Funde.<FundId>
--   Werkzeuge     freigeschaltete Hacken, wie lange sie noch halten, welche in der Hand ist
--   Skilltree     Skillpunkte und gelernte Fähigkeiten (extra, damit ein Rebirth sie behalten kann)
--   Upgrades      Stufen aus dem Upgrades-Laden
--   Rebirths      wie oft der Spieler schon neu angefangen hat
--   Prestige      Prestige-Stufe, Kaisersiegel, Siegel-Boni, alle Rebirths zusammen
--   Fahrzeuge     gekaufte Fahrzeuge und welches mit V kommt
--   Steinbrueche  welche Steinbrüche freigeschaltet sind
--   Ziele         Statistiken, Tutorial-Schritt, Aufträge und Erfolge (siehe Ziele.luau)
--   Automatik     Mitarbeiter, Steinlager, Fabriklager, Ziegel in der Fabrik, Fabrik und ihre
--                 Maschinen (siehe Automatik.speichern). Steine auf Karren und Bändern
--                 kommen beim Speichern zurück ins Lager.
--   Position      wo der Spieler zuletzt stand (siehe Aufenthalt.luau)
--   Mauer         wie viele Abschnitte fertig sind, ihre Steinart und die Ziegel im aktuellen
--                 Abschnitt (siehe MauerSlots.speichern). Alte Spielstände mit der Liste
--                 einzelner Plätze werden beim Laden automatisch umgewandelt.
--
-- Wann gespeichert wird:
--   - wenn der Spieler das Spiel verlässt
--   - wenn der Server herunterfährt (auch beim Stoppen des Tests in Studio)
--   - zwischendurch automatisch (GameConfig.DataStore.AutoSpeichernSekunden)
--
-- Wann geladen wird: sobald der Spieler das Spiel betritt.
--
-- Sicherheit:
--   - Jeder Zugriff auf den Roblox-Speicher steht in pcall und wird ein paar Mal wiederholt.
--   - Gespeichert wird erst, wenn der Spielstand KOMPLETT geladen ist. Geht beim Laden etwas schief,
--     wird für diesen Spieler nichts gespeichert. Sonst würde ein halber Spielstand den echten überschreiben.
--   - Sitzungssperre: Im Spielstand steht unter "Sperre", welche Sitzung ihn gerade offen hat.
--       Sperre = { Sitzung = Kennung, Nr = Nummer der Speicherung, Zeit = wann, Frei = true wenn fertig }
--     Wechselt ein Spieler schnell den Server, wartet der neue Server, bis der alte fertig gespeichert
--     hat. Hat ein anderer Server den Spielstand übernommen, schreibt der alte nichts mehr hinein.
--     Alte Spielstände ohne "Sperre" funktionieren ganz normal weiter.
--
-- Jeder Spieler hat seine eigene Mauer auf seiner Parzelle (MauerSlots.luau, Parzellen.luau).
-- Sie wird beim Betreten aus dem Spielstand aufgebaut und beim Verlassen gespeichert.
--
-- In Roblox Studio funktioniert das nur, wenn das Spiel veröffentlicht ist und unter
-- Spieleinstellungen -> Sicherheit "Studio-Zugriff auf API-Dienste" eingeschaltet ist.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Pruefen = require(ReplicatedStorage.Shared.Pruefen)
local Fortschritt = require(script.Parent.Fortschritt)
local FahrzeugBesitz = require(script.Parent.FahrzeugBesitz)
local MauerSlots = require(script.Parent.MauerSlots)
local Ziele = require(script.Parent.Ziele)
local Meilensteine = require(script.Parent.Meilensteine)
local Automatik = require(script.Parent.Automatik)
local Aufenthalt = require(script.Parent.Aufenthalt)
local KasinoKasse = require(script.Parent.KasinoKasse)
local Einstellungen = GameConfig.DataStore

----------------------------------------------------------------------
-- Den Speicher öffnen
----------------------------------------------------------------------

-- Version im Namen: Mit einer höheren Version in GameConfig fangen alle neu an. Studio hat einen eigenen.
local speicherName = GameConfig.speicherName(Einstellungen.Name)

local speicher = nil
local speicherFehler = nil

if RunService:IsStudio() and not Einstellungen.InStudioSpeichern then
	speicherFehler = "In Studio ausgeschaltet (GameConfig.DataStore.InStudioSpeichern)"
else
	local ok, ergebnis = pcall(function()
		return DataStoreService:GetDataStore(speicherName)
	end)
	if ok then
		speicher = ergebnis
	else
		speicherFehler = tostring(ergebnis)
	end
end

if speicherFehler then
	warn("[DataStore] Speichern ist aus: " .. speicherFehler)
end

local function schluessel(spieler)
	return "Spieler_" .. spieler.UserId
end

-- Kurzer Hinweis oben rechts (dasselbe Fenster wie beim Abbauen)
local function meldung(spieler, text)
	local remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
	local event = remotes and remotes:WaitForChild(GameConfig.Remotes.AbbauMeldung, 10)
	if event and spieler.Parent then
		event:FireClient(spieler, text)
	end
end

----------------------------------------------------------------------
-- Was weiß dieses Skript über jeden Spieler?
----------------------------------------------------------------------

local geladen = {} -- [spieler] = true, wenn der Spielstand komplett geladen wurde (oder es noch keinen gab)
local sitzungen = {} -- [spieler] = { Kennung, Nr }, siehe "Sitzungssperre" ganz oben
local weg = setmetatable({}, { __mode = "k" }) -- [spieler] = true, sobald er geht (auch wenn das Laden noch läuft)
local fertig = {} -- [spieler] = true, wenn beim Verlassen schon gespeichert wurde
local laufendeSpeicherungen = 0 -- wie viele Speicherungen gerade unterwegs sind

----------------------------------------------------------------------
-- Spielstand aus den Werten im Spiel zusammenstellen
-- (läuft ohne Warten, damit beim Verlassen nichts dazwischenkommt)
----------------------------------------------------------------------

local function zahlenAusOrdner(ordner)
	local zahlen = {}
	if ordner then
		for _, wert in ordner:GetChildren() do
			if wert:IsA("IntValue") and wert.Value > 0 then
				zahlen[wert.Name] = wert.Value
			end
		end
	end
	return zahlen
end

local function spielstandSammeln(spieler)
	local inventar = spieler:FindFirstChild("Inventar")
	local leaderstats = spieler:FindFirstChild("leaderstats")
	local gold = leaderstats and leaderstats:FindFirstChild("Gold")

	local stand = {
		Version = Einstellungen.Version,
		-- dazu Kasino-Gewinne, die noch auf ihre Animation warten
		Gold = (if gold then gold.Value else 0) + KasinoKasse.offen(spieler),
		Rohsteine = zahlenAusOrdner(inventar),
		Ziegel = zahlenAusOrdner(inventar and inventar:FindFirstChild("Ziegel")),
		Funde = zahlenAusOrdner(inventar and inventar:FindFirstChild("Funde")),
		-- Kraft und Tragkraft werden nicht mehr gespeichert: Sie ergeben sich aus Werkzeug und Skilltree.
		Werkzeuge = Fortschritt.werkzeugeSpeichern(spieler),
		Skilltree = Fortschritt.skilltreeSpeichern(spieler),
		Upgrades = Fortschritt.upgradesSpeichern(spieler),
		Rebirths = Fortschritt.rebirthsSpeichern(spieler),
		Steinbrueche = Fortschritt.steinbruecheSpeichern(spieler), -- freigeschaltete Steinbrüche
		Prestige = Fortschritt.prestigeSpeichern(spieler), -- Prestige-Stufe, Kaisersiegel, Siegel-Boni
		Fahrzeuge = FahrzeugBesitz.speichern(spieler), -- gekaufte Fahrzeuge
		Mauer = MauerSlots.speichern(spieler),
		Ziele = Ziele.speichern(spieler), -- Statistiken, Tutorial, Aufträge, Erfolge
		Meilensteine = Meilensteine.speichern(spieler), -- weitester je gebauter Abschnitt
		Automatik = Automatik.speichern(spieler), -- Mitarbeiter, Lager, Fabrik
		Position = Aufenthalt.speichern(spieler), -- wo der Spieler zuletzt stand (dort geht es weiter)
	}

	-- Steine, die noch in der Werkbank liegen, kommen als Rohsteine zurück ins Inventar
	for _, art in GameConfig.Steinarten do
		local inWerkbank = spieler:GetAttribute("Werkbank_" .. art.Id) or 0
		if inWerkbank > 0 then
			stand.Rohsteine[art.Id] = (stand.Rohsteine[art.Id] or 0) + inWerkbank
		end
	end

	return stand
end

-- Ist der Spieler noch da, und fährt der Server nicht gerade herunter?
local function istDa(spieler)
	return spieler.Parent ~= nil and not weg[spieler] and not fertig[spieler]
end

----------------------------------------------------------------------
-- Zugriff auf den Roblox-Speicher
----------------------------------------------------------------------

-- UpdateAsync mit Wiederholungen (Pausen: 1, 2, 4, 8 Sekunden). Gibt zurück: ok, Fehlertext.
-- weiter() = false bricht die Wiederholungen ab (z. B. weil der Spieler schon weg ist).
local function aendern(schluesselText, funktion, weiter)
	local versuch = 0
	while true do
		versuch += 1
		local ok, fehler = pcall(function()
			speicher:UpdateAsync(schluesselText, funktion)
		end)
		if ok then
			return true, nil
		end
		if versuch >= Einstellungen.VersucheProZugriff then
			return false, fehler
		end
		task.wait(2 ^ (versuch - 1))
		if weiter and not weiter() then
			return false, fehler
		end
	end
end

-- Der Spieler braucht den Spielstand hier nicht mehr: für den nächsten Server freigeben
local function freigeben(spieler, sitzung)
	if not speicher or not sitzung then
		return
	end
	laufendeSpeicherungen += 1
	aendern(schluessel(spieler), function(alt)
		local sperre = type(alt) == "table" and alt.Sperre
		if type(sperre) ~= "table" or sperre.Sitzung ~= sitzung.Kennung then
			return nil -- gelöscht oder schon von einem anderen Server übernommen: nichts ändern
		end
		sperre.Frei = true
		return alt, { spieler.UserId }
	end)
	laufendeSpeicherungen -= 1
end

----------------------------------------------------------------------
-- Speichern
----------------------------------------------------------------------

-- letztes = true: Der Spieler geht. Danach ist der Spielstand für andere Server frei.
local function speichern(spieler, stand, letztes)
	local sitzung = sitzungen[spieler]
	if not speicher or not geladen[spieler] or not sitzung then
		return -- nicht komplett geladen = nichts speichern (sonst wäre der echte Spielstand weg)
	end
	if spieler:GetAttribute("TestNichtSpeichern") then
		if letztes then
			freigeben(spieler, sitzung)
		end
		return -- Test-Modus: "Diese Sitzung NICHT speichern" ist an (siehe TestBefehleKern.luau)
	end
	local repariert = Pruefen.zahlenReparieren(stand)
	if repariert > 0 then
		warn("[DataStore] " .. repariert .. " kaputte Zahlen im Spielstand von " .. spieler.Name .. " durch 0 ersetzt")
	end

	-- Jede Speicherung hat eine Nummer. Kommt eine ältere erst nach einer neueren an, zählt sie nicht.
	sitzung.Nr += 1
	local nr = sitzung.Nr
	stand.Sperre = { Sitzung = sitzung.Kennung, Nr = nr, Zeit = os.time(), Frei = if letztes then true else nil }

	local uebernommen = false
	laufendeSpeicherungen += 1
	local ok, fehler = aendern(schluessel(spieler), function(alt)
		uebernommen = false
		if spieler:GetAttribute("TestNichtSpeichern") then
			return nil -- inzwischen im Test-Modus ausgeschaltet oder gelöscht
		end
		local sperre = type(alt) == "table" and alt.Sperre
		if type(sperre) == "table" then
			if sperre.Sitzung ~= sitzung.Kennung then
				uebernommen = true
				return nil -- ein anderer Server hat übernommen: seinen Stand nicht überschreiben
			elseif type(sperre.Nr) == "number" and sperre.Nr >= nr then
				return nil -- es ist schon etwas Neueres gespeichert
			end
		end
		return stand, { spieler.UserId }
	end, function()
		return sitzung.Nr == nr -- es gibt schon eine neuere Speicherung: diese hier aufgeben
	end)
	laufendeSpeicherungen -= 1

	if uebernommen then
		warn("[DataStore] Nicht gespeichert: Der Spielstand von " .. spieler.Name .. " gehört inzwischen einem anderen Server")
	elseif ok then
		print("[DataStore] Gespeichert: " .. spieler.Name .. " (" .. stand.Gold .. " Gold, Mauer: " .. stand.Mauer.Abschnitte .. " Abschnitte)")
	elseif sitzung.Nr == nr then
		warn("[DataStore] Speichern fehlgeschlagen für " .. spieler.Name .. ": " .. tostring(fehler))
	end
end

-- Beim Verlassen und beim Herunterfahren: genau einmal speichern
local function abschliessen(spieler)
	if fertig[spieler] then
		return
	end
	fertig[spieler] = true
	KasinoKasse.abschliessen(spieler) -- offene Gewinne auszahlen, bevor das Gold gezählt wird
	local stand = spielstandSammeln(spieler) -- sofort einsammeln, solange noch alles da ist
	speichern(spieler, stand, true)
	geladen[spieler] = nil
end

----------------------------------------------------------------------
-- Laden
----------------------------------------------------------------------

local function zahlenEintragen(ordner, zahlen)
	if not ordner or type(zahlen) ~= "table" then
		return
	end
	for name, anzahl in zahlen do
		if type(anzahl) == "number" then
			local wert = ordner:FindFirstChild(name)
			if not wert then
				-- z. B. ein Fund, den es im Ordner noch nicht gibt
				wert = Instance.new("IntValue")
				wert.Name = name
				wert.Parent = ordner
			end
			-- dazuzählen statt ersetzen: falls der Spieler beim Laden schon etwas abgebaut hat
			wert.Value += anzahl
		end
	end
end

local function mauerAufbauen(spieler, daten)
	if type(daten) ~= "table" then
		return
	end
	-- Ziegel, die in den ersten Sekunden vor dem Laden schon gesetzt wurden, kommen obendrauf
	local schonGesetzt = MauerSlots.speichern(spieler)
	local ziegel = MauerSlots.laden(spieler, daten)
	if (schonGesetzt.Abschnitte or 0) == 0 and #schonGesetzt.Aktuell > 0 then
		for _, lauf in schonGesetzt.Aktuell do
			local art = GameConfig.steinart(lauf[1])
			for _ = 1, if art then lauf[2] else 0 do
				MauerSlots.setzen(spieler, art, false)
			end
		end
		ziegel = MauerSlots.gesamtZiegel(spieler)
	end
	if ziegel > 0 then
		print("[DataStore] Mauer geladen: " .. spieler.Name .. ", " .. MauerSlots.fertigeAbschnitte(spieler) .. " Abschnitte, " .. ziegel .. " Ziegel")
	end
end

-- Holt den Spielstand und sperrt ihn für diese Sitzung (siehe "Sitzungssperre" ganz oben). Gibt zurück: ok, Spielstand (oder Fehlertext).
-- Ist er noch auf einem anderen Server offen, wird gewartet, bis der fertig gespeichert hat.
local function holen(spieler, sitzung)
	local start = os.clock()
	local gemeldet = false
	local nachgeschaut = false
	while true do
		local trotzdem = os.clock() - start >= Einstellungen.SperreWartenSekunden
		local gesperrt, stand, ohneSperre = false, nil, false
		local ok, fehler = aendern(schluessel(spieler), function(alt)
			gesperrt, stand = false, nil
			local daten = if type(alt) == "table" then alt else {}
			local sperre = daten.Sperre
			ohneSperre = next(daten) ~= nil and type(sperre) ~= "table"
			if type(sperre) == "table" and sperre.Sitzung ~= sitzung.Kennung and not sperre.Frei and not trotzdem then
				gesperrt = true
				return nil
			end
			daten.Sperre = nil
			stand = if next(daten) ~= nil then table.clone(daten) else nil
			daten.Sperre = { Sitzung = sitzung.Kennung, Nr = 0, Zeit = os.time() }
			return daten, { spieler.UserId }
		end, function()
			return spieler.Parent ~= nil
		end)
		if not ok then
			return false, fehler
		end
		if not gesperrt and ohneSperre and not nachgeschaut then
			-- Spielstand von einer alten Spielversion (bis Version 10), die noch keine Sperre kennt.
			-- Vielleicht speichert dort gerade noch ein alter Server: kurz warten und noch einmal lesen.
			nachgeschaut = true
			task.wait(4)
			if not istDa(spieler) then
				return false, "Spieler ist schon weg"
			end
			continue
		end
		if not gesperrt then
			return true, stand
		end
		if not gemeldet then
			gemeldet = true
			meldung(spieler, "Dein letzter Server speichert noch. Dein Spielstand kommt gleich ...")
		end
		task.wait(3)
		if not spieler.Parent then
			return false, "Spieler ist schon weg"
		end
	end
end

-- Den geladenen Spielstand ins Spiel übertragen. Bricht hier etwas ab, wird später nichts gespeichert.
local function uebernehmen(spieler, stand, inventar, leaderstats)
	if type(stand) ~= "table" then
		print("[DataStore] Neuer Spieler: " .. spieler.Name)
		Ziele.laden(spieler, nil) -- neuer Spieler: Tutorial startet
		return
	end

	-- Gold
	local gold = leaderstats:FindFirstChild("Gold")
	if gold and type(stand.Gold) == "number" then
		gold.Value += stand.Gold
	end

	-- Inventar
	zahlenEintragen(inventar, stand.Rohsteine)
	zahlenEintragen(inventar:FindFirstChild("Ziegel"), stand.Ziegel)
	zahlenEintragen(inventar:FindFirstChild("Funde"), stand.Funde)

	-- Werkzeuge, Skilltree und Upgrades (rechnet danach Kraft, Tragkraft usw. neu aus).
	-- Alte Spielstände ohne diese Einträge fangen mit der Faust und leerem Skilltree an.
	Fortschritt.laden(spieler, stand.Werkzeuge, stand.Skilltree, stand.Upgrades)
	Fortschritt.rebirthsLaden(spieler, stand.Rebirths)
	Fortschritt.steinbruecheLaden(spieler, stand.Steinbrueche) -- alte Spielstände haben noch keine
	Fortschritt.prestigeLaden(spieler, stand.Prestige)

	-- Fahrzeuge (alte Spielstände ohne diesen Eintrag haben noch keine)
	FahrzeugBesitz.laden(spieler, stand.Fahrzeuge)

	-- Mauer
	mauerAufbauen(spieler, stand.Mauer)
	Meilensteine.laden(spieler, stand.Meilensteine)

	-- Tutorial, Aufträge und Erfolge (alte Spielstände ohne diesen Eintrag bekommen das Tutorial)
	Ziele.laden(spieler, stand.Ziele)
	-- Level aus den gesetzten Ziegeln (die stehen in der Statistik, die Ziele gerade geladen hat)
	Fortschritt.levelPruefen(spieler, true)

	-- Mitarbeiter, Lager und Fabrik (alte Spielstände haben das noch nicht)
	Automatik.laden(spieler, stand.Automatik)

	-- Dort weitermachen, wo der Spieler zuletzt stand (Rueckkehr.server.luau setzt ihn hin)
	Aufenthalt.laden(spieler, stand.Position)

	print("[DataStore] Geladen: " .. spieler.Name .. " (" .. (stand.Gold or 0) .. " Gold)")
	meldung(spieler, "Willkommen zurück! Dein Spielstand ist geladen.")
end

local function laden(spieler)
	-- Warten, bis die anderen Skripte Inventar und Gold angelegt haben
	local inventar = spieler:WaitForChild("Inventar", 15)
	local leaderstats = spieler:WaitForChild("leaderstats", 15)
	if not inventar or not leaderstats or not spieler.Parent then
		warn("[DataStore] Inventar oder Gold fehlt bei " .. spieler.Name .. ", Spielstand wird nicht geladen")
		return
	end

	if not speicher then
		Ziele.laden(spieler, nil) -- ohne Speicher fängt das Tutorial einfach von vorne an
		if RunService:IsStudio() and Einstellungen.InStudioSpeichern then
			meldung(spieler, "Speichern ist aus. Studio: Spieleinstellungen > Sicherheit > API-Zugriff einschalten.")
		end
		return
	end

	local sitzung = { Kennung = HttpService:GenerateGUID(false), Nr = 0 }
	local ok, stand = holen(spieler, sitzung)
	if not istDa(spieler) then
		freigeben(spieler, sitzung) -- schon wieder weg: nichts verändern, nur freigeben
		return
	end
	if not ok then
		warn("[DataStore] Laden fehlgeschlagen für " .. spieler.Name .. ": " .. tostring(stand))
		if RunService:IsStudio() then
			meldung(spieler, "Spielstand konnte nicht geladen werden. Ist der API-Zugriff in Studio an?")
		else
			meldung(spieler, "Spielstand konnte nicht geladen werden. Diesmal wird nicht gespeichert. Komm am besten gleich noch einmal neu rein.")
		end
		return -- geladen bleibt leer: dann wird auch nichts gespeichert
	end

	local klappt, fehler = pcall(uebernehmen, spieler, stand, inventar, leaderstats)
	if not istDa(spieler) then
		freigeben(spieler, sitzung)
		return
	end
	if not klappt then
		-- Der Spielstand ist nur halb im Spiel. Speichern würde den guten überschreiben.
		warn("[DataStore] Spielstand von " .. spieler.Name .. " ließ sich nicht ganz laden, es wird nichts gespeichert: " .. tostring(fehler))
		meldung(spieler, "Dein Spielstand ließ sich nicht ganz laden. Zur Sicherheit wird diesmal nicht gespeichert.")
		freigeben(spieler, sitzung)
		return
	end
	sitzungen[spieler] = sitzung
	geladen[spieler] = true -- erst jetzt: Ab hier darf gespeichert werden
end

----------------------------------------------------------------------
-- Verbinden
----------------------------------------------------------------------

local function spielerKommt(spieler)
	spieler:SetAttribute("SpielstandLaedt", true) -- siehe Pruefen.spielstandBereit
	task.spawn(function()
		local ok, fehler = pcall(laden, spieler)
		if not ok then
			warn("[DataStore] Laden abgebrochen für " .. spieler.Name .. ": " .. tostring(fehler))
		end
		spieler:SetAttribute("SpielstandLaedt", nil)
	end)
end

Players.PlayerAdded:Connect(spielerKommt)
for _, spieler in Players:GetPlayers() do
	spielerKommt(spieler)
end

Players.PlayerRemoving:Connect(function(spieler)
	weg[spieler] = true
	abschliessen(spieler)
	fertig[spieler] = nil
	sitzungen[spieler] = nil
end)

-- Server fährt herunter (oder der Test in Studio wird gestoppt): alle speichern und warten,
-- bis alle Speicherungen fertig sind. Roblox wartet dafür höchstens 30 Sekunden.
game:BindToClose(function()
	for _, spieler in Players:GetPlayers() do
		task.spawn(abschliessen, spieler)
	end
	local start = os.clock()
	task.wait() -- den Speicherungen einen Moment geben, um loszulaufen
	while laufendeSpeicherungen > 0 and os.clock() - start < 25 do
		task.wait(0.1)
	end
end)

-- Nach einem Rebirth sofort speichern, damit der Neuanfang nicht verloren geht
-- (defer: erst wenn alle anderen Skripte Werkstatt, Mitarbeiter und Kasino geleert haben
-- und das Startgold da ist)
Fortschritt.RebirthPassiert.Event:Connect(function(spieler)
	task.defer(function()
		if geladen[spieler] and not fertig[spieler] then
			speichern(spieler, spielstandSammeln(spieler))
		end
	end)
end)

-- Zwischendurch automatisch speichern, falls der Server einmal abstürzt
if speicher and Einstellungen.AutoSpeichernSekunden > 0 then
	task.spawn(function()
		while true do
			task.wait(Einstellungen.AutoSpeichernSekunden)
			for _, spieler in Players:GetPlayers() do
				if geladen[spieler] and not fertig[spieler] then
					task.spawn(speichern, spieler, spielstandSammeln(spieler))
				end
			end
		end
	end)
end

print("[DataStore] bereit (" .. speicherName .. ")")
