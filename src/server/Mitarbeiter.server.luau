-- Mitarbeiter: Steinhauer und Träger arbeiten von selbst für dich.
--
-- Am Steinbruch steht das Arbeiterlager (Hütte mit Schild) und daneben das Steinlager (große Holzkiste).
--   Hütte, "Mitarbeiter" (E): Fenster zum Einstellen und Verbessern (src/client/Automatik.client.luau)
--   Steinlager, "Steine nehmen" (E): Steine aus dem Lager in deinen Rucksack
--
-- Steinhauer stehen am Rand der Grube und schlagen mit der Spitzhacke. Alle paar Sekunden
-- landet ein Stein im Steinlager. Welche Steinart, hängt davon ab, wie tief sie graben
-- (Upgrade "Tiefer graben"): Sie benutzen dieselben Chancen wie die Lagen der Grube.
-- Die Grube selbst wird dabei nicht kleiner (sonst wäre sie für dich schnell leer).
--
-- Träger holen eine Ladung aus dem Steinlager, schieben ihren Handkarren die Straße entlang
-- bis zur Fabrik, legen die Steine ins Fabriklager und laufen zurück.
-- Ist das Fabriklager voll, warten sie vor der Fabrik.
--
-- Die Zahlen stehen in GameConfig.Mitarbeiter, die Upgrades in GameConfig.Upgrades
-- (Station = "Arbeiterlager"), die Daten des Spielers in Automatik.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Automatik = require(script.Parent.Automatik)
local Fortschritt = require(script.Parent.Fortschritt)
local BauHelfer = require(script.Parent.BauHelfer)

local Einstellungen = GameConfig.Mitarbeiter
local zone = GameConfig.Zonen.Arbeiterlager

----------------------------------------------------------------------
-- Kleine Bau-Helfer
----------------------------------------------------------------------

local function teil(name, groesse, cframe, farbe, material, eltern)
	local t = Instance.new("Part")
	t.Name = name
	t.Size = groesse
	t.CFrame = cframe
	t.Color = farbe
	t.Material = material or Enum.Material.SmoothPlastic
	t.Anchored = true
	t.TopSurface = Enum.SurfaceType.Smooth
	t.BottomSurface = Enum.SurfaceType.Smooth
	t.Parent = eltern
	return t
end

-- Teil, das man nicht anfassen kann (für Figuren und Deko)
local function geist(t)
	t.CanCollide = false
	t.CanQuery = false
	t.CanTouch = false
	return t
end

local function schild(text, farbe, eltern, groesse)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Schild"
	gui.Size = groesse or UDim2.fromScale(10, 2.4)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 0, 0)
	gui.MaxDistance = 120
	gui.Parent = eltern
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = farbe
	label.TextStrokeTransparency = 0
	label.Text = text
	label.Parent = gui
	return label
end

local HOLZ = Color3.fromRGB(125, 85, 50)
local HOLZ_DUNKEL = Color3.fromRGB(90, 60, 35)
local STROH = Color3.fromRGB(215, 185, 110)

----------------------------------------------------------------------
-- Arbeiterlager und Steinlager bauen
----------------------------------------------------------------------

local ordner = BauHelfer.neuerOrdner("Arbeiterlager", workspace)
local figurenOrdner = BauHelfer.neuerOrdner("Mitarbeiter", workspace)

