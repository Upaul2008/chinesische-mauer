-- Fahrzeuge (Server): Fahrzeughändler, Fahrzeuge rufen, einsteigen.
--
-- Ablauf:
--   1. Vor dem Fahrzeughändler erscheint "Einkaufen" (E). Dann geht beim Spieler das Händler-Fenster auf.
--   2. Der Client schickt über "FahrzeugAktion":
--        "Kaufen", Id     -> Fahrzeug kaufen (nur direkt am Händler)
--        "Rufen", Id      -> Fahrzeug neben dir hinstellen (überall auf der Karte; ohne Id: das ausgewählte)
--        "Wegschicken"    -> dein Fahrzeug verschwindet wieder
--        "Upgrade", Id    -> Wagen-Upgrade kaufen (Ladefläche, Zugtiere, Räder; nur direkt am Händler)
--        "Daten"          -> "Schick mir bitte meine Fahrzeug-Daten"
--   3. Jeder Spieler hat höchstens ein Fahrzeug auf der Karte (Ordner workspace.Fahrzeuge).
--   4. Steigt der Besitzer ein, übernimmt sein Computer die Physik des Fahrzeugs.
--      Gefahren wird dann vom Client (src/client/Fahrzeuge.client.luau), damit es ohne Verzögerung lenkt.
--   5. Beladen und Abladen (Taste B hinten am Fahrzeug, Einstellungen in GameConfig.Beladen):
--        - Irgendwo auf der Karte: "Beladen". Deine Rohsteine fliegen einer nach dem anderen
--          auf die Ladefläche und bleiben dort sichtbar liegen.
--        - Nah an der Werkstatt in der Stadt: "Abladen". Die Steine fliegen zurück zu dir ins Inventar.
--        - Abladestelle (gelbes Feld auf der Straße vor der Werkstatt): Hält das Fahrzeug dort an,
--          wird es von selbst ausgeladen. Kein Knopf nötig.
--      Wie viel auf die Ladefläche passt, hängt vom Fahrzeug und vom Upgrade "Größere Ladefläche" ab.
--          (Dabei darfst du mehr haben als deine Tragkraft, du bringst sie ja direkt in die Werkstatt.)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Pruefen = require(ReplicatedStorage.Shared.Pruefen)
local Bremse = require(script.Parent.Bremse)
local FahrzeugModelle = require(script.Parent.FahrzeugModelle)
local FahrzeugBesitz = require(script.Parent.FahrzeugBesitz)
local Fortschritt = require(script.Parent.Fortschritt)
local Kollision = require(script.Parent.Kollision)

-- Fahrzeuge stoßen nicht mit anderen Fahrzeugen und nicht mit Spielern zusammen
Kollision.einrichten()

local Fahren = GameConfig.Fahren
local REICHWEITE = 22 -- so nah (in Studs) muss man zum Kaufen an der Theke oder einem Wagen stehen

----------------------------------------------------------------------
-- RemoteEvents und Vorlagen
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

local aktionEvent = neuesRemoteEvent(Fahren.RemoteAktion)
local datenEvent = neuesRemoteEvent(Fahren.RemoteDaten)
local meldungEvent = neuesRemoteEvent(GameConfig.Remotes.AbbauMeldung)
local flugEvent = neuesRemoteEvent(Fahren.RemoteFlug)
local Beladen = GameConfig.Beladen

local function meldung(spieler, text)
	if text then
		meldungEvent:FireClient(spieler, text)
	end
end

local vorlagen = FahrzeugModelle.vorlagenAnlegen()

local fahrzeugOrdner = workspace:FindFirstChild("Fahrzeuge")
if not fahrzeugOrdner then
	fahrzeugOrdner = Instance.new("Folder")
	fahrzeugOrdner.Name = "Fahrzeuge"
	fahrzeugOrdner.Parent = workspace
end

local ausgestiegenUm = {} -- [modell] = Zeit, wann der Fahrer ausgestiegen ist (oder es gerufen wurde)
local unterwegs = {} -- [spieler] = Modell des Fahrzeugs, das gerade auf der Karte steht

local function datenSenden(spieler, oeffnen)
	local d = FahrzeugBesitz.datenFuerClient(spieler)
	local modell = unterwegs[spieler]
	d.Unterwegs = if modell and modell.Parent then modell:GetAttribute("FahrzeugId") else nil
	d.Oeffnen = oeffnen == true
	-- Wagen-Upgrades (gibt es nur hier beim Wagenhändler)
	local stufen = Fortschritt.holen(spieler).Upgrades
	local level = Fortschritt.level(spieler)
	d.Upgrades = {}
	for _, upgrade in GameConfig.Upgrades do
		if upgrade.Station == "Wagenhaendler" then
			local stufe = stufen[upgrade.Id] or 0
			table.insert(d.Upgrades, {
				Id = upgrade.Id,
				Stufe = stufe,
				Preis = if stufe < upgrade.MaxStufe then GameConfig.upgradePreis(upgrade, stufe) else 0,
				Gesperrt = upgrade.AbLevel ~= nil and level < upgrade.AbLevel,
			})
		end
	end
	datenEvent:FireClient(spieler, d)
end

FahrzeugBesitz.beiAenderung = function(spieler)
	if spieler.Parent then
		datenSenden(spieler, false)
	end
end

