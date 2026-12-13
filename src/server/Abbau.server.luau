-- Abbau: Der Server entscheidet, ob ein Schlag auf einen Block in der Grube zählt.
--
-- Ablauf:
--   1. Der Client meldet über das RemoteEvent "SteinAbbauen": "Ich habe auf diesen Block geklickt."
--   2. Der Server prüft: Ist es ein echter Block? Steht der Spieler nah genug dran?
--      Ist die kurze Pause (Abklingzeit) vorbei? Ist im Inventar noch Platz?
--   3. Wenn alles passt: Der Schlag schlägt so viel Stein ab, wie der Spieler "Kraft" hat.
--      Genau so viele Steine kommen ins Inventar, und der Block wird sichtbar niedriger.
--   4. Ist der Block leer, verschwindet er. Manchmal liegt dann ein Fund an seiner Stelle.
--   5. Nach einer Weile wächst der Block wieder nach (aber nie, während jemand drin steht).
--
-- Warum prüft der Server und nicht der Client? Was auf dem Client läuft, könnte ein
-- Schummler verändern. Was der Server entscheidet, gilt.
--
-- Das Inventar ist (für den Anfang) ein Ordner "Inventar" im Spieler:
--   Inventar.Rohstein, Inventar.Granit, Inventar.Marmor  (Zahlen, eine pro Steinart)
--   Inventar.Funde.Stiefel, Inventar.Funde.Schatztruhe, ...  (entstehen beim ersten Fund)
-- Speichern (DataStore) kommt in einem späteren Schritt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local FundModelle = require(script.Parent.FundModelle)

local Abbau = GameConfig.Abbau
local Grube = GameConfig.Grube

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

local function meldung(spieler, text)
	abbauMeldungEvent:FireClient(spieler, text)
end

----------------------------------------------------------------------
-- Inventar und Spieler-Werte
----------------------------------------------------------------------

-- Wann hat welcher Spieler zuletzt geschlagen? (für die Abklingzeit)
local letzterSchlag = {}

local function spielerVorbereiten(spieler)
	local inventar = Instance.new("Folder")
	inventar.Name = "Inventar"

	-- Eine Zahl pro Steinart
	for _, art in GameConfig.Steinarten do
		local anzahl = Instance.new("IntValue")
		anzahl.Name = art.Id
		anzahl.Value = 0
		anzahl.Parent = inventar
	end

	local funde = Instance.new("Folder")
	funde.Name = "Funde"
	funde.Parent = inventar

	inventar.Parent = spieler

	-- Diese Werte gehören dem Spieler, damit Upgrades und Werkzeuge sie später ändern können.
	spieler:SetAttribute("Tragkraft", Abbau.Tragkraft)
	-- Zum Testen in Studio: unendlich großer Rucksack (siehe GameConfig.Test)
	if RunService:IsStudio() and GameConfig.Test.UnendlichTragen then
		spieler:SetAttribute("Tragkraft", 999999) -- so viel, dass es praktisch unendlich ist
	end
	spieler:SetAttribute("Kraft", Abbau.Kraft)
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

-- Wie viele Steine (alle Arten zusammen) trägt der Spieler gerade?
local function steineImInventar(inventar)
	local summe = 0
	for _, art in GameConfig.Steinarten do
		local anzahl = inventar:FindFirstChild(art.Id)
		if anzahl then
			summe += anzahl.Value
		end
	end
	return summe
end

----------------------------------------------------------------------
-- Blöcke: Größe merken, kleiner machen, verstecken, nachwachsen lassen
----------------------------------------------------------------------

-- Für jeden Block merken wir uns die volle Größe und Position.
local volleForm = {} -- [block] = { Groesse = ..., CFrame = ... }
-- Liegt in einem leeren Block-Platz gerade ein Fund? Dann wächst dort nichts nach.
local fundImPlatz = {} -- [block] = Fund-Modell

local function maxLeben(block)
	local art = GameConfig.steinart(block:GetAttribute("Steinart") or "Rohstein")
	return if art then art.Leben else 3
end

