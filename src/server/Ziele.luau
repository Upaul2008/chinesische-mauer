-- Ziele: Tutorial, Aufträge und Erfolge (Server).
--
-- Was hier passiert:
--   - Tutorial: Neue Spieler werden Schritt für Schritt durch das Spiel geführt
--     (Grube -> Werkstatt -> Mauer -> Werkzeugladen). Der Client zeigt dazu einen
--     Hinweis oben und einen Leuchtstrahl zum Ziel (src/client/Ziele.client.luau).
--   - Aufträge: immer 3 gleichzeitig, z. B. "Setze 100 Ziegel". Ist einer geschafft,
--     holt man die Belohnung im Aufträge-Fenster ab, dann rückt der nächste nach.
--   - Erfolge: einmalige Meilensteine. Die Belohnung kommt sofort.
--   - Tägliche Belohnung: einmal pro Tag, mit Login-Serie (ZieleConfig.Taeglich).
-- Was es alles gibt, steht in src/shared/ZieleConfig.luau.
--
-- Gezählt wird mit Statistik.luau. Gespeichert wird über DataStore.server.luau
-- (Ziele.speichern / Ziele.laden, Eintrag "Ziele" im Spielstand).
--
-- Ein Spielstand ohne "Ziele" (neuer Spieler oder alter Spielstand) bekommt das Tutorial.
-- Im Tutorial-Hinweis gibt es "Überspringen", und im Aufträge-Fenster "Tutorial neu starten".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Pruefen = require(ReplicatedStorage.Shared.Pruefen)
local ZieleConfig = require(ReplicatedStorage.Shared.ZieleConfig)
local Statistik = require(script.Parent.Statistik)
local Fortschritt = require(script.Parent.Fortschritt)

local Ziele = {}

----------------------------------------------------------------------
-- Remotes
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

local datenEvent = neuesRemoteEvent(ZieleConfig.RemoteDaten)
local aktionEvent = neuesRemoteEvent(ZieleConfig.RemoteAktion)
local erfolgEvent = neuesRemoteEvent(ZieleConfig.RemoteErfolg)
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung)

local function meldung(spieler, text)
	meldungEvent:FireClient(spieler, text)
end

----------------------------------------------------------------------
-- Zustand pro Spieler
----------------------------------------------------------------------

-- [spieler] = {
--   Tutorial = { Schritt = 1, Start = 0, SchrittZeit = os.clock() } oder nil (= fertig),
--   Auftraege = { Naechster = 4, Aktiv = { { Nr = 1, Start = 0 }, ... } },
--   Erfolge = { [ErfolgId] = true },
-- }
local zustand = {}
local geaendert = {} -- [spieler] = true: beim nächsten Durchlauf prüfen und neu senden

local function neuerZustand()
	return {
		Tutorial = { Schritt = 1, Start = 0, SchrittZeit = os.clock() },
		Auftraege = { Naechster = 1, Aktiv = {} },
		Erfolge = {},
		Taeglich = { LetzterTag = 0, Serie = 0 }, -- Tag der letzten Abholung (Tage seit 1970, UTC)
	}
end

----------------------------------------------------------------------
-- Belohnungen
----------------------------------------------------------------------

local function belohnen(spieler, belohnung)
	if not belohnung then
		return
	end
	if belohnung.Gold then
		local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
		if gold then
			gold.Value += belohnung.Gold
		end
	end
	if belohnung.Skillpunkte or belohnung.Dynamit then
		local d = Fortschritt.holen(spieler)
		d.Skilltree.Punkte += belohnung.Skillpunkte or 0
		d.Werkzeuge.Dynamit += belohnung.Dynamit or 0
		Fortschritt.aktualisieren(spieler)
	end
end

----------------------------------------------------------------------
-- Tutorial
----------------------------------------------------------------------

local function wurzel(spieler)
	local figur = spieler.Character
	return figur and figur:FindFirstChild("HumanoidRootPart")