----------------------------------------------------------------------
-- "Einkaufen" am Fahrzeughändler
----------------------------------------------------------------------

local function eingangVorbereiten(eingang)
	if eingang:GetAttribute("LadenId") ~= "Fahrzeuge" or not eingang:IsA("BasePart") or eingang:FindFirstChild("Einkaufen") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Einkaufen"
	prompt.ActionText = eingang:GetAttribute("Aktion") or "Einkaufen"
	prompt.ObjectText = eingang:GetAttribute("Anzeige") or "Wagenhändler"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = eingang:GetAttribute("PromptWeite") or 10
	prompt.RequiresLineOfSight = false
	local versatz = eingang:GetAttribute("PromptVersatz") -- z. B. bei Ausstellungsstücken mit Schild vorne
	if typeof(versatz) == "Vector2" then
		prompt.UIOffset = versatz
	end
	prompt.Parent = eingang
	prompt.Triggered:Connect(function(spieler)
		datenSenden(spieler, true)
	end)
end

for _, eingang in CollectionService:GetTagged(GameConfig.Tags.Laden) do
	eingangVorbereiten(eingang)
end
CollectionService:GetInstanceAddedSignal(GameConfig.Tags.Laden):Connect(eingangVorbereiten)

local function amHaendler(spieler)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return false
	end
	for _, eingang in CollectionService:GetTagged(GameConfig.Tags.Laden) do
		if eingang:GetAttribute("LadenId") == "Fahrzeuge" and (eingang.Position - wurzel.Position).Magnitude <= REICHWEITE then
			return true
		end
	end
	return false
end

----------------------------------------------------------------------
-- Fahrzeug wegschicken und rufen
----------------------------------------------------------------------

local function wegschicken(spieler)
	local modell = unterwegs[spieler]
	unterwegs[spieler] = nil
	if modell then
		ausgestiegenUm[modell] = nil
		modell:Destroy() -- wer drin sitzt, steht danach einfach auf dem Boden
	end
end

-- Die Hauptstraße geht von hier bis hier (siehe MapSetup.server.luau)
local Zonen = GameConfig.Zonen
local STRASSE_VON_X = GameConfig.Parzellen.SammelStrasseWestX + 10 -- hier beginnt sie an der Sammelstraße der Steinbrüche
local STRASSE_BIS_X = Zonen.Mauer.Position.X - 30

-- Ist an dieser Stelle Platz für das Fahrzeug? (nichts Festes im Weg)
local function istFrei(modell, bodenCFrame, ausnahmen)
	local _, groesse = modell:GetBoundingBox()
	local parameter = OverlapParams.new()
	parameter.FilterType = Enum.RaycastFilterType.Exclude
	parameter.FilterDescendantsInstances = ausnahmen
	parameter.RespectCanCollide = true
	-- Kasten etwas über dem Boden, damit Straße und Bordstein nicht zählen
	local kasten = bodenCFrame * CFrame.new(0, groesse.Y / 2 + 0.8, 0)
	return #workspace:GetPartBoundsInBox(kasten, groesse - Vector3.new(0, 1, 0), parameter) == 0
end

-- Steht man auf einer Straße, soll der Wagen die Straße entlang schauen (in die Richtung, die
-- am ehesten zum Blick des Spielers passt), nicht schräg quer darüber.
local function entlangDerStrasse(teil, blick)
	if not (teil:IsA("Part") and teil.Shape == Enum.PartType.Block and CollectionService:HasTag(teil, GameConfig.Tags.Strasse)) then
		return blick
	end
	local cf = teil.CFrame
	-- Die lange Seite des Pflasters ist die Fahrtrichtung
	local achse = if teil.Size.X >= teil.Size.Z then cf.RightVector else cf.LookVector
	achse = achse * Vector3.new(1, 0, 1)
	if achse.Magnitude < 0.1 or math.abs(teil.Size.X - teil.Size.Z) < 4 then
		return blick -- Platz oder Kreuzung: keine klare Richtung
	end
	achse = achse.Unit
	return if achse:Dot(blick) >= 0 then achse else -achse
end

-- Sucht eine gute Stelle für das Fahrzeug: vor dem Spieler, sonst auf der Hauptstraße
local function stelleFinden(spieler, modell)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return nil
	end
	local ausnahmen = { spieler.Character, fahrzeugOrdner }

	-- Blickrichtung des Spielers, nur flach (ohne nach oben/unten)
	local blick = wurzel.CFrame.LookVector * Vector3.new(1, 0, 1)
	if blick.Magnitude < 0.1 then
		blick = Vector3.new(1, 0, 0)
	end
	blick = blick.Unit
	local seite = blick:Cross(Vector3.yAxis) -- nach rechts

	-- 1. Versuch: neben dem Spieler (rechts, dann links, dann vorne)
	local strahl = RaycastParams.new()
	strahl.FilterType = Enum.RaycastFilterType.Exclude
	strahl.FilterDescendantsInstances = ausnahmen
	for _, versatz in { seite * 9, -seite * 9, blick * 12 } do
		local start = wurzel.Position + versatz + Vector3.new(0, 6, 0)
		local treffer = workspace:Raycast(start, Vector3.new(0, -20, 0), strahl)
		-- Nur auf ebenem Boden in normaler Höhe (nicht in der Grube, nicht auf einem Dach, nicht im Wasser)
		if treffer and treffer.Position.Y > -1 and treffer.Position.Y < 1.5 and treffer.Material ~= Enum.Material.Water and treffer.Normal.Y > 0.9 then
			local boden = CFrame.lookAt(treffer.Position, treffer.Position + entlangDerStrasse(treffer.Instance, blick))
			if istFrei(modell, boden, ausnahmen) then
				return boden
			end
		end
	end

	-- 2. Versuch: auf der Hauptstraße, auf der Höhe des Spielers, Richtung Mauer
	local x = math.clamp(wurzel.Position.X, STRASSE_VON_X, STRASSE_BIS_X)
	-- Auf der Brücke nicht, da ist es zu eng zum Hinstellen
	if math.abs(x - GameConfig.FlussX) < GameConfig.FlussBreite / 2 + 20 then
		x = GameConfig.FlussX + GameConfig.FlussBreite / 2 + 25
	end
	for _, z in { 4, -4 } do
		local boden = CFrame.lookAt(Vector3.new(x, 0.2, z), Vector3.new(x + 1, 0.2, z))
		if istFrei(modell, boden, ausnahmen) then
			return boden
		end
	end
	return CFrame.lookAt(Vector3.new(x, 0.2, 4), Vector3.new(x + 1, 0.2, 4))
