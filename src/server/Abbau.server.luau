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
local Statistik = require(script.Parent.Statistik) -- zählt mit für Aufträge und Erfolge
local Fortschritt = require(script.Parent.Fortschritt)
local FundModelle = require(script.Parent.FundModelle)
local GrubeBau = require(script.Parent.Grube)
local Grabmaschine = require(script.Parent.Grabmaschine)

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

local function nachwachsen(grube, bereich)
	task.wait(Grube.NachwachsZeit)
	while not bereichIstFrei(bereich) do
		task.wait(3)
	end
	grube:wiederherstellen(bereich)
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

local FUND_REICHWEITE = 28 -- Klick-Reichweite aus FundModelle.luau (20) plus Spielraum fürs Netz

local function fundAufheben(spieler, modell, fund)
	if not modell.Parent then
		return -- jemand anderes war schneller
	end
	-- Klicks prüft Roblox nicht selbst: Steht der Spieler wirklich in der Nähe?
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel or not ((modell:GetPivot().Position - wurzel.Position).Magnitude <= FUND_REICHWEITE) then
		return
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
	Statistik.zaehlen(spieler, "Funde", 1)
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

	-- Auf Handy und Tablet trifft man den Fund mit dem Finger kaum (ein Tippen in der Grube
	-- gräbt). Darum gibt es zusätzlich einen Knopf "Aufheben" (E oder antippen), sobald man nah dran ist.
	local griff = modell.PrimaryPart or modell:FindFirstChildWhichIsA("BasePart", true)
	if griff then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "Aufheben"
		prompt.ActionText = "Aufheben"
		prompt.ObjectText = fund.Name
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = griff
		prompt.Triggered:Connect(function(werDrueckt)
			fundAufheben(werDrueckt, modell, fund)
		end)
	end

	meldung(spieler, "Du hast etwas gefunden: " .. fund.Name .. "! Klick drauf oder drück E zum Aufheben.")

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

-- Jede Grube zählt für sich (jeder Steinbruch wird einzeln neu gefüllt)
local weggegraben = {} -- [grube] = Kubik-Studs, seit die Grube zuletzt gefüllt wurde
local fuelltGerade = {} -- [grube] = true

-- Wer ist gerade in oder an dieser Grube? (bekommt die Meldungen)
local function spielerBei(grube)
	local liste = {}
	for _, spieler in Players:GetPlayers() do
		local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
		if wurzel and (wurzel.Position * Vector3.new(1, 0, 1) - grube.Mitte * Vector3.new(1, 0, 1)).Magnitude < 90 then
			table.insert(liste, spieler)
		end
	end
	return liste
end

local function grubeNeuFuellen(grube)
	fuelltGerade[grube] = true
	local name = grube.Bruch.Name
	for _, spieler in spielerBei(grube) do
		meldung(spieler, name .. ": Die Grube wird in " .. Grube.NeuFuellenWarnung .. " Sekunden neu gefüllt!")
	end
	task.wait(Grube.NeuFuellenWarnung)

	-- Wer in der Grube steht, kommt nach oben an den Rand (sonst steckt er im Stein fest)
	local mitte = grube.Mitte
	local zurStrasse = if mitte.Z > 0 then -1 else 1 -- an den Rand auf der Seite der Hauptstraße
	local rand = Vector3.new(mitte.X, 4, mitte.Z + zurStrasse * (grube:lochGroesse().Z / 2 + 6))
	for _, spieler in Players:GetPlayers() do
		local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
		if wurzel and grube:enthaelt(wurzel.Position) and wurzel.Position.Y < 1 then
			spieler.Character:PivotTo(CFrame.new(rand + Vector3.new(math.random(-8, 8), 0, 0)))
		end
	end
	-- Funde und aufgestellte Leitern, die noch in der Grube sind, verschwinden
	for _, fund in fundeOrdner:GetChildren() do
		if fund:IsA("Model") and grube:enthaelt(fund:GetPivot().Position) then
			fund:Destroy()
		end
	end
	for _, leiter in GrubeBau.leiternOrdner():GetChildren() do
		if leiter:GetAttribute("Grube") == grube.Id then
			leiter:Destroy()
		end
	end

	grube:fuellen()
	weggegraben[grube] = 0
	fuelltGerade[grube] = false
	for _, spieler in spielerBei(grube) do
		meldung(spieler, name .. " ist wieder voll! Die seltenen Steine liegen jetzt woanders.")
	end
