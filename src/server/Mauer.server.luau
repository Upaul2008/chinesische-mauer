-- Mauer (Server): Ziegel auf die Mauer setzen und dafür Gold bekommen.
--
-- Ablauf:
--   1. Der nächste freie Platz auf der Mauer leuchtet weiß. Dort steht "Ziegel setzen".
--   2. Drückt der Spieler E, nimmt der Server den wertvollsten Ziegel aus
--      Inventar.Ziegel, legt ihn auf den Platz und gibt Gold (Wert der Steinart).
--   3. Hält der Spieler R gedrückt ("Alle setzen"), werden alle Ziegel nacheinander gesetzt.
--   4. Danach springt das Leuchten zum nächsten freien Platz.
--
-- Die Mauer ist (fast) endlos: Sie wächst Abschnitt für Abschnitt nach Osten.
-- Die Plätze ("Slots") des aktuellen Abschnitts baut MauerSlots.luau.
-- Reihenfolge: Lage 1 zuerst (ganz unten), in jeder Lage von West nach Ost,
-- quer über die ganze Dicke der Mauer. Ist ein Abschnitt voll, kommt sofort der nächste.
--
-- Weite Wege: Am Anfang der Mauer steht ein Wegweiser "Zum Bauende reisen", am Bauende
-- einer "Zurück zum Mauer-Anfang". Wer im eigenen Auto sitzt, reist mit Auto.
-- Über dem Bauende steht ein Lichtstrahl, den man von weitem sieht.
--
-- Gold liegt in player.leaderstats.Gold. "leaderstats" ist ein besonderer Name:
-- Roblox zeigt alles darin automatisch in der Spielerliste.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Statistik = require(script.Parent.Statistik) -- zählt mit für Aufträge und Erfolge
local MauerSlots = require(script.Parent.MauerSlots) -- Reihenfolge der Plätze und Ziegel-Aussehen
local MauerConfig = GameConfig.Mauer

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

local ziegelGesetztEvent = neuesRemoteEvent(GameConfig.Remotes.ZiegelGesetzt)
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung) -- kurze Hinweise oben rechts

local function meldung(spieler, text)
	meldungEvent:FireClient(spieler, text)
end

----------------------------------------------------------------------
-- Gold (leaderstats)
----------------------------------------------------------------------

local function spielerVorbereiten(spieler)
	if spieler:FindFirstChild("leaderstats") then
		return
	end
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats" -- genau so geschrieben, sonst zeigt Roblox es nicht an

	local gold = Instance.new("IntValue")
	gold.Name = "Gold"
	gold.Value = 0
	gold.Parent = leaderstats

	leaderstats.Parent = spieler
end

Players.PlayerAdded:Connect(spielerVorbereiten)
for _, spieler in Players:GetPlayers() do
	spielerVorbereiten(spieler)
end

----------------------------------------------------------------------
-- Die Plätze auf der Mauer (Reihenfolge und Bauen stehen in MauerSlots.luau)
----------------------------------------------------------------------

local function naechsterFreierSlot()
	return MauerSlots.naechsterSlot()
end

----------------------------------------------------------------------
-- Das Ziel: ein unsichtbares Teil, das immer auf dem nächsten freien Platz sitzt
-- und die Knöpfe "Ziegel setzen" (E) und "Alle setzen" (R halten) trägt.
----------------------------------------------------------------------

local ziel = Instance.new("Part")
ziel.Name = "MauerZiel"
ziel.Size = Vector3.new(0.2, 0.2, 0.2)
ziel.Anchored = true
ziel.CanCollide = false
ziel.CanQuery = false
ziel.CanTouch = false
ziel.Transparency = 1
ziel.Parent = workspace

