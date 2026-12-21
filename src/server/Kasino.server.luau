-- Kasino (Server): Spielautomat, Glücksrad, Münzwurf, Roulette und Blackjack.
--
-- Ablauf:
--   1. An jedem Automaten, Tisch und am Glücksrad-Pult erscheint "Spielen" (Taste E).
--      Der Server sagt dem Client über "KasinoOeffnen", welches Spiel er zeigen soll.
--   2. Der Client schickt "KasinoSpielen" mit Spiel, Einsatz und (beim Münzwurf) Kopf oder Zahl.
--   3. Der Server prüft alles (nah genug? erlaubter Einsatz? genug Gold? läuft schon ein Spiel?),
--      zieht den Einsatz ab und würfelt das Ergebnis aus. Nur der Server würfelt, damit niemand
--      schummeln kann.
--      Blackjack läuft in Schritten: Wahl = "Austeilen", "Ziehen", "Halten", "Verdoppeln"
--      (oder "Zustand": schick mir die laufende Runde nochmal).
--   4. Das Ergebnis geht sofort an den Client ("KasinoErgebnis"), damit er die Walzen, das Rad
--      oder die Münze passend drehen kann. Den Gewinn gibt es, wenn die Animation fertig ist.
--
-- Gespielt wird nur mit Gold aus dem Spiel. Die Regeln und Gewinne stehen in GameConfig.Kasino.
--
-- Ist GameConfig.Kasino.Spielbar aus, gibt es keine Knöpfe an den Tischen, und der Server nimmt
-- keinen Einsatz an. Dann ist das Kasino nur Kulisse.
--
-- Statistik (für Bestenlisten und Erfolge, gespeichert im Spielstand):
--   KasinoEinsatz  so viel Gold hat der Spieler insgesamt gesetzt
--   KasinoGewinn   so viel Gold hat er insgesamt ausgezahlt bekommen (Einsatz inklusive)
--   Kasino-Bilanz = KasinoGewinn - KasinoEinsatz (positiv = im Plus)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Pruefen = require(ReplicatedStorage.Shared.Pruefen)
local Bestenliste = require(script.Parent.Bestenliste)
local Fortschritt = require(script.Parent.Fortschritt)
local KasinoKasse = require(script.Parent.KasinoKasse) -- Gewinne, die noch auf die Animation warten

local K = GameConfig.Kasino
local zufall = Random.new()

-- Zählt Einsätze und Auszahlungen mit (KasinoEinsatz, KasinoGewinn)
local Statistik = require(script.Parent.Statistik)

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

local oeffnenEvent = neuesRemoteEvent(GameConfig.Remotes.KasinoOeffnen)
local spielenEvent = neuesRemoteEvent(GameConfig.Remotes.KasinoSpielen)
local ergebnisEvent = neuesRemoteEvent(GameConfig.Remotes.KasinoErgebnis)
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung)

local function meldung(spieler, text)
	meldungEvent:FireClient(spieler, text)
end

----------------------------------------------------------------------
-- "Spielen" an Automaten, Tischen und am Glücksrad
----------------------------------------------------------------------

local function platzVorbereiten(platz)
	local spiel = platz:GetAttribute("Spiel")
	if not K.Spielbar or not K[spiel] or not platz:IsA("BasePart") or platz:FindFirstChild("Spielen") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Spielen"
	prompt.ActionText = "Spielen"
	prompt.ObjectText = K[spiel].Name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = platz
	prompt.Triggered:Connect(function(spieler)
		oeffnenEvent:FireClient(spieler, spiel)
	end)
end

for _, platz in CollectionService:GetTagged(GameConfig.Tags.Kasino) do
	platzVorbereiten(platz)
end
CollectionService:GetInstanceAddedSignal(GameConfig.Tags.Kasino):Connect(platzVorbereiten)

-- Steht der Spieler nah genug an einem Platz für dieses Spiel?
local function amPlatz(spieler, spiel)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return false
	end
	for _, platz in CollectionService:GetTagged(GameConfig.Tags.Kasino) do
		if platz:GetAttribute("Spiel") == spiel and (platz.Position - wurzel.Position).Magnitude <= K.Reichweite then
			return true
		end
	end
	return false
end

----------------------------------------------------------------------
-- Die Spiele: Jedes gibt (Faktor, Ergebnis für den Client) zurück
----------------------------------------------------------------------

local Spiele = {}

