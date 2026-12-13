-- Kasino (Server): Spielautomat, Glücksrad und Münzwurf.
--
-- Ablauf:
--   1. An jedem Automaten, Tisch und am Glücksrad-Pult erscheint "Spielen" (Taste E).
--      Der Server sagt dem Client über "KasinoOeffnen", welches Spiel er zeigen soll.
--   2. Der Client schickt "KasinoSpielen" mit Spiel, Einsatz und (beim Münzwurf) Kopf oder Zahl.
--   3. Der Server prüft alles (nah genug? erlaubter Einsatz? genug Gold? läuft schon ein Spiel?),
--      zieht den Einsatz ab und würfelt das Ergebnis aus. Nur der Server würfelt, damit niemand
--      schummeln kann.
--   4. Das Ergebnis geht sofort an den Client ("KasinoErgebnis"), damit er die Walzen, das Rad
--      oder die Münze passend drehen kann. Den Gewinn gibt es, wenn die Animation fertig ist.
--
-- Gespielt wird nur mit Gold aus dem Spiel. Die Regeln und Gewinne stehen in GameConfig.Kasino.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local K = GameConfig.Kasino
local zufall = Random.new()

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
	if not K[spiel] or not platz:IsA("BasePart") or platz:FindFirstChild("Spielen") then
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

----------------------------------------------------------------------
-- Spielen
----------------------------------------------------------------------

local beschaeftigtBis = {} -- [spieler] = os.clock(), bis dahin läuft noch ein Spiel
local offeneGewinne = {} -- [spieler] = Gold, das nach der Animation noch kommt

local function goldVon(spieler)
	local leaderstats = spieler:FindFirstChild("leaderstats")
	return leaderstats and leaderstats:FindFirstChild("Gold")
end

spielenEvent.OnServerEvent:Connect(function(spieler, spiel, einsatz, wahl)
	if type(spiel) ~= "string" or not Spiele[spiel] or type(einsatz) ~= "number" then
		return
	end
	local jetzt = os.clock()
	if beschaeftigtBis[spieler] and jetzt < beschaeftigtBis[spieler] then
		return -- das letzte Spiel läuft noch
	end
	if not table.find(K.Einsaetze, einsatz) or einsatz > K.MaxEinsatz then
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

	gold.Value -= einsatz
	local gewinn = math.floor(einsatz * faktor + 0.5)
	local dauer = K[spiel].Dauer
	beschaeftigtBis[spieler] = jetzt + dauer

	ergebnis.Spiel = spiel
	ergebnis.Einsatz = einsatz
	ergebnis.Faktor = faktor
	ergebnis.Gewinn = gewinn
	ergebnisEvent:FireClient(spieler, ergebnis)

	if gewinn > 0 then
		offeneGewinne[spieler] = (offeneGewinne[spieler] or 0) + gewinn
		task.delay(dauer, function()
			local offen = offeneGewinne[spieler]
			if not offen then
				return -- schon ausgezahlt (Spieler hat das Spiel verlassen)
			end
			offeneGewinne[spieler] = math.max(0, offen - gewinn)
			if offeneGewinne[spieler] == 0 then
				offeneGewinne[spieler] = nil
			end
			local g = goldVon(spieler)
			if g then
				g.Value += gewinn
			end
		end)
	end
end)

-- Wer mitten im Spiel geht, bekommt seinen Gewinn sofort (damit er mitgespeichert wird)
Players.PlayerRemoving:Connect(function(spieler)
	local offen = offeneGewinne[spieler]
	offeneGewinne[spieler] = nil
	beschaeftigtBis[spieler] = nil
	local gold = offen and goldVon(spieler)
	if gold then
		gold.Value += offen
	end
end)

print("[Server] Kasino bereit")