local setzenPrompt = Instance.new("ProximityPrompt")
setzenPrompt.Name = "ZiegelSetzen"
setzenPrompt.ActionText = "Ziegel setzen"
setzenPrompt.ObjectText = "Mauer"
setzenPrompt.KeyboardKeyCode = Enum.KeyCode.E
setzenPrompt.HoldDuration = 0
setzenPrompt.MaxActivationDistance = MauerConfig.Reichweite
setzenPrompt.RequiresLineOfSight = false
setzenPrompt.Enabled = false
setzenPrompt.Parent = ziel

local alleSetzenPrompt = Instance.new("ProximityPrompt")
alleSetzenPrompt.Name = "AlleSetzen"
alleSetzenPrompt.ActionText = "Alle setzen"
alleSetzenPrompt.ObjectText = "Mauer"
alleSetzenPrompt.KeyboardKeyCode = Enum.KeyCode.R
alleSetzenPrompt.HoldDuration = MauerConfig.AlleSetzenHalten
alleSetzenPrompt.MaxActivationDistance = MauerConfig.Reichweite
alleSetzenPrompt.RequiresLineOfSight = false
alleSetzenPrompt.UIOffset = Vector2.new(0, 70) -- unter dem ersten Knopf, nicht darüber
alleSetzenPrompt.Enabled = false
alleSetzenPrompt.Parent = ziel

local markierterSlot = nil -- der Platz, der gerade weiß leuchtet

-- Rahmen eines Platzes: weiß und dick für den nächsten Platz, sonst gelb wie in MapSetup
local function rahmenFaerben(slot, istNaechster)
	local rahmen = slot:FindFirstChildWhichIsA("SelectionBox")
	if not rahmen then
		return
	end
	if istNaechster then
		rahmen.Color3 = Color3.new(1, 1, 1)
		rahmen.LineThickness = 0.08
		rahmen.Transparency = 0
	else
		rahmen.Color3 = Color3.fromRGB(255, 220, 60)
		rahmen.LineThickness = 0.04
		-- Die aktuelle Lage leuchtet kräftig, höhere Lagen blass
		local aktuelleLage = if markierterSlot then markierterSlot:GetAttribute("Lage") else 1
		rahmen.Transparency = if slot:GetAttribute("Lage") == aktuelleLage then 0 else 0.7
	end
end

local function zielAktualisieren()
	local slot = naechsterFreierSlot()
	local alteLage = if markierterSlot then markierterSlot:GetAttribute("Lage") else nil

	if markierterSlot and markierterSlot ~= slot and not markierterSlot:GetAttribute("Belegt") then
		rahmenFaerben(markierterSlot, false)
	end
	markierterSlot = slot

	if not slot then
		setzenPrompt.Enabled = false
		alleSetzenPrompt.Enabled = false
		return
	end

	ziel.CFrame = slot.CFrame
	setzenPrompt.Enabled = true
	alleSetzenPrompt.Enabled = true
	rahmenFaerben(slot, true)

	-- Neue Lage angefangen: ihre Rahmen kräftig leuchten lassen
	local neueLage = slot:GetAttribute("Lage")
	if neueLage ~= alteLage then
		for _, andererSlot in MauerSlots.aktuelleSlots() do
			if andererSlot ~= slot and not andererSlot:GetAttribute("Belegt") then
				rahmenFaerben(andererSlot, false)
			end
		end
	end
end

zielAktualisieren()

-- Die Mauer wurde neu aufgebaut (Spielstand geladen oder Rebirth):
-- nächsten freien Platz suchen und die Rahmen der aktuellen Lage neu färben.
MauerSlots.Geladen.Event:Connect(function()
	markierterSlot = nil
	zielAktualisieren()
end)

----------------------------------------------------------------------
-- Weite Wege: Reisen zwischen Mauer-Anfang und Bauende, Lichtstrahl über dem Bauende
----------------------------------------------------------------------

local Strecke = GameConfig.MauerStrecke
local letzteReise = {} -- [spieler] = os.clock() der letzten Reise (gegen Doppeldrücken)
local reiseOrdner = Instance.new("Folder")
reiseOrdner.Name = "MauerReise"
reiseOrdner.Parent = workspace