local function blockVorbereiten(block)
	if not block:IsA("BasePart") then
		return
	end
	volleForm[block] = { Groesse = block.Size, CFrame = block.CFrame }
	block:SetAttribute("Leben", maxLeben(block))
	block:SetAttribute("Abgebaut", false)
end

-- Je weniger Stein übrig ist, desto niedriger wird der Block. Die Unterseite bleibt liegen,
-- so sieht es aus, als würde man von oben in den Stein hineingraben.
local function blockFormAnpassen(block)
	local form = volleForm[block]
	local anteil = block:GetAttribute("Leben") / maxLeben(block)
	local hoehe = math.max(form.Groesse.Y * anteil, 0.2)
	local unten = form.CFrame * CFrame.new(0, -form.Groesse.Y / 2, 0)
	block.Size = Vector3.new(form.Groesse.X, hoehe, form.Groesse.Z)
	block.CFrame = unten * CFrame.new(0, hoehe / 2, 0)
end

local function blockVerstecken(block)
	block:SetAttribute("Abgebaut", true)
	block.Transparency = 1
	block.CanCollide = false
	block.CanQuery = false -- Maus und Klicks gehen jetzt durch den Block hindurch
	local klick = block:FindFirstChildOfClass("ClickDetector")
	if klick then
		klick.MaxActivationDistance = 0 -- nicht mehr anklickbar
	end
end

-- Steht gerade ein Spieler (oder liegt ein Fund) dort, wo der Block nachwachsen soll?
local function platzIstFrei(block)
	if fundImPlatz[block] and fundImPlatz[block].Parent then
		return false
	end
	local form = volleForm[block]
	for _, spieler in Players:GetPlayers() do
		local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
		if wurzel then
			local lokal = form.CFrame:PointToObjectSpace(wurzel.Position)
			local halb = form.Groesse / 2 + Vector3.new(2, 3, 2) -- etwas Abstand zum Körper
			if math.abs(lokal.X) < halb.X and math.abs(lokal.Y) < halb.Y and math.abs(lokal.Z) < halb.Z then
				return false
			end
		end
	end
	return true
end

local function blockNachwachsen(block)
	-- Warten, bis der Platz frei ist, dann den Block wieder voll machen
	while block.Parent and not platzIstFrei(block) do
		task.wait(3)
	end
	if not block.Parent then
		return
	end
	block:SetAttribute("Leben", maxLeben(block))
	blockFormAnpassen(block)
	block.Transparency = 0
	block.CanCollide = true
	block.CanQuery = true
	local klick = block:FindFirstChildOfClass("ClickDetector")
	if klick then
		klick.MaxActivationDistance = Abbau.Reichweite
	end
	block:SetAttribute("Abgebaut", false)
end

-- Die Grube wird von MapSetup gebaut. Je nachdem, welches Skript zuerst startet,
-- gibt es die Blöcke schon oder sie kommen gleich. Wir fangen beide Fälle ab.
for _, block in CollectionService:GetTagged(GameConfig.Tags.Steinvorkommen) do
	blockVorbereiten(block)
end
CollectionService:GetInstanceAddedSignal(GameConfig.Tags.Steinvorkommen):Connect(blockVorbereiten)

----------------------------------------------------------------------
-- Funde
----------------------------------------------------------------------

local fundeOrdner = Instance.new("Folder")
fundeOrdner.Name = "Funde"
fundeOrdner.Parent = workspace

-- Wählt zufällig einen Fund aus. Funde mit höherem Gewicht kommen öfter.
local function fundAuswuerfeln()
	local gesamt = 0
	for _, fund in GameConfig.Funde do
		gesamt += fund.Gewicht
	end
	local wurf = math.random() * gesamt
	for _, fund in GameConfig.Funde do
		wurf -= fund.Gewicht
		if wurf <= 0 then
			return fund
		end
	end
	return GameConfig.Funde[1]
end