local mitte = zone.Position
-- Die Hütte (westliche Hälfte), Tür nach Süden zur Straße
local huetteMitte = CFrame.new(mitte + Vector3.new(-6, 0, -2))
do
	local huette = Instance.new("Model")
	huette.Name = "Huette"
	huette.Parent = ordner
	teil("Boden", Vector3.new(14, 0.6, 12), huetteMitte * CFrame.new(0, 0.3, 0), HOLZ_DUNKEL, Enum.Material.WoodPlanks, huette)
	-- Wände (vorne mit Tür)
	teil("WandHinten", Vector3.new(14, 8, 0.6), huetteMitte * CFrame.new(0, 4.6, -5.7), HOLZ, Enum.Material.WoodPlanks, huette)
	teil("WandLinks", Vector3.new(0.6, 8, 12), huetteMitte * CFrame.new(-6.7, 4.6, 0), HOLZ, Enum.Material.WoodPlanks, huette)
	teil("WandRechts", Vector3.new(0.6, 8, 12), huetteMitte * CFrame.new(6.7, 4.6, 0), HOLZ, Enum.Material.WoodPlanks, huette)
	teil("WandVorneL", Vector3.new(4.5, 8, 0.6), huetteMitte * CFrame.new(-4.75, 4.6, 5.7), HOLZ, Enum.Material.WoodPlanks, huette)
	teil("WandVorneR", Vector3.new(4.5, 8, 0.6), huetteMitte * CFrame.new(4.75, 4.6, 5.7), HOLZ, Enum.Material.WoodPlanks, huette)
	teil("Sturz", Vector3.new(5, 2, 0.6), huetteMitte * CFrame.new(0, 7.6, 5.7), HOLZ, Enum.Material.WoodPlanks, huette)
	-- Spitzes Strohdach aus zwei schrägen Platten
	for _, seite in { -1, 1 } do
		teil("Dach", Vector3.new(16, 0.6, 8.6), huetteMitte * CFrame.new(0, 10.2, seite * 3.1) * CFrame.Angles(seite * math.rad(35), 0, 0), STROH, Enum.Material.Grass, huette)
	end
	teil("Giebel", Vector3.new(0.6, 3.4, 9), huetteMitte * CFrame.new(-6.7, 10, 0), HOLZ, Enum.Material.WoodPlanks, huette)
	teil("Giebel", Vector3.new(0.6, 3.4, 9), huetteMitte * CFrame.new(6.7, 10, 0), HOLZ, Enum.Material.WoodPlanks, huette)
	-- Tisch mit Schreibrolle drinnen
	teil("Tisch", Vector3.new(5, 0.4, 2.5), huetteMitte * CFrame.new(0, 3, -3.5), HOLZ_DUNKEL, Enum.Material.Wood, huette)
	for _, x in { -2.2, 2.2 } do
		teil("Bein", Vector3.new(0.4, 2.6, 0.4), huetteMitte * CFrame.new(x, 1.6, -3.5), HOLZ_DUNKEL, Enum.Material.Wood, huette)
	end
	teil("Rolle", Vector3.new(2.6, 0.3, 1.2), huetteMitte * CFrame.new(0, 3.35, -3.3), Color3.fromRGB(235, 220, 180), Enum.Material.Fabric, huette)
	local laterne = geist(teil("Laterne", Vector3.new(0.8, 1.2, 0.8), huetteMitte * CFrame.new(3, 7.5, 6.3), Color3.fromRGB(220, 60, 40), Enum.Material.Neon, huette))
	local licht = Instance.new("PointLight")
	licht.Color = Color3.fromRGB(255, 160, 90)
	licht.Range = 14
	licht.Parent = laterne

	-- Schild über der Tür
	local tafel = teil("Tafel", Vector3.new(8, 1.8, 0.3), huetteMitte * CFrame.new(0, 9.2, 6.2), Color3.fromRGB(150, 40, 35), Enum.Material.Wood, huette)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = tafel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 220, 120)
	label.Text = "Arbeiterlager"
	label.Parent = gui
end

-- Der Knopf "Mitarbeiter" am Tisch in der Hütte
local pult = geist(teil("Pult", Vector3.new(2, 2, 2), huetteMitte * CFrame.new(0, 3, -1.5), Color3.new(1, 1, 1), nil, ordner))
pult.Transparency = 1
local huettePrompt = Instance.new("ProximityPrompt")
huettePrompt.Name = "MitarbeiterPrompt"
huettePrompt.ActionText = "Mitarbeiter"
huettePrompt.ObjectText = "Arbeiterlager"
huettePrompt.KeyboardKeyCode = Enum.KeyCode.E
huettePrompt.MaxActivationDistance = 12
huettePrompt.RequiresLineOfSight = false
huettePrompt.Parent = pult

-- Das Steinlager: eine große Holzkiste (östliche Hälfte), vorne an der Straße
local lagerCF = CFrame.new(mitte + Vector3.new(8, 0, 4))
local lagerSteine = {} -- Steine in der Kiste, die je nach Füllstand sichtbar werden
local lagerText
do
	local kiste = Instance.new("Model")
	kiste.Name = "Steinlager"
	kiste.Parent = ordner
	teil("Boden", Vector3.new(10, 0.6, 8), lagerCF * CFrame.new(0, 0.3, 0), HOLZ_DUNKEL, Enum.Material.WoodPlanks, kiste)
	teil("WandN", Vector3.new(10, 3, 0.5), lagerCF * CFrame.new(0, 2, -3.75), HOLZ, Enum.Material.WoodPlanks, kiste)
	teil("WandS", Vector3.new(10, 3, 0.5), lagerCF * CFrame.new(0, 2, 3.75), HOLZ, Enum.Material.WoodPlanks, kiste)
	teil("WandW", Vector3.new(0.5, 3, 8), lagerCF * CFrame.new(-4.75, 2, 0), HOLZ, Enum.Material.WoodPlanks, kiste)
	teil("WandO", Vector3.new(0.5, 3, 8), lagerCF * CFrame.new(4.75, 2, 0), HOLZ, Enum.Material.WoodPlanks, kiste)
	for _, x in { -4.75, 4.75 } do
		for _, z in { -3.75, 3.75 } do
			teil("Pfosten", Vector3.new(0.8, 4, 0.8), lagerCF * CFrame.new(x, 2, z), HOLZ_DUNKEL, Enum.Material.Wood, kiste)
		end
	end
	-- Steine in der Kiste (von unten nach oben)
	local zufall = Random.new(7)
	for i = 1, 40 do
		local lage = math.floor((i - 1) / 14)
		local stein = geist(teil(
			"Stein",
			Vector3.new(1, 1, 1) * zufall:NextNumber(1.2, 1.9),
			lagerCF * CFrame.new(zufall:NextNumber(-3.8, 3.8), 1.2 + lage * 1.1, zufall:NextNumber(-2.8, 2.8))
				* CFrame.Angles(zufall:NextNumber(0, 6), zufall:NextNumber(0, 6), 0),
			GameConfig.Steinarten[1].Farbe,
			Enum.Material.Slate,
			kiste
		))
		stein.Transparency = 1
		table.insert(lagerSteine, stein)
	end
	local anzeige = geist(teil("Anzeige", Vector3.new(1, 1, 1), lagerCF * CFrame.new(0, 7, 0), Color3.new(1, 1, 1), nil, kiste))
	anzeige.Transparency = 1
	lagerText = schild("Steinlager", Color3.fromRGB(255, 230, 160), anzeige)