local function wegweiser(name, position, actionText)
	local modell = Instance.new("Model")
	modell.Name = name
	modell.Parent = reiseOrdner

	local pfahl = Instance.new("Part")
	pfahl.Name = "Pfahl"
	pfahl.Size = Vector3.new(1, 7, 1)
	pfahl.Position = position + Vector3.new(0, 3.5, 0)
	pfahl.Anchored = true
	pfahl.Color = Color3.fromRGB(120, 30, 30)
	pfahl.Material = Enum.Material.Wood
	pfahl.Parent = modell
	modell.PrimaryPart = pfahl

	local brett = Instance.new("Part")
	brett.Name = "Brett"
	brett.Size = Vector3.new(0.3, 1.6, 5) -- quer zur Straße, damit man es beim Fahren lesen kann
	brett.CFrame = CFrame.new(position + Vector3.new(0, 6, 0))
	brett.Anchored = true
	brett.CanCollide = false
	brett.Color = Color3.fromRGB(230, 190, 90)
	brett.Material = Enum.Material.Wood
	brett.Parent = modell

	local schild = Instance.new("SurfaceGui")
	schild.Face = Enum.NormalId.Left
	schild.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	schild.PixelsPerStud = 40
	schild.Parent = brett
	local textFeld = Instance.new("TextLabel")
	textFeld.Size = UDim2.fromScale(1, 1)
	textFeld.BackgroundTransparency = 1
	textFeld.Font = Enum.Font.GothamBold
	textFeld.TextScaled = true
	textFeld.TextColor3 = Color3.fromRGB(80, 30, 20)
	textFeld.Text = actionText
	textFeld.Parent = schild
	local vorne = schild:Clone()
	vorne.Face = Enum.NormalId.Right
	vorne.Parent = brett

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.ObjectText = "Wegweiser"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 14 -- weit genug, dass es auch aus dem Auto klappt
	prompt.RequiresLineOfSight = false
	prompt.Parent = pfahl
	return modell, prompt
end

-- Wegweiser am Anfang der Mauer, südlich der Straße
local startPunkt = Vector3.new(Strecke.StartX - 14, 0, 12)
local _, zumEndePrompt = wegweiser("ZumBauende", startPunkt, "Zum Bauende reisen")
local endPfahl, zumAnfangPrompt = wegweiser("ZumAnfang", startPunkt, "Zurück zum Anfang")

-- Lichtstrahl über dem Bauende: so findet man es auch von weitem
local strahl = Instance.new("Part")
strahl.Name = "BauendeStrahl"
strahl.Shape = Enum.PartType.Cylinder
strahl.Size = Vector3.new(120, 1.5, 1.5) -- Zylinder: X ist die Länge
strahl.Anchored = true
strahl.CanCollide = false
strahl.CanQuery = false
strahl.CanTouch = false
strahl.CastShadow = false
strahl.Material = Enum.Material.Neon
strahl.Color = Color3.fromRGB(255, 230, 120)
strahl.Transparency = 0.55
strahl.Parent = reiseOrdner

local function reisePunkteAktualisieren()
	local ende = MauerSlots.bauEnde()
	local obenY = Strecke.FundamentHoehe + Strecke.HoeheInZiegeln * GameConfig.ZiegelGroesse.Y + 2
	strahl.CFrame = CFrame.new(ende.X, obenY + 60, Strecke.MitteZ) * CFrame.Angles(0, 0, math.rad(90))
	-- Den Rückweg-Wegweiser gibt es nur, wenn das Bauende weit weg vom Anfang ist
	local weit = ende.X - Strecke.StartX > 80
	endPfahl:PivotTo(CFrame.new(ende.X - 6, 3.5, 12))
	endPfahl.Parent = if weit then reiseOrdner else nil
	zumEndePrompt.Enabled = weit
	zumAnfangPrompt.Enabled = weit
