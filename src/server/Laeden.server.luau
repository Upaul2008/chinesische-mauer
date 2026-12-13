-- Läden: Werkzeugladen und Fähigkeiten-Laden (Skilltree) in der Stadt.
--
-- Ablauf:
--   1. Vor der Tür jedes Ladens erscheint "Einkaufen" (ein ProximityPrompt, Taste E).
--   2. Der Server sagt dem Client über "LadenOeffnen", welches Fenster er zeigen soll.
--   3. Klickt der Spieler im Fenster auf einen Knopf, schickt der Client "LadenAktion":
--        "WerkzeugKaufen", Id   -> Hacke freischalten oder eine neue kaufen
--        "Ausruesten", Id       -> andere Hacke in die Hand nehmen
--        "PunktKaufen"          -> Skillpunkt für Gold kaufen
--        "Lernen", Id           -> Fähigkeit im Skilltree lernen
--        "Daten"                -> "Schick mir bitte meine Daten" (beim Start des Clients)
--   4. Der Server prüft alles (genug Gold? nah genug am Laden?) und erledigt es
--      über src/server/Fortschritt.luau.
--
-- Die Läden Fahrzeuge und Upgrades bekommen ihre Fenster in einem späteren Schritt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Fortschritt = require(script.Parent.Fortschritt)

local REICHWEITE = 14 -- so nah (in Studs) muss man an der Ladentür stehen

-- Diese Läden haben schon ein Fenster
local OFFENE_LAEDEN = {
	Werkzeuge = "Werkzeugladen",
	Faehigkeiten = "Fähigkeiten",
}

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

local ladenOeffnenEvent = neuesRemoteEvent(GameConfig.Remotes.LadenOeffnen)
local ladenAktionEvent = neuesRemoteEvent(GameConfig.Remotes.LadenAktion)
local testGoldEvent = neuesRemoteEvent(GameConfig.Remotes.TestGold)
-- Die Hinweise oben rechts kommen über dasselbe Event wie beim Abbauen
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung)

local function meldung(spieler, text)
	if text then
		meldungEvent:FireClient(spieler, text)
	end
end

Fortschritt.starten()

----------------------------------------------------------------------
-- "Einkaufen" an den Ladentüren
----------------------------------------------------------------------

local function eingangVorbereiten(eingang)
	local ladenId = eingang:GetAttribute("LadenId")
	local name = OFFENE_LAEDEN[ladenId]
	if not name or not eingang:IsA("BasePart") or eingang:FindFirstChild("Einkaufen") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Einkaufen"
	prompt.ActionText = "Einkaufen"
	prompt.ObjectText = name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = eingang

	prompt.Triggered:Connect(function(spieler)
		Fortschritt.senden(spieler) -- frische Daten, damit das Fenster stimmt
		ladenOeffnenEvent:FireClient(spieler, ladenId)
	end)
end

for _, eingang in CollectionService:GetTagged(GameConfig.Tags.Laden) do
	eingangVorbereiten(eingang)
end
CollectionService:GetInstanceAddedSignal(GameConfig.Tags.Laden):Connect(eingangVorbereiten)

-- Steht der Spieler nah genug an der Tür dieses Ladens? (Der Client könnte schummeln.)
local function amLaden(spieler, ladenId)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return false
	end
	for _, eingang in CollectionService:GetTagged(GameConfig.Tags.Laden) do
		if eingang:GetAttribute("LadenId") == ladenId and (eingang.Position - wurzel.Position).Magnitude <= REICHWEITE then
			return true
		end
	end
	return false
end

----------------------------------------------------------------------
-- Knöpfe in den Fenstern
----------------------------------------------------------------------

local letzteAktion = {} -- [spieler] = Zeit, gegen Doppelklicks

ladenAktionEvent.OnServerEvent:Connect(function(spieler, aktion, id)
	if aktion == "Daten" then
		Fortschritt.senden(spieler)
		return
	end
	if type(aktion) ~= "string" or (id ~= nil and type(id) ~= "string") then
		return
	end
	local jetzt = os.clock()
	if letzteAktion[spieler] and jetzt - letzteAktion[spieler] < 0.25 then
		return
	end
	letzteAktion[spieler] = jetzt

	local ok, text
	if aktion == "WerkzeugKaufen" or aktion == "Ausruesten" then
		if not amLaden(spieler, "Werkzeuge") then
			meldung(spieler, "Geh näher an den Werkzeugladen.")
			return
		end
		if aktion == "WerkzeugKaufen" then
			ok, text = Fortschritt.werkzeugKaufen(spieler, id)
		else
			ok, text = Fortschritt.werkzeugAusruesten(spieler, id)
		end
	elseif aktion == "PunktKaufen" or aktion == "Lernen" then
		if not amLaden(spieler, "Faehigkeiten") then
			meldung(spieler, "Geh näher an den Fähigkeiten-Laden.")
			return
		end
		if aktion == "PunktKaufen" then
			ok, text = Fortschritt.skillpunktKaufen(spieler)
		else
			ok, text = Fortschritt.faehigkeitLernen(spieler, id)
		end
	else
		return
	end

	meldung(spieler, text)
	if not ok then
		Fortschritt.senden(spieler) -- Fenster wieder auf den richtigen Stand bringen
	end
end)

Players.PlayerRemoving:Connect(function(spieler)
	letzteAktion[spieler] = nil
end)

----------------------------------------------------------------------
-- Nur in Studio: Taste H gibt 1000 Gold, damit man die Läden schnell testen kann
----------------------------------------------------------------------

testGoldEvent.OnServerEvent:Connect(function(spieler)
	if not RunService:IsStudio() or not GameConfig.Test.GoldTaste then
		return -- im echten Spiel gibt es kein geschenktes Gold
	end
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if gold then
		gold.Value += 1000
		meldung(spieler, "Test-Modus: +1000 Gold")
	end
end)

print("[Server] Läden bereit")