end

----------------------------------------------------------------------
-- Parken: Ein Fahrzeug ohne Fahrer, das steht, wird festgemacht (Anchored).
-- Dann rutscht oder rollt es nicht weg, auch nicht beim Beladen. Beim Einsteigen wird es gelöst.
----------------------------------------------------------------------

-- Wie schief steht das Fahrzeug? (Winkel zwischen "oben" am Wagen und "oben" in der Welt, in Grad)
local function schraeglage(fahrgestell)
	local hoch = math.clamp(fahrgestell.CFrame.UpVector.Y, -1, 1)
	return math.deg(math.acos(hoch))
end

-- Stellt das Fahrzeug gerade auf den Boden: gleiche Blickrichtung, aber nicht mehr schief und
-- nicht im Boden versunken. Der Boden wird an fünf Stellen unter dem Wagen gesucht (Mitte und
-- vier Ecken); der Wagen kommt auf die höchste Stelle, damit keine Kugel im Pflaster steckt.
-- Wer drin sitzt, wird mitbewegt (er ist am Sitz festgeschweißt).
local bodenStrahl = RaycastParams.new()
bodenStrahl.FilterType = Enum.RaycastFilterType.Exclude
bodenStrahl.RespectCanCollide = true
bodenStrahl.CollisionGroup = GameConfig.Kollision.Fahrzeuge -- Deko, durch die man fährt, zählt nicht

local function aufrichten(modell)
	local fahrgestell = modell.PrimaryPart
	if not fahrgestell then
		return
	end
	local ausnahmen = { fahrzeugOrdner }
	for _, s in Players:GetPlayers() do
		if s.Character then
			table.insert(ausnahmen, s.Character)
		end
	end
	bodenStrahl.FilterDescendantsInstances = ausnahmen

	-- Blickrichtung flach machen (ohne Kippen nach vorne/hinten/zur Seite)
	local cf = fahrgestell.CFrame
	local blick = cf.LookVector * Vector3.new(1, 0, 1)
	if blick.Magnitude < 0.1 then
		blick = cf.UpVector * Vector3.new(1, 0, 1) -- stand fast senkrecht: irgendeine flache Richtung
	end
	if blick.Magnitude < 0.1 then
		blick = Vector3.new(1, 0, 0)
	end
	blick = blick.Unit
	local gerade = CFrame.lookAt(cf.Position, cf.Position + blick)

	local _, groesse = modell:GetBoundingBox()
	local hx, hz = groesse.X * 0.35, groesse.Z * 0.4
	local hoechste = nil
	for _, punkt in { Vector3.zero, Vector3.new(hx, 0, hz), Vector3.new(-hx, 0, hz), Vector3.new(hx, 0, -hz), Vector3.new(-hx, 0, -hz) } do
		local start = gerade * (punkt + Vector3.new(0, GameConfig.Fahren.StufeMax + 1, 0))
		local treffer = workspace:Raycast(start, Vector3.new(0, -(GameConfig.Fahren.StufeMax + 8), 0), bodenStrahl)
		if treffer and treffer.Material ~= Enum.Material.Water and (not hoechste or treffer.Position.Y > hoechste) then
			hoechste = treffer.Position.Y
		end
	end
	-- Das Fahrgestell liegt 1 Stud über der Unterkante der Rutschkugeln (siehe FahrzeugModelle)
	local y = if hoechste then hoechste + 1.05 else cf.Position.Y
	fahrgestell.AssemblyLinearVelocity = Vector3.zero
	fahrgestell.AssemblyAngularVelocity = Vector3.zero
	modell:PivotTo(CFrame.new(cf.Position.X, y, cf.Position.Z) * gerade.Rotation)
end

local function festmachen(modell)
	local fahrgestell = modell.PrimaryPart
	local sitz = modell:FindFirstChild("Sitz")
	if sitz and sitz.Occupant then
		return -- wer drin sitzt, will gleich weiterfahren
	end
	if fahrgestell and not fahrgestell.Anchored then
		fahrgestell.AssemblyLinearVelocity = Vector3.zero
		fahrgestell.AssemblyAngularVelocity = Vector3.zero
		fahrgestell.Anchored = true
		-- Schief geparkt (z. B. halb auf einer Kante)? Dann gerade hinstellen.
		if schraeglage(fahrgestell) > GameConfig.Fahren.SchiefAb then
			aufrichten(modell)
		end
	end