local function fundAufheben(spieler, modell, fund)
	if not modell.Parent then
		return -- jemand anderes war schneller
	end
	local inventar = spieler:FindFirstChild("Inventar")
	local funde = inventar and inventar:FindFirstChild("Funde")
	if not funde then
		return
	end
	local anzahl = funde:FindFirstChild(fund.Id)
	if not anzahl then
		anzahl = Instance.new("IntValue")
		anzahl.Name = fund.Id
		anzahl.Parent = funde
	end
	anzahl.Value += 1
	modell:Destroy()
	meldung(spieler, fund.Name .. " eingesammelt! Verkaufen kannst du das später im Antiquitätenladen.")
end

local function fundErscheinen(spieler, block)
	local fund = fundAuswuerfeln()
	local form = volleForm[block]
	local boden = form.CFrame.Position - Vector3.new(0, form.Groesse.Y / 2, 0)
	local modell = FundModelle.erstellen(fund.Id, boden, fundeOrdner)
	CollectionService:AddTag(modell, GameConfig.Tags.Fund)
	fundImPlatz[block] = modell

	modell:FindFirstChildOfClass("ClickDetector").MouseClick:Connect(function(werKlickt)
		fundAufheben(werKlickt, modell, fund)
	end)

	meldung(spieler, "Du hast etwas gefunden: " .. fund.Name .. "! Klick drauf zum Aufheben.")

	-- Liegengelassene Funde verschwinden nach einer Weile wieder
	task.delay(Grube.FundVerschwindetNach, function()
		if modell.Parent then
			modell:Destroy()
		end
	end)
end

----------------------------------------------------------------------
-- Der eigentliche Abbau
----------------------------------------------------------------------

steinAbbauenEvent.OnServerEvent:Connect(function(spieler, block)
	-- 1. Ist das wirklich ein Block aus der Grube? (Der Client könnte irgendwas schicken.)
	if typeof(block) ~= "Instance" or not CollectionService:HasTag(block, GameConfig.Tags.Steinvorkommen) then
		return
	end
	if block:GetAttribute("Abgebaut") or not volleForm[block] then
		return
	end

	-- 2. Steht der Spieler nah genug dran?
	-- Wir messen bis zur Mitte des Blocks, der Klick zählt aber schon am Rand.
	-- Darum geben wir 5 Studs Spielraum dazu.
	local charakter = spieler.Character
	local wurzel = charakter and charakter:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return
	end
	if (wurzel.Position - block.Position).Magnitude > Abbau.Reichweite + 5 then
		meldung(spieler, "Zu weit weg! Geh näher ran.")
		return
	end

	-- 3. Ist die kurze Pause (Abklingzeit) vorbei?
	local jetzt = os.clock()
	if letzterSchlag[spieler] and jetzt - letzterSchlag[spieler] < Abbau.Abklingzeit then
		return
	end

	-- 4. Ist im Inventar noch Platz?
	local inventar = spieler:FindFirstChild("Inventar")
	local art = GameConfig.steinart(block:GetAttribute("Steinart") or "Rohstein")
	local zaehler = inventar and art and inventar:FindFirstChild(art.Id)
	if not zaehler then
		return
	end
	local tragkraft = spieler:GetAttribute("Tragkraft") or Abbau.Tragkraft
	local platz = tragkraft - steineImInventar(inventar)
	if platz <= 0 then
		meldung(spieler, "Inventar voll! Bring die Steine zur Werkbank.")
		return
	end

	-- Alles in Ordnung: zuschlagen!
	letzterSchlag[spieler] = jetzt
	local kraft = spieler:GetAttribute("Kraft") or Abbau.Kraft
	local leben = block:GetAttribute("Leben")
	-- Man bekommt nie mehr, als im Block steckt oder ins Inventar passt
	local abgeschlagen = math.min(kraft, leben, platz)

	zaehler.Value += abgeschlagen
	leben -= abgeschlagen
	block:SetAttribute("Leben", leben)

	if leben > 0 then
		blockFormAnpassen(block)
		return
	end

	-- Block ist leer: weg damit, vielleicht ein Fund, und später nachwachsen lassen
	blockVerstecken(block)
	local lage = Grube.Lagen[block:GetAttribute("Ebene") or 1]
	if lage and math.random() < lage.FundChance then
		fundErscheinen(spieler, block)
	end
	task.delay(Grube.NachwachsZeit, blockNachwachsen, block)
end)

print("[Server] Abbau bereit")
