-- Läden: Werkzeugladen, Fähigkeiten (Skilltree), Upgrades und Antiquitäten in der Stadt.
--
-- Ablauf:
--   1. Im Laden an der Theke erscheint "Einkaufen" (ein ProximityPrompt, Taste E), an jedem
--      Ausstellungsstück "Ansehen" (beides öffnet das Ladenfenster, siehe Ladeneinrichtung.luau).
--   2. Der Server sagt dem Client über "LadenOeffnen", welches Fenster er zeigen soll.
--   3. Klickt der Spieler im Fenster auf einen Knopf, schickt der Client "LadenAktion":
--        "WerkzeugKaufen", Id   -> Hacke freischalten oder eine neue kaufen
--        "Ausruesten", Id       -> anderes Werkzeug in die Hand nehmen
--        "WerkzeugUpgraden", Id -> Werkzeug eine Stufe verbessern
--        "DynamitKaufen", "1"   -> so viele Stangen Dynamit kaufen ("1" oder "10")
--        "PunktKaufen"          -> geht nicht mehr (Skillpunkte gibt es für Level), gibt nur einen Hinweis
--        "Lernen", Id           -> Fähigkeit im Skilltree lernen
--        "Rune", Id             -> Rune auf dem Werkzeug in der Hand eine Stufe höher (Werkzeugladen)
--        "UpgradeKaufen", Id    -> Upgrade eine Stufe höher
--        "Verkaufen", Id        -> Funde dieser Sorte verkaufen (ohne Id: alle Funde)
--        "Daten"                -> "Schick mir bitte meine Daten" (beim Start des Clients)
--   4. Der Server prüft alles (genug Gold? nah genug am Laden?) und erledigt es
--      über src/server/Fortschritt.luau.
--
-- Der Fahrzeughändler bekommt sein Fenster in einem eigenen Skript.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Pruefen = require(ReplicatedStorage.Shared.Pruefen)
local Bremse = require(script.Parent.Bremse)
local Statistik = require(script.Parent.Statistik) -- zählt mit für Aufträge und Erfolge
local Fortschritt = require(script.Parent.Fortschritt)

local REICHWEITE = 14 -- so nah (in Studs) muss man an der Ladentür stehen