end

-- Wo liegt ein Ziel? (Server braucht das nur für Schritte mit Ort = true)
local function zielPosition(ziel, spieler)
	if ziel == "Grube" then
		-- der Alte Steinbruch auf der eigenen Parzelle
		return GameConfig.bruchMitte(GameConfig.Steinbrueche[1], GameConfig.parzelleVon(spieler))
	elseif ziel == "Werkstatt" then
		return GameConfig.Zonen.Verarbeitung.Position
	end
	return nil
end

local function tutorialSchrittStarten(spieler, nummer)
	local z = zustand[spieler]
	local schritt = ZieleConfig.Tutorial[nummer]
	if not schritt then
		z.Tutorial = nil -- fertig
		return
	end
	z.Tutorial = {
		Schritt = nummer,
		Start = if schritt.Stat then Statistik.wert(spieler, schritt.Stat) else 0,
		SchrittZeit = os.clock(),
	}
end

-- Ist der aktuelle Schritt geschafft? Dann zum nächsten.
local function tutorialPruefen(spieler)
	local z = zustand[spieler]
	local t = z and z.Tutorial
	if not t then
		return false
	end
	local schritt = ZieleConfig.Tutorial[t.Schritt]
	if not schritt then
		z.Tutorial = nil
		return true
	end

	local geschafft = false
	if schritt.Ort then
		local w = wurzel(spieler)
		local ort = zielPosition(schritt.Ziel, spieler)
		if w and ort then
			local abstand = (Vector3.new(w.Position.X, 0, w.Position.Z) - Vector3.new(ort.X, 0, ort.Z)).Magnitude
			geschafft = abstand <= (schritt.Radius or 25)
		end
	elseif schritt.Stat then
		geschafft = Statistik.wert(spieler, schritt.Stat) - t.Start >= schritt.Menge
	elseif schritt.Dauer then
		geschafft = os.clock() - t.SchrittZeit >= schritt.Dauer
	end

	if geschafft then
		belohnen(spieler, schritt.Belohnung)
		if schritt.Belohnung then
			meldung(spieler, "Tutorial: " .. ZieleConfig.belohnungText(schritt.Belohnung))
		end
		tutorialSchrittStarten(spieler, t.Schritt + 1)
		return true
	end
	return false
end

----------------------------------------------------------------------
-- Aufträge
----------------------------------------------------------------------

-- Freie Plätze mit neuen Aufträgen füllen
local function auftraegeAuffuellen(spieler)
	local a = zustand[spieler].Auftraege
	while #a.Aktiv < ZieleConfig.Gleichzeitig do
		local nr = a.Naechster
		local auftrag = ZieleConfig.auftrag(nr)
		table.insert(a.Aktiv, { Nr = nr, Start = Statistik.wert(spieler, auftrag.Stat) })
		a.Naechster = nr + 1
	end
end

local function auftragFortschritt(spieler, eintrag)
	local auftrag = ZieleConfig.auftrag(eintrag.Nr)
	local stand = math.max(0, Statistik.wert(spieler, auftrag.Stat) - eintrag.Start)
	return math.min(stand, auftrag.Menge), auftrag
end

local function abholen(spieler, nr)
	local z = zustand[spieler]
	if not z then
		return
	end
	for i, eintrag in z.Auftraege.Aktiv do
		if eintrag.Nr == nr then
			local stand, auftrag = auftragFortschritt(spieler, eintrag)
			if stand < auftrag.Menge then
				meldung(spieler, "Dieser Auftrag ist noch nicht fertig.")
				return
			end
			table.remove(z.Auftraege.Aktiv, i)
			belohnen(spieler, auftrag.Belohnung)
			meldung(spieler, "Auftrag erledigt! " .. ZieleConfig.belohnungText(auftrag.Belohnung))
			auftraegeAuffuellen(spieler)
			geaendert[spieler] = true
			return
		end
	end