end

-- Spieler (oder sein Auto, wenn er drin sitzt) an eine Stelle auf der Straße bringen.
-- boden = Stelle auf der Straße, Blick nach Osten.
local function reisen(spieler, boden)
	local jetzt = os.clock()
	if letzteReise[spieler] and jetzt - letzteReise[spieler] < 2 then
		return
	end
	letzteReise[spieler] = jetzt

	local figur = spieler.Character
	local humanoid = figur and figur:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	-- Die Umgebung am Ziel vorher laden lassen (wichtig, wenn "Streaming" an ist)
	pcall(function()
		spieler:RequestStreamAroundAsync(boden.Position, 3)
	end)

	local sitz = humanoid.SeatPart
	-- Das Fahrzeug ist das Modell mit dem Attribut "Besitzer" (siehe Fahrzeuge.server.luau)
	local auto = sitz and sitz:FindFirstAncestorWhichIsA("Model")
	while auto and auto:GetAttribute("Besitzer") == nil do
		auto = auto:FindFirstAncestorWhichIsA("Model")
	end
	if auto and auto:GetAttribute("Besitzer") == spieler.UserId then
		-- Mit dem eigenen Auto reisen (Fahrspur südlich der Mittellinie)
		auto:PivotTo(boden * CFrame.new(4, 1.3, 0))
		for _, teil in auto:GetDescendants() do
			if teil:IsA("BasePart") then
				teil.AssemblyLinearVelocity = Vector3.zero
				teil.AssemblyAngularVelocity = Vector3.zero
			end
		end
	else
		if sitz then
			humanoid.Sit = false
			local schweiss = sitz:FindFirstChild("SeatWeld")
			if schweiss then
				schweiss:Destroy()
			end
		end
		-- Zu Fuß: an den Straßenrand direkt neben der Mauer
		figur:PivotTo(boden * CFrame.new(-6, 3, 0))
	end
end

-- Blick nach Osten: Roblox schaut entlang -Z, darum um 90° drehen
local function strassenPunkt(x)
	return CFrame.new(x, 0.2, 0) * CFrame.Angles(0, math.rad(-90), 0)
end

zumEndePrompt.Triggered:Connect(function(spieler)
	reisen(spieler, strassenPunkt(MauerSlots.bauEnde().X - 8))
	meldung(spieler, "Willkommen am Bauende! Zurück geht's am Wegweiser.")
end)

-- Knopf "Zum Bauende" im Bild (Taste M, auf dem Handy ein runder Knopf): von überall aus reisen.
-- Siehe src/client/Meilensteine.client.luau. Kurze Abklingzeit, damit niemand dauernd springt.
local MeilensteinConfig = require(ReplicatedStorage.Shared.MeilensteinConfig)
local knopfReiseEvent = neuesRemoteEvent(MeilensteinConfig.ReiseRemote)
local letzteKnopfReise = {} -- [spieler] = os.clock()
knopfReiseEvent.OnServerEvent:Connect(function(spieler)
	local jetzt = os.clock()
	local rest = MeilensteinConfig.ReiseAbklingzeit - (jetzt - (letzteKnopfReise[spieler] or -math.huge))
	if rest > 0 then
		meldung(spieler, "Gleich wieder! Noch " .. math.ceil(rest) .. " Sekunden.")
		return
	end
	-- Nur an der Mauer und erst ab ein paar fertigen Abschnitten (sonst eine Abkürzung vom Steinbruch)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel or wurzel.Position.X < Strecke.StartX - MeilensteinConfig.ReiseAbstandVorMauer then
		meldung(spieler, "Zum Bauende reisen geht nur an der Mauer.")
		return
	end
	if MauerSlots.fertigeAbschnitte() < MeilensteinConfig.ReiseAbAbschnitten then
		meldung(spieler, "Zum Bauende reisen geht ab " .. MeilensteinConfig.ReiseAbAbschnitten .. " fertigen Abschnitten.")
		return
	end
	letzteKnopfReise[spieler] = jetzt
	reisen(spieler, strassenPunkt(MauerSlots.bauEnde().X - 8))
	meldung(spieler, "Willkommen am Bauende!")
end)
Players.PlayerRemoving:Connect(function(spieler)
	letzteKnopfReise[spieler] = nil
end)

