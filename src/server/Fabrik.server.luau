-- Fabrik: eine Halle, in der du selbst eine Fertigungsstraße baust.
--
-- Die Halle steht zwischen Stadt und Mauer, südlich der Hauptstraße (GameConfig.Fabrik.Position).
-- Drinnen ist ein Raster aus Feldern (GameConfig.Fabrik.Breite x Tiefe). Links (Westen) steht
-- die Steinannahme, rechts (Osten) die Ziegelkiste, beide in derselben Reihe.
--
-- So läuft es:
--   1. Rohsteine liegen im Fabriklager (Träger bringen sie, oder du lädst sie an der
--      Steinannahme ab). Die Steinannahme legt sie als "Palette" (ein paar Steine derselben Art)
--      auf das Feld rechts neben sich, wenn dort ein Band oder eine Maschine steht.
--   2. Jedes Band und jede Maschine schiebt die Palette in ihre Pfeilrichtung ein Feld weiter.
--      Ist das nächste Feld leer (nichts aufgestellt) oder besetzt, wartet die Palette.
--   3. Eine Maschine verarbeitet nur, was zu ihr passt (GameConfig.Fabrik.Maschinen, Von -> Zu).
--      Alles andere schiebt sie einfach weiter wie ein Band.
--   4. In der Ziegelkiste werden fertige Ziegel gezählt (Ziegellager). Unfertiges geht als
--      Rohstein zurück ins Fabriklager.
--
-- Bauen: Im Fenster am Pult (src/client/Automatik.client.luau) kauft man Maschinen, dann
-- geht man in den Baumodus (src/client/FabrikBauen.client.luau) und stellt sie aufs Raster.
-- Der Server prüft alles noch einmal (gehört dir? hast du noch eine? ist das Feld frei?).
--
-- Verteiler schicken Paletten abwechselnd geradeaus, links und rechts weiter. Dampfgeneratoren
-- liefern Strom (siehe GameConfig.Fabrik). Ohne genug Strom arbeiten die Maschinen langsamer.
--
-- Jede aufgestellte Maschine ist ein Model in workspace.Fabrik.Maschinen mit den Attributen
-- Typ, X, Z, Richtung. Der Baumodus liest sie, um freie Felder zu erkennen.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Automatik = require(script.Parent.Automatik)
local Fortschritt = require(script.Parent.Fortschritt)
local BauHelfer = require(script.Parent.BauHelfer)

local F = GameConfig.Fabrik
local ZELLE = F.Zelle
local RICHTUNGEN = GameConfig.FabrikRichtungen
local BODEN = 0.4 -- Oberkante des Hallenbodens
local BAND_HOEHE = 1 -- Oberkante der Bänder über dem Boden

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

local function deko(t)
	t.CanCollide = false
	t.CanQuery = false
	t.CanTouch = false
	return t
end

local function partikel(name, eltern, einstellungen)
	local p = Instance.new("ParticleEmitter")
	p.Name = name
	p.Enabled = false
	for eigenschaft, wert in einstellungen do
		p[eigenschaft] = wert
	end
	p.Parent = eltern
	return p
end

local function schild(text, farbe, eltern, groesse)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Schild"
	gui.Size = groesse or UDim2.fromScale(8, 2)
	gui.MaxDistance = 90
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

local BETON = Color3.fromRGB(150, 148, 142)
local WAND = Color3.fromRGB(160, 95, 70)
local STAHL = Color3.fromRGB(80, 84, 92)
local GELB = Color3.fromRGB(240, 190, 40)

----------------------------------------------------------------------
-- Die Halle
----------------------------------------------------------------------

local hallenBreite = F.Breite * ZELLE + 2 * F.Rand -- Ost-West
local hallenTiefe = F.Tiefe * ZELLE + 2 * F.Rand -- Nord-Süd
local mitte = F.Position
local nordZ = mitte.Z - hallenTiefe / 2
local suedZ = mitte.Z + hallenTiefe / 2
local westX = mitte.X - hallenBreite / 2
local ostX = mitte.X + hallenBreite / 2
local H = F.WandHoehe

local fabrikOrdner = BauHelfer.neuerOrdner("Fabrik", workspace)
local halle = BauHelfer.neuerOrdner("Halle", fabrikOrdner)
local maschinenOrdner = BauHelfer.neuerOrdner("Maschinen", fabrikOrdner)
local warenOrdner = BauHelfer.neuerOrdner("Paletten", fabrikOrdner)
local rasterOrdner = BauHelfer.neuerOrdner("Raster", fabrikOrdner) -- die Felder (der Baumodus zeigt mit der Maus darauf)

-- Boden aus Beton, das Raster als Schachbrett aus helleren und dunkleren Platten
teil("Boden", Vector3.new(hallenBreite, BODEN, hallenTiefe), CFrame.new(mitte.X, BODEN / 2, mitte.Z), BETON, Enum.Material.Concrete, halle)
for x = 1, F.Breite do
	for z = 1, F.Tiefe do
		-- Die Reihe von der Steinannahme zur Ziegelkiste ist sandfarben: Dort muss die
		-- Straße liegen. Im Baumodus sieht man sonst schräg von oben kaum, welche Reihe das ist.
		local hell, dunkel = Color3.fromRGB(120, 120, 118), Color3.fromRGB(105, 105, 104)
		if z == F.Reihe then
			hell, dunkel = Color3.fromRGB(170, 140, 95), Color3.fromRGB(155, 127, 86)
		end
		local feld = deko(teil(
			"Feld",
			Vector3.new(ZELLE - 0.3, 0.05, ZELLE - 0.3),
			CFrame.new(GameConfig.fabrikZellenMitte(x, z) + Vector3.new(0, BODEN + 0.02, 0)),
			if (x + z) % 2 == 0 then hell else dunkel,
			Enum.Material.Concrete,
			rasterOrdner
		))
		feld.CanQuery = true -- damit der Baumodus mit der Maus darauf zeigen kann
	end
end
-- Gelbe Sicherheitslinie rund um das Raster
do
	local rasterB, rasterT = F.Breite * ZELLE, F.Tiefe * ZELLE
	for _, seite in { -1, 1 } do
		deko(teil("Linie", Vector3.new(rasterB + 1, 0.06, 0.5), CFrame.new(mitte.X, BODEN + 0.03, mitte.Z + seite * (rasterT / 2 + 0.25)), GELB, nil, halle))
		deko(teil("Linie", Vector3.new(0.5, 0.06, rasterT + 1), CFrame.new(mitte.X + seite * (rasterB / 2 + 0.25), BODEN + 0.03, mitte.Z), GELB, nil, halle))
	end
end

-- Wände aus Ziegeln mit Fensterband, die Tür in der Mitte der Nordwand (zur Straße)
local TUER = 12
local function wand(name, groesse, position)
	teil(name, groesse, CFrame.new(position), WAND, Enum.Material.Brick, halle)
end
-- Süd, West, Ost: unten Mauer, oben Fenster, darüber Mauer
for _, w in {
	{ Vector3.new(hallenBreite, 0, 1), Vector3.new(mitte.X, 0, suedZ + 0.5) },
	{ Vector3.new(1, 0, hallenTiefe + 2), Vector3.new(westX - 0.5, 0, mitte.Z) },
	{ Vector3.new(1, 0, hallenTiefe + 2), Vector3.new(ostX + 0.5, 0, mitte.Z) },
} do
	local groesse, position = w[1], w[2]
	wand("Wand", Vector3.new(groesse.X, 8, groesse.Z), position + Vector3.new(0, 4, 0))
	local glas = teil("Fenster", Vector3.new(math.max(groesse.X, 0.4), 4, math.max(groesse.Z, 0.4)) - Vector3.new(groesse.X > 1 and 0 or 0.5, 0, groesse.Z > 1 and 0 or 0.5), CFrame.new(position + Vector3.new(0, 10, 0)), Color3.fromRGB(170, 210, 230), Enum.Material.Glass, halle)
	glas.Transparency = 0.5
	wand("Wand", Vector3.new(groesse.X, H - 12, groesse.Z), position + Vector3.new(0, 12 + (H - 12) / 2, 0))
end
-- Nordwand mit Tor
local nordStueck = (hallenBreite - TUER) / 2
for _, seite in { -1, 1 } do
	wand("Wand", Vector3.new(nordStueck, H, 1), Vector3.new(mitte.X + seite * (TUER / 2 + nordStueck / 2), H / 2, nordZ - 0.5))
	-- gelb-schwarze Torpfosten
	teil("Torpfosten", Vector3.new(1.2, 10, 1.4), CFrame.new(mitte.X + seite * (TUER / 2 + 0.6), 5, nordZ - 0.5), GELB, nil, halle)
