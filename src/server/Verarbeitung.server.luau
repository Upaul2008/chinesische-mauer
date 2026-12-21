-- Verarbeitung: In der Werkstatt werden Rohsteine zu Ziegeln (1 Stein = 1 Ziegel,
-- edle Steine aus den neuen Steinbrüchen geben mehr, siehe GameConfig.Steinarten ZiegelProStein).
--
-- Die Werkstatt (gebaut von Werkstatt.luau) hat vier Stationen in den Ecken. An jeder
-- erscheint "Benutzen" (E). Der Server schickt dann "WerkbankOeffnen" mit der Station,
-- und das Fenster dieser Station geht auf (siehe src/client/Verarbeitung.client.luau).
--
-- Ablauf (die Einstellungen stehen in GameConfig.Verarbeitung):
--   1. Schmelzofen: "Einlegen" legt Rohsteine als eine Ladung hinein, aber höchstens so viele,
--      wie in den Ofen passen (Attribut OfenPlatz, wertvollste zuerst). Dann tippt der
--      Spieler schnell (Blasebalg). Ist der Balken voll, meldet der Client "Schmelzen".
--   2. Formpresse: Der Spieler hält gedrückt. Ist der Balken voll, meldet der Client "Formen".
--   3. Kühlbecken: Der Server wartet von selbst. Der Spieler darf weggehen.
--      Danach "Abholen" am Kühlbecken gibt normale Ziegel.
--   4. Veredelungstisch: Wer Polieren oder Verzaubern im Skilltree gelernt hat, kann die
--      Ziegel hier veredeln (dauert länger, bringt mehr Gold).
-- An jeder Station kann man außerdem ihr Upgrade kaufen ("Upgrade", Id), z. B. einen
-- größeren Blasebalg. Die Upgrades stehen in GameConfig.Upgrades (die mit "Station").
--
-- Schummeln: Der Server merkt sich, wann ein Schritt angefangen hat. Meldet der Client
-- "fertig" zu früh (schneller, als der Schritt mindestens dauert), zählt das nicht.
--
-- Diese Attribute am Spieler liest das Fenster:
--   WerkbankPhase      = "Schmelzen", "Formen", "Abkuehlen", "Fertig", "Poliert", "Verzaubert" (nil = leer)
--   WerkbankAnzahl     = so viele Steine sind in der Ladung
--   WerkbankArt        = wertvollste Steinart in der Ladung (für die Farbe)
--   WerkbankPhaseStart = Server-Zeit, wann der Schritt angefangen hat
--   WerkbankPhaseDauer = so viele Sekunden dauert der Schritt (mit Upgrades)
--   Kann_Poliert, Kann_Verzaubert = true, wenn die Veredelung freigeschaltet ist
--   Werkbank_<Steinart> = so viele Steine dieser Art liegen in der Werkbank.
--                       Verlässt der Spieler das Spiel, legt DataStore.server.luau sie
--                       als Rohsteine zurück ins gespeicherte Inventar (nichts geht verloren).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Pruefen = require(ReplicatedStorage.Shared.Pruefen)
local Fortschritt = require(script.Parent.Fortschritt)
local Statistik = require(script.Parent.Statistik)
local Verarbeitung = GameConfig.Verarbeitung

----------------------------------------------------------------------
-- RemoteEvents anlegen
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

local werkbankOeffnenEvent = neuesRemoteEvent(GameConfig.Remotes.WerkbankOeffnen)
local werkbankAktionEvent = neuesRemoteEvent(GameConfig.Remotes.WerkbankAktion)
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung) -- kurze Hinweise oben rechts

local function meldung(spieler, text)
	meldungEvent:FireClient(spieler, text)
end

----------------------------------------------------------------------
-- Die Werkbank finden und vorbereiten
----------------------------------------------------------------------

-- Die Werkbank wird von MapSetup gebaut und bekommt den Tag "Werkbank".
-- Das Teil, an dem "Verarbeiten" erscheint: die Tischplatte (PrimaryPart) oder das Teil selbst.
local function hauptteil(werkbank)
	if werkbank:IsA("Model") then
		return werkbank.PrimaryPart or werkbank:FindFirstChildWhichIsA("BasePart")
	end
	return werkbank
end

-- Steht der Spieler an dieser Station? (stationId = nil: an irgendeiner)
local function anStation(spieler, stationId)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return false
	end
	for _, werkbank in CollectionService:GetTagged(GameConfig.Tags.Werkbank) do
		local teil = hauptteil(werkbank)
		if teil and (stationId == nil or werkbank:GetAttribute("Station") == stationId) then
			if (teil.Position - wurzel.Position).Magnitude <= Verarbeitung.Reichweite + 5 then
				return true
			end
		end
	end
	return false