function Spiele.Muenze(wahl)
	if wahl ~= "Kopf" and wahl ~= "Zahl" then
		return nil
	end
	local seite = if zufall:NextInteger(1, 2) == 1 then "Kopf" else "Zahl"
	return if seite == wahl then K.Muenze.Gewinn else 0, { Seite = seite, Wahl = wahl }
end

function Spiele.Rad()
	local feld = zufall:NextInteger(1, #K.Rad.Felder)
	return K.Rad.Felder[feld], { Feld = feld }
end

-- Ein Bild für eine Walze auswürfeln (seltene Bilder haben kleines Gewicht)
local function walze()
	local summe = 0
	for _, bild in K.Automat.Bilder do
		summe += bild.Gewicht
	end
	local wurf = zufall:NextNumber() * summe
	for _, bild in K.Automat.Bilder do
		wurf -= bild.Gewicht
		if wurf <= 0 then
			return bild
		end
	end
	return K.Automat.Bilder[1]
end

function Spiele.Automat()
	local a, b, c = walze(), walze(), walze()
	local drachen = 0
	for _, bild in { a, b, c } do
		if bild.Id == "Drache" then
			drachen += 1
		end
	end
	local faktor = 0
	if a == b and b == c then
		faktor = a.Dreier
	elseif drachen == 2 then
		faktor = K.Automat.ZweiDrachen
	elseif a == b or b == c or a == c then
		faktor = K.Automat.ZweiGleiche
	end
	return faktor, { Walzen = { a.Id, b.Id, c.Id } }
end

function Spiele.Roulette(wette)
	if not GameConfig.rouletteWetteGueltig(wette) then
		return nil
	end
	local zahl = zufall:NextInteger(0, 36)
	return GameConfig.rouletteFaktor(wette, zahl), { Zahl = zahl, Wette = wette }
end

----------------------------------------------------------------------
-- Gold auszahlen, wenn die Animation fertig ist
----------------------------------------------------------------------

local beschaeftigtBis = {} -- [spieler] = os.clock(), bis dahin läuft noch ein Spiel

local function goldVon(spieler)
	local leaderstats = spieler:FindFirstChild("leaderstats")
	return leaderstats and leaderstats:FindFirstChild("Gold")
end

-- Einsatz abziehen und mitzählen
local function einsatzAbziehen(spieler, gold, einsatz)
	gold.Value -= einsatz
	Statistik.zaehlen(spieler, "KasinoEinsatz", einsatz)
end

local function spaeterAuszahlen(spieler, gewinn, dauer)
	if gewinn <= 0 then
		return
	end
	KasinoKasse.dazu(spieler, gewinn)
	-- Ist der Spieler vorher gegangen, hat KasinoKasse.abschliessen schon alles ausgezahlt
	task.delay(dauer, KasinoKasse.auszahlen, spieler, gewinn)
end

----------------------------------------------------------------------
-- Blackjack: läuft in mehreren Schritten (Austeilen, Ziehen, Halten, Verdoppeln)
----------------------------------------------------------------------

local BJ = K.Blackjack
local RAENGE = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "B", "D", "K" }
local runden = {} -- [spieler] = { Einsatz, Spieler = {Karten}, Bank = {Karten}, Fertig }