end
wand("Wand", Vector3.new(TUER, H - 10, 1), Vector3.new(mitte.X, 10 + (H - 10) / 2, nordZ - 0.5))
-- Dach mit Oberlichtern
teil("Dach", Vector3.new(hallenBreite + 4, 1, hallenTiefe + 4), CFrame.new(mitte.X, H + 0.5, mitte.Z), Color3.fromRGB(90, 70, 60), Enum.Material.Slate, halle)
for i = -1, 1 do
	local licht = teil("Oberlicht", Vector3.new(8, 1.2, hallenTiefe - 16), CFrame.new(mitte.X + i * 20, H + 0.6, mitte.Z), Color3.fromRGB(200, 230, 240), Enum.Material.Glass, halle)
	licht.Transparency = 0.4
end
-- Lampen unter dem Dach
for _, x in { -1, 0, 1 } do
	for _, z in { -1, 1 } do
		local lampe = deko(teil("Lampe", Vector3.new(2.5, 0.4, 2.5), CFrame.new(mitte.X + x * 20, H - 1.5, mitte.Z + z * 12), Color3.fromRGB(255, 240, 200), Enum.Material.Neon, halle))
		local l = Instance.new("PointLight")
		l.Range = 30
		l.Brightness = 1.2
		l.Color = Color3.fromRGB(255, 235, 200)
		l.Parent = lampe
		deko(teil("Kabel", Vector3.new(0.15, 1.3, 0.15), CFrame.new(mitte.X + x * 20, H - 0.65, mitte.Z + z * 12), STAHL, nil, halle))
	end
end
-- Schornstein mit Rauch, damit man die Fabrik von weitem sieht
local schornstein = teil("Schornstein", Vector3.new(4, 30, 4), CFrame.new(ostX - 6, 15, suedZ - 6), WAND, Enum.Material.Brick, halle)
local rauchQuelle = deko(teil("Rauchquelle", Vector3.new(3, 0.2, 3), CFrame.new(ostX - 6, 30.2, suedZ - 6), Color3.new(0, 0, 0), nil, halle))
rauchQuelle.Transparency = 1
local hallenRauch = partikel("Rauch", rauchQuelle, {
	Color = ColorSequence.new(Color3.fromRGB(80, 80, 80), Color3.fromRGB(190, 190, 190)),
	Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 8) }),
	Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
	Lifetime = NumberRange.new(4, 6),
	Speed = NumberRange.new(4, 6),
	Rate = 4,
	Acceleration = Vector3.new(2, 1, 0),
	EmissionDirection = Enum.NormalId.Top,
})
local _ = schornstein

-- Großes Schild über dem Tor
do
	local tafel = teil("Tafel", Vector3.new(20, 3.5, 0.4), CFrame.new(mitte.X, H - 2.5, nordZ - 1.2), Color3.fromRGB(40, 40, 45), Enum.Material.Metal, halle)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = tafel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = GELB
	label.Text = "ZIEGELFABRIK"
	label.Parent = gui
end

-- Das Pult gleich hinter dem Tor (Fenster "Fabrik")
local pultCF = CFrame.new(mitte.X - 9, BODEN, nordZ + 5)
teil("Pult", Vector3.new(4, 3, 2), pultCF * CFrame.new(0, 1.5, 0), STAHL, Enum.Material.Metal, halle)
local bildschirm = teil("Bildschirm", Vector3.new(3, 2, 0.3), pultCF * CFrame.new(0, 4, 0.3) * CFrame.Angles(math.rad(-20), 0, 0), Color3.fromRGB(60, 200, 120), Enum.Material.Neon, halle)
local pultPrompt = Instance.new("ProximityPrompt")
pultPrompt.Name = "FabrikPrompt"
pultPrompt.ActionText = "Fabrik"
pultPrompt.ObjectText = "Steuerpult"
pultPrompt.KeyboardKeyCode = Enum.KeyCode.E
pultPrompt.MaxActivationDistance = F.Reichweite
pultPrompt.RequiresLineOfSight = false
pultPrompt.Parent = bildschirm
local pultText = schild("Fabrik", Color3.fromRGB(150, 255, 180), bildschirm, UDim2.fromScale(10, 2.5))
pultText.Parent.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)

----------------------------------------------------------------------
-- Steinannahme (links) und Ziegelkiste (rechts)
----------------------------------------------------------------------

local eingangZelle = { 0, F.Reihe }
local ausgangZelle = { F.Breite + 1, F.Reihe }
local eingangPos = GameConfig.fabrikZellenMitte(0, F.Reihe)
local ausgangPos = GameConfig.fabrikZellenMitte(F.Breite + 1, F.Reihe)

local eingangText, ausgangText
do
	-- Trichter: ein Kasten mit schrägen Wänden, darin ein Steinhaufen
	local m = Instance.new("Model")
	m.Name = "Steinannahme"
	m.Parent = halle
	local cf = CFrame.new(eingangPos.X, BODEN, eingangPos.Z)
	teil("Sockel", Vector3.new(5.6, BAND_HOEHE, 5.6), cf * CFrame.new(0, BAND_HOEHE / 2, 0), STAHL, Enum.Material.DiamondPlate, m)
	teil("Band", Vector3.new(5.6, 0.1, 3), cf * CFrame.new(0, BAND_HOEHE + 0.05, 0), Color3.fromRGB(30, 30, 32), nil, m)
	for _, seite in { -1, 1 } do
		teil("Stuetze", Vector3.new(0.6, 6, 0.6), cf * CFrame.new(-2, 3 + BAND_HOEHE, seite * 2.4), STAHL, Enum.Material.Metal, m)
	end
	teil("Trichter", Vector3.new(4, 3, 5.6), cf * CFrame.new(-1, 6.5, 0), GELB, Enum.Material.Metal, m)
	teil("Haufen", Vector3.new(3.5, 1.2, 5), cf * CFrame.new(-1, 8.6, 0), GameConfig.Steinarten[1].Farbe, Enum.Material.Slate, m)
	local anzeige = deko(teil("Anzeige", Vector3.new(1, 1, 1), cf * CFrame.new(-1, 12, 0), Color3.new(1, 1, 1), nil, m))
	anzeige.Transparency = 1
	eingangText = schild("Steinannahme", Color3.fromRGB(255, 230, 160), anzeige)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Abladen"
	prompt.ActionText = "Steine abladen"
	prompt.ObjectText = "Steinannahme"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = m:FindFirstChild("Sockel")
end
do
	local m = Instance.new("Model")
	m.Name = "Ziegelkiste"
	m.Parent = halle
	local cf = CFrame.new(ausgangPos.X, BODEN, ausgangPos.Z)
	local holz = Color3.fromRGB(125, 85, 50)
	teil("Boden", Vector3.new(5.6, 0.4, 5.6), cf * CFrame.new(0, 0.2, 0), holz, Enum.Material.WoodPlanks, m)
	for _, s in { { 0, 2.6, 5.6, 0.4 }, { 0, -2.6, 5.6, 0.4 }, { 2.6, 0, 0.4, 5.6 } } do
		teil("Wand", Vector3.new(s[3], 2.5, s[4]), cf * CFrame.new(s[1], 1.25, s[2]), holz, Enum.Material.WoodPlanks, m)
	end
	local stapel = teil("Stapel", Vector3.new(4, 0.1, 4.6), cf * CFrame.new(0.2, 0.45, 0), Color3.fromRGB(180, 90, 60), Enum.Material.Brick, m)
	stapel.Name = "Stapel"
	local anzeige = deko(teil("Anzeige", Vector3.new(1, 1, 1), cf * CFrame.new(0, 7, 0), Color3.new(1, 1, 1), nil, m))
	anzeige.Transparency = 1
	ausgangText = schild("Ziegelkiste", Color3.fromRGB(255, 200, 150), anzeige)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Abholen"
	prompt.ActionText = "Ziegel abholen"
	prompt.ObjectText = "Ziegelkiste"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = m:FindFirstChild("Boden")
end

----------------------------------------------------------------------
-- Maschinen-Modelle im chinesischen Stil
-- Jede Maschine steht auf einem Band (die Paletten laufen unten durch). Darüber sitzt ihr
-- Gehäuse auf rot lackierten Säulen, mit Goldkanten, einem geschwungenen Ziegeldach und
-- einem Namensschild. Gebaut wird mit Blick nach Osten (+X), dann gedreht.
--
-- Teile, die sich bewegen, haben das Attribut "Anim". Bewegt werden sie auf dem Client
-- (src/client/FabrikEffekte.client.luau), immer, auch wenn die Maschine gerade nichts tut,
-- dann nur ruhiger. Das Attribut "Arbeitet" am Model sagt, ob sie gerade eine Palette hat.
----------------------------------------------------------------------

