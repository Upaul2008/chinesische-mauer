-- Mitarbeiter: Steinhauer und Träger arbeiten von selbst für dich.
--
-- Jede Parzelle (GameConfig.Parzellen) hat am Ende ihrer Steinbruch-Reihe ein eigenes Arbeiterlager
-- (Hütte mit Schild) und daneben das Steinlager (große Holzkiste). Es arbeitet nur für den Spieler,
-- dem die Parzelle gerade gehört.
--   Hütte, "Mitarbeiter" (E): Fenster zum Einstellen und Verbessern (src/client/Automatik.client.luau)
--   Steinlager, "Steine nehmen" (E): Steine aus dem Lager in deinen Rucksack
--
-- Steinhauer stehen am Rand der Grube und schlagen mit der Spitzhacke. Alle paar Sekunden
-- landet ein Stein im Steinlager. Welche Steinart, hängt davon ab, wie tief sie graben
-- (Upgrade "Tiefer graben"): Sie benutzen dieselben Chancen wie die Lagen deines BESTEN
-- Steinbruchs (Automatik.besterBruch). Mit jedem neuen Steinbruch bringen sie also edlere Steine.
-- Die Grube selbst wird dabei nicht kleiner (sonst wäre sie für dich schnell leer).
--
-- Träger holen eine Ladung aus dem Steinlager, tragen sie in zwei Körben an einer Schulterstange die Straße entlang
-- bis zur Fabrik, legen die Steine ins Fabriklager und laufen zurück.
-- Ist das Fabriklager voll, warten sie vor der Fabrik.
--
-- Die Zahlen stehen in GameConfig.Mitarbeiter, die Upgrades in GameConfig.Upgrades
-- (Station = "Arbeiterlager"), die Daten des Spielers in Automatik.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Pruefen = require(ReplicatedStorage.Shared.Pruefen)
local Automatik = require(script.Parent.Automatik)
local Fortschritt = require(script.Parent.Fortschritt)
local BauHelfer = require(script.Parent.BauHelfer)
local TraegerWeg = require(ReplicatedStorage.Shared.TraegerWeg)
local Parzellen = require(script.Parent.Parzellen)

local Einstellungen = GameConfig.Mitarbeiter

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

local hauptOrdner = BauHelfer.neuerOrdner("Arbeiterlager", workspace)
local hauptFiguren = BauHelfer.neuerOrdner("Mitarbeiter", workspace)

local lager = {} -- [parzelle] = { Parzelle, Mitte, Ordner, Figuren, LagerSteine, LagerText, Hauer, Traeger, Angefangen, Pfad }

local function lagerVon(spieler)
	local parzelle = spieler and spieler.Parent and Parzellen.von(spieler)
	return parzelle and lager[parzelle]
end

local lagerAnzeigen -- kommt weiter unten

local function lagerBauen(parzelle)
local L = { Parzelle = parzelle, Hauer = {}, Traeger = {}, Angefangen = 0, LagerSteine = {} }
lager[parzelle] = L
local ordner = BauHelfer.neuerOrdner("Arbeiterlager_" .. parzelle, hauptOrdner)
L.Ordner = ordner
L.Figuren = BauHelfer.neuerOrdner("Mitarbeiter_" .. parzelle, hauptFiguren)
L.Figuren:SetAttribute("Parzelle", parzelle)

local mitte = GameConfig.arbeiterlagerMitte(parzelle)
L.Mitte = mitte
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
	label.Text = "Arbeiterlager " .. parzelle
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
local lagerCF = CFrame.new(mitte + TraegerWeg.LagerVersatz)
local lagerSteine = L.LagerSteine -- Steine in der Kiste, die je nach Füllstand sichtbar werden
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
	L.LagerText = schild("Steinlager", Color3.fromRGB(255, 230, 160), anzeige)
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

lagerPrompt.Triggered:Connect(function(spieler)
	if spieler ~= Parzellen.besitzer(parzelle) then
		Automatik.meldung(spieler, "Das ist nicht dein Steinlager. Deins steht auf deiner eigenen Parzelle.")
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
	lagerAnzeigen(L)
	Automatik.geaendert(spieler)
end)