end

-- Solange man sitzt, wiegt die Spielfigur nichts. Sonst zieht ihr Gewicht den Wagen beim
-- Einsteigen schief oder dreht ihn, und mit Fahrer fährt er sich anders als ohne.
local gewichtVorher = {} -- [teil] = Massless-Wert vor dem Einsteigen

local function figurOhneGewicht(figur)
	for _, teil in figur:GetDescendants() do
		if teil:IsA("BasePart") and gewichtVorher[teil] == nil then
			gewichtVorher[teil] = teil.Massless
			teil.Massless = true
		end
	end
end

local function figurMitGewicht(figur)
	if not figur then
		return
	end
	for _, teil in figur:GetDescendants() do
		if teil:IsA("BasePart") and gewichtVorher[teil] ~= nil then
			teil.Massless = gewichtVorher[teil]
			gewichtVorher[teil] = nil
		end
	end
end

local function loesen(modell)
	local fahrgestell = modell.PrimaryPart
	if fahrgestell then
		fahrgestell.Anchored = false
	end
end

local function einsteigenVorbereiten(spieler, modell)
	local sitz = modell:FindFirstChild("Sitz")
	local fahrgestell = modell.PrimaryPart
	sitz:SetAttribute("Besitzer", spieler.UserId)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Einsteigen"
	prompt.ActionText = "Einsteigen"
	prompt.ObjectText = GameConfig.fahrzeug(modell:GetAttribute("FahrzeugId")).Name
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = sitz

	prompt.Triggered:Connect(function(wer)
		local humanoid = wer.Character and wer.Character:FindFirstChildOfClass("Humanoid")
		if wer == spieler and humanoid and humanoid.Health > 0 and not sitz.Occupant then
			sitz.Disabled = false
			sitz:Sit(humanoid)
		end
	end)

	local letzterFahrer = nil -- wer zuletzt saß (zum Absetzen neben der Tür)
	sitz:GetPropertyChangedSignal("Occupant"):Connect(function()
		local humanoid = sitz.Occupant
		prompt.Enabled = humanoid == nil
		if not humanoid and letzterFahrer then
			-- Ausgestiegen: neben die Fahrertür stellen. Sonst landet man auf dem Fahrzeug,
			-- berührt den Sitz und sitzt sofort wieder drin. Kurz sperren hilft zusätzlich.
			local figur = letzterFahrer.Parent
			letzterFahrer = nil
			figurMitGewicht(figur)
			sitz.Disabled = true
			task.delay(1.5, function()
				if sitz.Parent then
					sitz.Disabled = false
				end
			end)
			task.defer(function()
				if figur and figur.Parent and modell.Parent then
					local breite = modell:GetExtentsSize().X
					figur:PivotTo(sitz.CFrame * CFrame.new(-(breite / 2 + 2), 2.5, 0))
				end
			end)
		end
		letzterFahrer = humanoid
		if humanoid then
			local wer = Players:GetPlayerFromCharacter(humanoid.Parent)
			if wer ~= spieler then
				-- Nur der Besitzer darf fahren
				task.defer(function()
					local schweiss = sitz:FindFirstChild("SeatWeld")
					if schweiss then
						schweiss:Destroy()
					end
					humanoid.Sit = false
				end)
				return
			end
			-- Einsteigen: Erst sitzt man fest (der Wagen ist noch verankert), dann wird der Wagen
			-- gerade auf den Boden gestellt und erst danach gelöst. So kippt er nicht, sinkt nicht in
			-- die Straße und dreht sich nicht weg, wenn das Gewicht der Figur dazukommt.
			figurOhneGewicht(humanoid.Parent)
			task.delay(GameConfig.Fahren.EinsteigenPause, function()
				if sitz.Occupant ~= humanoid or not modell.Parent then
					return
				end
				if not fahrgestell.Anchored then
					fahrgestell.Anchored = true
				end
				aufrichten(modell)
				loesen(modell)
				-- Der Computer des Fahrers rechnet jetzt die Physik: Lenken ohne Verzögerung
				pcall(function()
					fahrgestell:SetNetworkOwner(spieler)
				end)
			end)
		else
			-- Ausgestiegen: Der Server übernimmt wieder. Sobald es steht, wird es festgemacht.
			pcall(function()
				fahrgestell:SetNetworkOwner(nil)
			end)
			ausgestiegenUm[modell] = os.clock()
		end
	end)
end

----------------------------------------------------------------------
-- Ladefläche: Steine zeigen, beladen, abladen
----------------------------------------------------------------------

local laeuft = {} -- [spieler] = true, solange gerade beladen oder abgeladen wird

local function ladeplatz(modell)
	local info = GameConfig.fahrzeug(modell:GetAttribute("FahrzeugId") or "")
	if not info or not modell:GetAttribute("LadeFlaeche") then
		return 0
	end
	-- Upgrade "Größere Ladefläche" des Besitzers
	local besitzer = Players:GetPlayerByUserId(modell:GetAttribute("Besitzer") or 0)
	local faktor = besitzer and besitzer:GetAttribute("LadeplatzFaktor") or 1
	return math.floor((info.Ladeplatz or 0) * faktor)