local ROT = Color3.fromRGB(165, 30, 25)
local GOLD = Color3.fromRGB(215, 170, 60)
local DACHZIEGEL = Color3.fromRGB(45, 70, 62)
local DUNKELHOLZ = Color3.fromRGB(70, 45, 30)

local function anim(t, art, extra)
	t:SetAttribute("Anim", art)
	for name, wert in extra or {} do
		t:SetAttribute(name, wert)
	end
	return t
end

local function bandBauen(m, cf)
	local innen = ZELLE - 1.6
	teil("Rahmen", Vector3.new(ZELLE - 0.2, BAND_HOEHE - 0.2, innen), cf * CFrame.new(0, (BAND_HOEHE - 0.2) / 2, 0), DUNKELHOLZ, Enum.Material.Wood, m)
	teil("Gurt", Vector3.new(ZELLE - 0.2, 0.1, innen - 0.6), cf * CFrame.new(0, BAND_HOEHE - 0.05, 0), Color3.fromRGB(30, 30, 32), Enum.Material.Fabric, m)
	-- rot lackierte Seitenleisten mit goldenen Nieten
	for _, seite in { -1, 1 } do
		local z = seite * (innen / 2 + 0.1)
		teil("Leiste", Vector3.new(ZELLE - 0.2, 0.45, 0.25), cf * CFrame.new(0, BAND_HOEHE + 0.05, z), ROT, Enum.Material.SmoothPlastic, m)
		deko(teil("Goldkante", Vector3.new(ZELLE - 0.2, 0.08, 0.3), cf * CFrame.new(0, BAND_HOEHE + 0.3, z), GOLD, Enum.Material.Metal, m))
		for _, x in { -2.2, 0, 2.2 } do
			deko(teil("Niete", Vector3.new(0.18, 0.18, 0.1), cf * CFrame.new(x, BAND_HOEHE + 0.05, z + seite * 0.15), GOLD, Enum.Material.Metal, m))
		end
	end
	-- kurze Füße
	for _, x in { -2.4, 2.4 } do
		for _, seite in { -1, 1 } do
			teil("Fuss", Vector3.new(0.4, 0.3, 0.4), cf * CFrame.new(x, 0.15, seite * (innen / 2 - 0.2)), GOLD, Enum.Material.Metal, m)
		end
	end
	-- gelber Pfeil ">" in Laufrichtung, der über das Band wandert
	for _, seite in { -1, 1 } do
		anim(deko(teil("Pfeil", Vector3.new(1.4, 0.05, 0.25), cf * CFrame.new(0.6, BAND_HOEHE + 0.03, seite * 0.45) * CFrame.Angles(0, seite * math.rad(45), 0), GELB, Enum.Material.Neon, m)), "Pfeil")
	end
	-- Rollen unter dem Gurt (drehen sich)
	for _, x in { -2.5, -1.25, 0, 1.25, 2.5 } do
		local rolle = deko(teil("Rolle", Vector3.new(innen - 0.4, 0.45, 0.45), cf * CFrame.new(x, BAND_HOEHE - 0.35, 0) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(160, 160, 165), Enum.Material.Metal, m))
		rolle.Shape = Enum.PartType.Cylinder
		anim(rolle, "Rolle")
	end
end

-- Geschwungenes Ziegeldach mit hochgebogenen Ecken (wie bei einer Pagode)
local function dach(m, cf, y, breite)
	teil("Traufe", Vector3.new(breite + 1.4, 0.3, breite + 1.4), cf * CFrame.new(0, y, 0), DACHZIEGEL, Enum.Material.Slate, m)
	teil("Dach", Vector3.new(breite + 0.2, 0.45, breite + 0.2), cf * CFrame.new(0, y + 0.35, 0), DACHZIEGEL, Enum.Material.Slate, m)
	teil("Dach", Vector3.new(breite - 1.2, 0.45, breite - 1.2), cf * CFrame.new(0, y + 0.75, 0), DACHZIEGEL, Enum.Material.Slate, m)
	teil("First", Vector3.new(breite - 1.8, 0.35, 0.5), cf * CFrame.new(0, y + 1.15, 0), DACHZIEGEL:Lerp(Color3.new(0, 0, 0), 0.3), Enum.Material.Slate, m)
	for _, seite in { -1, 1 } do
		deko(teil("Firstende", Vector3.new(0.5, 0.7, 0.5), cf * CFrame.new(seite * (breite / 2 - 0.8), y + 1.4, 0), GOLD, Enum.Material.Metal, m))
	end
	-- goldene Spitzen an den vier Ecken, schräg nach oben
	local h = (breite + 1.4) / 2
	for _, ex in { -1, 1 } do
		for _, ez in { -1, 1 } do
			local ecke = cf * CFrame.new(ex * h, y + 0.15, ez * h)
			deko(teil("Eckspitze", Vector3.new(0.3, 0.3, 1.1), ecke * CFrame.Angles(0, math.atan2(-ex, -ez), 0) * CFrame.Angles(math.rad(35), 0, 0) * CFrame.new(0, 0, -0.3), GOLD, Enum.Material.Metal, m))
		end
	end
end

-- Rote Säulen mit Steinsockel und Goldkappe, darauf das Gehäuse mit Goldkanten
local function gehaeuse(m, cf, farbe, material, hoehe)
	for _, x in { -2.5, 2.5 } do
		for _, z in { -2.5, 2.5 } do
			teil("Sockel", Vector3.new(0.9, 0.35, 0.9), cf * CFrame.new(x, 0.18, z), Color3.fromRGB(140, 135, 125), Enum.Material.Granite, m)
			teil("Saeule", Vector3.new(0.6, 2.9, 0.6), cf * CFrame.new(x, 1.8, z), ROT, Enum.Material.SmoothPlastic, m)
			deko(teil("Kappe", Vector3.new(0.8, 0.2, 0.8), cf * CFrame.new(x, 3.15, z), GOLD, Enum.Material.Metal, m))
		end
	end
	local breite = ZELLE - 0.4
	local g = teil("Gehaeuse", Vector3.new(breite, hoehe, breite), cf * CFrame.new(0, 3.25 + hoehe / 2, 0), farbe, material, m)
	deko(teil("Goldkante", Vector3.new(breite + 0.1, 0.2, breite + 0.1), cf * CFrame.new(0, 3.3, 0), GOLD, Enum.Material.Metal, m))
	deko(teil("Goldkante", Vector3.new(breite + 0.1, 0.2, breite + 0.1), cf * CFrame.new(0, 3.2 + hoehe, 0), GOLD, Enum.Material.Metal, m))
	dach(m, cf, 3.45 + hoehe, breite)
	return g, 3.25 + hoehe
end

-- Rotes Namensschild mit goldener Schrift an der Nordseite des Gehäuses
local function namensschild(m, cf, text, y)
	local tafel = deko(teil("Schild", Vector3.new(3.4, 0.9, 0.12), cf * CFrame.new(0, y, -(ZELLE - 0.4) / 2 - 0.08), ROT, Enum.Material.Wood, m))
	deko(teil("Schildrahmen", Vector3.new(3.6, 1.1, 0.08), cf * CFrame.new(0, y, -(ZELLE - 0.4) / 2 - 0.02), GOLD, Enum.Material.Metal, m))
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.Parent = tafel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.Fondamento
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 215, 110)
	label.Text = text
	label.Parent = gui
end

-- Rote Papierlaterne, die an einer Schnur hängt und sanft schaukelt
local function laterne(m, aufhaengung)
	local function lt(name, groesse, versatz, farbe, material, form)
		local t = deko(teil(name, groesse, aufhaengung * versatz, farbe, material, m))
		if form then
			t.Shape = form
		end
		return anim(t, "Pendel", { Pendel = aufhaengung })
	end
	lt("Schnur", Vector3.new(0.06, 0.8, 0.06), CFrame.new(0, -0.4, 0), Color3.fromRGB(40, 30, 25), Enum.Material.Fabric)
	lt("LaterneOben", Vector3.new(0.5, 0.15, 0.5), CFrame.new(0, -0.85, 0), GOLD, Enum.Material.Metal)
	local ball = lt("Laterne", Vector3.new(1.1, 1.1, 1.1), CFrame.new(0, -1.45, 0), Color3.fromRGB(220, 40, 30), Enum.Material.Neon, Enum.PartType.Ball)
	ball.Transparency = 0.1
	lt("LaterneUnten", Vector3.new(0.45, 0.15, 0.45), CFrame.new(0, -2.05, 0), GOLD, Enum.Material.Metal)
	lt("Quaste", Vector3.new(0.12, 0.6, 0.12), CFrame.new(0, -2.45, 0), Color3.fromRGB(200, 30, 30), Enum.Material.Fabric)
	local licht = Instance.new("PointLight")
	licht.Name = "Laternenlicht"
	licht.Color = Color3.fromRGB(255, 120, 80)
	licht.Range = 8
	licht.Brightness = 0.8
	licht:SetAttribute("Immer", true)
	licht.Parent = ball
