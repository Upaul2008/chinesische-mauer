-- Abbau: Der Server entscheidet, ob ein Schlag in der Grube zählt, und gräbt die Kuhle.
--
-- Ablauf:
--   1. Der Client meldet über das RemoteEvent "SteinAbbauen": "Ich habe auf diese Stelle geklickt."
--   2. Der Server prüft: Liegt die Stelle in der Grube? Steht der Spieler nah genug dran?
--      Ist die kurze Pause (Abklingzeit) vorbei? Ist im Inventar noch Platz?
--   3. Wenn alles passt: Eine runde Kuhle wird aus dem Terrain gegraben. Je mehr "Kraft"
--      der Spieler hat, desto größer ist sie.
--   4. Der Server misst, wie viel Stein (und welche Steinart) weggegraben wurde, und
--      legt entsprechend viele Steine ins Inventar. Manchmal kommt dabei ein Fund zum Vorschein.
--   5. Nach einer Weile wächst die Stelle wieder zu (aber nie, während jemand drin steht).
--
-- Warum prüft der Server und nicht der Client? Was auf dem Client läuft, könnte ein
-- Schummler verändern. Was der Server entscheidet, gilt.
--
-- Das Inventar ist (für den Anfang) ein Ordner "Inventar" im Spieler:
--   Inventar.Rohstein, Inventar.Granit, Inventar.Marmor  (Zahlen, eine pro Steinart)
--   Inventar.Funde.Stiefel, Inventar.Funde.Schatztruhe, ...  (entstehen beim ersten Fund)
--   Inventar.Ziegel.Rohstein, Inventar.Ziegel.Granit, ...  (fertige Ziegel aus der Werkbank)
-- Speichern (DataStore) kommt in einem späteren Schritt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Fortschritt = require(script.Parent.Fortschritt)
local FundModelle = require(script.Parent.FundModelle)
local GrubeBau = require(script.Parent.Grube)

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

	-- Fertige Ziegel aus der Werkbank: auch eine Zahl pro Steinart (siehe Verarbeitung.server.luau)
	local ziegel = Instance.new("Folder")
	ziegel.Name = "Ziegel"
	for _, art in GameConfig.Steinarten do
		local anzahl = Instance.new("IntValue")
		anzahl.Name = art.Id
		anzahl.Value = 0
		anzahl.Parent = ziegel
	end
	ziegel.Parent = inventar

	inventar.Parent = spieler

	-- Die Werte Tragkraft, Kraft und Abklingzeit setzt src/server/Fortschritt.luau:
	-- Sie hängen von der Hacke in der Hand und vom Skilltree ab.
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
-- Nachwachsen: abgegrabene Stellen füllen sich nach einer Weile wieder
----------------------------------------------------------------------

local VOXEL = 4
local fundeOrdner -- wird weiter unten angelegt

-- Steht gerade ein Spieler dort, oder liegt dort ein Fund?
local function bereichIstFrei(bereich)
	local mitte = bereich.CFrame.Position
	local halb = bereich.Size / 2 + Vector3.new(2, 3, 2) -- etwas Abstand zum Körper
	local function drin(punkt)
		local d = punkt - mitte
		return math.abs(d.X) < halb.X and math.abs(d.Y) < halb.Y and math.abs(d.Z) < halb.Z
	end
	for _, spieler in Players:GetPlayers() do
		local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
		if wurzel and drin(wurzel.Position) then
			return false
		end
	end
	for _, fund in fundeOrdner:GetChildren() do
		if fund:IsA("Model") and drin(fund:GetPivot().Position) then
			return false
		end
	end
	return true
end

local function nachwachsen(bereich)
	task.wait(Grube.NachwachsZeit)
	while not bereichIstFrei(bereich) do
		task.wait(3)
	end
	GrubeBau.wiederherstellen(bereich)
end

----------------------------------------------------------------------
-- Funde
----------------------------------------------------------------------

fundeOrdner = Instance.new("Folder")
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

local function fundErscheinen(spieler, position)
	local fund = fundAuswuerfeln()
	local modell = FundModelle.erstellen(fund.Id, position, fundeOrdner)
	CollectionService:AddTag(modell, GameConfig.Tags.Fund)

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
-- Grube neu füllen, wenn sie zu großen Teilen leer gegraben ist
----------------------------------------------------------------------

local weggegraben = 0 -- Kubik-Studs, seit die Grube zuletzt gefüllt wurde
local fuelltGerade = false

local function grubeNeuFuellen()
	fuelltGerade = true
	for _, spieler in Players:GetPlayers() do
		meldung(spieler, "Die Grube wird in " .. Grube.NeuFuellenWarnung .. " Sekunden neu gefüllt!")
	end
	task.wait(Grube.NeuFuellenWarnung)

	-- Wer in der Grube steht, kommt nach oben an den Rand (sonst steckt er im Stein fest)
	local mitte = GameConfig.Zonen.Steinbruch.Position
	local rand = Vector3.new(mitte.X, 4, mitte.Z + GameConfig.Grube.Laenge / 2 + 6)
	for _, spieler in Players:GetPlayers() do
		local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
		if wurzel and GrubeBau.enthaelt(wurzel.Position) and wurzel.Position.Y < 1 then
			spieler.Character:PivotTo(CFrame.new(rand + Vector3.new(math.random(-8, 8), 0, 0)))
		end
	end
	-- Funde, die noch in der Grube liegen, verschwinden
	for _, fund in fundeOrdner:GetChildren() do
		fund:Destroy()
	end

	GrubeBau.fuellen()
	weggegraben = 0
	fuelltGerade = false
	for _, spieler in Players:GetPlayers() do
		meldung(spieler, "Die Grube ist wieder voll! Die seltenen Steine liegen jetzt woanders.")
	end