end

-- Wo liegt der Stein Nummer "nummer" auf der Ladefläche? (Reihe für Reihe von vorne, dann Lage für Lage)
local function steinPlatz(modell, nummer)
	local boden = modell:GetAttribute("LadeBoden")
	local flaeche = modell:GetAttribute("LadeFlaeche")
	local spalten = math.max(1, math.floor(flaeche.X / 1))
	local reihen = math.max(1, math.floor(flaeche.Y / 1.1))
	local k = nummer - 1
	local lage = k // (spalten * reihen)
	local rest = k % (spalten * reihen)
	local spalte = rest % spalten
	local reihe = rest // spalten
	local versatz = Vector3.new(
		(spalte + 0.5) * flaeche.X / spalten - flaeche.X / 2,
		0.35 + lage * 0.75,
		(reihe + 0.5) * flaeche.Y / reihen - flaeche.Y / 2
	)
	return modell.PrimaryPart.CFrame * CFrame.new(boden + versatz)
end

local function steinFarbe(artId)
	for _, art in GameConfig.Steinarten do
		if art.Id == artId then
			return art.Farbe
		end
	end
	return Color3.fromRGB(150, 145, 135)
end

local function steinHinlegen(modell, nummer, farbe)
	if nummer > Beladen.SichtbareSteine then
		return -- so viele zeigen wir nicht mehr (die Steine zählen trotzdem)
	end
	local ordner = modell:FindFirstChild("Ladung")
	if not ordner then
		ordner = Instance.new("Folder")
		ordner.Name = "Ladung"
		ordner.Parent = modell
	end
	local stein = Instance.new("Part")
	stein.Name = "Stein" .. nummer
	stein.Size = Vector3.new(0.9, 0.7, 1)
	stein.CFrame = steinPlatz(modell, nummer) * CFrame.Angles(0, (nummer % 5 - 2) * 0.12, 0)
	stein.Color = farbe
	stein.Material = Enum.Material.Slate
	stein.CanCollide = false
	stein.CanQuery = false
	stein.CanTouch = false
	stein.Massless = true
	stein.Parent = ordner
	local schweiss = Instance.new("WeldConstraint")
	schweiss.Part0 = modell.PrimaryPart
	schweiss.Part1 = stein
	schweiss.Parent = stein
end

local function steinWegnehmen(modell, nummer)
	local ordner = modell:FindFirstChild("Ladung")
	local stein = ordner and ordner:FindFirstChild("Stein" .. nummer)
	if stein then
		stein:Destroy()
	end
end

-- Alle Steine neu auf die Ladefläche legen (nach dem Rufen oder Laden des Spielstands)
local function ladungZeigen(spieler, modell)
	local alt = modell:FindFirstChild("Ladung")
	if alt then
		alt:Destroy()
	end
	if ladeplatz(modell) == 0 then
		return
	end
	local nummer = 0
	for _, art in GameConfig.Steinarten do
		local anzahl = FahrzeugBesitz.ladung(spieler, modell:GetAttribute("FahrzeugId"))[art.Id] or 0
		for _ = 1, anzahl do
			nummer += 1
			steinHinlegen(modell, nummer, art.Farbe)
		end
	end
end

local function nahAnWerkstatt(position)
	local werkstatt = GameConfig.Zonen.Verarbeitung.Position
	return (Vector3.new(position.X, 0, position.Z) - Vector3.new(werkstatt.X, 0, werkstatt.Z)).Magnitude <= Beladen.WerkstattRadius
end

local function stehtDabei(spieler, kante)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	return wurzel and kante.Parent and (wurzel.Position - kante.Position).Magnitude <= Beladen.Reichweite + 6, wurzel
end

-- Wie viele Steine pro Takt? Klein: einer nach dem anderen. Groß: mehrere auf einmal, damit
-- auch ein voller Wagen in höchstens Beladen.DauerMax Sekunden fertig ist.
local function steineProTakt(menge)
	local takte = math.max(1, math.floor(Beladen.DauerMax / Beladen.Takt))
	return math.max(1, math.ceil(menge / takte))
end

-- Rohsteine im Inventar zählen
local function rohsteineImInventar(inventar)
	local summe = 0
	for _, art in GameConfig.Steinarten do
		local wert = inventar:FindFirstChild(art.Id)
		if wert and wert:IsA("IntValue") then
			summe += math.max(0, wert.Value)
		end
	end
	return summe
end