end

-- Runde Anzeige (Manometer) mit Zeiger, der beim Arbeiten zittert
local function anzeigeUhr(m, cf)
	local scheibe = deko(teil("Uhr", Vector3.new(0.15, 1, 1), cf * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(240, 235, 220), Enum.Material.SmoothPlastic, m))
	scheibe.Shape = Enum.PartType.Cylinder
	local ring = deko(teil("UhrRing", Vector3.new(0.12, 1.15, 1.15), cf * CFrame.new(0, 0, 0.03) * CFrame.Angles(0, math.rad(90), 0), GOLD, Enum.Material.Metal, m))
	ring.Shape = Enum.PartType.Cylinder
	anim(deko(teil("Zeiger", Vector3.new(0.06, 0.4, 0.04), cf * CFrame.new(0, 0.15, -0.1), Color3.fromRGB(180, 20, 20), Enum.Material.SmoothPlastic, m)), "Zeiger", { Mitte = cf * CFrame.new(0, 0, -0.1) })
end

local MASCHINEN_BAU = {}

MASCHINEN_BAU.Band = function(m, cf)
	bandBauen(m, cf)
end

MASCHINEN_BAU.Ofen = function(m, cf, maschine)
	bandBauen(m, cf)
	local _, oben = gehaeuse(m, cf, maschine.Farbe, Enum.Material.Brick, 3)
	namensschild(m, cf, "Schmelzofen", 4.4)
	-- runde Ofentür mit Goldrand auf der Südseite, durch die man die Glut sieht
	local tuer = deko(teil("Ofentuer", Vector3.new(0.2, 2.2, 2.2), cf * CFrame.new(0, 4.6, (ZELLE - 0.4) / 2 + 0.05) * CFrame.Angles(0, math.rad(90), 0), GOLD, Enum.Material.Metal, m))
	tuer.Shape = Enum.PartType.Cylinder
	local loch = deko(teil("Glut", Vector3.new(0.22, 1.7, 1.7), cf * CFrame.new(0, 4.6, (ZELLE - 0.4) / 2 + 0.08) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(120, 50, 20), Enum.Material.Neon, m))
	loch.Shape = Enum.PartType.Cylinder
	anim(loch, "Glut")
	-- Glut auch unten am Gehäuse, über dem Band
	local glut = anim(deko(teil("Glut", Vector3.new(ZELLE - 1, 0.2, ZELLE - 1.5), cf * CFrame.new(0, 3.15, 0), Color3.fromRGB(120, 50, 20), Enum.Material.Neon, m)), "Glut")
	local licht = Instance.new("PointLight")
	licht.Name = "Licht"
	licht.Color = Color3.fromRGB(255, 130, 40)
	licht.Range = 14
	licht.Enabled = false
	licht.Parent = glut
	partikel("Funken", glut, {
		Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 80, 20)),
		LightEmission = 1,
		Size = NumberSequence.new(0.2, 0),
		Lifetime = NumberRange.new(0.4, 0.8),
		Speed = NumberRange.new(3, 6),
		SpreadAngle = Vector2.new(60, 60),
		Acceleration = Vector3.new(0, -10, 0),
		Rate = 25,
		EmissionDirection = Enum.NormalId.Bottom,
	})
	-- Schornstein mit eigenem kleinen Dach
	teil("Schornstein", Vector3.new(1.4, 4.5, 1.4), cf * CFrame.new(-1.6, oben + 2.6, 1.6), maschine.Farbe, Enum.Material.Brick, m)
	teil("Schornsteindach", Vector3.new(2.2, 0.3, 2.2), cf * CFrame.new(-1.6, oben + 5.1, 1.6), DACHZIEGEL, Enum.Material.Slate, m)
	local rauch = deko(teil("Rauchquelle", Vector3.new(1, 0.2, 1), cf * CFrame.new(-1.6, oben + 5.4, 1.6), Color3.new(), nil, m))
	rauch.Transparency = 1
	partikel("Rauch", rauch, {
		Color = ColorSequence.new(Color3.fromRGB(90, 90, 90), Color3.fromRGB(200, 200, 200)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 3) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(2, 3),
		Speed = NumberRange.new(3, 4),
		Rate = 8,
		EmissionDirection = Enum.NormalId.Top,
	})
	-- Blasebalg aus Holz und Leder an der Westseite (pumpt)
	anim(deko(teil("Balg", Vector3.new(0.9, 1.2, 1.8), cf * CFrame.new(-(ZELLE - 0.4) / 2 - 0.5, 4.2, 0), Color3.fromRGB(110, 75, 45), Enum.Material.Leather, m)), "Balg")
	laterne(m, cf * CFrame.new(2.9, 3.45 + 3 + 0.1, 2.9))
end

MASCHINEN_BAU.Presse = function(m, cf, maschine)
	bandBauen(m, cf)
	local _, oben = gehaeuse(m, cf, DUNKELHOLZ, Enum.Material.WoodPlanks, 2)
	namensschild(m, cf, "Formpresse", 4.25)
	-- dicker Holzbalken und eiserne Spindel, darunter die steinerne Pressplatte
	teil("Spindel", Vector3.new(0.7, 1.8, 0.7), cf * CFrame.new(0, oben + 1.8, 0), Color3.fromRGB(90, 95, 105), Enum.Material.Metal, m)
	local rad = deko(teil("Handrad", Vector3.new(0.25, 2.6, 2.6), cf * CFrame.new(0, oben + 2.9, 0) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Metal, m))
	rad.Shape = Enum.PartType.Cylinder
	anim(rad, "Rad", { Achse = "X" })
	for i = 0, 3 do
		anim(deko(teil("Speiche", Vector3.new(0.3, 0.15, 2.4), cf * CFrame.new(0, oben + 2.9, 0) * CFrame.Angles(0, i * math.pi / 4, 0), ROT, Enum.Material.SmoothPlastic, m)), "Rad", { Achse = "Y" })
	end
	local platte = deko(teil("Pressplatte", Vector3.new(4, 0.5, 3.5), cf * CFrame.new(0, 2.95, 0), Color3.fromRGB(150, 145, 135), Enum.Material.Granite, m))
	platte:SetAttribute("Oben", platte.CFrame)
	platte:SetAttribute("Unten", cf * CFrame.new(0, BAND_HOEHE + 1.6, 0))
	anim(platte, "Presse")
	anzeigeUhr(m, cf * CFrame.new(0, 4.3, (ZELLE - 0.4) / 2 + 0.1) * CFrame.Angles(0, math.pi, 0))
	partikel("Staub", platte, {
		Color = ColorSequence.new(Color3.fromRGB(200, 120, 70)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1.5) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(2, 4),
		SpreadAngle = Vector2.new(80, 10),
		Rate = 10,
		EmissionDirection = Enum.NormalId.Bottom,
	})
	local _ = maschine
end

MASCHINEN_BAU.Kuehler = function(m, cf, maschine)
	bandBauen(m, cf)
	local tank, oben = gehaeuse(m, cf, maschine.Farbe, Enum.Material.Glass, 3)
	tank.Transparency = 0.45
	namensschild(m, cf, "Kühler", 6.85)
	-- Wasser im Tank, das sich bewegt
	anim(deko(teil("Wasser", Vector3.new(ZELLE - 0.9, 2.2, ZELLE - 0.9), cf * CFrame.new(0, 4.4, 0), Color3.fromRGB(60, 140, 210), Enum.Material.Glass, m)), "Wasser").Transparency = 0.3
	-- Dampf zischt unten heraus
	local duese = deko(teil("Duese", Vector3.new(3, 0.2, 3), cf * CFrame.new(0, 3.15, 0), Color3.fromRGB(200, 230, 255), Enum.Material.Neon, m))
	partikel("Dampf", duese, {
		Color = ColorSequence.new(Color3.fromRGB(235, 245, 255)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2.5) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(2, 4),
		SpreadAngle = Vector2.new(40, 40),
		Rate = 20,
		EmissionDirection = Enum.NormalId.Bottom,
	})
	-- Bambusrohre oben, aus denen Wasser tropft
	for _, z in { -1.5, 1.5 } do
		local rohr = teil("Bambusrohr", Vector3.new(ZELLE + 1, 0.45, 0.45), cf * CFrame.new(0, oben + 2.2, z), Color3.fromRGB(150, 170, 90), Enum.Material.Wood, m)
		rohr.Shape = Enum.PartType.Cylinder
		for _, x in { -2, 0, 2 } do
			deko(teil("Bambusring", Vector3.new(0.12, 0.55, 0.55), cf * CFrame.new(x, oben + 2.2, z), Color3.fromRGB(120, 140, 70), Enum.Material.Wood, m)).Shape = Enum.PartType.Cylinder
		end
	end
	local tropfen = deko(teil("Tropfen", Vector3.new(0.3, 0.2, 0.3), cf * CFrame.new(3.4, oben + 2, 1.5), Color3.new(), nil, m))
	tropfen.Transparency = 1
	partikel("Tropfen", tropfen, {
		Color = ColorSequence.new(Color3.fromRGB(150, 200, 255)),
		Size = NumberSequence.new(0.15),
		Lifetime = NumberRange.new(0.6, 0.8),
		Speed = NumberRange.new(0, 1),
		Acceleration = Vector3.new(0, -30, 0),
		Rate = 6,
		EmissionDirection = Enum.NormalId.Bottom,
	})