end

local lagerPrompt = Instance.new("ProximityPrompt")
lagerPrompt.Name = "SteineNehmen"
lagerPrompt.ActionText = "Steine nehmen"
lagerPrompt.ObjectText = "Steinlager"
lagerPrompt.KeyboardKeyCode = Enum.KeyCode.E
lagerPrompt.MaxActivationDistance = 12
lagerPrompt.RequiresLineOfSight = false
local promptTeil = geist(teil("PromptTeil", Vector3.new(1, 1, 1), lagerCF * CFrame.new(0, 3, 4.5), Color3.new(1, 1, 1), nil, ordner))
promptTeil.Transparency = 1
lagerPrompt.Parent = promptTeil

-- Steinlager-Anzeige und sichtbare Steine an den Füllstand anpassen
local function lagerAnzeigen()
	local besitzer = Automatik.besitzer()
	if not besitzer then
		lagerText.Text = "Steinlager"
		for _, stein in lagerSteine do
			stein.Transparency = 1
		end
		return
	end
	local d = Automatik.holen(besitzer)
	local werte = Automatik.werte(besitzer)
	local summe = Automatik.summe(d.Steinlager)
	lagerText.Text = "Steinlager  " .. summe .. " / " .. werte.LagerGroesse
	-- Die Farbe der Steine: je nach Anteil der Steinarten im Lager
	local farben = {}
	for _, art in GameConfig.Steinarten do
		for _ = 1, d.Steinlager[art.Id] or 0 do
			table.insert(farben, art.Farbe)
			if #farben > 400 then
				break
			end
		end
	end
	local sichtbar = math.ceil(#lagerSteine * math.min(1, summe / math.max(1, werte.LagerGroesse)))
	for i, stein in lagerSteine do
		stein.Transparency = if i <= sichtbar then 0 else 1
		if #farben > 0 then
			stein.Color = farben[math.clamp(math.floor((i / #lagerSteine) * #farben), 1, #farben)]
		end
	end
end

lagerPrompt.Triggered:Connect(function(spieler)
	if spieler ~= Automatik.besitzer() then
		Automatik.meldung(spieler, "Das Steinlager gehört " .. (Automatik.besitzer() and Automatik.besitzer().DisplayName or "jemand anderem") .. ".")
		return
	end
	local d = Automatik.holen(spieler)
	if Automatik.summe(d.Steinlager) == 0 then
		Automatik.meldung(spieler, "Das Steinlager ist leer. Stell Steinhauer ein, dann füllt es sich von selbst.")
		return
	end
	local genommen = Automatik.insInventar(spieler, d.Steinlager)
	if genommen == 0 then
		Automatik.meldung(spieler, "Dein Rucksack ist voll!")
	else
		Automatik.meldung(spieler, "+" .. genommen .. " Steine aus dem Steinlager")
	end
	lagerAnzeigen()
	Automatik.geaendert(spieler)
end)

huettePrompt.Triggered:Connect(function(spieler)
	Automatik.senden(spieler)
	Automatik.OeffnenEvent:FireClient(spieler, "Arbeiterlager")
end)

----------------------------------------------------------------------
-- Figuren: einfache Männchen aus Blöcken, mit Strohhut
----------------------------------------------------------------------

local HAUT = { Color3.fromRGB(240, 200, 160), Color3.fromRGB(210, 165, 120), Color3.fromRGB(170, 120, 85) }

-- Baut eine Figur. Alle Teile hängen (verschweißt) an "Wurzel": Bewegt man die Wurzel,
-- bewegt sich die ganze Figur. Der rechte Arm ist extra, damit er schwingen kann.
local function figurBauen(name, kleidung, zufall)
	local modell = Instance.new("Model")
	modell.Name = name
	local wurzel = geist(teil("Wurzel", Vector3.new(2, 2, 1), CFrame.new(), Color3.new(1, 1, 1), nil, modell))
	wurzel.Transparency = 1
	modell.PrimaryPart = wurzel
	local haut = HAUT[zufall:NextInteger(1, #HAUT)]

	local function stueck(n, groesse, versatz, farbe, material)
		local t = geist(teil(n, groesse, versatz, farbe, material, modell))
		t.Anchored = false
		t.Massless = true
		local schweiss = Instance.new("WeldConstraint")
		schweiss.Part0 = wurzel
		schweiss.Part1 = t
		schweiss.Parent = t
		return t
	end

	stueck("Bein", Vector3.new(0.9, 2, 0.9), CFrame.new(-0.5, -2, 0), Color3.fromRGB(60, 55, 50))
	stueck("Bein", Vector3.new(0.9, 2, 0.9), CFrame.new(0.5, -2, 0), Color3.fromRGB(60, 55, 50))
	stueck("Koerper", Vector3.new(2, 2, 1), CFrame.new(0, 0, 0), kleidung, Enum.Material.Fabric)
	stueck("Guertel", Vector3.new(2.05, 0.3, 1.05), CFrame.new(0, -0.7, 0), Color3.fromRGB(70, 45, 30))
	stueck("Kopf", Vector3.new(1.2, 1.2, 1.2), CFrame.new(0, 1.6, 0), haut)
	stueck("Arm", Vector3.new(0.8, 2, 0.8), CFrame.new(-1.4, 0, 0), kleidung, Enum.Material.Fabric)
	-- Strohhut: flache, breite Scheibe und ein kleiner Kegel obendrauf
	local hut = stueck("Hut", Vector3.new(0.3, 3, 3), CFrame.new(0, 2.3, 0) * CFrame.Angles(0, 0, math.rad(90)), STROH, Enum.Material.Grass)
	hut.Shape = Enum.PartType.Cylinder
	local spitze = stueck("Hutspitze", Vector3.new(0.6, 1.4, 1.4), CFrame.new(0, 2.6, 0) * CFrame.Angles(0, 0, math.rad(90)), STROH, Enum.Material.Grass)
	spitze.Shape = Enum.PartType.Cylinder

	-- rechter Arm (an der Schulter drehbar)
	local arm = stueck("ArmRechts", Vector3.new(0.8, 2, 0.8), CFrame.new(1.4, 0, 0), kleidung, Enum.Material.Fabric)
	return modell, wurzel, arm
end

-- Achtung: WeldConstraints merken sich den Abstand, den die Teile haben, wenn die Figur in den
-- Workspace kommt. Darum wird jede Figur bei (0,0,0) gebaut, dann in den Workspace gelegt
-- und erst danach an ihren Platz geschoben.

----------------------------------------------------------------------
-- Steinhauer am Rand der Grube
----------------------------------------------------------------------

local grube = GameConfig.Zonen.Steinbruch.Position
local randAbstand = GameConfig.Grube.Laenge / 2 + 4 -- so weit vom Mittelpunkt der Grube stehen sie

-- Stellplätze: abwechselnd am Nord- und Südrand, schauen zur Grube
local hauerPlaetze = {}
for i = 1, 10 do
	local seite = if i % 2 == 1 then -1 else 1
	local spalte = math.ceil(i / 2) -- 1 bis 5
	local x = grube.X + (spalte - 3) * 7
	local position = Vector3.new(x, 3, grube.Z + seite * randAbstand)
	hauerPlaetze[i] = CFrame.lookAt(position, Vector3.new(x, 3, grube.Z))
end

local hauer = {} -- Liste von { Modell, Tween }

local function hauerEntfernen()
	for _, h in hauer do
		h.Tween:Cancel()
		h.Modell:Destroy()
	end
	hauer = {}
end

local function hauerBauen(anzahl)
	hauerEntfernen()
	local zufall = Random.new(11)
	for i = 1, math.min(anzahl, #hauerPlaetze) do
		local modell, wurzel, arm = figurBauen("Steinhauer", Color3.fromRGB(170, 80, 55), zufall)
		-- Spitzhacke in der rechten Hand (hängt am Arm)
		local stiel = geist(teil("Stiel", Vector3.new(0.3, 3, 0.3), CFrame.new(1.4, -1.2, -1.2) * CFrame.Angles(math.rad(90), 0, 0), HOLZ, Enum.Material.Wood, modell))
		stiel.Anchored = false
		stiel.Massless = true
		local kopf = geist(teil("Hacke", Vector3.new(0.3, 0.4, 2.4), CFrame.new(1.4, -1.2, -2.6) * CFrame.Angles(math.rad(90), 0, 0), Color3.fromRGB(90, 95, 105), Enum.Material.Metal, modell))
		kopf.Anchored = false
		kopf.Massless = true
		for _, t in { stiel, kopf } do
			local schweiss = Instance.new("WeldConstraint")
			schweiss.Part0 = arm
			schweiss.Part1 = t
			schweiss.Parent = t
		end
		-- Steinsplitter, die beim Schlagen fliegen
		local splitter = Instance.new("ParticleEmitter")
		splitter.Name = "Splitter"
		splitter.Color = ColorSequence.new(Color3.fromRGB(150, 145, 135))
		splitter.Size = NumberSequence.new(0.25, 0.05)
		splitter.Lifetime = NumberRange.new(0.4, 0.8)
		splitter.Speed = NumberRange.new(5, 9)
		splitter.SpreadAngle = Vector2.new(50, 50)
		splitter.Acceleration = Vector3.new(0, -30, 0)
		splitter.Rate = 6
		splitter.Parent = kopf

		modell.Parent = figurenOrdner
		local platz = hauerPlaetze[i]
		wurzel.CFrame = platz

		-- Der Arm wird fest (verankert) und schwingt: hoch über dem Kopf, dann runter.
		-- Hacke und Stiel hängen am Arm und schwingen mit.
		for _, w in arm:GetChildren() do
			if w:IsA("WeldConstraint") then
				w:Destroy()
			end
		end
		arm.Anchored = true
		local schulter = platz * CFrame.new(1.4, 0.8, 0)
		local oben = schulter * CFrame.Angles(math.rad(150), 0, 0) * CFrame.new(0, -0.8, 0)
		local unten = schulter * CFrame.Angles(math.rad(40), 0, 0) * CFrame.new(0, -0.8, 0)
		arm.CFrame = oben
		local tween = TweenService:Create(
			arm,
			TweenInfo.new(zufall:NextNumber(0.35, 0.5), Enum.EasingStyle.Quad, Enum.EasingDirection.In, -1, true, zufall:NextNumber(0.2, 0.5)),
			{ CFrame = unten }
		)
		task.delay(zufall:NextNumber(0, 1), function()
			tween:Play()
		end)
		table.insert(hauer, { Modell = modell, Tween = tween })
	end
end

----------------------------------------------------------------------
-- Träger mit Handkarren
----------------------------------------------------------------------

-- Der Weg: vom Steinlager über die Straße bis vor die Tür der Fabrik.
local fabrik = GameConfig.Fabrik.Position
local fabrikTuerZ = fabrik.Z - (GameConfig.Fabrik.Tiefe * GameConfig.Fabrik.Zelle) / 2 - GameConfig.Fabrik.Rand - 6 -- vor der Nordwand
local SPUR_Z = 5 -- auf der rechten Fahrspur der Hauptstraße (die Träger sind nicht anfassbar)
local wegEcken = {
	Vector3.new(lagerCF.X, 0, lagerCF.Z + 6),
	Vector3.new(lagerCF.X, 0, SPUR_Z),
	Vector3.new(fabrik.X, 0, SPUR_Z),
	Vector3.new(fabrik.X, 0, fabrikTuerZ),
}

local pfad = nil -- { Punkte = { Vector3 }, Strecke = { bis hierher gelaufene Studs }, Laenge }

-- Den Weg in kleine Stücke teilen und für jedes Stück die Bodenhöhe suchen
local function pfadBerechnen()
	local karte = workspace:FindFirstChild("Karte")
	local parameter = RaycastParams.new()
	parameter.FilterType = Enum.RaycastFilterType.Include
	parameter.FilterDescendantsInstances = if karte then { karte } else {}
	local punkte, strecke = {}, {}
	local gelaufen = 0
	local function hinzu(p)
		local treffer = workspace:Raycast(Vector3.new(p.X, 4, p.Z), Vector3.new(0, -12, 0), parameter)
		local y = if treffer then math.clamp(treffer.Position.Y, -1, 3) else 0
		local punkt = Vector3.new(p.X, y, p.Z)
		if #punkte > 0 then
			gelaufen += (punkt - punkte[#punkte]).Magnitude
		end
		table.insert(punkte, punkt)
		table.insert(strecke, gelaufen)
	end
	hinzu(wegEcken[1])
	for i = 2, #wegEcken do
		local von, bis = wegEcken[i - 1], wegEcken[i]
		local schritte = math.max(1, math.ceil((bis - von).Magnitude / 6))
		for s = 1, schritte do
			hinzu(von:Lerp(bis, s / schritte))
		end
	end
	return { Punkte = punkte, Strecke = strecke, Laenge = gelaufen }
end

local function holePfad()
	if not pfad then
		pfad = pfadBerechnen()
	end
	return pfad
end

-- Wo ist man nach "s" Studs auf dem Weg? Gibt Position und Blickrichtung zurück.
local function pfadPunkt(s)
	local p = holePfad()
	s = math.clamp(s, 0, p.Laenge)
	local lo, hi = 1, #p.Strecke
	while hi - lo > 1 do
		local m = (lo + hi) // 2
		if p.Strecke[m] <= s then
			lo = m
		else
			hi = m
		end
	end
	local a, b = p.Punkte[lo], p.Punkte[hi]
	local stueck = p.Strecke[hi] - p.Strecke[lo]
	local t = if stueck > 0 then (s - p.Strecke[lo]) / stueck else 0
	return a:Lerp(b, t), (b - a)
end

-- Für die Rechnung "Während du weg warst": eine ganze Fahrt hin und zurück, plus Laden
Automatik.fahrtDauer = function(werte)
	return 2 * holePfad().Laenge / werte.TraegerTempo + 6
end

local traeger = {} -- Liste von { Modell, Wurzel, Steine = { Teile }, Phase, Start, Dauer, Ladung, Nummer }

local function traegerEntfernen()
	for _, t in traeger do
		t.Modell:Destroy()
	end
	traeger = {}
end

local function traegerBauen(anzahl)
	traegerEntfernen()
	local zufall = Random.new(23)
	for i = 1, anzahl do
		local modell, wurzel, arm = figurBauen("Traeger", Color3.fromRGB(70, 110, 170), zufall)
		-- Arme nach vorne zum Karren (Schweißnaht neu, damit sie die neue Haltung merkt)
		local function armHalten(t, x)
			for _, w in t:GetChildren() do
				if w:IsA("WeldConstraint") then
					w:Destroy()
				end
			end
			t.CFrame = CFrame.new(x, 0.2, -0.8) * CFrame.Angles(math.rad(70), 0, 0)
			local schweiss = Instance.new("WeldConstraint")
			schweiss.Part0 = wurzel
			schweiss.Part1 = t
			schweiss.Parent = t
		end
		armHalten(arm, 1.4)
		armHalten(modell:FindFirstChild("Arm"), -1.4)
		-- Der Handkarren vor dem Träger
		local function karrenTeil(n, groesse, cf, farbe, material)
			local t = geist(teil(n, groesse, cf, farbe, material, modell))
			t.Anchored = false
			t.Massless = true
			local schweiss = Instance.new("WeldConstraint")
			schweiss.Part0 = wurzel
			schweiss.Part1 = t
			schweiss.Parent = t
			return t
		end
		karrenTeil("Ladeflaeche", Vector3.new(3, 0.4, 3.4), CFrame.new(0, -1.3, -4), HOLZ, Enum.Material.WoodPlanks)
		karrenTeil("Rand", Vector3.new(3, 1, 0.3), CFrame.new(0, -0.6, -5.6), HOLZ_DUNKEL, Enum.Material.Wood)
		karrenTeil("Rand", Vector3.new(0.3, 1, 3.4), CFrame.new(-1.4, -0.6, -4), HOLZ_DUNKEL, Enum.Material.Wood)
		karrenTeil("Rand", Vector3.new(0.3, 1, 3.4), CFrame.new(1.4, -0.6, -4), HOLZ_DUNKEL, Enum.Material.Wood)
		karrenTeil("Griff", Vector3.new(0.25, 0.25, 2.4), CFrame.new(-1.3, -0.6, -1.6), HOLZ_DUNKEL, Enum.Material.Wood)
		karrenTeil("Griff", Vector3.new(0.25, 0.25, 2.4), CFrame.new(1.3, -0.6, -1.6), HOLZ_DUNKEL, Enum.Material.Wood)
		local rad = karrenTeil("Rad", Vector3.new(0.4, 2, 2), CFrame.new(0, -2, -4.2), HOLZ_DUNKEL, Enum.Material.Wood)
		rad.Shape = Enum.PartType.Cylinder
		local steine = {}
		for s = 1, 5 do
			local stein = karrenTeil("Stein", Vector3.new(1.1, 1.1, 1.1), CFrame.new((s % 3 - 1) * 0.9, -0.6 + (if s > 3 then 0.8 else 0), -4 + (s % 2 - 0.5) * 1.2), GameConfig.Steinarten[1].Farbe, Enum.Material.Slate)
			stein.Transparency = 1
			table.insert(steine, stein)
		end

		modell.Parent = figurenOrdner
		local start, richtung = pfadPunkt(0)
		wurzel.CFrame = CFrame.lookAt(start + Vector3.new(0, 3, 0), start + Vector3.new(0, 3, 0) + richtung)
		table.insert(traeger, {
			Modell = modell,
			Wurzel = wurzel,
			Steine = steine,
			Phase = "Warten",
			Start = os.clock() + (i - 1) * 3, -- nicht alle gleichzeitig losschicken
			Dauer = 0,
			Ladung = {},
			Nummer = i,
		})
	end
end

-- Was gerade auf den Karren liegt (zum Speichern: kommt zurück ins Steinlager)
local letzterBesitzer = Automatik.besitzer() -- für wen die Träger gerade laufen
Automatik.karrenLadung = function(spieler)
	local summe = {}
	if spieler == letzterBesitzer then
		for _, t in traeger do
			for id, n in t.Ladung do
				Automatik.dazu(summe, id, n)
			end
		end
	end
	return summe
end

-- Steine auf dem Karren zeigen (Farbe der wertvollsten Steinart)
local function karrenFuellen(t)
	local summe = Automatik.summe(t.Ladung)
	local beste = nil
	for _, art in GameConfig.Steinarten do
		if (t.Ladung[art.Id] or 0) > 0 then
			beste = art
		end
	end
	for i, stein in t.Steine do
		stein.Transparency = if summe > 0 and i <= math.ceil(summe / 4) then 0 else 1
		if beste then
			stein.Color = beste.Farbe
		end
	end
end

-- Jeden Frame: Träger weiterlaufen lassen und an den Enden Steine laden/abladen
local function traegerSchritt()
	local besitzer = Automatik.besitzer()
	if not besitzer or #traeger == 0 then
		return
	end
	local d = Automatik.holen(besitzer)
	local werte = Automatik.werte(besitzer)
	local jetzt = os.clock()
	local p = holePfad()

	for _, t in traeger do
		local vergangen = jetzt - t.Start
		if t.Phase == "Warten" then
			-- am Steinlager: aufladen, sobald Steine da sind
			if vergangen >= 0 then
				local ladung, gesamt = Automatik.nehmen(d.Steinlager, werte.TraegerLadung)
				if gesamt > 0 then
					t.Ladung = ladung
					t.Phase = "Hin"
					t.Start = jetzt
					t.Dauer = p.Laenge / werte.TraegerTempo
					karrenFuellen(t)
					lagerAnzeigen()
					Automatik.geaendert(besitzer)
				else
					t.Start = jetzt + 2 -- in 2 Sekunden noch mal schauen
				end
			end
		elseif t.Phase == "Abladen" then
			if vergangen >= 0 then
				local platz = math.max(0, werte.FabrikLager - Automatik.summe(d.Fabriklager))
				local genommen = Automatik.nehmen(t.Ladung, platz)
				for id, n in genommen do
					Automatik.dazu(d.Fabriklager, id, n)
				end
				Automatik.geaendert(besitzer)
				karrenFuellen(t)
				if Automatik.summe(t.Ladung) > 0 then
					t.Start = jetzt + 3 -- Fabriklager voll: warten
				else
					t.Phase = "Zurueck"
					t.Start = jetzt
					t.Dauer = p.Laenge / werte.TraegerTempo
				end
			end
		else
			-- unterwegs
			local anteil = math.clamp(vergangen / math.max(0.1, t.Dauer), 0, 1)
			local s = if t.Phase == "Hin" then anteil * p.Laenge else (1 - anteil) * p.Laenge
			local position, richtung = pfadPunkt(s)
			if t.Phase == "Zurueck" then
				richtung = -richtung
			end
			-- leichtes Auf und Ab beim Laufen
			local wippen = math.abs(math.sin(vergangen * 8)) * 0.25
			local oben = position + Vector3.new(0, 3 + wippen, 0)
			if richtung.Magnitude > 0.01 then
				t.Wurzel.CFrame = CFrame.lookAt(oben, oben + Vector3.new(richtung.X, 0, richtung.Z))
			end
			if anteil >= 1 then
				t.Phase = if t.Phase == "Hin" then "Abladen" else "Warten"
				t.Start = jetzt + 1 -- kurz stehen bleiben
			end
		end
	end
end

----------------------------------------------------------------------
-- Steinhauer: alle paar Sekunden ein Stein ins Steinlager
----------------------------------------------------------------------

local angefangen = 0 -- angefangene Steine (Bruchteile)

local function hauerArbeiten(sekunden)
	local besitzer = Automatik.besitzer()
	if not besitzer then
		return
	end
	local d = Automatik.holen(besitzer)
	local anzahl = d.Mitarbeiter.Steinhauer or 0
	if anzahl == 0 then
		return
	end
	local werte = Automatik.werte(besitzer)
	angefangen += anzahl * werte.SteineProMinute / 60 * sekunden
	local neu = false
	while angefangen >= 1 do
		angefangen -= 1
		if Automatik.summe(d.Steinlager) < werte.LagerGroesse then
			Automatik.dazu(d.Steinlager, Automatik.zufallsStein(werte.HauerLage), 1)
			neu = true
		else
			angefangen = 0 -- Lager voll: Die Steinhauer machen Pause
		end
	end
	if neu then
		lagerAnzeigen()
		Automatik.geaendert(besitzer)
	end
end

----------------------------------------------------------------------
-- Alles neu aufbauen (Spielstand geladen, Rebirth, Mitarbeiter eingestellt, neuer Besitzer)
----------------------------------------------------------------------

local function aufbauen()
	local besitzer = Automatik.besitzer()
	local d = besitzer and Automatik.holen(besitzer)
	local hauerAnzahl = d and d.Mitarbeiter.Steinhauer or 0
	local traegerAnzahl = d and d.Mitarbeiter.Traeger or 0
	if #hauer ~= hauerAnzahl then
		hauerBauen(hauerAnzahl)
	end
	if #traeger ~= traegerAnzahl then
		-- Ladungen, die gerade unterwegs sind, gehen zurück ins Steinlager
		if d then
			for _, t in traeger do
				for id, n in t.Ladung do
					Automatik.dazu(d.Steinlager, id, n)
				end
			end
		end
		traegerBauen(traegerAnzahl)
	end
	lagerAnzeigen()
end

Automatik.NeuAufbauen.Event:Connect(function(spieler)
	if spieler == Automatik.besitzer() then
		-- Nach Rebirth oder Laden: Träger sind leer (die Lager wurden neu gesetzt)
		traegerEntfernen()
		aufbauen()
	end
end)
Automatik.BesitzerGeaendert.Event:Connect(function(neuer)
	-- Ladungen auf den Karren gehören dem alten Besitzer: zurück in sein Steinlager
	if letzterBesitzer then
		local alt = Automatik.holen(letzterBesitzer)
		for _, t in traeger do
			for id, n in t.Ladung do
				Automatik.dazu(alt.Steinlager, id, n)
			end
		end
	end
	letzterBesitzer = neuer
	traegerEntfernen()
	hauerEntfernen()
	aufbauen()
end)

----------------------------------------------------------------------
-- Was der Spieler im Fenster drückt
----------------------------------------------------------------------

local function nahAmLager(spieler)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	return wurzel ~= nil and (wurzel.Position - mitte).Magnitude < 30
end

Automatik.AktionEvent.OnServerEvent:Connect(function(spieler, aktion, extra)
	if aktion == "Daten" then
		Automatik.senden(spieler)
		return
	end
	if aktion ~= "Einstellen" and aktion ~= "LagerUpgrade" then
		return -- andere Aktionen gehören zur Fabrik
	end
	if spieler ~= Automatik.besitzer() then
		Automatik.meldung(spieler, "Das Arbeiterlager arbeitet gerade für " .. (Automatik.besitzer() and Automatik.besitzer().DisplayName or "jemand anderen") .. ".")
		return
	end
	if not nahAmLager(spieler) then
		Automatik.meldung(spieler, "Geh näher an das Arbeiterlager.")
		return
	end
	if not Fortschritt.hatGelernt(spieler, Einstellungen.BrauchtFaehigkeit) then
		Automatik.meldung(spieler, "Lerne zuerst \"Vorarbeiter\" im Skilltree (Zweig Betrieb).")
		return
	end

	if aktion == "Einstellen" and type(extra) == "string" then
		local art = GameConfig.mitarbeiterArt(extra)
		local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
		if not art or not gold then
			return
		end
		local d = Automatik.holen(spieler)
		local anzahl = d.Mitarbeiter[art.Id] or 0
		if anzahl >= art.Max then
			Automatik.meldung(spieler, "Mehr " .. art.Name .. " passen nicht ins Lager.")
			return
		end
		local preis = GameConfig.mitarbeiterPreis(art, anzahl)
		if gold.Value < preis then
			Automatik.meldung(spieler, "Zu wenig Gold! Du brauchst " .. preis .. " Gold.")
			return
		end
		gold.Value -= preis
		d.Mitarbeiter[art.Id] = anzahl + 1
		Automatik.meldung(spieler, "Ein neuer " .. art.Name .. " fängt an zu arbeiten!")
		aufbauen()
	elseif aktion == "LagerUpgrade" and type(extra) == "string" then
		local upgrade = GameConfig.upgrade(extra)
		if not upgrade or upgrade.Station ~= "Arbeiterlager" then
			return
		end
		local _, text = Fortschritt.upgradeKaufen(spieler, upgrade.Id)
		if text then
			Automatik.meldung(spieler, text)
		end
		lagerAnzeigen()
	end
	Automatik.geaendert(spieler)
end)

----------------------------------------------------------------------
-- Los geht's
----------------------------------------------------------------------

RunService.Heartbeat:Connect(traegerSchritt)

task.spawn(function()
	while true do
		task.wait(1)
		hauerArbeiten(1)
	end
end)

-- Warten, bis die Karte steht (für die Bodenhöhe des Weges)
task.defer(function()
	workspace:WaitForChild("Karte", 30)
	task.wait(1)
	pfad = pfadBerechnen()
	aufbauen()
end)

Players.PlayerAdded:Connect(function()
	lagerAnzeigen()
end)

print("[Server] Mitarbeiter bereit")