end

-- Hat der Spieler Polieren / Verzaubern im Skilltree gelernt? Steht danach als Attribut am Spieler.
local function freischaltenPruefen(spieler)
	if not spieler.Parent then
		return -- schon weg
	end
	for _, veredelung in Verarbeitung.Veredelungen do
		spieler:SetAttribute("Kann_" .. veredelung.Id, Fortschritt.hatGelernt(spieler, veredelung.Faehigkeit) or nil)
	end
end

local function werkbankVorbereiten(werkbank)
	local teil = hauptteil(werkbank)
	if not teil or teil:FindFirstChild("VerarbeitenPrompt") then
		return
	end
	local station = GameConfig.station(werkbank:GetAttribute("Station") or "")

	-- "Benutzen" erscheint, wenn man nah genug dran ist
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "VerarbeitenPrompt"
	prompt.ActionText = "Benutzen"
	prompt.ObjectText = if station then station.Name else "Werkbank"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Verarbeitung.Reichweite
	prompt.RequiresLineOfSight = false
	prompt.Parent = teil

	prompt.Triggered:Connect(function(spieler)
		freischaltenPruefen(spieler) -- vielleicht hat er gerade im Skilltree etwas gelernt
		werkbankOeffnenEvent:FireClient(spieler, if station then station.Id else "Ofen")
	end)
end

for _, werkbank in CollectionService:GetTagged(GameConfig.Tags.Werkbank) do
	werkbankVorbereiten(werkbank)
end
CollectionService:GetInstanceAddedSignal(GameConfig.Tags.Werkbank):Connect(werkbankVorbereiten)

----------------------------------------------------------------------
-- Die Ladung in der Werkbank
----------------------------------------------------------------------

-- [spieler] = { Steine = { Granit = 3, ... }, Anzahl = 5, Phase = "Schmelzen", Start = ..., Dauer = ..., Nummer = ... }
local ladungen = {}
local naechsteNummer = 0

-- Wie schnell ist dieser Schritt beim Spieler? (1 = normal, 0.5 = doppelt so schnell)
-- Zwei Dinge wirken: das allgemeine Tempo der Werkbank (ZeitProStein, Upgrades-Laden und
-- "Geübte Hände") und das Upgrade an der Station (z. B. TempoFormen von der stärkeren Presse).
local TEMPO_ATTRIBUT = {
	Schmelzen = "TempoSchmelzen",
	Formen = "TempoFormen",
	Abkuehlen = "TempoAbkuehlen",
	Poliert = "TempoVeredeln",
	Verzaubert = "TempoVeredeln",
}
local function tempo(spieler, phase)
	local zeit = spieler:GetAttribute("ZeitProStein") or Verarbeitung.ZeitProStein
	local station = TEMPO_ATTRIBUT[phase] and spieler:GetAttribute(TEMPO_ATTRIBUT[phase]) or 1
	return zeit / Verarbeitung.ZeitProStein * station
end

-- Die wertvollste Steinart in der Ladung (für die Farbe auf der Werkbank)
local function besteArt(steine)
	local beste = nil
	for _, art in GameConfig.Steinarten do
		if (steine[art.Id] or 0) > 0 and (not beste or art.Wert > beste.Wert) then
			beste = art
		end
	end
	return beste
end

-- Schreibt alles, was das Fenster wissen muss, als Attribute an den Spieler
local function attributeSetzen(spieler)
	local ladung = ladungen[spieler]
	for _, art in GameConfig.Steinarten do
		local anzahl = ladung and ladung.Steine[art.Id] or 0
		spieler:SetAttribute("Werkbank_" .. art.Id, if anzahl > 0 then anzahl else nil)
	end
	local art = ladung and besteArt(ladung.Steine)
	spieler:SetAttribute("WerkbankPhase", ladung and ladung.Phase)
	spieler:SetAttribute("WerkbankAnzahl", ladung and ladung.Anzahl)
	-- So viele Ziegel kommen am Ende raus (edle Steine geben mehrere pro Stein)
	local ziegel = 0
	for artId, anzahl in if ladung then ladung.Steine else {} do
		ziegel += anzahl * GameConfig.ziegelProStein(artId)
	end
	spieler:SetAttribute("WerkbankZiegel", ladung and ziegel)
	spieler:SetAttribute("WerkbankArt", art and art.Id)
	spieler:SetAttribute("WerkbankPhaseStart", ladung and ladung.Start)
	spieler:SetAttribute("WerkbankPhaseDauer", ladung and ladung.Dauer)
end