end

MASCHINEN_BAU.Polierer = function(m, cf, maschine)
	bandBauen(m, cf)
	gehaeuse(m, cf, maschine.Farbe, Enum.Material.Marble, 2)
	namensschild(m, cf, "Poliermaschine", 4.25)
	-- großes Schleifrad mit Goldnabe, dreht sich über dem Band
	local rad = deko(teil("Schleifrad", Vector3.new(0.6, 2.6, 2.6), cf * CFrame.new(0, 3.0, 0) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(220, 220, 230), Enum.Material.Sandstone, m))
	rad.Shape = Enum.PartType.Cylinder
	anim(rad, "Rad", { Achse = "X", Schnell = 14 })
	local nabe = deko(teil("Nabe", Vector3.new(0.8, 0.7, 0.7), cf * CFrame.new(0, 3.0, 0) * CFrame.Angles(0, math.rad(90), 0), GOLD, Enum.Material.Metal, m))
	nabe.Shape = Enum.PartType.Cylinder
	partikel("Glitzer", rad, {
		Color = ColorSequence.new(Color3.fromRGB(200, 240, 255)),
		LightEmission = 1,
		Size = NumberSequence.new(0.2, 0),
		Lifetime = NumberRange.new(0.3, 0.6),
		Speed = NumberRange.new(4, 8),
		SpreadAngle = Vector2.new(80, 80),
		Rate = 30,
	})
	anzeigeUhr(m, cf * CFrame.new(0, 4.3, (ZELLE - 0.4) / 2 + 0.1) * CFrame.Angles(0, math.pi, 0))
	laterne(m, cf * CFrame.new(-2.9, 3.45 + 2 + 0.1, 2.9))
end

MASCHINEN_BAU.Zauberer = function(m, cf, maschine)
	bandBauen(m, cf)
	local _, oben = gehaeuse(m, cf, Color3.fromRGB(60, 40, 80), Enum.Material.Slate, 1.5)
	namensschild(m, cf, "Zaubermaschine", 4)
	-- schwebender Jade-Kristall über dem Dach, umkreist von acht leuchtenden Bagua-Zeichen
	local mitte = cf * CFrame.new(0, oben + 3.8, 0)
	local kristall = deko(teil("Kristall", Vector3.new(1.4, 2.4, 1.4), mitte * CFrame.Angles(0, math.rad(45), math.rad(45)), maschine.Farbe, Enum.Material.Neon, m))
	anim(kristall, "Schweben")
	local licht = Instance.new("PointLight")
	licht.Name = "Licht"
	licht.Color = maschine.Farbe
	licht.Range = 14
	licht.Enabled = false
	licht.Parent = kristall
	for i = 0, 7 do
		local w = i * math.pi / 4
		anim(deko(teil("Zeichen", Vector3.new(0.5, 0.12, 0.25), mitte * CFrame.Angles(0, w, 0) * CFrame.new(0, -0.3, -2.1), Color3.fromRGB(255, 215, 120), Enum.Material.Neon, m)), "Ring", { Mitte = mitte })
	end
	partikel("Magie", kristall, {
		Color = ColorSequence.new(maschine.Farbe, Color3.fromRGB(255, 220, 255)),
		LightEmission = 1,
		Size = NumberSequence.new(0.4, 0),
		Lifetime = NumberRange.new(0.8, 1.5),
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(180, 180),
		Rate = 30,
	})
	-- magischer Schimmer über dem Band
	local schimmer = deko(teil("Schimmer", Vector3.new(ZELLE - 1, 0.1, ZELLE - 1.5), cf * CFrame.new(0, 3.15, 0), maschine.Farbe, Enum.Material.Neon, m))
	anim(schimmer, "Glut", { Farbe = maschine.Farbe })
	laterne(m, cf * CFrame.new(2.9, 3.45 + 1.5 + 0.1, -2.9))
end

MASCHINEN_BAU.Verteiler = function(m, cf, maschine)
	bandBauen(m, cf)
	-- Drehteller in der Mitte und drei goldene Pfeile: geradeaus, links, rechts
	local teller = deko(teil("Drehteller", Vector3.new(0.3, 3.2, 3.2), cf * CFrame.new(0, BAND_HOEHE + 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)), maschine.Farbe, Enum.Material.Metal, m))
	teller.Shape = Enum.PartType.Cylinder
	anim(teller, "Rad", { Achse = "Y" })
	for _, w in { 0, 90, -90 } do
		deko(teil("Richtungspfeil", Vector3.new(1.6, 0.08, 0.4), cf * CFrame.Angles(0, math.rad(w), 0) * CFrame.new(2, BAND_HOEHE + 0.3, 0), GELB, Enum.Material.Neon, m))
	end
	for _, z in { -1, 1 } do
		teil("Pfosten", Vector3.new(0.4, 2.4, 0.4), cf * CFrame.new(-2.6, 1.2, z * 2.6), ROT, Enum.Material.SmoothPlastic, m)
	end
	namensschild(m, cf, "Verteiler", 2.2)
end

MASCHINEN_BAU.Generator = function(m, cf, maschine)
	-- kein Band: Paletten können hier nicht durch
	teil("Sockel", Vector3.new(ZELLE - 0.4, 0.6, ZELLE - 0.4), cf * CFrame.new(0, 0.3, 0), Color3.fromRGB(120, 115, 108), Enum.Material.Granite, m)
	local kessel = teil("Kessel", Vector3.new(ZELLE - 2.2, 3.6, 3.6), cf * CFrame.new(0, 2.6, 0) * CFrame.Angles(0, 0, math.rad(90)), maschine.Farbe, Enum.Material.Metal, m)
	kessel.Shape = Enum.PartType.Cylinder
	for _, x in { -1.6, 0, 1.6 } do
		deko(teil("Ring", Vector3.new(0.25, 3.8, 3.8), cf * CFrame.new(x, 2.6, 0) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Metal, m)).Shape = Enum.PartType.Cylinder
	end
	teil("Schornstein", Vector3.new(1, 3.5, 1), cf * CFrame.new(1.6, 5.8, 0), Color3.fromRGB(60, 58, 55), Enum.Material.Metal, m)
	local rad = deko(teil("Schwungrad", Vector3.new(0.3, 3, 3), cf * CFrame.new(0, 2.6, -2.5) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(70, 70, 75), Enum.Material.Metal, m))
	rad.Shape = Enum.PartType.Cylinder
	anim(rad, "Rad", { Achse = "X", Schnell = 6 })
	local rauch = deko(teil("Rauchquelle", Vector3.new(1, 0.2, 1), cf * CFrame.new(1.6, 7.6, 0), Color3.new(), nil, m))
	rauch.Transparency = 1
	local qualm = partikel("Dampf", rauch, {
		Color = ColorSequence.new(Color3.fromRGB(220, 220, 225)),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2.5) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }),
		Lifetime = NumberRange.new(1.5, 2.5),
		Speed = NumberRange.new(3, 4),
		Rate = 6,
		EmissionDirection = Enum.NormalId.Top,
	})
	if qualm then
		qualm:SetAttribute("Immer", true)
		qualm.Enabled = true
	end
	-- Blitz-Schild: zeigt, dass hier Strom herkommt
	namensschild(m, cf, "Strom +" .. (maschine.Erzeugt or 0), 4.9)
end

local function maschineBauen(typ, x, z, richtung)
	local maschine = GameConfig.maschine(typ)
	local m = Instance.new("Model")
	m.Name = maschine.Name
	m:SetAttribute("Typ", typ)
	m:SetAttribute("X", x)
	m:SetAttribute("Z", z)
	m:SetAttribute("Richtung", richtung)
	m:SetAttribute("Arbeitet", false)
	local position = GameConfig.fabrikZellenMitte(x, z)
	local cf = CFrame.new(position.X, BODEN, position.Z) * CFrame.Angles(0, -richtung * math.pi / 2, 0)
	MASCHINEN_BAU[typ](m, cf, maschine)
	m.Parent = maschinenOrdner
	return m