local function beladen(spieler, modell, kante)
	local id = modell:GetAttribute("FahrzeugId")
	local platz = ladeplatz(modell)
	local ladung = FahrzeugBesitz.ladung(spieler, id)
	local inventar = spieler:FindFirstChild("Inventar")
	if not inventar then
		return
	end
	festmachen(modell) -- beim Beladen steht der Wagen fest, er rutscht nicht weg
	local geladen = 0
	local proTakt = steineProTakt(math.min(rohsteineImInventar(inventar), platz - FahrzeugBesitz.ladungAnzahl(spieler, id)))
	while modell.Parent do
		if FahrzeugBesitz.ladungAnzahl(spieler, id) >= platz then
			break
		end
		local dabei, wurzel = stehtDabei(spieler, kante)
		if not dabei then
			meldung(spieler, "Zu weit weg vom Wagen, Beladen gestoppt.")
			break
		end
		local fertig = false
		for i = 1, proTakt do
			local anzahl = FahrzeugBesitz.ladungAnzahl(spieler, id)
			if anzahl >= platz then
				break
			end
			-- Den wertvollsten Stein zuerst
			local art = nil
			for k = #GameConfig.Steinarten, 1, -1 do
				local wert = inventar:FindFirstChild(GameConfig.Steinarten[k].Id)
				if wert and wert:IsA("IntValue") and wert.Value > 0 then
					art = GameConfig.Steinarten[k]
					wert.Value -= 1
					break
				end
			end
			if not art then
				fertig = true
				break
			end
			ladung[art.Id] = (ladung[art.Id] or 0) + 1
			geladen += 1
			local nummer = anzahl + 1
			-- Pro Takt fliegt ein Stein sichtbar (bei vielen Steinen steht er für die ganze Gruppe)
			if i == 1 then
				local ziel = steinPlatz(modell, nummer)
				flugEvent:FireAllClients(wurzel.Position + Vector3.new(0, 1, 0), modell.PrimaryPart, modell.PrimaryPart.CFrame:ToObjectSpace(ziel), art.Farbe, Beladen.FlugDauer)
			end
			task.delay(Beladen.FlugDauer, function()
				-- Erst hinlegen, wenn der fliegende Stein angekommen ist
				if modell.Parent and FahrzeugBesitz.ladungAnzahl(spieler, id) >= nummer then
					steinHinlegen(modell, nummer, art.Farbe)
				end
			end)
		end
		if fertig then
			break
		end
		task.wait(Beladen.Takt)
	end
	local jetzt = FahrzeugBesitz.ladungAnzahl(spieler, id)
	if geladen > 0 then
		meldung(spieler, geladen .. " Steine aufgeladen (" .. jetzt .. "/" .. platz .. "). Ab zur Werkstatt, dort mit B abladen!")
	elseif jetzt >= platz then
		meldung(spieler, "Die Ladefläche ist voll.")
	else
		meldung(spieler, "Du hast keine Rohsteine dabei.")
	end
end

-- automatisch = true: an der Abladestelle, man muss nicht neben dem Fahrzeug stehen
local function abladen(spieler, modell, kante, automatisch)
	local id = modell:GetAttribute("FahrzeugId")
	local ladung = FahrzeugBesitz.ladung(spieler, id)
	local inventar = spieler:FindFirstChild("Inventar")
	if not inventar then
		return
	end
	festmachen(modell)
	local abgeladen = 0
	local proTakt = steineProTakt(FahrzeugBesitz.ladungAnzahl(spieler, id))
	while modell.Parent do
		if FahrzeugBesitz.ladungAnzahl(spieler, id) <= 0 then
			break
		end
		local dabei, wurzel = stehtDabei(spieler, kante)
		if automatisch then
			if not wurzel then
				break
			end
		elseif not dabei then
			meldung(spieler, "Zu weit weg vom Wagen, Abladen gestoppt.")
			break
		end
		for i = 1, proTakt do
			local anzahl = FahrzeugBesitz.ladungAnzahl(spieler, id)
			if anzahl <= 0 then
				break
			end
			local art = nil
			for _, a in GameConfig.Steinarten do
				if (ladung[a.Id] or 0) > 0 then
					art = a
					break
				end
			end
			if not art then
				break
			end
			ladung[art.Id] -= 1
			if ladung[art.Id] <= 0 then
				ladung[art.Id] = nil
			end
			local start = steinPlatz(modell, anzahl)
			steinWegnehmen(modell, anzahl)
			if i == 1 then
				flugEvent:FireAllClients(start.Position, wurzel, CFrame.new(0, 0.5, 0), art.Farbe, Beladen.FlugDauer)
			end
			local wert = inventar:FindFirstChild(art.Id)
			if not wert then
				wert = Instance.new("IntValue")
				wert.Name = art.Id
				wert.Parent = inventar
			end
			wert.Value += 1
			abgeladen += 1
		end
		task.wait(Beladen.Takt)
	end
	if abgeladen > 0 then
		meldung(spieler, abgeladen .. " Steine abgeladen. Bring sie in der Werkstatt zum Ofen!")
	end
end

local function ladeKnopfVorbereiten(spieler, modell)
	local kante = modell:FindFirstChild("Ladekante")
	if not kante or ladeplatz(modell) == 0 then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Laden"
	prompt.ActionText = "Beladen"
	prompt.KeyboardKeyCode = Beladen.Taste
	prompt.MaxActivationDistance = Beladen.Reichweite
	prompt.RequiresLineOfSight = false
	prompt.UIOffset = Vector2.new(0, 60) -- nicht über "Einsteigen" legen
	prompt.Parent = kante

	prompt.Triggered:Connect(function(wer)
		if wer ~= spieler or laeuft[spieler] then
			return
		end
		laeuft[spieler] = true
		prompt.Enabled = false
		if nahAnWerkstatt(kante.Position) then
			abladen(spieler, modell, kante)
		else
			beladen(spieler, modell, kante)
		end
		laeuft[spieler] = nil
		datenSenden(spieler, false)
	end)
end

