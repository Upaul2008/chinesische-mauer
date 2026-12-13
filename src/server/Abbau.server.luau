-- Abbau: Der Server entscheidet, ob ein Klick auf einen Stein zählt.
--
-- Ablauf:
--   1. Der Client meldet über das RemoteEvent "SteinAbbauen": "Ich habe auf diesen Stein geklickt."
--   2. Der Server prüft: Ist es ein echtes Steinvorkommen? Steht der Spieler nah genug dran?
--      Ist die Pause (Cooldown) vorbei? Ist im Inventar noch Platz?
--   3. Wenn alles passt: +1 Rohstein ins Inventar, der Stein verliert einen "Treffer".
--   4. Nach allen Treffern verschwindet der Stein und kommt nach ein paar Sekunden wieder.
--
-- Warum prüft der Server und nicht der Client? Was auf dem Client läuft, könnte ein
-- Schummler verändern. Was der Server entscheidet, gilt.
--
-- Das Inventar ist (für den Anfang) ein Ordner "Inventar" im Spieler mit einem
-- Zahlenwert "Rohsteine". Speichern (DataStore) kommt in einem späteren Schritt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Abbau = GameConfig.Abbau

----------------------------------------------------------------------
-- RemoteEvents anlegen (damit Client und Server miteinander reden können)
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

local steinAbbauenEvent = neuesRemoteEvent(GameConfig.Remotes.SteinAbbauen)
local abbauMeldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung)

----------------------------------------------------------------------
-- Inventar und Spieler-Werte
----------------------------------------------------------------------

-- Wann hat welcher Spieler zuletzt geschlagen? (für den Cooldown)
local letzterSchlag = {}

local function spielerVorbereiten(spieler)
	local inventar = Instance.new("Folder")
	inventar.Name = "Inventar"
	inventar.Parent = spieler

	local rohsteine = Instance.new("IntValue")
	rohsteine.Name = "Rohsteine"
	rohsteine.Value = 0
	rohsteine.Parent = inventar

	-- Diese Werte gehören dem Spieler, damit Upgrades sie später ändern können.
	spieler:SetAttribute("Tragkraft", Abbau.Tragkraft)
	spieler:SetAttribute("AbbauCooldown", Abbau.Cooldown)
end

Players.PlayerAdded:Connect(spielerVorbereiten)
-- Falls schon jemand im Spiel ist, bevor dieses Skript startet (passiert in Studio manchmal)
for _, spieler in Players:GetPlayers() do
	if not spieler:FindFirstChild("Inventar") then
		spielerVorbereiten(spieler)
	end
end

Players.PlayerRemoving:Connect(function(spieler)
	letzterSchlag[spieler] = nil
end)

----------------------------------------------------------------------
-- Steinvorkommen: verstecken und wieder auftauchen lassen
----------------------------------------------------------------------

local function steinVorbereiten(stein)
	stein:SetAttribute("TrefferUebrig", Abbau.TrefferProStein)
	stein:SetAttribute("Abgebaut", false)
end

local function steinVerstecken(stein)
	stein:SetAttribute("Abgebaut", true)
	for _, teil in stein:GetDescendants() do
		if teil:IsA("BasePart") then
			-- Ursprüngliche Durchsichtigkeit merken, damit wir sie später zurücksetzen können
			teil:SetAttribute("NormaleTransparenz", teil.Transparency)
			teil.Transparency = 1
			teil.CanCollide = false
			teil.CanQuery = false -- Maus und Klicks gehen jetzt durch den Stein hindurch
		elseif teil:IsA("ClickDetector") then
			teil:SetAttribute("NormaleReichweite", teil.MaxActivationDistance)
			teil.MaxActivationDistance = 0 -- nicht mehr anklickbar
		end
	end
end

local function steinZeigen(stein)
	for _, teil in stein:GetDescendants() do
		if teil:IsA("BasePart") then
			teil.Transparency = teil:GetAttribute("NormaleTransparenz") or 0
			teil.CanCollide = true
			teil.CanQuery = true
		elseif teil:IsA("ClickDetector") then
			teil.MaxActivationDistance = teil:GetAttribute("NormaleReichweite") or 16
		end
	end
	steinVorbereiten(stein)
end

-- Die Karte wird von MapSetup gebaut. Je nachdem, welches Skript zuerst startet,
-- gibt es die Steine schon oder sie kommen gleich. Wir fangen beide Fälle ab.
for _, stein in CollectionService:GetTagged(GameConfig.Tags.Steinvorkommen) do
	steinVorbereiten(stein)
end
CollectionService:GetInstanceAddedSignal(GameConfig.Tags.Steinvorkommen):Connect(steinVorbereiten)

----------------------------------------------------------------------
-- Der eigentliche Abbau
----------------------------------------------------------------------

local function steinPosition(stein)
	if stein:IsA("Model") then
		return stein:GetPivot().Position
	end
	return stein.Position
end

local function meldung(spieler, text)
	abbauMeldungEvent:FireClient(spieler, text)
end

steinAbbauenEvent.OnServerEvent:Connect(function(spieler, stein)
	-- 1. Ist das wirklich ein Steinvorkommen? (Der Client könnte irgendwas schicken.)
	if typeof(stein) ~= "Instance" or not CollectionService:HasTag(stein, GameConfig.Tags.Steinvorkommen) then
		return
	end
	if stein:GetAttribute("Abgebaut") then
		return
	end

	-- 2. Steht der Spieler nah genug dran?
	local charakter = spieler.Character
	local wurzel = charakter and charakter:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return
	end
	-- Wir messen bis zur Mitte des Steins, der Klick zählt aber schon am Rand.
	-- Darum geben wir 5 Studs Spielraum dazu.
	if (wurzel.Position - steinPosition(stein)).Magnitude > Abbau.Reichweite + 5 then
		meldung(spieler, "Zu weit weg! Geh näher an den Stein.")
		return
	end

	-- 3. Ist die Pause vorbei?
	local jetzt = os.clock()
	local cooldown = spieler:GetAttribute("AbbauCooldown") or Abbau.Cooldown
	if letzterSchlag[spieler] and jetzt - letzterSchlag[spieler] < cooldown then
		return -- zu schnell geklickt, einfach ignorieren
	end

	-- 4. Ist im Inventar noch Platz?
	local rohsteine = spieler:FindFirstChild("Inventar") and spieler.Inventar:FindFirstChild("Rohsteine")
	if not rohsteine then
		return
	end
	local tragkraft = spieler:GetAttribute("Tragkraft") or Abbau.Tragkraft
	if rohsteine.Value >= tragkraft then
		meldung(spieler, "Inventar voll! Bring die Steine zur Werkbank.")
		return
	end

	-- Alles in Ordnung: abbauen!
	letzterSchlag[spieler] = jetzt
	rohsteine.Value = math.min(rohsteine.Value + Abbau.RohsteinProTreffer, tragkraft)

	local uebrig = (stein:GetAttribute("TrefferUebrig") or Abbau.TrefferProStein) - 1
	stein:SetAttribute("TrefferUebrig", uebrig)

	if uebrig <= 0 then
		steinVerstecken(stein)
		task.delay(Abbau.RespawnZeit, function()
			if stein.Parent then
				steinZeigen(stein)
			end
		end)
	end
end)

print("[Server] Abbau bereit")