huettePrompt.Triggered:Connect(function(spieler)
	if spieler ~= Parzellen.besitzer(parzelle) then
		Automatik.meldung(spieler, "Das ist nicht dein Arbeiterlager. Deins steht auf deiner eigenen Parzelle.")
		return
	end
	Automatik.senden(spieler)
	Automatik.OeffnenEvent:FireClient(spieler, "Arbeiterlager")
end)
return L
end

for parzelle = 1, GameConfig.Parzellen.Anzahl do
	lagerBauen(parzelle)
end

-- Steinlager-Anzeige und sichtbare Steine an den Füllstand anpassen
function lagerAnzeigen(L)
	local lagerText, lagerSteine = L.LagerText, L.LagerSteine
	local besitzer = Parzellen.besitzer(L.Parzelle)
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



----------------------------------------------------------------------
-- Figuren: chinesische Arbeiter mit Strohhut (Dǒulì), Tunika, roter Schärpe und Zopf
--
-- Jede Figur ist ein Model aus festen (verankerten) Teilen. Jedes Teil hat zwei Attribute:
--   Glied   = zu welchem Körperteil es gehört ("Koerper", "Kopf", "ArmL", "ArmR", "BeinL",
--             "BeinR", "KorbV", "KorbH")
--   Versatz = wo es in der Grundhaltung sitzt, gemessen von der "Wurzel" (Mitte des Oberkörpers)
-- Am Model steht für jedes Glied sein Drehpunkt (Attribut "Drehpunkt_<Glied>", z. B. die Schulter).
-- Die Bewegung (Hacke schwingen, Laufen, Körbe schaukeln) macht der Client in
-- src/client/MitarbeiterAnimation.client.luau. So läuft alles flüssig, ohne den Server zu bremsen.
----------------------------------------------------------------------

local HAUT = { Color3.fromRGB(245, 210, 170), Color3.fromRGB(225, 180, 135), Color3.fromRGB(195, 145, 100) }
local HAARE = Color3.fromRGB(25, 20, 20)
local SCHAERPE = Color3.fromRGB(175, 35, 30)
local SCHUH = Color3.fromRGB(30, 28, 26)
local WICKEL = Color3.fromRGB(205, 195, 170)
local BAMBUS = Color3.fromRGB(195, 175, 105)
local KORB = Color3.fromRGB(165, 125, 70)

local ARTEN = {
	Steinhauer = { Tunika = Color3.fromRGB(150, 100, 65), Hose = Color3.fromRGB(80, 68, 55), Saum = Color3.fromRGB(110, 70, 45) },
	Traeger = { Tunika = Color3.fromRGB(55, 85, 145), Hose = Color3.fromRGB(45, 48, 60), Saum = Color3.fromRGB(35, 55, 100) },
}