end

local function weggegrabenZaehlen(grube, volumen)
	weggegraben[grube] = weggegraben[grube] or 0
	for _, menge in volumen do
		weggegraben[grube] += menge
	end
	if not fuelltGerade[grube] and Grube.NeuFuellenAb < 1 and weggegraben[grube] >= grube:steinVolumen() * Grube.NeuFuellenAb then
		task.spawn(grubeNeuFuellen, grube)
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

-- Gräbt eine runde Kuhle bei "punkt" und legt die Steine ins Inventar des Spielers.
-- Gibt zurück: wie viele Steine er bekommen hat, und ob überhaupt Stein weggegraben wurde.
local function graben(spieler, grube, punkt, radius)
	local inventar = spieler:FindFirstChild("Inventar")
	if not inventar then
		return 0, false
	end
	local tragkraft = spieler:GetAttribute("Tragkraft") or Abbau.Tragkraft
	local platz = math.max(0, tragkraft - steineImInventar(inventar))

	local bereich = grube:bereichUm(punkt, radius)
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

	-- Volumen in Steine umrechnen und ins Inventar legen (nie mehr, als hineinpasst).
	-- Harter Stein (GameConfig.Steinarten, Haerte) braucht mehr Volumen für einen Stein.
	angefangen[spieler] = angefangen[spieler] or {}
	local rest = angefangen[spieler]
	local bekommen = 0
	local erhalten = {} -- [Steinart-Id] = so viele Steine gab es gerade (für Zwillingsschlag und Steinkenner)
	for _, art in GameConfig.Steinarten do
		if volumen[art.Id] then
			rest[art.Id] = math.min((rest[art.Id] or 0) + volumen[art.Id] / (Abbau.VolumenProStein * (art.Haerte or 1)), platz + 1)
			local ganze = math.min(math.floor(rest[art.Id]), platz)
			rest[art.Id] -= ganze
			platz -= ganze
			bekommen += ganze
			inventar[art.Id].Value += ganze
			Statistik.zaehlen(spieler, "Stein_" .. art.Id, ganze)
			erhalten[art.Id] = ganze
		end
	end
	-- Skilltree, Runen und Kräfte: manche Steine sind doppelt oder eine Sorte besser
	bekommen += Fortschritt.bonusSteine(spieler, inventar, erhalten, platz)

	-- Wurde überhaupt etwas weggegraben? Dann wächst die Stelle später wieder zu.
	local etwasWeg = next(volumen) ~= nil
	if etwasWeg and Grube.Nachwachsen then
		task.spawn(nachwachsen, grube, bereich)
	end
	weggegrabenZaehlen(grube, volumen)
	Statistik.zaehlen(spieler, "Steine", bekommen)

	-- Vielleicht kommt ein Fund zum Vorschein: pro Stein eine Chance, tiefer = öfter
	local lage = grube.Lagen[grube:lageBei(punkt.Y)]
	local fundFaktor = spieler:GetAttribute("FundFaktor") or 1 -- Fähigkeit "Glückspilz"
	if bekommen > 0 and math.random() < lage.FundChance * fundFaktor * bekommen then
		fundErscheinen(spieler, punkt - Vector3.new(0, math.min(radius, 4) * 0.5, 0))
	end

	return bekommen, etwasWeg
end