----------------------------------------------------------------------
-- Abladestelle: gelbes Feld auf der Hauptstraße vor der Werkstatt
----------------------------------------------------------------------

local ABLADE_MITTE = Vector3.new(Beladen.AbladestelleX, 0, 0)

local function abladestelleBauen()
	local ordner = workspace:FindFirstChild("Abladestelle")
	if ordner then
		ordner:Destroy()
	end
	-- Boden suchen (die Straße liegt nicht genau auf Höhe 0)
	local parameter = RaycastParams.new()
	parameter.FilterType = Enum.RaycastFilterType.Exclude
	parameter.FilterDescendantsInstances = { fahrzeugOrdner }
	local treffer = workspace:Raycast(ABLADE_MITTE + Vector3.new(0, 200, 0), Vector3.new(0, -400, 0), parameter)
	local hoehe = if treffer then treffer.Position.Y else 0
	ABLADE_MITTE = Vector3.new(ABLADE_MITTE.X, hoehe, ABLADE_MITTE.Z)

	local feld = Instance.new("Part")
	feld.Name = "Abladestelle"
	feld.Anchored = true
	feld.CanCollide = false
	feld.CanQuery = false
	feld.CanTouch = false
	feld.Size = Vector3.new(Beladen.AbladestelleGroesse, 0.1, Beladen.AbladestelleGroesse)
	feld.Position = ABLADE_MITTE + Vector3.new(0, 0.06, 0)
	feld.Color = Color3.fromRGB(240, 200, 40)
	feld.Material = Enum.Material.SmoothPlastic
	feld.Transparency = 0.35
	feld.Parent = workspace

	local schild = Instance.new("BillboardGui")
	schild.Size = UDim2.fromOffset(220, 46)
	schild.StudsOffset = Vector3.new(0, 7, 0)
	schild.MaxDistance = 160
	schild.AlwaysOnTop = false
	schild.Parent = feld
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundColor3 = Color3.fromRGB(40, 35, 30)
	text.BackgroundTransparency = 0.25
	text.TextColor3 = Color3.fromRGB(255, 220, 80)
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.Text = "ABLADESTELLE\nhier anhalten = automatisch ausladen"
	text.Parent = schild
	local ecke = Instance.new("UICorner")
	ecke.CornerRadius = UDim.new(0, 8)
	ecke.Parent = text
end
task.delay(3, abladestelleBauen) -- erst, wenn Straße und Stadt gebaut sind

local function aufAbladestelle(modell)
	local teil = modell.PrimaryPart
	if not teil then
		return false
	end
	local abstand = teil.Position - ABLADE_MITTE
	local halb = Beladen.AbladestelleGroesse / 2 + 2
	return math.abs(abstand.X) <= halb and math.abs(abstand.Z) <= halb
		and teil.AssemblyLinearVelocity.Magnitude <= Beladen.AbladestelleStillstand
end

-- Zweimal pro Sekunde: "Beladen" oder "Abladen"? Und wie voll ist die Ladefläche?
-- Außerdem: Steht ein Fahrzeug ohne Fahrer still, wird es festgemacht.
task.spawn(function()
	while true do
		task.wait(0.5)
		for spieler, modell in unterwegs do
			local fahrgestell = modell.Parent and modell.PrimaryPart
			local fahrersitz = modell.Parent and modell:FindFirstChild("Sitz")
			if fahrgestell and fahrersitz and not fahrersitz.Occupant and not fahrgestell.Anchored then
				local seit = os.clock() - (ausgestiegenUm[modell] or 0)
				if seit > 1 and fahrgestell.AssemblyLinearVelocity.Magnitude < 1.5 then
					festmachen(modell)
				end
			end
			local kante = modell.Parent and modell:FindFirstChild("Ladekante")
			local prompt = kante and kante:FindFirstChild("Laden")
			if prompt then
				local id = modell:GetAttribute("FahrzeugId")
				local anzahl = FahrzeugBesitz.ladungAnzahl(spieler, id)
				local platz = ladeplatz(modell)
				local sitz = modell:FindFirstChild("Sitz")
				local amAbladen = nahAnWerkstatt(kante.Position)
				prompt.ActionText = if amAbladen then "Abladen" else "Beladen"
				prompt.ObjectText = "Ladung " .. anzahl .. "/" .. platz
				prompt.Enabled = not laeuft[spieler]
					and not (sitz and sitz.Occupant)
					and (if amAbladen then anzahl > 0 else anzahl < platz)

				-- Auf der Abladestelle angehalten? Dann von selbst ausladen.
				if anzahl > 0 and not laeuft[spieler] and aufAbladestelle(modell) then
					laeuft[spieler] = true
					prompt.Enabled = false
					task.spawn(function()
						meldung(spieler, "Abladestelle: Dein Fahrzeug wird ausgeladen ...")
						abladen(spieler, modell, kante, true)
						laeuft[spieler] = nil
						datenSenden(spieler, false)
					end)
				end
			end
		end
	end
end)

FahrzeugBesitz.beiLaden = function(spieler)
	local modell = unterwegs[spieler]
	if modell and modell.Parent then
		ladungZeigen(spieler, modell)
	end
end

-- Rebirth: Die Steine auf den Ladeflächen sind weg (wie alle anderen Steine auch)
Fortschritt.RebirthPassiert.Event:Connect(function(spieler)
	local d = FahrzeugBesitz.holen(spieler)
	d.Ladung = {}
	FahrzeugBesitz.beiLaden(spieler)
	datenSenden(spieler, false)
end)