end

----------------------------------------------------------------------
-- Tägliche Belohnung
----------------------------------------------------------------------

local function heute()
	return math.floor(os.time() / 86400)
end

-- Gibt zurück: kann man heute abholen?, Serie nach dem Abholen, Tag im 7-Tage-Kreis (1-7)
local function taeglichStand(spieler)
	local t = zustand[spieler].Taeglich
	local tag = heute()
	if t.LetzterTag == tag then
		return false, t.Serie, (t.Serie - 1) % #ZieleConfig.Taeglich + 1
	end
	local serie = if t.LetzterTag == tag - 1 then t.Serie + 1 else 1
	return true, serie, (serie - 1) % #ZieleConfig.Taeglich + 1
end

-- Belohnung für diesen Tag im Kreis, mit mehr Gold nach Rebirths
local function taeglichBelohnung(spieler, tagImKreis)
	local basis = ZieleConfig.Taeglich[tagImKreis]
	local faktor = 1 + ZieleConfig.TaeglichRebirthBonus * (spieler:GetAttribute("Rebirths") or 0)
	local belohnung = {}
	for name, wert in basis do
		belohnung[name] = if name == "Gold" then math.floor(wert * faktor + 0.5) else wert
	end
	return belohnung
end

local function taeglichAbholen(spieler)
	local verfuegbar, serie, tagImKreis = taeglichStand(spieler)
	if not verfuegbar then
		meldung(spieler, "Heute schon abgeholt. Morgen gibt es mehr!")
		return
	end
	local belohnung = taeglichBelohnung(spieler, tagImKreis)
	zustand[spieler].Taeglich = { LetzterTag = heute(), Serie = serie }
	belohnen(spieler, belohnung)
	Statistik.zaehlen(spieler, "Tage", 1)
	meldung(spieler, "Tag " .. serie .. " in Folge! " .. ZieleConfig.belohnungText(belohnung))
	geaendert[spieler] = true
end

----------------------------------------------------------------------
-- Erfolge
----------------------------------------------------------------------

local function erfolgePruefen(spieler)
	local z = zustand[spieler]
	local neu = false
	for _, erfolg in ZieleConfig.Erfolge do
		if not z.Erfolge[erfolg.Id] and Statistik.wert(spieler, erfolg.Stat) >= erfolg.Menge then
			z.Erfolge[erfolg.Id] = true
			belohnen(spieler, erfolg.Belohnung)
			erfolgEvent:FireClient(spieler, erfolg.Name, erfolg.Text, ZieleConfig.belohnungText(erfolg.Belohnung))
			neu = true
		end
	end
	return neu
end

----------------------------------------------------------------------
-- An den Client schicken
----------------------------------------------------------------------