-- Ist das die eigene Grube, und ist der Steinbruch für den Spieler freigeschaltet?
-- mitWerkzeug = true: Ist das Werkzeug in der Hand stark genug für den harten Stein dort?
-- (Dynamit geht immer, darum prüft der Dynamit-Wurf das Werkzeug nicht.)
local function darfGraben(spieler, grube, mitWerkzeug)
	if grube.Parzelle ~= GameConfig.parzelleVon(spieler) then
		meldung(spieler, "Das ist nicht deine Grube! Deine Steinbrüche liegen auf deiner Parzelle (Fahne mit deinem Namen).")
		return false
	end
	if not GameConfig.steinbruchFrei(spieler, grube.Bruch) then
		meldung(spieler, grube.Bruch.Name .. " ist noch gesperrt. Schalte ihn am Zaun frei (" .. grube.Bruch.Preis .. " Gold).")
		return false
	end
	if mitWerkzeug then
		local reicht, noetig = GameConfig.werkzeugReicht(grube.Bruch, spieler:GetAttribute("Werkzeug") or "Faust")
		if not reicht then
			meldung(spieler, "Der Stein hier ist zu hart! Im " .. grube.Bruch.Name .. " brauchst du mindestens: " .. noetig.Name .. " (oder Dynamit).")
			return false
		end
	end
	return true
end

local letzteSchlagZahl = setmetatable({}, { __mode = "k" }) -- [spieler] = Zeit

steinAbbauenEvent.OnServerEvent:Connect(function(spieler, punkt)
	-- 1. Liegt die Stelle wirklich in einer Grube? (Der Client könnte irgendwas schicken.)
	local grube = typeof(punkt) == "Vector3" and GrubeBau.finden(punkt)
	if not grube or not darfGraben(spieler, grube, true) then
		return
	end

	-- 2. Steht der Spieler nah genug dran? (Jedes Werkzeug hat seine eigene Reichweite.)
	local charakter = spieler.Character
	local wurzel = charakter and charakter:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return
	end
	-- Werkzeug weggepackt? Beim Graben automatisch wieder in die Hand nehmen.
	if spieler:GetAttribute("WerkzeugWeg") then
		Fortschritt.wegpacken(spieler, false)
	end
	-- Grabmaschine: gebohrt wird nur aus der Kabine. Wer daneben steht, steigt automatisch ein.
	local inDerHand = GameConfig.werkzeug(spieler:GetAttribute("Werkzeug") or "")
	if inDerHand and inDerHand.Art == "Maschine" and not Grabmaschine.sitztDrin(spieler) then
		local _, text = Grabmaschine.rufen(spieler, inDerHand)
		meldung(spieler, text)
		return
	end
	local reichweite = spieler:GetAttribute("Reichweite") or Abbau.Reichweite
	if not ((wurzel.Position - punkt).Magnitude <= reichweite + 4) then -- so herum fällt auch NaN durch
		meldung(spieler, "Zu weit weg! Geh näher ran.")
		return
	end

	-- 3. Ist die kurze Pause (Abklingzeit) vorbei?
	-- (etwas Spielraum, weil Nachrichten übers Internet nicht immer gleich schnell ankommen)
	local jetzt = os.clock()
	-- Bei Regen ist der Stein nass und schwerer abzubauen (siehe src/shared/WetterConfig.luau)
	local abklingzeit = (spieler:GetAttribute("Abklingzeit") or Abbau.Abklingzeit) * (workspace:GetAttribute("WetterAbbauFaktor") or 1)
	if letzterSchlag[spieler] and jetzt - letzterSchlag[spieler] < abklingzeit * 0.8 then
		return
	end

	-- 4. Ist im Inventar noch Platz?
	local inventar = spieler:FindFirstChild("Inventar")
	if not inventar then
		return
	end
	local tragkraft = spieler:GetAttribute("Tragkraft") or Abbau.Tragkraft
	if tragkraft - steineImInventar(inventar) <= 0 then
		meldung(spieler, "Inventar voll! Bring die Steine zur Werkbank.")
		return
	end
	letzterSchlag[spieler] = jetzt
	-- Für die Mitspieler: "schlägt gerade zu" (WerkzeugAnimation.client.luau). Beim Bohrer reicht es
	-- ein paar Mal pro Sekunde.
	if jetzt - (letzteSchlagZahl[spieler] or 0) > 0.2 then
		letzteSchlagZahl[spieler] = jetzt
		spieler:SetAttribute("SchlagZahl", ((spieler:GetAttribute("SchlagZahl") or 0) + 1) % 1000)
	end

	-- Kuhle graben. Den Radius bestimmt das Werkzeug in der Hand (siehe Fortschritt.luau).
	local radius = spieler:GetAttribute("Radius") or Abbau.Radius
	local _, etwasWeg = graben(spieler, grube, punkt, radius)

	-- Das Werkzeug nutzt sich bei jedem Schlag in den Stein ab
	if etwasWeg then
		local kaputt = Fortschritt.abnutzen(spieler)
		if kaputt then
			meldung(spieler, kaputt)
		end
	end
end)