-- Nächsten Schritt beginnen. schritt = Einstellungen aus GameConfig (für die Dauer) oder nil
local function phaseStarten(spieler, phase, schritt)
	local ladung = ladungen[spieler]
	ladung.Phase = phase
	ladung.Start = workspace:GetServerTimeNow()
	ladung.Dauer = if schritt then GameConfig.schrittDauer(schritt, ladung.Anzahl) * tempo(spieler, phase) else 0
	attributeSetzen(spieler)
end

-- Ist der aktuelle Schritt lange genug gelaufen? (etwas Spielraum für die Verzögerung im Netz)
local function schrittLangGenug(ladung)
	return workspace:GetServerTimeNow() - ladung.Start >= ladung.Dauer - 0.5
end

-- Ziegel ins Inventar legen. veredelungId = nil (normale Ziegel), "Poliert" oder "Verzaubert"
local function ziegelAusgeben(spieler, veredelungId)
	local ladung = ladungen[spieler]
	local ziegelOrdner = spieler:FindFirstChild("Inventar") and spieler.Inventar:FindFirstChild("Ziegel")
	if not ladung or not ziegelOrdner then
		return
	end
	local ziegelGesamt = 0
	for artId, anzahl in ladung.Steine do
		local name = GameConfig.ziegelName(artId, veredelungId)
		local wert = ziegelOrdner:FindFirstChild(name)
		if not wert then
			wert = Instance.new("IntValue")
			wert.Name = name
			wert.Parent = ziegelOrdner
		end
		-- Edle Steine aus den neuen Steinbrüchen ergeben mehrere Ziegel pro Stein
		local ziegel = anzahl * GameConfig.ziegelProStein(artId)
		wert.Value += ziegel
		ziegelGesamt += ziegel
	end

	Statistik.zaehlen(spieler, "Ziegel", ladung.Anzahl)
	if veredelungId then
		Statistik.zaehlen(spieler, veredelungId, ladung.Anzahl) -- "Poliert" oder "Verzaubert"
	end

	local veredelung = veredelungId and GameConfig.veredelung(veredelungId)
	local wie = if veredelung then string.lower(veredelung.Id) .. "e " else ""
	meldung(spieler, ziegelGesamt .. " " .. wie .. "Ziegel ins Inventar gelegt!")

	ladungen[spieler] = nil
	attributeSetzen(spieler)
end

-- Abkühlen oder Veredeln: Der Server wartet und macht dann von selbst weiter
local function abwarten(spieler, danach)
	local ladung = ladungen[spieler]
	local nummer = ladung.Nummer
	task.delay(ladung.Dauer, function()
		local jetzt = ladungen[spieler]
		-- Nur weitermachen, wenn es noch dieselbe Ladung ist (nicht nach Rebirth oder Verlassen)
		if spieler.Parent and jetzt and jetzt.Nummer == nummer then
			danach()
		end
	end)
end

local function abkuehlenStarten(spieler)
	phaseStarten(spieler, "Abkuehlen", Verarbeitung.Abkuehlen)
	abwarten(spieler, function()
		freischaltenPruefen(spieler)
		local kannVeredeln = false
		for _, veredelung in Verarbeitung.Veredelungen do
			if spieler:GetAttribute("Kann_" .. veredelung.Id) then
				kannVeredeln = true
			end
		end
		if kannVeredeln then
			phaseStarten(spieler, "Fertig", nil)
			meldung(spieler, "Die Ziegel sind abgekühlt! Hol sie am Kühlbecken ab oder veredle sie am Veredelungstisch.")
		else
			-- Noch nichts zum Veredeln freigeschaltet: Die Ziegel kommen direkt ins Inventar
			ziegelAusgeben(spieler, nil)
		end
	end)
end

----------------------------------------------------------------------
-- Was der Spieler im Fenster drückt
----------------------------------------------------------------------

local function einlegen(spieler)
	if ladungen[spieler] then
		meldung(spieler, "In der Werkbank liegt schon eine Ladung.")
		return
	end
	local inventar = spieler:FindFirstChild("Inventar")
	if not inventar then
		return
	end

	-- Nur so viele, wie in den Ofen passen. Die wertvollsten Steine zuerst.
	local platz = spieler:GetAttribute("OfenPlatz") or Verarbeitung.OfenPlatz
	local steine, anzahl, uebrig = {}, 0, 0
	for i = #GameConfig.Steinarten, 1, -1 do
		local art = GameConfig.Steinarten[i]
		local wert = inventar:FindFirstChild(art.Id)
		if wert and wert:IsA("IntValue") and wert.Value > 0 then
			local nehmen = math.min(wert.Value, platz - anzahl)
			if nehmen > 0 then
				steine[art.Id] = nehmen
				anzahl += nehmen
				wert.Value -= nehmen
			end
			uebrig += wert.Value
		end
	end
	if anzahl == 0 then
		meldung(spieler, "Du hast keine Steine dabei. Hol welche aus der Grube!")
		return
	end
	if uebrig > 0 then
		meldung(spieler, "In den Ofen passen nur " .. platz .. " Steine. Einen größeren Ofen gibt es im Upgrades-Laden.")
	end

	naechsteNummer += 1
	ladungen[spieler] = { Steine = steine, Anzahl = anzahl, Nummer = naechsteNummer }
	phaseStarten(spieler, "Schmelzen", Verarbeitung.Schmelzen)