local function figurBauen(art, zufall)
	local farben = ARTEN[art]
	local modell = Instance.new("Model")
	modell.Name = art
	modell:SetAttribute("Art", art)
	local wurzel = geist(teil("Wurzel", Vector3.new(0.2, 0.2, 0.2), CFrame.new(), Color3.new(1, 1, 1), nil, modell))
	wurzel.Transparency = 1
	modell.PrimaryPart = wurzel
	local haut = HAUT[zufall:NextInteger(1, #HAUT)]

	local function p(glied, name, groesse, versatz, farbe, material, form)
		local t = geist(teil(name, groesse, versatz, farbe, material or Enum.Material.SmoothPlastic, modell))
		if form then
			t.Shape = form
		end
		t:SetAttribute("Glied", glied)
		t:SetAttribute("Versatz", versatz)
		return t
	end
	local function drehpunkt(glied, cf)
		modell:SetAttribute("Drehpunkt_" .. glied, cf)
	end
	local stoff = Enum.Material.Fabric

	-- Oberkörper: Tunika mit Kreuzkragen, Saum über den Hüften, rote Schärpe mit Knoten
	p("Koerper", "Tunika", Vector3.new(2, 1.9, 1.05), CFrame.new(0, 0.05, 0), farben.Tunika, stoff)
	p("Koerper", "Saum", Vector3.new(2.15, 0.75, 1.15), CFrame.new(0, -1.15, 0), farben.Tunika, stoff)
	p("Koerper", "Saumkante", Vector3.new(2.17, 0.15, 1.17), CFrame.new(0, -1.5, 0), farben.Saum, stoff)
	p("Koerper", "Schaerpe", Vector3.new(2.2, 0.35, 1.2), CFrame.new(0, -0.7, 0), SCHAERPE, stoff)
	p("Koerper", "Knoten", Vector3.new(0.35, 0.35, 0.2), CFrame.new(0.55, -0.7, -0.66), SCHAERPE, stoff)
	p("Koerper", "Band", Vector3.new(0.18, 0.7, 0.08), CFrame.new(0.5, -1.15, -0.67) * CFrame.Angles(0, 0, math.rad(8)), SCHAERPE, stoff)
	p("Koerper", "Band", Vector3.new(0.18, 0.6, 0.08), CFrame.new(0.65, -1.1, -0.67) * CFrame.Angles(0, 0, math.rad(-10)), SCHAERPE, stoff)
	p("Koerper", "Kragen", Vector3.new(0.22, 1.5, 0.06), CFrame.new(0.2, 0.35, -0.55) * CFrame.Angles(0, 0, math.rad(32)), farben.Saum, stoff)
	p("Koerper", "Kragen", Vector3.new(1.1, 0.22, 0.06), CFrame.new(0, 0.9, -0.55), farben.Saum, stoff)
	p("Koerper", "Knopf", Vector3.new(0.14, 0.14, 0.06), CFrame.new(0.55, 0.35, -0.57), Color3.fromRGB(220, 190, 90), Enum.Material.Metal)
	p("Koerper", "Hals", Vector3.new(0.5, 0.35, 0.5), CFrame.new(0, 1.15, 0), haut)
	if art == "Steinhauer" then
		-- Lederschurz und ein Flicken auf dem Rücken
		p("Koerper", "Schurz", Vector3.new(1.5, 1.5, 0.1), CFrame.new(0, -1.05, -0.65), Color3.fromRGB(110, 75, 45), Enum.Material.Leather)
		p("Koerper", "Flicken", Vector3.new(0.6, 0.6, 0.06), CFrame.new(-0.4, 0.2, 0.55), farben.Saum, stoff)
	end

	-- Kopf mit Gesicht, Haaren und Zopf, darauf der spitze Strohhut
	drehpunkt("Kopf", CFrame.new(0, 1.2, 0))
	p("Kopf", "Kopf", Vector3.new(1.15, 1.2, 1.1), CFrame.new(0, 1.85, 0), haut)
	for _, seite in { -1, 1 } do
		p("Kopf", "Auge", Vector3.new(0.2, 0.1, 0.05), CFrame.new(seite * 0.25, 1.95, -0.56), Color3.fromRGB(20, 15, 15))
		p("Kopf", "Braue", Vector3.new(0.3, 0.06, 0.05), CFrame.new(seite * 0.26, 2.1, -0.56) * CFrame.Angles(0, 0, seite * math.rad(-8)), HAARE)
	end
	p("Kopf", "Nase", Vector3.new(0.14, 0.22, 0.08), CFrame.new(0, 1.8, -0.59), haut)
	p("Kopf", "Mund", Vector3.new(0.34, 0.06, 0.05), CFrame.new(0, 1.55, -0.56), Color3.fromRGB(140, 60, 55))
	p("Kopf", "Haare", Vector3.new(1.2, 1.0, 0.4), CFrame.new(0, 1.95, 0.42), HAARE)
	p("Kopf", "Zopf", Vector3.new(0.22, 1.9, 0.22), CFrame.new(0, 1.05, 0.66) * CFrame.Angles(math.rad(-6), 0, 0), HAARE, stoff)
	p("Kopf", "Zopfband", Vector3.new(0.27, 0.2, 0.27), CFrame.new(0, 0.15, 0.72), SCHAERPE, stoff)
	-- Strohhut aus Scheiben, die nach oben kleiner werden (sieht aus wie ein flacher Kegel)
	local hutY = 2.5
	for i, durchmesser in { 3.8, 3.0, 2.2, 1.45, 0.75, 0.3 } do
		local farbe = STROH:Lerp(Color3.fromRGB(170, 135, 70), (i % 2) * 0.25 + zufall:NextNumber(0, 0.1))
		p("Kopf", "Hut", Vector3.new(0.14, durchmesser, durchmesser), CFrame.new(0, hutY + (i - 1) * 0.13, 0) * CFrame.Angles(0, 0, math.rad(90)), farbe, Enum.Material.Grass, Enum.PartType.Cylinder)
	end
	p("Kopf", "Hutband", Vector3.new(0.08, 1.5, 1.5), CFrame.new(0, hutY + 0.33, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(120, 45, 35), stoff, Enum.PartType.Cylinder)
	p("Kopf", "Kinnband", Vector3.new(1.2, 0.05, 0.05), CFrame.new(0, 1.3, -0.35), Color3.fromRGB(90, 60, 35), stoff)

	-- Beine: Hose, Wadenwickel, Stoffschuhe. Drehpunkt an der Hüfte.
	for _, s in { { "BeinL", -0.5 }, { "BeinR", 0.5 } } do
		local glied, x = s[1], s[2]
		drehpunkt(glied, CFrame.new(x, -1.0, 0))
		p(glied, "Hose", Vector3.new(0.85, 1.55, 0.85), CFrame.new(x, -1.9, 0), farben.Hose, stoff)
		p(glied, "Wickel", Vector3.new(0.9, 0.4, 0.9), CFrame.new(x, -2.5, 0), WICKEL, stoff)
		p(glied, "Schuh", Vector3.new(0.85, 0.35, 1.2), CFrame.new(x, -2.83, -0.15), SCHUH, stoff)
	end

	-- Arme: weiter Ärmel, Stulpe, Hand. Drehpunkt an der Schulter.
	for _, s in { { "ArmL", -1.38 }, { "ArmR", 1.38 } } do
		local glied, x = s[1], s[2]
		drehpunkt(glied, CFrame.new(x, 0.8, 0))
		p(glied, "Aermel", Vector3.new(0.75, 1.35, 0.8), CFrame.new(x, 0.25, 0), farben.Tunika, stoff)
		p(glied, "Stulpe", Vector3.new(0.95, 0.4, 0.95), CFrame.new(x, -0.6, 0), farben.Saum, stoff)
		p(glied, "Hand", Vector3.new(0.55, 0.55, 0.55), CFrame.new(x, -1.05, 0), haut)
	end

	if art == "Steinhauer" then
		-- Spitzhacke in der rechten Hand: Holzstiel nach vorne, eiserner Kopf mit zwei Spitzen
		p("ArmR", "Stiel", Vector3.new(0.25, 0.25, 3.2), CFrame.new(1.38, -1.05, -1.4), Color3.fromRGB(120, 80, 45), Enum.Material.Wood)
		p("ArmR", "Bindung", Vector3.new(0.35, 0.35, 0.4), CFrame.new(1.38, -1.05, -2.85), Color3.fromRGB(80, 55, 30), stoff)
		p("ArmR", "Hacke", Vector3.new(0.3, 1.0, 0.4), CFrame.new(1.38, -0.55, -2.95) * CFrame.Angles(math.rad(-15), 0, 0), Color3.fromRGB(85, 88, 95), Enum.Material.Metal)
		local spitze = p("ArmR", "Spitze", Vector3.new(0.3, 1.2, 0.35), CFrame.new(1.38, -1.75, -3.05) * CFrame.Angles(math.rad(20), 0, 0), Color3.fromRGB(110, 115, 125), Enum.Material.Metal)
		local splitter = Instance.new("ParticleEmitter")
		splitter.Name = "Splitter"
		splitter.Color = ColorSequence.new(Color3.fromRGB(150, 145, 135), Color3.fromRGB(110, 105, 100))
		splitter.Size = NumberSequence.new(0.3, 0.05)
		splitter.Lifetime = NumberRange.new(0.4, 0.8)
		splitter.Speed = NumberRange.new(6, 11)
		splitter.SpreadAngle = Vector2.new(60, 60)
		splitter.Acceleration = Vector3.new(0, -35, 0)
		splitter.Rate = 0 -- der Client lässt sie bei jedem Schlag sprühen (Emit)
		splitter.Parent = spitze
		local staub = Instance.new("ParticleEmitter")
		staub.Name = "Staub"
		staub.Color = ColorSequence.new(Color3.fromRGB(190, 180, 165))
		staub.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 2) })
		staub.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
		staub.Lifetime = NumberRange.new(0.6, 1)
		staub.Speed = NumberRange.new(1, 3)
		staub.SpreadAngle = Vector2.new(180, 180)
		staub.Rate = 0
		staub.Parent = spitze
	else
		-- Schulterstange aus Bambus mit zwei geflochtenen Körben vorne und hinten
		p("Koerper", "Stange", Vector3.new(0.22, 0.22, 7.2), CFrame.new(0.95, 1.2, 0), BAMBUS, Enum.Material.Wood)
		for _, z in { -2.4, -0.8, 0.8, 2.4 } do
			p("Koerper", "Knoten", Vector3.new(0.28, 0.28, 0.12), CFrame.new(0.95, 1.2, z), Color3.fromRGB(160, 140, 80), Enum.Material.Wood)
		end
		for _, s in { { "KorbV", -3.3 }, { "KorbH", 3.3 } } do
			local glied, z = s[1], s[2]
			drehpunkt(glied, CFrame.new(0.95, 1.2, z))
			for _, dx in { -0.55, 0.55 } do
				p(glied, "Seil", Vector3.new(0.06, 1.9, 0.06), CFrame.new(0.95 + dx * 0.6, 0.25, z) * CFrame.Angles(0, 0, -dx * 0.5), Color3.fromRGB(150, 120, 80), stoff)
			end
			p(glied, "Korb", Vector3.new(1.5, 1.0, 1.5), CFrame.new(0.95, -1.15, z), KORB, Enum.Material.Wood)
			p(glied, "Rand", Vector3.new(1.65, 0.15, 1.65), CFrame.new(0.95, -0.62, z), Color3.fromRGB(130, 95, 50), Enum.Material.Wood)
			p(glied, "Boden", Vector3.new(1.3, 0.12, 1.3), CFrame.new(0.95, -1.7, z), Color3.fromRGB(130, 95, 50), Enum.Material.Wood)
			for i = 1, 3 do
				local stein = p(glied, "Stein", Vector3.new(0.7, 0.6, 0.7), CFrame.new(0.95 + (i - 2) * 0.4, -0.45, z + (i % 2 - 0.5) * 0.4) * CFrame.Angles(i, i * 2, 0), GameConfig.Steinarten[1].Farbe, Enum.Material.Slate)
				stein.Transparency = 1
			end
		end
	end
	return modell, wurzel