----------------------------------------------------------------------
-- Dynamit: Stange fällt auf die Stelle, zischt kurz und sprengt ein großes Loch
----------------------------------------------------------------------

local Dynamit = GameConfig.Dynamit
local dynamitEvent = neuesRemoteEvent(GameConfig.Remotes.DynamitWerfen)
local letzterWurf = {} -- [spieler] = Zeit, damit man nicht 20 Stangen auf einmal wirft

local function dynamitStange(position)
	local stange = Instance.new("Part")
	stange.Name = "Dynamit"
	stange.Shape = Enum.PartType.Cylinder
	stange.Size = Vector3.new(1.4, 0.5, 0.5)
	stange.CFrame = CFrame.new(position + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90))
	stange.Color = Color3.fromRGB(200, 40, 35)
	stange.Material = Enum.Material.SmoothPlastic
	stange.Anchored = true
	stange.CanCollide = false
	stange.CanQuery = false
	stange.Parent = workspace

	-- Die Zündschnur sprüht Funken
	local funken = Instance.new("ParticleEmitter")
	funken.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(255, 120, 40))
	funken.LightEmission = 1
	funken.Size = NumberSequence.new(0.25, 0)
	funken.Lifetime = NumberRange.new(0.2, 0.5)
	funken.Speed = NumberRange.new(4, 8)
	funken.SpreadAngle = Vector2.new(60, 60)
	funken.Rate = 60
	funken.EmissionDirection = Enum.NormalId.Right -- nach oben, weil die Stange gedreht ist
	funken.Parent = stange

	local licht = Instance.new("PointLight")
	licht.Color = Color3.fromRGB(255, 170, 80)
	licht.Range = 8
	licht.Parent = stange
	return stange
end

dynamitEvent.OnServerEvent:Connect(function(spieler, punkt)
	local grube = typeof(punkt) == "Vector3" and GrubeBau.finden(punkt)
	if not grube then
		meldung(spieler, "Dynamit nur in der Grube!")
		return
	end
	if not darfGraben(spieler, grube) then
		return
	end
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel or not ((wurzel.Position - punkt).Magnitude <= Dynamit.Wurfweite + 4) then
		meldung(spieler, "So weit kannst du nicht werfen.")
		return
	end
	local jetzt = os.clock()
	if letzterWurf[spieler] and jetzt - letzterWurf[spieler] < 0.8 then
		return
	end
	if not Fortschritt.dynamitNehmen(spieler) then
		meldung(spieler, "Du hast kein Dynamit. Kauf welches im Werkzeugladen!")
		return
	end
	letzterWurf[spieler] = jetzt

	local stange = dynamitStange(punkt)
	task.delay(Dynamit.Zuendzeit, function()
		stange:Destroy()
		-- Sichtbarer Knall, der niemandem schadet und nichts kaputt macht (das Loch graben wir selbst)
		local knall = Instance.new("Explosion")
		knall.Position = punkt
		knall.BlastRadius = Dynamit.Radius
		knall.BlastPressure = 0
		knall.DestroyJointRadiusPercent = 0
		knall.ExplosionType = Enum.ExplosionType.NoCraters
		knall.Parent = workspace
		if not spieler.Parent then
			return
		end
		-- Fähigkeit "Sprengmeister" und Upgrade "Pulverfass" machen das Loch größer
		local bekommen = graben(spieler, grube, punkt, Dynamit.Radius * math.min(2.5, spieler:GetAttribute("DynamitRadius") or 1))
		meldung(spieler, "BUMM! +" .. bekommen .. " Steine" .. (if bekommen == 0 then " (Inventar voll?)" else ""))
	end)
end)

Players.PlayerRemoving:Connect(function(spieler)
	letzterWurf[spieler] = nil
end)

print("[Server] Abbau bereit")