zumAnfangPrompt.Triggered:Connect(function(spieler)
	reisen(spieler, strassenPunkt(Strecke.StartX - 24))
end)

MauerSlots.Geladen.Event:Connect(reisePunkteAktualisieren)
reisePunkteAktualisieren()

----------------------------------------------------------------------
-- Einen Ziegel setzen
----------------------------------------------------------------------

-- Der wertvollste Ziegel, den der Spieler dabeihat (oder nil).
-- Veredelte Ziegel von der Werkbank (z. B. "Granit_Poliert") zählen mit ihrem Faktor.
-- Gibt zurück: Steinart, die Zahl im Inventar, Gold-Faktor der Veredelung (1 = normal)
local function besterZiegel(spieler)
	local inventar = spieler:FindFirstChild("Inventar")
	local ziegel = inventar and inventar:FindFirstChild("Ziegel")
	if not ziegel then
		return nil, nil, 1
	end
	local beste, besteAnzahl, besterFaktor = nil, nil, 1
	-- Upgrade "Meisterliche Veredelung" am Veredelungstisch: veredelte Ziegel bringen noch mehr
	local extra = spieler:GetAttribute("VeredelGold") or 0
	local function pruefen(art, name, faktor)
		local anzahl = ziegel:FindFirstChild(name)
		if anzahl and anzahl.Value > 0 and (not beste or art.Wert * faktor > beste.Wert * besterFaktor) then
			beste, besteAnzahl, besterFaktor = art, anzahl, faktor
		end
	end
	for _, art in GameConfig.Steinarten do
		pruefen(art, art.Id, 1)
		for _, veredelung in GameConfig.Verarbeitung.Veredelungen do
			pruefen(art, GameConfig.ziegelName(art.Id, veredelung.Id), veredelung.Faktor + extra)
		end
	end
	return beste, besteAnzahl, besterFaktor
end

local function ziegelAnzahl(spieler)
	local inventar = spieler:FindFirstChild("Inventar")
	local ziegel = inventar and inventar:FindFirstChild("Ziegel")
	local summe = 0
	for _, anzahl in if ziegel then ziegel:GetChildren() else {} do
		if anzahl:IsA("IntValue") then
			summe += anzahl.Value
		end
	end
	return summe
end

local function spielerPosition(spieler)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	return wurzel and wurzel.Position
end

local goldRest = {} -- [spieler] = angefangenes Gold (Bruchteile vom Gold-Bonus)