end

-- Teile an ihren Platz stellen: Wurzel bei "cf", jedes Teil an seinem Versatz (Grundhaltung).
-- (Der Client bewegt sie danach weiter.)
local function figurHinstellen(modell, cf)
	modell:SetAttribute("Wurzel", cf)
	for _, t in modell:GetChildren() do
		if t:IsA("BasePart") then
			local versatz = t:GetAttribute("Versatz")
			t.CFrame = if versatz then cf * versatz else cf
		end
	end
end

----------------------------------------------------------------------
-- Steinhauer am Rand der Grube (am besten freigeschalteten Steinbruch der eigenen Parzelle)
----------------------------------------------------------------------

-- Stellplätze: abwechselnd am Nord- und Südrand, schauen zur Grube
local function hauerPlaetze(L, spieler)
	local bruch = if spieler then Automatik.besterBruch(spieler) else GameConfig.Steinbrueche[1]
	local grube = GameConfig.bruchMitte(bruch, L.Parzelle)
	local randAbstand = bruch.Laenge / 2 + 4 -- so weit vom Mittelpunkt der Grube stehen sie
	local plaetze = {}
	for i = 1, 10 do
		local seite = if i % 2 == 1 then -1 else 1
		local spalte = math.ceil(i / 2) -- 1 bis 5
		local x = grube.X + (spalte - 3) * 7
		local position = Vector3.new(x, 3.3, grube.Z + seite * randAbstand)
		plaetze[i] = CFrame.lookAt(position, Vector3.new(x, 3.3, grube.Z))
	end
	return plaetze, bruch.Id