end

-- Maschine an- oder ausschalten: Funken, Dampf und Licht. Die Bewegungen (Presse, Räder,
-- Kristall, Glut) liest der Client aus dem Attribut "Arbeitet".
local function arbeitet(m, an)
	if not m or not m.Parent or m:GetAttribute("Arbeitet") == an then
		return
	end
	m:SetAttribute("Arbeitet", an)
	for _, d in m:GetDescendants() do
		if (d:IsA("ParticleEmitter") or d:IsA("PointLight")) and not d:GetAttribute("Immer") then
			d.Enabled = an
		end
	end
end

----------------------------------------------------------------------
-- Das Raster und die Paletten
----------------------------------------------------------------------

-- zellen[x][z] = { Typ, Richtung, Modell, Ware }
local zellen = {}
local function zelle(x, z)
	return zellen[x] and zellen[x][z]
end

local function rasterLeeren()
	for _, palette in warenOrdner:GetChildren() do
		palette:Destroy()
	end
	maschinenOrdner:ClearAllChildren()
	zellen = {}
	for x = 1, F.Breite do
		zellen[x] = {}
	end
end
rasterLeeren()

-- Wie eine Palette aussieht: je nach Zustand ein Stein, eine glühende Kugel oder ein Ziegel
local function paletteAussehen(ware)
	local t = ware.Teil
	local art = GameConfig.steinart(ware.Art)
	local zustand = F.Zustaende[ware.Zustand] or {}
	for _, k in t:GetChildren() do
		if k:IsA("Sparkles") or k:IsA("PointLight") then
			k:Destroy()
		end
	end
	t.Reflectance = 0
	t.Shape = Enum.PartType.Block
	if ware.Zustand == "Stein" then
		t.Size = Vector3.new(1.6, 1.4, 1.6)
		t.Material = Enum.Material.Slate
		t.Color = art.Farbe
	elseif ware.Zustand == "Geschmolzen" then
		t.Shape = Enum.PartType.Ball
		t.Size = Vector3.new(1.6, 1.6, 1.6)
		t.Material = Enum.Material.Neon
		t.Color = zustand.Farbe:Lerp(art.Farbe, 0.25)
		local l = Instance.new("PointLight")
		l.Color = zustand.Farbe
		l.Range = 8
		l.Parent = t
	elseif ware.Zustand == "Geformt" then
		t.Size = Vector3.new(2.2, 1.1, 1.1)
		t.Material = Enum.Material.SmoothPlastic
		t.Color = zustand.Farbe:Lerp(art.Farbe, 0.4)
	else
		-- fertige Ziegel (auch poliert / verzaubert)
		t.Size = Vector3.new(2.2, 1.1, 1.1)
		t.Material = Enum.Material.Brick
		t.Color = art.Farbe
		if ware.Zustand == "Poliert" then
			t.Material = Enum.Material.SmoothPlastic
			t.Reflectance = 0.35
		elseif ware.Zustand == "Verzaubert" then
			t.Material = Enum.Material.Neon
			t.Color = art.Farbe:Lerp(Color3.fromRGB(180, 110, 230), 0.5)
			local funkeln = Instance.new("Sparkles")
			funkeln.SparkleColor = Color3.fromRGB(220, 160, 255)
			funkeln.Parent = t
		end
	end
	local zahl = t:FindFirstChild("Schild")
	if zahl then
		zahl.Text.Text = "x" .. ware.Anzahl
	end
end

local function warenPosition(x, z, ware)
	local p = GameConfig.fabrikZellenMitte(x, z)
	local hoehe = if ware.Zustand == "Stein" or ware.Zustand == "Geschmolzen" then 0.8 else 0.55
	return CFrame.new(p.X, BODEN + BAND_HOEHE + hoehe, p.Z)
end

local function paletteErzeugen(art, anzahl)
	local ware = { Art = art, Anzahl = anzahl, Zustand = "Stein", Bereit = 0 }
	local t = deko(teil("Palette", Vector3.new(1, 1, 1), warenPosition(0, F.Reihe, ware), Color3.new(), nil, warenOrdner))
	local zahl = schild("", Color3.new(1, 1, 1), t, UDim2.fromOffset(40, 20))
	zahl.Parent.StudsOffsetWorldSpace = Vector3.new(0, 1.2, 0)
	zahl.Parent.MaxDistance = 40
	ware.Teil = t
	paletteAussehen(ware)
	return ware
end

local function paletteBewegen(ware, x, z, dauer)
	TweenService:Create(ware.Teil, TweenInfo.new(dauer, Enum.EasingStyle.Linear), { CFrame = warenPosition(x, z, ware) }):Play()
end

-- Alle Steine, die gerade auf dem Band liegen (zum Speichern und beim Besitzerwechsel)
local function steineAufBand()
	local summe = {}
	for x = 1, F.Breite do
		for z = 1, F.Tiefe do
			local feld = zelle(x, z)
			if feld and feld.Ware then
				Automatik.dazu(summe, feld.Ware.Art, feld.Ware.Anzahl)
			end
		end
	end
	return summe
end

-- Für wen die Fabrik gerade läuft (wird erst nach dem Aufbauen für den neuen Besitzer umgestellt,
-- damit beim Verlassen die Paletten noch zum alten Besitzer gezählt werden)
local letzterBesitzer = Automatik.besitzer()

Automatik.palettenAufBand = function(spieler)
	if spieler == letzterBesitzer then
		return steineAufBand()
	end
	return {}
end

----------------------------------------------------------------------
-- Anzeigen auf Steinannahme, Ziegelkiste und Pult
----------------------------------------------------------------------

local function anzeigen()
	local besitzer = Automatik.besitzer()
	if not besitzer then
		eingangText.Text = "Steinannahme"
		ausgangText.Text = "Ziegelkiste"
		pultText.Text = "Fabrik"
		return
	end
	local d = Automatik.holen(besitzer)
	local werte = Automatik.werte(besitzer)
	eingangText.Text = "Fabriklager  " .. Automatik.summe(d.Fabriklager) .. " / " .. werte.FabrikLager
	ausgangText.Text = "Ziegel  " .. Automatik.summe(d.Ziegellager)
	pultText.Text = if d.Fabrik.Gekauft then "Fabrik  ·  Strom " .. werte.StromErzeugt .. " / " .. werte.StromBedarf else "Zu verkaufen: " .. F.Preis .. " Gold"
	local kiste = halle:FindFirstChild("Ziegelkiste")
	local stapel = kiste and kiste:FindFirstChild("Stapel")
	if stapel then
		local hoehe = math.clamp(Automatik.summe(d.Ziegellager) / 60, 0.1, 2.2)
		stapel.Size = Vector3.new(4, hoehe, 4.6)
		stapel.Position = Vector3.new(ausgangPos.X + 0.2, BODEN + 0.4 + hoehe / 2, ausgangPos.Z)
	end
end

----------------------------------------------------------------------
-- Die Fertigungsstraße: läuft 10-mal pro Sekunde
----------------------------------------------------------------------

local naechsteAnnahme = 0
local warAktiv = false

-- Kann eine Palette auf dieses Feld fahren? (Ziegelkiste, oder ein freies Feld mit Band/Maschine,
-- aber kein Generator)
local function befahrbar(x, z)
	if x == ausgangZelle[1] and z == ausgangZelle[2] then
		return true
	end
	local ziel = zelle(x, z)
	return ziel ~= nil and not ziel.Ware and not GameConfig.maschine(ziel.Typ).Erzeugt
end

-- Wohin will die Palette auf diesem Feld? Bänder und Maschinen: in Pfeilrichtung.
-- Verteiler: abwechselnd geradeaus, links, rechts (überspringt Richtungen, die gerade nicht gehen).
local function zielFeld(feld, x, z)
	local r = RICHTUNGEN[feld.Richtung]
	if feld.Typ ~= "Verteiler" then
		return x + r[1], z + r[2]
	end
	local reihenfolge = { feld.Richtung, (feld.Richtung + 1) % 4, (feld.Richtung + 3) % 4 }
	local start = feld.NaechsterAusgang or 1
	for i = 0, 2 do
		local nummer = (start - 1 + i) % 3 + 1
		local d = RICHTUNGEN[reihenfolge[nummer]]
		if befahrbar(x + d[1], z + d[2]) then
			feld.NaechsterAusgang = nummer % 3 + 1
			return x + d[1], z + d[2]
		end
	end
	return x + r[1], z + r[2] -- nichts frei: geradeaus warten
end

local stromHinweis = false