-- Setzt einen Ziegel. Gibt true zurück, wenn es geklappt hat.
local function einenZiegelSetzen(spieler)
	if not naechsterFreierSlot() then
		return false
	end

	local art, anzahl, veredelungsFaktor = besterZiegel(spieler)
	if not art then
		meldung(spieler, "Du hast keine Ziegel. Bring Steine zur Werkbank!")
		return false
	end

	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if not gold then
		return false
	end

	-- Gold mit Bonus aus dem Skilltree ("Goldene Kelle"). Bruchteile werden gesammelt,
	-- damit auch bei billigen Ziegeln der Bonus nach und nach dazukommt.
	-- Veredelte Ziegel (poliert, verzaubert) bringen mehr.
	local betrag = art.Wert * veredelungsFaktor * (spieler:GetAttribute("GoldFaktor") or 1)
	-- Skilltree "Glückskelle": manchmal bringt ein Ziegel fünfmal so viel Gold
	if math.random() < (spieler:GetAttribute("Glueckskelle") or 0) then
		betrag *= 5
		Statistik.zaehlen(spieler, "Glueckstreffer", 1)
	end
	betrag += goldRest[spieler] or 0
	local ganze = math.floor(betrag)
	goldRest[spieler] = betrag - ganze

	-- Erst abziehen und belegen, dann zeigen (so kann nichts doppelt passieren)
	anzahl.Value -= 1
	gold.Value += ganze
	local slot, abschnittFertig = MauerSlots.setzen(art, true)

	ziegelGesetztEvent:FireClient(spieler, slot.Position, ganze, art.Id)
	Statistik.zaehlen(spieler, "Gesetzt", 1)
	Statistik.zaehlen(spieler, "GoldVerdient", ganze)
	if abschnittFertig then
		Statistik.zaehlen(spieler, "Abschnitte", 1)
	end
	if abschnittFertig then
		markierterSlot = nil -- neuer Abschnitt: Rahmen neu färben
		local ziel = GameConfig.rebirthZiel(spieler:GetAttribute("Rebirths") or 0)
		local text = "Abschnitt " .. abschnittFertig .. " ist fertig! Der nächste wird angebaut."
		if abschnittFertig == ziel then
			text = "Abschnitt " .. abschnittFertig .. " ist fertig! Die Mauer ist lang genug für den Rebirth. Am Rebirth-Altar siehst du, was noch fehlt."
		elseif abschnittFertig % GameConfig.MauerStrecke.TurmAlle == 0 then
			text = "Abschnitt " .. abschnittFertig .. " ist fertig, ein Wachturm steht! Weiter geht's."
		end
		meldung(spieler, text)
		MauerSlots.AbschnittFertig:Fire(spieler, abschnittFertig) -- Meilensteine feiern
	end
	zielAktualisieren()
	if abschnittFertig then
		reisePunkteAktualisieren()
	end
	return true
end

setzenPrompt.Triggered:Connect(function(spieler)
	einenZiegelSetzen(spieler)
end)

-- "Alle setzen": Ziegel nacheinander setzen, bis keine mehr da sind oder die Mauer voll ist
local setztGerade = {} -- [spieler] = true, solange "Alle setzen" läuft


alleSetzenPrompt.Triggered:Connect(function(spieler)
	if setztGerade[spieler] then
		return
	end
	setztGerade[spieler] = true

	local vorher = ziegelAnzahl(spieler)
	local gesetzt = 0
	local goldVorher = spieler.leaderstats.Gold.Value
	local startPunkt = spielerPosition(spieler)
	while spieler.Parent and einenZiegelSetzen(spieler) do
		gesetzt += 1
		task.wait(spieler:GetAttribute("ZeitProZiegel") or MauerConfig.ZeitProZiegel)
		-- Wer weggeht, hört auf zu bauen. Gemessen wird, wie weit man vom Startpunkt weggelaufen ist,
		-- nicht der Abstand zum nächsten Platz: Der wandert beim Bauen ja selbst nach Osten weiter.
		local jetzt = spielerPosition(spieler)
		if not jetzt or not startPunkt or (jetzt - startPunkt).Magnitude > MauerConfig.Reichweite then
			break
		end
	end

	if spieler.Parent and gesetzt > 0 then
		local verdient = spieler.leaderstats.Gold.Value - goldVorher
		local rest = vorher - gesetzt
		local text = gesetzt .. " Ziegel gesetzt, +" .. verdient .. " Gold!"
		if rest > 0 then
			text ..= " (" .. rest .. " übrig)"
		end
		meldung(spieler, text)
	end
	setztGerade[spieler] = nil
end)

Players.PlayerRemoving:Connect(function(spieler)
	setztGerade[spieler] = nil
	goldRest[spieler] = nil
	letzteReise[spieler] = nil
end)

print("[Server] Mauer bereit")