end

local function hauerEntfernen(L)
	for _, h in L.Hauer do
		h:Destroy()
	end
	L.Hauer = {}
end

local function hauerBauen(L, anzahl, spieler)
	hauerEntfernen(L)
	local zufall = Random.new(11)
	local plaetze, bruchId = hauerPlaetze(L, spieler)
	L.HauerBruch = bruchId
	for i = 1, math.min(anzahl, #plaetze) do
		local modell = figurBauen("Steinhauer", zufall)
		local platz = plaetze[i]
		-- Ein Felsbrocken vor dem Steinhauer, an dem er arbeitet, und ein kleiner Haufen daneben
		local fels = geist(teil("Fels", Vector3.new(2.6, 2.2, 2.4), platz * CFrame.new(0.6, -2.4, -3.6) * CFrame.Angles(0.3, 0.7, 0.2), Color3.fromRGB(125, 120, 112), Enum.Material.Slate, modell))
		fels.CanCollide = true
		for k = 1, 4 do
			geist(teil("Brocken", Vector3.new(0.7, 0.6, 0.7) * zufall:NextNumber(0.7, 1.3), platz * CFrame.new(-1.6 + zufall:NextNumber(-0.6, 0.6), -3.0, -2 + k * 0.4) * CFrame.Angles(k, k * 2, 0), Color3.fromRGB(145, 140, 130), Enum.Material.Slate, modell))
		end
		-- Takt und Startzeit, damit nicht alle im Gleichschritt hacken
		modell:SetAttribute("Takt", zufall:NextNumber(1.1, 1.5))
		modell:SetAttribute("Versetzt", zufall:NextNumber(0, 2))
		modell:SetAttribute("Parzelle", L.Parzelle)
		modell.Parent = L.Figuren
		figurHinstellen(modell, platz)
		table.insert(L.Hauer, modell)
	end
end

----------------------------------------------------------------------
-- Träger mit Schulterstange und zwei Körben
----------------------------------------------------------------------

local karteFertig = false

local function holePfad(L)
	if not L.Pfad then
		L.Pfad = TraegerWeg.berechnen(L.Parzelle)
	end
	return L.Pfad
end

-- Wie lange dauert ein Weg (hin oder zurück)? Jede Parzelle hat ihren eigenen Weg zur eigenen
-- Fabrikhalle, die äußeren sind länger. Damit niemand im Nachteil ist, dauert jeder Weg so lange
-- wie der kürzeste: Auf längeren Wegen laufen die Träger einfach etwas schneller.
local kuerzesterWeg = nil
local function wegZeit(L, werte)
	if not kuerzesterWeg then
		for _, anderes in lager do
			kuerzesterWeg = math.min(kuerzesterWeg or math.huge, holePfad(anderes).Laenge)
		end
	end
	return math.min(holePfad(L).Laenge, kuerzesterWeg) / werte.TraegerTempo
end

-- Für die Rechnung "Während du weg warst": eine ganze Fahrt hin und zurück, plus Laden
Automatik.fahrtDauer = function(werte, spieler)
	local L = lagerVon(spieler) or lager[1]
	return 2 * wegZeit(L, werte) + 6
end

local function traegerEntfernen(L)
	for _, t in L.Traeger do
		t.Modell:Destroy()
	end
	L.Traeger = {}
end

-- Phase am Model eintragen: Daraus rechnet der Client, wo der Träger gerade läuft
local function phaseSetzen(t, phase, start, dauer)
	t.Phase, t.Start, t.Dauer = phase, start, dauer
	t.Modell:SetAttribute("Phase", phase)
	t.Modell:SetAttribute("Start", start)
	t.Modell:SetAttribute("Dauer", dauer)
end

local function traegerBauen(L, anzahl)
	traegerEntfernen(L)
	local zufall = Random.new(23)
	local jetzt = workspace:GetServerTimeNow()
	for i = 1, anzahl do
		local modell = figurBauen("Traeger", zufall)
		local steine = {}
		for _, t in modell:GetChildren() do
			if t.Name == "Stein" then
				table.insert(steine, t)
			end
		end
		modell:SetAttribute("Parzelle", L.Parzelle) -- der Client sucht damit den richtigen Weg
		modell.Parent = L.Figuren
		local start, richtung = TraegerWeg.punkt(holePfad(L), 0)
		figurHinstellen(modell, CFrame.lookAt(start + Vector3.new(0, 3, 0), start + Vector3.new(0, 3, 0) + richtung))
		local t = { Modell = modell, Steine = steine, Ladung = {}, Nummer = i }
		phaseSetzen(t, "Warten", jetzt + (i - 1) * 3, 0) -- nicht alle gleichzeitig losschicken
		table.insert(L.Traeger, t)
	end
end

-- Was gerade in den Körben liegt (zum Speichern: kommt zurück ins Steinlager)
Automatik.karrenLadung = function(spieler)
	local summe = {}
	local L = lagerVon(spieler)
	if L and L.Spieler == spieler then
		for _, t in L.Traeger do
			for id, n in t.Ladung do
				Automatik.dazu(summe, id, n)
			end
		end
	end
	return summe
end

-- Steine in den Körben zeigen (Farbe der wertvollsten Steinart)
local function koerbeFuellen(t)
	local summe = Automatik.summe(t.Ladung)
	local beste = nil
	for _, art in GameConfig.Steinarten do
		if (t.Ladung[art.Id] or 0) > 0 then
			beste = art
		end
	end
	local sichtbar = if summe > 0 then math.clamp(math.ceil(summe / 4), 2, #t.Steine) else 0
	for i, stein in t.Steine do
		stein.Transparency = if i <= sichtbar then 0 else 1
		if beste then
			stein.Color = beste.Farbe
		end
	end
end

-- Alle 0,2 Sekunden: Ist ein Träger angekommen? Dann laden, abladen oder umkehren.
-- (Das Laufen selbst zeigt der Client.) Die Steine kommen ins Fabriklager des Besitzers.
local function traegerSchritt(L)
	local besitzer = L.Spieler
	if not besitzer or #L.Traeger == 0 then
		return
	end
	local d = Automatik.holen(besitzer)
	local werte = Automatik.werte(besitzer)
	local jetzt = workspace:GetServerTimeNow()

	for _, t in L.Traeger do
		local vergangen = jetzt - t.Start
		if t.Phase == "Warten" then
			-- am Steinlager: aufladen, sobald Steine da sind
			if vergangen >= 0 then
				local ladung, gesamt = Automatik.nehmen(d.Steinlager, werte.TraegerLadung)
				if gesamt > 0 then
					t.Ladung = ladung
					koerbeFuellen(t)
					lagerAnzeigen(L)
					Automatik.geaendert(besitzer)
					phaseSetzen(t, "Hin", jetzt, wegZeit(L, werte))
				else
					t.Start = jetzt + 2 -- in 2 Sekunden noch mal schauen (steht weiter da)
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
				koerbeFuellen(t)
				if Automatik.summe(t.Ladung) > 0 then
					t.Start = jetzt + 3 -- Fabriklager voll: warten
				else
					phaseSetzen(t, "Zurueck", jetzt, wegZeit(L, werte))
				end
			end
		elseif vergangen >= t.Dauer then
			-- angekommen: kurz stehen bleiben (Körbe absetzen oder aufnehmen)
			phaseSetzen(t, if t.Phase == "Hin" then "Abladen" else "Warten", jetzt + 1.5, 0)
		end
	end
end

----------------------------------------------------------------------
-- Steinhauer: alle paar Sekunden ein Stein ins Steinlager
----------------------------------------------------------------------

local function hauerArbeiten(L, sekunden)
	local besitzer = L.Spieler
	if not besitzer then
		return
	end
	local d = Automatik.holen(besitzer)
	local anzahl = d.Mitarbeiter.Steinhauer or 0
	if anzahl == 0 then
		return
	end
	local werte = Automatik.werte(besitzer)
	L.Angefangen += anzahl * werte.SteineProMinute / 60 * sekunden
	local neu = false
	while L.Angefangen >= 1 do
		L.Angefangen -= 1
		if Automatik.summe(d.Steinlager) < werte.LagerGroesse then
			Automatik.dazu(d.Steinlager, Automatik.zufallsStein(werte.HauerLage, werte.Bruch), 1)
			neu = true
		else
			L.Angefangen = 0 -- Lager voll: Die Steinhauer machen Pause
		end
	end
	if neu then
		lagerAnzeigen(L)
		Automatik.geaendert(besitzer)
	end
end

----------------------------------------------------------------------
-- Alles neu aufbauen (Spielstand geladen, Rebirth, Mitarbeiter eingestellt, neuer Besitzer)
----------------------------------------------------------------------

local function aufbauen(L)
	if not karteFertig then
		return -- der Weg braucht die fertige Karte (Bodenhöhe)
	end
	local besitzer = L.Spieler
	local d = besitzer and Automatik.holen(besitzer)
	local hauerAnzahl = d and d.Mitarbeiter.Steinhauer or 0
	local traegerAnzahl = d and d.Mitarbeiter.Traeger or 0
	-- Neuer Steinbruch freigeschaltet? Dann ziehen die Steinhauer dorthin um.
	local bruchId = if besitzer then Automatik.besterBruch(besitzer).Id else nil
	if #L.Hauer ~= hauerAnzahl or (hauerAnzahl > 0 and L.HauerBruch ~= bruchId) then
		hauerBauen(L, hauerAnzahl, besitzer)
	end
	if #L.Traeger ~= traegerAnzahl then
		-- Ladungen, die gerade unterwegs sind, gehen zurück ins Steinlager
		if d then
			for _, t in L.Traeger do
				for id, n in t.Ladung do
					Automatik.dazu(d.Steinlager, id, n)
				end
			end
		end
		traegerBauen(L, traegerAnzahl)
	end
	lagerAnzeigen(L)
end

Automatik.NeuAufbauen.Event:Connect(function(spieler)
	local L = lagerVon(spieler)
	if L and L.Spieler == spieler then
		-- Nach Rebirth oder Laden: Träger sind leer (die Lager wurden neu gesetzt)
		traegerEntfernen(L)
		aufbauen(L)
	end
end)

-- Neuer Spieler auf der Parzelle: Das Lager arbeitet ab jetzt für ihn
Parzellen.Zugewiesen.Event:Connect(function(spieler, parzelle)
	local L = lager[parzelle]
	L.Spieler = spieler
	L.Angefangen = 0
	traegerEntfernen(L)
	hauerEntfernen(L)
	aufbauen(L)
end)
for parzelle, spieler in Parzellen.alle() do
	lager[parzelle].Spieler = spieler
end

-- Spieler weg: Seine Körbe hat der DataStore beim Speichern schon zurück ins Steinlager gezählt
Parzellen.Freigegeben.Event:Connect(function(parzelle)
	local L = lager[parzelle]
	L.Spieler = nil
	traegerEntfernen(L)
	hauerEntfernen(L)
	lagerAnzeigen(L)
end)

-- Ein neuer Steinbruch wurde freigeschaltet: Steinhauer ziehen um
Players.PlayerAdded:Connect(function(spieler)
	spieler:GetAttributeChangedSignal("Steinbrueche"):Connect(function()
		local L = lagerVon(spieler)
		if L and L.Spieler == spieler then
			aufbauen(L)
		end
	end)
end)

----------------------------------------------------------------------
-- Was der Spieler im Fenster drückt
----------------------------------------------------------------------

local function nahAmLager(spieler, L)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	return wurzel ~= nil and (wurzel.Position - L.Mitte).Magnitude < 30
end

Automatik.AktionEvent.OnServerEvent:Connect(function(spieler, aktion, extra)
	if aktion == "Daten" then
		Automatik.geaendert(spieler) -- wird gesammelt und höchstens alle 0,4 Sekunden geschickt
		return
	end
	if aktion ~= "Einstellen" and aktion ~= "LagerUpgrade" then
		return -- andere Aktionen gehören zur Fabrik
	end
	if not Pruefen.spielstandBereit(spieler) then
		Automatik.meldung(spieler, Pruefen.LAEDT_TEXT)
		return
	end
	local L = lagerVon(spieler)
	if not L then
		return
	end
	if not nahAmLager(spieler, L) then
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
		aufbauen(L)
	elseif aktion == "LagerUpgrade" and type(extra) == "string" then
		local upgrade = GameConfig.upgrade(extra)
		if not upgrade or upgrade.Station ~= "Arbeiterlager" then
			return
		end
		local _, text = Fortschritt.upgradeKaufen(spieler, upgrade.Id)
		if text then
			Automatik.meldung(spieler, text)
		end
		lagerAnzeigen(L)
	end
	Automatik.geaendert(spieler)
end)

----------------------------------------------------------------------
-- Los geht's
----------------------------------------------------------------------

task.spawn(function()
	while true do
		task.wait(0.2)
		for _, L in lager do
			traegerSchritt(L)
		end
	end
end)

task.spawn(function()
	while true do
		task.wait(1)
		for _, L in lager do
			hauerArbeiten(L, 1)
		end
	end
end)

-- Warten, bis die Karte steht (für die Bodenhöhe des Weges)
task.defer(function()
	workspace:WaitForChild("Karte", 30)
	task.wait(1)
	karteFertig = true
	for _, L in lager do
		L.Pfad = TraegerWeg.berechnen(L.Parzelle)
		kuerzesterWeg = nil -- mit der fertigen Karte neu ausrechnen
		aufbauen(L)
	end
end)

print("[Server] Mitarbeiter bereit")
