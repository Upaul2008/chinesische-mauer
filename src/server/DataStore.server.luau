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
-- Sicherheit: Jeder Zugriff auf den Roblox-Speicher steht in pcall. Klappt etwas nicht,
-- läuft das Spiel trotzdem weiter. Konnte der Spielstand NICHT geladen werden, wird für
-- diesen Spieler auch nichts gespeichert. Sonst würde ein leerer Spielstand den echten überschreiben.
--
-- Jeder Spieler hat seine eigene Mauer auf seiner Parzelle (MauerSlots.luau, Parzellen.luau).
-- Sie wird beim Betreten aus dem Spielstand aufgebaut und beim Verlassen gespeichert.
--
-- In Roblox Studio funktioniert das nur, wenn das Spiel veröffentlicht ist und unter
-- Spieleinstellungen -> Sicherheit "Studio-Zugriff auf API-Dienste" eingeschaltet ist.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Fortschritt = require(script.Parent.Fortschritt)
local FahrzeugBesitz = require(script.Parent.FahrzeugBesitz)
local MauerSlots = require(script.Parent.MauerSlots)
local Ziele = require(script.Parent.Ziele)
local Meilensteine = require(script.Parent.Meilensteine)
local Automatik = require(script.Parent.Automatik)
local Aufenthalt = require(script.Parent.Aufenthalt)
local Einstellungen = GameConfig.DataStore

----------------------------------------------------------------------
-- Den Speicher öffnen
----------------------------------------------------------------------

-- Version im Namen: Mit Version = 2 in GameConfig fangen alle neu an.
local speicherName = Einstellungen.Name .. "_v" .. Einstellungen.Version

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

local geladen = {} -- [spieler] = true, wenn der Spielstand geladen wurde (oder es noch keinen gab)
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
		Gold = if gold then gold.Value else 0,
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

----------------------------------------------------------------------
-- Speichern
----------------------------------------------------------------------

local function speichern(spieler, stand)
	if not speicher or not geladen[spieler] then
		return -- nichts geladen = nichts speichern (sonst wäre der echte Spielstand weg)
	end
	if spieler:GetAttribute("TestNichtSpeichern") then
		return -- Test-Modus: "Diese Sitzung NICHT speichern" ist an (siehe TestBefehleKern.luau)
	end
	laufendeSpeicherungen += 1
	local ok, fehler = pcall(function()
		speicher:SetAsync(schluessel(spieler), stand, { spieler.UserId })
	end)
	laufendeSpeicherungen -= 1
	if ok then
		print("[DataStore] Gespeichert: " .. spieler.Name .. " (" .. stand.Gold .. " Gold, Mauer: " .. stand.Mauer.Abschnitte .. " Abschnitte)")
	else
		warn("[DataStore] Speichern fehlgeschlagen für " .. spieler.Name .. ": " .. tostring(fehler))
	end
end

-- Beim Verlassen und beim Herunterfahren: genau einmal speichern
local function abschliessen(spieler)
	if fertig[spieler] then
		return
	end
	fertig[spieler] = true
	local stand = spielstandSammeln(spieler) -- sofort einsammeln, solange noch alles da ist
	speichern(spieler, stand)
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

	local ok, stand = pcall(function()
		return speicher:GetAsync(schluessel(spieler))
	end)
	if not spieler.Parent then
		return
	end
	if not ok then
		warn("[DataStore] Laden fehlgeschlagen für " .. spieler.Name .. ": " .. tostring(stand))
		if RunService:IsStudio() then
			meldung(spieler, "Spielstand konnte nicht geladen werden. Ist der API-Zugriff in Studio an?")
		else
			meldung(spieler, "Spielstand konnte nicht geladen werden. Diesmal wird nicht gespeichert.")
		end
		return -- geladen bleibt leer: dann wird auch nichts gespeichert
	end

	geladen[spieler] = true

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

----------------------------------------------------------------------
-- Verbinden
----------------------------------------------------------------------

local function spielerKommt(spieler)
	task.spawn(laden, spieler)
end

Players.PlayerAdded:Connect(spielerKommt)
for _, spieler in Players:GetPlayers() do
	spielerKommt(spieler)
end

Players.PlayerRemoving:Connect(function(spieler)
	abschliessen(spieler)
	fertig[spieler] = nil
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
Fortschritt.RebirthPassiert.Event:Connect(function(spieler)
	if geladen[spieler] and not fertig[spieler] then
		task.spawn(speichern, spieler, spielstandSammeln(spieler))
	end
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