local function rasterSchritt()
	local besitzer = Automatik.besitzer()
	if not besitzer then
		return
	end
	local d = Automatik.holen(besitzer)
	if not d.Fabrik.Gekauft then
		return
	end
	local werte = Automatik.werte(besitzer)
	local jetzt = os.clock()
	local etwasGeaendert = false
	if werte.Strom > 0 then
		stromHinweis = false -- beim nächsten Stromausfall wieder Bescheid sagen
	end

	-- 1. Maschinen, die mit ihrer Palette fertig sind: Zustand ändern
	for x = 1, F.Breite do
		for z = 1, F.Tiefe do
			local feld = zellen[x][z]
			local ware = feld and feld.Ware
			if ware and ware.FertigBei and jetzt >= ware.FertigBei then
				ware.Zustand = ware.NeuerZustand
				ware.FertigBei = nil
				ware.NeuerZustand = nil
				paletteAussehen(ware)
				arbeitet(feld.Modell, false)
			end
		end
	end

	-- 2. Paletten weiterschieben (jede höchstens einmal pro Schritt)
	for x = 1, F.Breite do
		for z = 1, F.Tiefe do
			local feld = zellen[x][z]
			local ware = feld and feld.Ware
			if ware and jetzt >= ware.Bereit and not ware.FertigBei then
				local zx, zz = zielFeld(feld, x, z)
				if zx == ausgangZelle[1] and zz == ausgangZelle[2] then
					-- In die Ziegelkiste
					feld.Ware = nil
					paletteBewegen(ware, zx, zz, werte.BandZeit)
					local teilWeg = ware.Teil
					task.delay(werte.BandZeit, function()
						teilWeg:Destroy()
					end)
					local zustand = F.Zustaende[ware.Zustand]
					if ware.Zustand == "Ziegel" or (zustand and zustand.Veredelung) then
						-- edle Steine geben wie in der Werkstatt mehrere Ziegel (GameConfig.Steinarten ZiegelProStein)
						Automatik.dazu(d.Ziegellager, GameConfig.ziegelName(ware.Art, zustand.Veredelung), ware.Anzahl * GameConfig.ziegelProStein(ware.Art))
					else
						-- Unfertig: zurück ins Fabriklager
						Automatik.dazu(d.Fabriklager, ware.Art, ware.Anzahl)
						if not d.Hinweis then
							d.Hinweis = true
							Automatik.meldung(besitzer, "Unfertige Steine in der Ziegelkiste! Ofen, Presse und Kühler müssen in der richtigen Reihenfolge stehen.")
						end
					end
					etwasGeaendert = true
				else
					local ziel = zelle(zx, zz)
					local zielMaschine = ziel and GameConfig.maschine(ziel.Typ)
					local ohneStrom = zielMaschine and zielMaschine.Von == ware.Zustand and werte.Strom <= 0
					if ohneStrom then
						-- Kein Strom: Die Maschine kann nicht arbeiten, die Palette wartet davor
						ware.Bereit = jetzt + 1
						if not stromHinweis then
							stromHinweis = true
							Automatik.meldung(besitzer, "Die Maschinen haben keinen Strom! Stell einen Dampfgenerator in die Fabrik.")
						end
					elseif ziel and befahrbar(zx, zz) then
						feld.Ware = nil
						ziel.Ware = ware
						paletteBewegen(ware, zx, zz, werte.BandZeit)
						local maschine = zielMaschine
						if maschine.Von and maschine.Von == ware.Zustand then
							-- Die Maschine verarbeitet die Palette (mit zu wenig Strom langsamer)
							local zeit = maschine.Zeit * werte.MaschinenFaktor / werte.Strom
							ware.FertigBei = jetzt + werte.BandZeit + zeit
							ware.NeuerZustand = maschine.Zu
							ware.Bereit = ware.FertigBei
							local modell = ziel.Modell
							task.delay(werte.BandZeit, function()
								if ziel.Ware == ware and ware.FertigBei then
									arbeitet(modell, true)
								end
							end)
						else
							ware.Bereit = jetzt + werte.BandZeit
						end
					end
				end
			end
		end
	end

	-- 3. Steinannahme: neue Palette aufs erste Feld legen
	if jetzt >= naechsteAnnahme then
		local erstes = zelle(eingangZelle[1] + 1, eingangZelle[2])
		local ersteMaschine = erstes and GameConfig.maschine(erstes.Typ)
		local wartetAufStrom = ersteMaschine and ersteMaschine.Von == "Stein" and werte.Strom <= 0
		if erstes and not wartetAufStrom and befahrbar(eingangZelle[1] + 1, eingangZelle[2]) and Automatik.summe(d.Fabriklager) > 0 then
			-- immer nur eine Steinart pro Palette, die wertvollste zuerst
			for i = #GameConfig.Steinarten, 1, -1 do
				local id = GameConfig.Steinarten[i].Id
				local da = d.Fabriklager[id] or 0
				if da > 0 then
					local anzahl = math.min(da, werte.Stapel)
					d.Fabriklager[id] = if da - anzahl > 0 then da - anzahl else nil
					local ware = paletteErzeugen(id, anzahl)
					erstes.Ware = ware
					paletteBewegen(ware, eingangZelle[1] + 1, eingangZelle[2], werte.BandZeit)
					ware.Bereit = jetzt + werte.BandZeit
					local maschine = GameConfig.maschine(erstes.Typ)
					if maschine.Von == "Stein" then
						ware.FertigBei = jetzt + werte.BandZeit + maschine.Zeit * werte.MaschinenFaktor / werte.Strom
						ware.NeuerZustand = maschine.Zu
						ware.Bereit = ware.FertigBei
						task.delay(werte.BandZeit, arbeitet, erstes.Modell, true)
					end
					etwasGeaendert = true
					break
				end
			end
		end
		naechsteAnnahme = jetzt + werte.BandZeit
	end

	local aktiv = #warenOrdner:GetChildren() > 0
	if aktiv ~= warAktiv then
		warAktiv = aktiv
		hallenRauch.Enabled = aktiv
	end

	if etwasGeaendert then
		anzeigen()
		Automatik.geaendert(besitzer)
	end
end

----------------------------------------------------------------------
-- Aufbauen: alle Maschinen des Besitzers aufstellen
----------------------------------------------------------------------

local function aufbauen()
	rasterLeeren()
	local besitzer = Automatik.besitzer()
	if besitzer then
		local d = Automatik.holen(besitzer)
		for _, eintrag in d.Fabrik.Platziert do
			local typ, x, z, r = eintrag[1], eintrag[2], eintrag[3], eintrag[4]
			zellen[x][z] = { Typ = typ, Richtung = r, Modell = maschineBauen(typ, x, z, r) }
		end
	end
	anzeigen()
end

Automatik.NeuAufbauen.Event:Connect(function(spieler)
	if spieler == Automatik.besitzer() then
		aufbauen() -- Paletten auf dem Band verschwinden (nach Rebirth ist das Fabriklager eh leer)
	end
end)

Automatik.BesitzerGeaendert.Event:Connect(function(neuer)
	-- Paletten auf dem Band gehören dem alten Besitzer: zurück in sein Fabriklager
	if letzterBesitzer then
		local alt = Automatik.holen(letzterBesitzer)
		for id, n in steineAufBand() do
			Automatik.dazu(alt.Fabriklager, id, n)
		end
	end
	letzterBesitzer = neuer
	aufbauen()
end)

----------------------------------------------------------------------
-- Was der Spieler macht
----------------------------------------------------------------------

local function inDerHalle(spieler)
	local wurzel = spieler.Character and spieler.Character:FindFirstChild("HumanoidRootPart")
	if not wurzel then
		return false
	end
	local p = wurzel.Position
	return p.X > westX - 4 and p.X < ostX + 4 and p.Z > nordZ - 10 and p.Z < suedZ + 4
end

local function steineAbladen(spieler)
	local d = Automatik.holen(spieler)
	local inventar = spieler:FindFirstChild("Inventar")
	if not inventar then
		return
	end
	local werte = Automatik.werte(spieler)
	local platz = math.max(0, werte.FabrikLager - Automatik.summe(d.Fabriklager))
	local abgeladen = 0
	for i = #GameConfig.Steinarten, 1, -1 do
		local wert = inventar:FindFirstChild(GameConfig.Steinarten[i].Id)
		if wert and wert.Value > 0 and platz > 0 then
			local n = math.min(wert.Value, platz)
			wert.Value -= n
			platz -= n
			abgeladen += n
			Automatik.dazu(d.Fabriklager, wert.Name, n)
		end
	end
	if abgeladen > 0 then
		Automatik.meldung(spieler, abgeladen .. " Steine ins Fabriklager gelegt.")
	elseif platz == 0 then
		Automatik.meldung(spieler, "Das Fabriklager ist voll.")
	else
		Automatik.meldung(spieler, "Du hast keine Steine dabei.")
	end
end