end

-- An welcher Station muss man für diese Aktion stehen?
local STATION_FUER_AKTION = {
	Einlegen = "Ofen",
	Schmelzen = "Ofen",
	Formen = "Presse",
	Poliert = "Veredelung",
	Verzaubert = "Veredelung",
}

local function upgradeKaufen(spieler, upgradeId)
	local upgrade = GameConfig.upgrade(upgradeId)
	if not upgrade or not upgrade.Station then
		return
	end
	if not anStation(spieler, upgrade.Station) then
		meldung(spieler, "Geh näher an die Station.")
		return
	end
	local _, text = Fortschritt.upgradeKaufen(spieler, upgrade.Id)
	if text then
		meldung(spieler, text)
	end
end

werkbankAktionEvent.OnServerEvent:Connect(function(spieler, aktion, extra)
	if type(aktion) ~= "string" then
		return
	end
	if aktion == "Upgrade" then
		if not Pruefen.spielstandBereit(spieler) then
			meldung(spieler, Pruefen.LAEDT_TEXT)
			return
		end
		if type(extra) == "string" then
			upgradeKaufen(spieler, extra)
		end
		return
	end

	-- Steht der Spieler wirklich an der richtigen Station? (Der Client könnte schummeln.)
	-- Abholen geht am Kühlbecken und am Veredelungstisch.
	local stationId = STATION_FUER_AKTION[aktion]
	local nahGenug = if aktion == "Abholen"
		then anStation(spieler, "Kuehlbecken") or anStation(spieler, "Veredelung")
		else anStation(spieler, stationId)
	if not nahGenug then
		meldung(spieler, "Geh näher an die richtige Station.")
		return
	end

	if aktion == "Einlegen" then
		einlegen(spieler)
		return
	end

	local ladung = ladungen[spieler]
	if not ladung then
		return
	end

	if aktion == "Schmelzen" and ladung.Phase == "Schmelzen" then
		if schrittLangGenug(ladung) then
			phaseStarten(spieler, "Formen", Verarbeitung.Formen)
			meldung(spieler, "Geschmolzen! Jetzt ab zur Formpresse (2).")
		end
	elseif aktion == "Formen" and ladung.Phase == "Formen" then
		if schrittLangGenug(ladung) then
			abkuehlenStarten(spieler)
			meldung(spieler, "Geformt! Die Ziegel kühlen jetzt im Kühlbecken (3) ab.")
		end
	elseif aktion == "Abholen" and ladung.Phase == "Fertig" then
		ziegelAusgeben(spieler, nil)
	elseif ladung.Phase == "Fertig" and GameConfig.veredelung(aktion) then
		-- Polieren oder Verzaubern: erst prüfen, ob es freigeschaltet ist
		local veredelung = GameConfig.veredelung(aktion)
		if not Fortschritt.hatGelernt(spieler, veredelung.Faehigkeit) then
			meldung(spieler, veredelung.Name .. " musst du erst im Skilltree (Handwerk) lernen.")
			return
		end
		phaseStarten(spieler, veredelung.Id, veredelung)
		abwarten(spieler, function()
			ziegelAusgeben(spieler, veredelung.Id)
		end)
	end
end)

----------------------------------------------------------------------
-- Spieler kommt, geht oder macht Rebirth
----------------------------------------------------------------------

local function spielerVorbereiten(spieler)
	-- ZeitProStein setzt src/server/Fortschritt.luau (Upgrades und "Geübte Hände" machen sie kürzer)
	attributeSetzen(spieler)
	task.delay(3, freischaltenPruefen, spieler) -- nachdem der Spielstand geladen ist
end

Players.PlayerAdded:Connect(spielerVorbereiten)
for _, spieler in Players:GetPlayers() do
	spielerVorbereiten(spieler)
end

Players.PlayerRemoving:Connect(function(spieler)
	-- Die Attribute Werkbank_<Steinart> bleiben stehen: DataStore legt die Steine zurück ins Inventar.
	ladungen[spieler] = nil
end)

-- Rebirth: Die Werkbank wird geleert (die Steine darin sind weg)
Fortschritt.RebirthPassiert.Event:Connect(function(spieler)
	ladungen[spieler] = nil
	attributeSetzen(spieler)
	freischaltenPruefen(spieler)
end)

print("[Server] Verarbeitung bereit")