local function senden(spieler)
	local z = zustand[spieler]
	if not z or not spieler.Parent then
		return
	end

	local tutorial = nil
	if z.Tutorial then
		local schritt = ZieleConfig.Tutorial[z.Tutorial.Schritt]
		if schritt then
			tutorial = {
				Nr = z.Tutorial.Schritt,
				Anzahl = #ZieleConfig.Tutorial,
				Id = schritt.Id,
				Titel = schritt.Titel,
				Text = schritt.Text,
				Ziel = schritt.Ziel,
				Menge = schritt.Menge,
				Stand = if schritt.Stat then math.min(schritt.Menge, Statistik.wert(spieler, schritt.Stat) - z.Tutorial.Start) else nil,
			}
		end
	end

	local auftraege = {}
	for _, eintrag in z.Auftraege.Aktiv do
		local stand, auftrag = auftragFortschritt(spieler, eintrag)
		table.insert(auftraege, {
			Nr = eintrag.Nr,
			Text = auftrag.Text,
			Stand = stand,
			Menge = auftrag.Menge,
			Belohnung = ZieleConfig.belohnungText(auftrag.Belohnung),
			Fertig = stand >= auftrag.Menge,
		})
	end

	local erfolge = {}
	for _, erfolg in ZieleConfig.Erfolge do
		table.insert(erfolge, {
			Id = erfolg.Id,
			Reihe = erfolg.Reihe,
			Name = erfolg.Name,
			Text = erfolg.Text,
			Stand = math.min(erfolg.Menge, Statistik.wert(spieler, erfolg.Stat)),
			Menge = erfolg.Menge,
			Belohnung = ZieleConfig.belohnungText(erfolg.Belohnung),
			Geschafft = z.Erfolge[erfolg.Id] == true,
		})
	end

	local verfuegbar, serie, tagImKreis = taeglichStand(spieler)
	local taeglich = { Verfuegbar = verfuegbar, Serie = serie, Tag = tagImKreis, Belohnungen = {} }
	for i in ZieleConfig.Taeglich do
		taeglich.Belohnungen[i] = ZieleConfig.belohnungText(taeglichBelohnung(spieler, i))
	end

	datenEvent:FireClient(spieler, {
		Taeglich = taeglich,
		Tutorial = tutorial,
		Auftraege = auftraege,
		Erfolge = erfolge,
		Erledigt = z.Auftraege.Naechster - 1 - #z.Auftraege.Aktiv,
	})
end

local function allesPruefen(spieler)
	if not zustand[spieler] then
		return
	end
	-- Mehrere Tutorial-Schritte können auf einmal geschafft sein
	for _ = 1, #ZieleConfig.Tutorial do
		if not tutorialPruefen(spieler) then
			break
		end
	end
	erfolgePruefen(spieler)
	senden(spieler)
end

----------------------------------------------------------------------
-- Speichern und Laden (ruft DataStore.server.luau auf)
----------------------------------------------------------------------

function Ziele.speichern(spieler)
	local z = zustand[spieler]
	local erfolge = {}
	local tutorial = nil
	local auftraege = nil
	if z then
		for id in z.Erfolge do
			table.insert(erfolge, id)
		end
		if z.Tutorial then
			tutorial = { Schritt = z.Tutorial.Schritt, Start = z.Tutorial.Start }
		end
		auftraege = { Naechster = z.Auftraege.Naechster, Aktiv = {} }
		for _, eintrag in z.Auftraege.Aktiv do
			table.insert(auftraege.Aktiv, { Nr = eintrag.Nr, Start = eintrag.Start })
		end
	end
	return {
		Statistik = Statistik.speichern(spieler),
		TutorialFertig = z ~= nil and z.Tutorial == nil,
		Tutorial = tutorial,
		Auftraege = auftraege,
		Erfolge = erfolge,
		Taeglich = if z then { LetzterTag = z.Taeglich.LetzterTag, Serie = z.Taeglich.Serie } else nil,
	}
end

-- daten = Eintrag "Ziele" aus dem Spielstand, oder nil (neuer Spieler / alter Spielstand)
function Ziele.laden(spieler, daten)
	if not spieler.Parent then
		return
	end
	local z = neuerZustand()
	if type(daten) == "table" then
		Statistik.laden(spieler, daten.Statistik)
		if daten.TutorialFertig then
			z.Tutorial = nil
		elseif type(daten.Tutorial) == "table" and type(daten.Tutorial.Schritt) == "number" then
			-- Ort- und Zeit-Schritte fangen neu an, gezählte Schritte zählen weiter
			z.Tutorial = { Schritt = daten.Tutorial.Schritt, Start = tonumber(daten.Tutorial.Start) or 0, SchrittZeit = os.clock() }
		end
		local a = daten.Auftraege
		if type(a) == "table" and type(a.Naechster) == "number" and type(a.Aktiv) == "table" then
			z.Auftraege.Naechster = a.Naechster
			for _, eintrag in a.Aktiv do
				if type(eintrag) == "table" and type(eintrag.Nr) == "number" then
					table.insert(z.Auftraege.Aktiv, { Nr = eintrag.Nr, Start = tonumber(eintrag.Start) or 0 })
				end
			end
		end
		if type(daten.Erfolge) == "table" then
			for _, id in daten.Erfolge do
				z.Erfolge[id] = true
			end
		end
		local t = daten.Taeglich
		if type(t) == "table" and type(t.LetzterTag) == "number" and type(t.Serie) == "number" then
			z.Taeglich = { LetzterTag = t.LetzterTag, Serie = t.Serie }
		end
	end
	zustand[spieler] = z
	auftraegeAuffuellen(spieler)
	geaendert[spieler] = true