-- Eine Karte aus einem endlosen Stapel (jede Karte ist gleich wahrscheinlich)
local function karte()
	return { Rang = RAENGE[zufall:NextInteger(1, #RAENGE)], Farbe = zufall:NextInteger(1, 4) }
end

-- Punkte einer Hand: Bildkarten zählen 10, Asse 11 (oder 1, wenn man sonst über 21 käme)
local function punkte(hand)
	local summe, asse = 0, 0
	for _, k in hand do
		if k.Rang == "A" then
			summe += 11
			asse += 1
		elseif k.Rang == "B" or k.Rang == "D" or k.Rang == "K" then
			summe += 10
		else
			summe += tonumber(k.Rang)
		end
	end
	while summe > 21 and asse > 0 do
		summe -= 10
		asse -= 1
	end
	return summe
end

local function istBlackjack(hand)
	return #hand == 2 and punkte(hand) == 21
end

-- Den Stand an den Client schicken. Solange die Runde läuft, bleibt die zweite Karte der Bank verdeckt.
local function bjSenden(spieler, runde, extra)
	local bank = runde.Bank
	if not runde.Fertig then
		bank = { runde.Bank[1] }
	end
	local daten = {
		Spiel = "Blackjack",
		Einsatz = runde.Einsatz,
		Spieler = runde.Spieler,
		Bank = bank,
		Verdeckt = not runde.Fertig,
		SpielerPunkte = punkte(runde.Spieler),
		BankPunkte = punkte(bank),
		Fertig = runde.Fertig,
	}
	for name, wert in extra or {} do
		daten[name] = wert
	end
	ergebnisEvent:FireClient(spieler, daten)
end

-- Runde beenden: Bank zieht, Gewinn ausrechnen, auszahlen
local function bjBeenden(spieler, runde, bankZieht)
	local vorher = #runde.Bank
	local spielerPunkte = punkte(runde.Spieler)
	if bankZieht and spielerPunkte <= 21 then
		while punkte(runde.Bank) < BJ.BankZiehtBis do
			table.insert(runde.Bank, karte())
		end
	end
	runde.Fertig = true
	local bankPunkte = punkte(runde.Bank)
	local faktor, text
	if spielerPunkte > 21 then
		faktor, text = 0, "Über 21! Die Bank gewinnt."
	elseif istBlackjack(runde.Spieler) and not istBlackjack(runde.Bank) then
		faktor, text = BJ.BlackjackGewinn, "BLACKJACK!"
	elseif istBlackjack(runde.Bank) and not istBlackjack(runde.Spieler) then
		faktor, text = 0, "Die Bank hat Blackjack."
	elseif bankPunkte > 21 then
		faktor, text = BJ.Gewinn, "Die Bank hat sich überkauft!"
	elseif spielerPunkte > bankPunkte then
		faktor, text = BJ.Gewinn, "Du hast gewonnen!"
	elseif spielerPunkte == bankPunkte then
		faktor, text = 1, "Unentschieden."
	else
		faktor, text = 0, "Die Bank gewinnt."
	end
	local gewinn = math.floor(runde.Einsatz * faktor + 0.5)
	-- So lange braucht die Animation: verdeckte Karte umdrehen und jede neue Karte der Bank
	local dauer = BJ.Dauer + (#runde.Bank - vorher + 1) * BJ.KartenZeit
	beschaeftigtBis[spieler] = os.clock() + dauer
	bjSenden(spieler, runde, { Faktor = faktor, Gewinn = gewinn, Text = text })
	spaeterAuszahlen(spieler, gewinn, dauer)
	Bestenliste.kasinoGewinn(spieler, gewinn - runde.Einsatz)
end

local function blackjack(spieler, einsatz, aktion)
	local runde = runden[spieler]
	if aktion == "Zustand" then
		if runde and not runde.Fertig then
			bjSenden(spieler, runde)
		end
		return
	end
	if not amPlatz(spieler, "Blackjack") then
		meldung(spieler, "Geh näher an den Blackjack-Tisch.")
		return
	end
	local gold = goldVon(spieler)
	if not gold then
		return
	end

	if aktion == "Austeilen" then
		if runde and not runde.Fertig then
			return -- es läuft schon eine Runde
		end
		if not GameConfig.kasinoEinsatzGueltig(einsatz) then
			meldung(spieler, "Der Einsatz muss mindestens " .. K.MinEinsatz .. " Gold sein.")
			ergebnisEvent:FireClient(spieler, { Spiel = "Blackjack", Abgelehnt = true })
			return
		end
		if gold.Value < einsatz then
			meldung(spieler, "Du hast nicht genug Gold für diesen Einsatz.")
			ergebnisEvent:FireClient(spieler, { Spiel = "Blackjack", Abgelehnt = true })
			return
		end
		einsatzAbziehen(spieler, gold, einsatz)
		runde = { Einsatz = einsatz, Spieler = { karte(), karte() }, Bank = { karte(), karte() }, Fertig = false }
		runden[spieler] = runde
		if istBlackjack(runde.Spieler) or istBlackjack(runde.Bank) then
			bjBeenden(spieler, runde, false)
		else
			bjSenden(spieler, runde)
		end
		return
	end

	if not runde or runde.Fertig then
		return
	end
	if aktion == "Ziehen" then
		table.insert(runde.Spieler, karte())
		local p = punkte(runde.Spieler)
		if p > 21 then
			bjBeenden(spieler, runde, false)
		elseif p == 21 then
			bjBeenden(spieler, runde, true)
		else
			bjSenden(spieler, runde)
		end
	elseif aktion == "Halten" then
		bjBeenden(spieler, runde, true)
	elseif aktion == "Verdoppeln" then
		if #runde.Spieler ~= 2 or gold.Value < runde.Einsatz then
			meldung(spieler, "Verdoppeln geht nur mit den ersten zwei Karten und genug Gold.")
			bjSenden(spieler, runde)
			return
		end
		einsatzAbziehen(spieler, gold, runde.Einsatz)
		runde.Einsatz *= 2
		table.insert(runde.Spieler, karte())
		bjBeenden(spieler, runde, true)
	end
end

----------------------------------------------------------------------
-- Spielen
----------------------------------------------------------------------

local letzteAktion = {} -- [spieler] = Zeit, gegen Doppelklicks

spielenEvent.OnServerEvent:Connect(function(spieler, spiel, einsatz, wahl)
	if type(spiel) ~= "string" or type(einsatz) ~= "number" then
		return
	end
	if not K.Spielbar then
		return
	end
	if not Pruefen.spielstandBereit(spieler) then
		meldung(spieler, Pruefen.LAEDT_TEXT)
		ergebnisEvent:FireClient(spieler, { Spiel = spiel, Abgelehnt = true })
		return
	end
	local jetzt = os.clock()
	if spiel == "Blackjack" and wahl == "Zustand" then
		blackjack(spieler, einsatz, wahl)
		return
	end
	if beschaeftigtBis[spieler] and jetzt < beschaeftigtBis[spieler] then
		return -- das letzte Spiel läuft noch
	end
	if letzteAktion[spieler] and jetzt - letzteAktion[spieler] < 0.3 then
		return
	end
	letzteAktion[spieler] = jetzt
	if spiel == "Blackjack" then
		if type(wahl) == "string" then
			blackjack(spieler, einsatz, wahl)
		end
		return
	end
	if not Spiele[spiel] then
		return
	end
	if not GameConfig.kasinoEinsatzGueltig(einsatz) then
		meldung(spieler, "Der Einsatz muss mindestens " .. K.MinEinsatz .. " Gold sein.")
		ergebnisEvent:FireClient(spieler, { Spiel = spiel, Abgelehnt = true })
		return
	end
	if not amPlatz(spieler, spiel) then
		meldung(spieler, "Geh näher heran, um zu spielen.")
		return
	end
	local gold = goldVon(spieler)
	if not gold or gold.Value < einsatz then
		meldung(spieler, "Du hast nicht genug Gold für diesen Einsatz.")
		ergebnisEvent:FireClient(spieler, { Spiel = spiel, Abgelehnt = true })
		return
	end

	local faktor, ergebnis = Spiele[spiel](wahl)
	if faktor == nil then
		return
	end

	einsatzAbziehen(spieler, gold, einsatz)
	local gewinn = math.floor(einsatz * faktor + 0.5)
	local dauer = K[spiel].Dauer
	beschaeftigtBis[spieler] = jetzt + dauer

	ergebnis.Spiel = spiel
	ergebnis.Einsatz = einsatz
	ergebnis.Faktor = faktor
	ergebnis.Gewinn = gewinn
	ergebnisEvent:FireClient(spieler, ergebnis)
	spaeterAuszahlen(spieler, gewinn, dauer)
	Bestenliste.kasinoGewinn(spieler, gewinn - einsatz)
end)

-- Wer mitten in einer Blackjack-Runde geht, "hält" automatisch: Die Bank spielt zu Ende.
-- (Den Einsatz einfach zurückgeben geht nicht, sonst würde man bei schlechten Karten immer gehen.)
KasinoKasse.rundeBeenden = function(spieler)
	local runde = runden[spieler]
	if runde and not runde.Fertig then
		bjBeenden(spieler, runde, true)
	end
end

-- Rebirth oder Prestige: Einsätze und Gewinne von vorher zählen nicht mehr
-- (sonst könnte man Gold in einer offenen Runde durch den Rebirth retten)
Fortschritt.RebirthPassiert.Event:Connect(function(spieler)
	runden[spieler] = nil
	KasinoKasse.verwerfen(spieler)
end)

-- Wer mitten im Spiel geht, bekommt seinen Gewinn sofort (DataStore.server.luau ruft das vor dem
-- Speichern auch auf, wer zuerst dran ist, ist egal)
Players.PlayerRemoving:Connect(function(spieler)
	KasinoKasse.abschliessen(spieler)
	beschaeftigtBis[spieler] = nil
	letzteAktion[spieler] = nil
	runden[spieler] = nil
end)

print("[Server] Kasino bereit")