local function ziegelAbholen(spieler)
	local d = Automatik.holen(spieler)
	local ziegelOrdner = spieler:FindFirstChild("Inventar") and spieler.Inventar:FindFirstChild("Ziegel")
	if not ziegelOrdner then
		return
	end
	local summe = 0
	for name, anzahl in d.Ziegellager do
		local wert = ziegelOrdner:FindFirstChild(name)
		if not wert then
			wert = Instance.new("IntValue")
			wert.Name = name
			wert.Parent = ziegelOrdner
		end
		wert.Value += anzahl
		summe += anzahl
	end
	d.Ziegellager = {}
	if summe > 0 then
		Automatik.meldung(spieler, summe .. " Ziegel abgeholt! Ab zur Mauer.")
	else
		Automatik.meldung(spieler, "In der Ziegelkiste liegen noch keine Ziegel.")
	end
end

local function nichtBesitzer(spieler)
	if spieler ~= Automatik.besitzer() then
		Automatik.meldung(spieler, "Die Fabrik gehört " .. (Automatik.besitzer() and Automatik.besitzer().DisplayName or "jemand anderem") .. ".")
		return true
	end
	return false
end

local function geld(spieler)
	return spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
end

-- Ware auf einem Feld zurück ins Fabriklager (z. B. wenn die Maschine abgebaut wird)
local function wareZurueck(d, feld)
	if feld and feld.Ware then
		Automatik.dazu(d.Fabriklager, feld.Ware.Art, feld.Ware.Anzahl)
		feld.Ware.Teil:Destroy()
		feld.Ware = nil
	end
end

local AKTIONEN = {}

AKTIONEN.FabrikKaufen = function(spieler, d)
	if d.Fabrik.Gekauft then
		return
	end
	if not Fortschritt.hatGelernt(spieler, F.BrauchtFaehigkeit) then
		Automatik.meldung(spieler, "Lerne zuerst \"Fabrikant\" im Skilltree (Zweig Betrieb).")
		return
	end
	local gold = geld(spieler)
	if not gold or gold.Value < F.Preis then
		Automatik.meldung(spieler, "Zu wenig Gold! Die Fabrik kostet " .. F.Preis .. " Gold.")
		return
	end
	gold.Value -= F.Preis
	d.Fabrik.Gekauft = true
	-- Zum Start gibt es ein paar Fließbänder geschenkt
	d.Fabrik.Besitz.Band = (d.Fabrik.Besitz.Band or 0) + 4
	Automatik.meldung(spieler, "Die Fabrik gehört dir! 4 Fließbänder gibt es geschenkt. Kauf Maschinen und drück \"Bauen\".")
end

AKTIONEN.MaschineKaufen = function(spieler, d, typ, anzahl)
	local maschine = type(typ) == "string" and GameConfig.maschine(typ)
	if not maschine or not d.Fabrik.Gekauft then
		return
	end
	if maschine.BrauchtFaehigkeit and not Fortschritt.hatGelernt(spieler, maschine.BrauchtFaehigkeit) then
		Automatik.meldung(spieler, maschine.Name .. ": Lerne zuerst \"" .. GameConfig.faehigkeit(maschine.BrauchtFaehigkeit).Name .. "\" im Skilltree.")
		return
	end
	anzahl = if type(anzahl) == "number" then math.clamp(math.floor(anzahl), 1, 10) else 1
	local gold = geld(spieler)
	local preis = maschine.Preis * anzahl
	if not gold or gold.Value < preis then
		Automatik.meldung(spieler, "Zu wenig Gold! Du brauchst " .. preis .. " Gold.")
		return
	end
	gold.Value -= preis
	d.Fabrik.Besitz[typ] = (d.Fabrik.Besitz[typ] or 0) + anzahl
	Automatik.meldung(spieler, anzahl .. "x " .. maschine.Name .. " gekauft. Stell sie im Baumodus auf!")
end

AKTIONEN.Platzieren = function(spieler, d, typ, x, z, r)
	local maschine = type(typ) == "string" and GameConfig.maschine(typ)
	if not maschine or not d.Fabrik.Gekauft or type(x) ~= "number" or type(z) ~= "number" or type(r) ~= "number" then
		return
	end
	x, z, r = math.floor(x), math.floor(z), math.floor(r) % 4
	if x < 1 or x > F.Breite or z < 1 or z > F.Tiefe then
		return
	end
	if zelle(x, z) then
		Automatik.meldung(spieler, "Da steht schon etwas. Mit Q abbauen.")
		return
	end
	if Automatik.platziertAnzahl(d, typ) >= (d.Fabrik.Besitz[typ] or 0) then
		Automatik.meldung(spieler, "Du hast keine " .. maschine.Name .. " mehr übrig. Kauf eine am Pult.")
		return
	end
	table.insert(d.Fabrik.Platziert, { typ, x, z, r })
	zellen[x][z] = { Typ = typ, Richtung = r, Modell = maschineBauen(typ, x, z, r) }
end

AKTIONEN.Entfernen = function(_spieler, d, x, z)
	if type(x) ~= "number" or type(z) ~= "number" then
		return
	end
	local feld = zelle(x, z)
	if not feld then
		return
	end
	wareZurueck(d, feld)
	feld.Modell:Destroy()
	zellen[x][z] = nil
	for i, eintrag in d.Fabrik.Platziert do
		if eintrag[2] == x and eintrag[3] == z then
			table.remove(d.Fabrik.Platziert, i)
			break
		end
	end
end

AKTIONEN.Drehen = function(_spieler, d, x, z)
	if type(x) ~= "number" or type(z) ~= "number" then
		return
	end
	local feld = zelle(x, z)
	if not feld then
		return
	end
	local r = (feld.Richtung + 1) % 4
	wareZurueck(d, feld)
	feld.Modell:Destroy()
	feld.Richtung = r
	feld.Modell = maschineBauen(feld.Typ, x, z, r)
	for _, eintrag in d.Fabrik.Platziert do
		if eintrag[2] == x and eintrag[3] == z then
			eintrag[4] = r
		end
	end
end

AKTIONEN.FabrikUpgrade = function(spieler, _d, upgradeId)
	local upgrade = type(upgradeId) == "string" and GameConfig.upgrade(upgradeId)
	if not upgrade or upgrade.Station ~= "Fabrik" then
		return
	end
	local _, text = Fortschritt.upgradeKaufen(spieler, upgrade.Id)
	if text then
		Automatik.meldung(spieler, text)
	end
end

AKTIONEN.SteineAbladen = function(spieler)
	steineAbladen(spieler)
end

AKTIONEN.ZiegelAbholen = function(spieler)
	ziegelAbholen(spieler)
end

AKTIONEN.RohsteineNehmen = function(spieler, d)
	local n = Automatik.insInventar(spieler, d.Fabriklager)
	Automatik.meldung(spieler, if n > 0 then "+" .. n .. " Steine aus dem Fabriklager" else "Nichts genommen (Rucksack voll oder Lager leer).")
end

Automatik.AktionEvent.OnServerEvent:Connect(function(spieler, aktion, ...)
	local handlung = type(aktion) == "string" and AKTIONEN[aktion]
	if not handlung then
		return -- gehört zum Arbeiterlager
	end
	if nichtBesitzer(spieler) then
		return
	end
	if not inDerHalle(spieler) then
		Automatik.meldung(spieler, "Geh in die Fabrik.")
		return
	end
	local d = Automatik.holen(spieler)
	handlung(spieler, d, ...)
	anzeigen()
	Automatik.geaendert(spieler)
end)

pultPrompt.Triggered:Connect(function(spieler)
	Automatik.senden(spieler)
	Automatik.OeffnenEvent:FireClient(spieler, "Fabrik")
end)

for _, prompt in { halle.Steinannahme.Sockel.Abladen, halle.Ziegelkiste.Boden.Abholen } do
	prompt.Triggered:Connect(function(spieler)
		if nichtBesitzer(spieler) then
			return
		end
		if prompt.Name == "Abladen" then
			steineAbladen(spieler)
		else
			ziegelAbholen(spieler)
		end
		anzeigen()
		Automatik.geaendert(spieler)
	end)
end

----------------------------------------------------------------------
-- Los geht's
----------------------------------------------------------------------

local seitLetztemSchritt = 0
RunService.Heartbeat:Connect(function(dt)
	seitLetztemSchritt += dt
	if seitLetztemSchritt >= 0.1 then
		seitLetztemSchritt = 0
		rasterSchritt()
	end
end)

-- Anzeigen ab und zu auffrischen (Träger bringen Steine, Upgrades ändern die Lagergröße)
task.spawn(function()
	while true do
		task.wait(1)
		anzeigen()
	end
end)

aufbauen()
Players.PlayerAdded:Connect(anzeigen)

print("[Server] Fabrik bereit")