end

local function weggegrabenZaehlen(volumen)
	for _, menge in volumen do
		weggegraben += menge
	end
	if not fuelltGerade and Grube.NeuFuellenAb < 1 and weggegraben >= GrubeBau.steinVolumen() * Grube.NeuFuellenAb then
		task.spawn(grubeNeuFuellen)
	end
end

----------------------------------------------------------------------
-- Der eigentliche Abbau
----------------------------------------------------------------------

-- Angefangene Steine: Bruchteile, die noch keinen ganzen Stein ergeben, werden gemerkt.
local angefangen = {} -- [spieler] = { Rohstein = 0.4, ... }

Players.PlayerRemoving:Connect(function(spieler)
	angefangen[spieler] = nil
end)

steinAbbauenEvent.OnServerEvent:Connect(function(spieler, punkt)
	-- 1. Liegt die Stelle wirklich in der Grube? (Der Client könnte irgendwas schicken.)
	if typeof(punkt) ~= "Vector3" or not GrubeBau.enthaelt(punkt) then
		return
	end

	-- 2. Steht der Spieler nah genug dran?
	local charakter = spieler.Character
	local wurzel = charakter and charakter:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return
	end
	if (wurzel.Position - punkt).Magnitude > Abbau.Reichweite + 3 then
		meldung(spieler, "Zu weit weg! Geh näher ran.")
		return
	end

	-- 3. Ist die kurze Pause (Abklingzeit) vorbei?
	-- (etwas Spielraum, weil Nachrichten übers Internet nicht immer gleich schnell ankommen)
	local jetzt = os.clock()
	local abklingzeit = spieler:GetAttribute("Abklingzeit") or Abbau.Abklingzeit
	if letzterSchlag[spieler] and jetzt - letzterSchlag[spieler] < abklingzeit * 0.85 then
		return
	end

	-- 4. Ist im Inventar noch Platz?
	local inventar = spieler:FindFirstChild("Inventar")
	if not inventar then
		return
	end
	local tragkraft = spieler:GetAttribute("Tragkraft") or Abbau.Tragkraft
	local platz = tragkraft - steineImInventar(inventar)
	if platz <= 0 then
		meldung(spieler, "Inventar voll! Bring die Steine zur Werkbank.")
		return
	end
	letzterSchlag[spieler] = jetzt

	-- Kuhle graben. Doppelte Kraft = doppeltes Volumen, darum die Kubikwurzel beim Radius.
	local kraft = spieler:GetAttribute("Kraft") or Abbau.Kraft
	local radius = Abbau.Radius * kraft ^ (1 / 3)
	local bereich = GrubeBau.bereichUm(punkt, radius)

	local terrain = workspace.Terrain
	local materialVorher, fuellungVorher = terrain:ReadVoxels(bereich, VOXEL)
	terrain:FillBall(punkt, radius, Enum.Material.Air)
	local _, fuellungNachher = terrain:ReadVoxels(bereich, VOXEL)

	-- Messen, wie viel Stein von welcher Art weggegraben wurde
	local volumen = {} -- [Steinart-Id] = Kubik-Studs
	for x = 1, #fuellungVorher do
		for y = 1, #fuellungVorher[x] do
			for z = 1, #fuellungVorher[x][y] do
				local weg = fuellungVorher[x][y][z] - fuellungNachher[x][y][z]
				if weg > 0 then
					local art = GameConfig.steinartVonMaterial(materialVorher[x][y][z])
					if art then
						volumen[art.Id] = (volumen[art.Id] or 0) + weg * VOXEL ^ 3
					end
				end
			end
		end
	end

	-- Volumen in Steine umrechnen und ins Inventar legen (nie mehr, als hineinpasst)
	angefangen[spieler] = angefangen[spieler] or {}
	local rest = angefangen[spieler]
	local bekommen = 0
	for _, art in GameConfig.Steinarten do
		if volumen[art.Id] then
			rest[art.Id] = (rest[art.Id] or 0) + volumen[art.Id] / Abbau.VolumenProStein
			local ganze = math.min(math.floor(rest[art.Id]), platz)
			rest[art.Id] -= ganze
			platz -= ganze
			bekommen += ganze
			inventar[art.Id].Value += ganze
		end
	end

	-- Wurde überhaupt etwas weggegraben? Dann wächst die Stelle später wieder zu.
	if next(volumen) and Grube.Nachwachsen then
		task.spawn(nachwachsen, bereich)
	end

	weggegrabenZaehlen(volumen)

	-- Die Hacke nutzt sich bei jedem Schlag in den Stein ab
	if next(volumen) then
		local kaputt = Fortschritt.abnutzen(spieler)
		if kaputt then
			meldung(spieler, kaputt)
		end
	end

	-- Vielleicht kommt ein Fund zum Vorschein: pro Stein eine Chance, tiefer = öfter
	local lage = Grube.Lagen[GrubeBau.lageBei(punkt.Y)]
	local fundFaktor = spieler:GetAttribute("FundFaktor") or 1 -- Fähigkeit "Glückspilz"
	if bekommen > 0 and math.random() < lage.FundChance * fundFaktor * bekommen then
		fundErscheinen(spieler, punkt - Vector3.new(0, radius * 0.5, 0))
	end
end)

print("[Server] Abbau bereit")