-- Diese Läden haben schon ein Fenster
local OFFENE_LAEDEN = {
	Werkzeuge = "Werkzeugladen",
	Faehigkeiten = "Fähigkeiten",
	Upgrades = "Upgrades",
	Antiquitaeten = "Antiquitäten",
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
	-- Ausstellungsstücke im Laden haben eigene Texte (Attribute Anzeige, Aktion, PromptWeite),
	-- die Theke zeigt einfach "Einkaufen" und den Namen des Ladens.
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Einkaufen"
	prompt.ActionText = eingang:GetAttribute("Aktion") or "Einkaufen"
	prompt.ObjectText = eingang:GetAttribute("Anzeige") or name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = eingang:GetAttribute("PromptWeite") or 10
	prompt.RequiresLineOfSight = false
	local versatz = eingang:GetAttribute("PromptVersatz") -- z. B. bei Ausstellungsstücken mit Schild vorne
	if typeof(versatz) == "Vector2" then
		prompt.UIOffset = versatz
	end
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
-- Antiquitätenladen: Funde aus der Grube gegen Gold verkaufen
----------------------------------------------------------------------

-- Verkauft alle Funde einer Sorte (fundId) oder, ohne fundId, alle Funde
local function fundeVerkaufen(spieler, fundId)
	local inventar = spieler:FindFirstChild("Inventar")
	local funde = inventar and inventar:FindFirstChild("Funde")
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if not funde or not gold then
		return false, nil
	end
	local stueck, erloes = 0, 0
	for _, fund in GameConfig.Funde do
		local anzahl = funde:FindFirstChild(fund.Id)
		if anzahl and anzahl.Value > 0 and (fundId == nil or fundId == fund.Id) then
			stueck += anzahl.Value
			erloes += anzahl.Value * fund.Wert
			anzahl.Value = 0
		end
	end
	-- Fähigkeit "Feilschen" und Upgrade "Händlerwaage": Funde bringen mehr
	erloes = math.floor(erloes * (spieler:GetAttribute("FundWert") or 1) + 0.5)
	if stueck == 0 then
		return false, "Du hast nichts zum Verkaufen. Funde gibt's beim Graben in der Grube."
	end
	gold.Value += erloes
	Statistik.zaehlen(spieler, "FundeVerkauft", stueck)
	Statistik.zaehlen(spieler, "GoldVerdient", erloes)
	return true, stueck .. (if stueck == 1 then " Fund" else " Funde") .. " verkauft: +" .. erloes .. " Gold!"
end

----------------------------------------------------------------------
-- Knöpfe in den Fenstern
----------------------------------------------------------------------

local letzteAktion = {} -- [spieler] = Zeit, gegen Doppelklicks

local darfFragen = Bremse.neu(2, 10) -- "Schick mir meine Daten"

ladenAktionEvent.OnServerEvent:Connect(function(spieler, aktion, id)
	if aktion == "Daten" then
		if darfFragen(spieler) then
			Fortschritt.senden(spieler)
		end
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

	if not Pruefen.spielstandBereit(spieler) then
		meldung(spieler, Pruefen.LAEDT_TEXT)
		return
	end

	local ok, text
	if aktion == "Wegpacken" then
		-- Werkzeug wegpacken/auspacken geht überall (Taste X)
		ok, text = Fortschritt.wegpacken(spieler)
	elseif aktion == "WerkzeugKaufen" or aktion == "Ausruesten" or aktion == "WerkzeugUpgraden" or aktion == "DynamitKaufen" or aktion == "Rune" then
		if not amLaden(spieler, "Werkzeuge") then
			meldung(spieler, "Geh näher an den Werkzeugladen.")
			return
		end
		if aktion == "WerkzeugKaufen" then
			ok, text = Fortschritt.werkzeugKaufen(spieler, id)
		elseif aktion == "WerkzeugUpgraden" then
			ok, text = Fortschritt.werkzeugUpgraden(spieler, id)
		elseif aktion == "DynamitKaufen" then
			ok, text = Fortschritt.dynamitKaufen(spieler, tonumber(id))
		elseif aktion == "Rune" then
			ok, text = Fortschritt.runeKaufen(spieler, id)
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
	elseif aktion == "UpgradeKaufen" then
		if not amLaden(spieler, "Upgrades") then
			meldung(spieler, "Geh näher an den Upgrades-Laden.")
			return
		end
		local upgrade = GameConfig.upgrade(id or "")
		if not upgrade or upgrade.Station then
			return -- Werkstatt-, Wagen-, Lager- und Fabrik-Upgrades gibt es nur an ihrer Station
		end
		ok, text = Fortschritt.upgradeKaufen(spieler, id)
	elseif aktion == "Verkaufen" then
		if not amLaden(spieler, "Antiquitaeten") then
			meldung(spieler, "Geh näher an den Antiquitätenladen.")
			return
		end
		ok, text = fundeVerkaufen(spieler, id)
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
-- Nur in Studio: Taste H gibt Gold (GameConfig.Test.GoldMenge), damit man die Läden schnell testen kann
----------------------------------------------------------------------

testGoldEvent.OnServerEvent:Connect(function(spieler)
	if not RunService:IsStudio() or not GameConfig.Test.GoldTaste then
		return -- im echten Spiel gibt es kein geschenktes Gold
	end
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if gold then
		local menge = GameConfig.Test.GoldMenge or 1000
		gold.Value += menge
		meldung(spieler, "Test-Modus: +" .. menge .. " Gold")
	end
end)

print("[Server] Läden bereit")