local letztesRufen = {} -- [spieler] = Zeit

local function rufen(spieler, fahrzeugId)
	fahrzeugId = fahrzeugId or FahrzeugBesitz.ausgewaehlt(spieler)
	if not fahrzeugId then
		return false, "Du hast noch keinen Wagen. Kauf einen beim Wagenhändler in der Stadt!"
	end
	if not FahrzeugBesitz.besitzt(spieler, fahrzeugId) then
		return false, nil
	end
	local jetzt = os.clock()
	if letztesRufen[spieler] and jetzt - letztesRufen[spieler] < Fahren.RufenPause then
		return false, "Moment, dein Wagen ist schon unterwegs."
	end
	local humanoid = spieler.Character and spieler.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return false, nil
	end
	local vorlage = vorlagen:FindFirstChild(fahrzeugId)
	if not vorlage then
		return false, nil
	end
	letztesRufen[spieler] = jetzt

	-- Wer gerade fährt, steigt erst aus
	if humanoid.SeatPart then
		humanoid.Sit = false
		local schweiss = humanoid.SeatPart:FindFirstChild("SeatWeld")
		if schweiss then
			schweiss:Destroy()
		end
	end

	wegschicken(spieler)
	local modell = vorlage:Clone()
	modell.Name = fahrzeugId .. "_" .. spieler.Name
	modell:SetAttribute("Besitzer", spieler.UserId)

	local boden = stelleFinden(spieler, modell)
	if not boden then
		modell:Destroy()
		return false, nil
	end
	-- Das Fahrgestell liegt 1 Stud über dem Boden des Modells, dazu ein kleines bisschen Luft
	modell:PivotTo(boden * CFrame.new(0, 1.3, 0))
	Kollision.fahrzeug(modell)
	modell.Parent = fahrzeugOrdner
	unterwegs[spieler] = modell
	ausgestiegenUm[modell] = os.clock() -- erst auf den Boden fallen lassen, dann festmachen
	einsteigenVorbereiten(spieler, modell)
	ladeKnopfVorbereiten(spieler, modell)
	ladungZeigen(spieler, modell)

	FahrzeugBesitz.auswaehlen(spieler, fahrzeugId)
	return true, GameConfig.fahrzeug(fahrzeugId).Name .. " ist da! Geh hin und drück E zum Einsteigen."
end

----------------------------------------------------------------------
-- Knöpfe und Tasten vom Client
----------------------------------------------------------------------

local letzteAktion = {}

local darfFragen = Bremse.neu(2, 10) -- "Schick mir meine Daten"

aktionEvent.OnServerEvent:Connect(function(spieler, aktion, id)
	if type(aktion) ~= "string" or (id ~= nil and type(id) ~= "string") then
		return
	end
	if aktion == "Daten" then
		if darfFragen(spieler) then
			datenSenden(spieler, false)
		end
		return
	end
	if not Pruefen.spielstandBereit(spieler) then
		meldung(spieler, Pruefen.LAEDT_TEXT)
		return
	end
	local jetzt = os.clock()
	if letzteAktion[spieler] and jetzt - letzteAktion[spieler] < 0.25 then
		return
	end
	letzteAktion[spieler] = jetzt

	local ok, text
	if aktion == "Kaufen" then
		if not amHaendler(spieler) then
			meldung(spieler, "Geh näher an den Wagenhändler.")
			return
		end
		ok, text = FahrzeugBesitz.kaufen(spieler, id)
	elseif aktion == "Rufen" then
		ok, text = rufen(spieler, id)
	elseif aktion == "Upgrade" then
		local upgrade = GameConfig.upgrade(id or "")
		if not upgrade or upgrade.Station ~= "Wagenhaendler" then
			return
		end
		if not amHaendler(spieler) then
			meldung(spieler, "Wagen-Upgrades gibt es nur beim Wagenhändler in der Stadt.")
			return
		end
		ok, text = Fortschritt.upgradeKaufen(spieler, upgrade.Id)
	elseif aktion == "Wegschicken" then
		wegschicken(spieler)
		ok, text = true, "Wagen weggeschickt. Mit V kommt er wieder."
	else
		return
	end
	meldung(spieler, text)
	datenSenden(spieler, false)
end)

----------------------------------------------------------------------
-- Aufräumen
----------------------------------------------------------------------

Players.PlayerAdded:Connect(function(spieler)
	FahrzeugBesitz.holen(spieler)
end)

Players.PlayerRemoving:Connect(function(spieler)
	wegschicken(spieler)
	letzteAktion[spieler] = nil
	letztesRufen[spieler] = nil
	laeuft[spieler] = nil
end)

-- Ein Fahrzeug, das ins Wasser oder in die Tiefe gefallen ist, verschwindet nach einer Weile.
-- Man kann es einfach mit V neu rufen.
task.spawn(function()
	while true do
		task.wait(5)
		for spieler, modell in unterwegs do
			if not modell.Parent or not modell.PrimaryPart or modell.PrimaryPart.Position.Y < -40 then
				wegschicken(spieler)
				if spieler.Parent then
					datenSenden(spieler, false)
				end
			end
		end
	end
end)

print("[Server] Fahrzeughändler bereit")