end

----------------------------------------------------------------------
-- Verbinden
----------------------------------------------------------------------

-- Lädt DataStore nichts (z. B. Speichern in Studio aus oder Laden fehlgeschlagen),
-- fangen die Ziele leer an. Solange der Spielstand noch lädt, wird gewartet: Sonst könnte man
-- die tägliche Belohnung abholen und nach dem Laden gleich noch einmal.
local function spielerKommt(spieler)
	task.delay(12, function()
		while spieler.Parent and not Pruefen.spielstandBereit(spieler) do
			task.wait(1)
		end
		if spieler.Parent and not zustand[spieler] then
			Ziele.laden(spieler, nil)
		end
	end)
end

function Ziele.starten()
	Players.PlayerAdded:Connect(spielerKommt)
	for _, spieler in Players:GetPlayers() do
		spielerKommt(spieler)
	end

	Players.PlayerRemoving:Connect(function(spieler)
		-- Erst nach dem Speichern vergessen (DataStore liest beim Verlassen noch einmal)
		task.delay(10, function()
			zustand[spieler] = nil
			geaendert[spieler] = nil
		end)
	end)

	Statistik.Geaendert.Event:Connect(function(spieler)
		geaendert[spieler] = true
	end)

	Fortschritt.RebirthPassiert.Event:Connect(function(spieler)
		Statistik.zaehlen(spieler, "Rebirths", 1)
	end)

	aktionEvent.OnServerEvent:Connect(function(spieler, aktion, wert)
		local z = zustand[spieler]
		if not z then
			return
		end
		if aktion == "Abholen" and type(wert) == "number" then
			abholen(spieler, wert)
		elseif aktion == "Taeglich" then
			taeglichAbholen(spieler)
		elseif aktion == "TutorialUeberspringen" then
			z.Tutorial = nil
			meldung(spieler, "Tutorial übersprungen. Im Aufträge-Fenster (J) kannst du es neu starten.")
			geaendert[spieler] = true
		elseif aktion == "TutorialNeu" then
			tutorialSchrittStarten(spieler, 1)
			geaendert[spieler] = true
		elseif aktion == "Daten" then
			geaendert[spieler] = true
		end
	end)

	-- Regelmäßig prüfen: Tutorial-Orte, Zeit-Schritte und alles, was sich geändert hat
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, spieler in Players:GetPlayers() do
				local z = zustand[spieler]
				if z then
					local tutorialSchritt = z.Tutorial and ZieleConfig.Tutorial[z.Tutorial.Schritt]
					local brauchtZeitPruefung = tutorialSchritt and (tutorialSchritt.Ort or tutorialSchritt.Dauer)
					if geaendert[spieler] then
						geaendert[spieler] = nil
						allesPruefen(spieler)
					elseif brauchtZeitPruefung and tutorialPruefen(spieler) then
						allesPruefen(spieler)
					end
				end
			end
		end
	end)

	-- Spielzeit zählen
	task.spawn(function()
		while true do
			task.wait(60)
			for _, spieler in Players:GetPlayers() do
				if zustand[spieler] then
					Statistik.zaehlen(spieler, "Minuten", 1)
				end
			end
		end
	end)
end

return Ziele
