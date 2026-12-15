-- Meilensteine: Besondere Orte entlang der endlosen Mauer.
--
-- Alle paar Abschnitte steht etwas Besonderes neben der Mauer (Liste in MeilensteinConfig):
--   Rastplatz  -> Teehaus mit Tischen und Laternen
--   Tor        -> rotes Ehrentor über der Straße
--   Dorf       -> fünf Häuser mit Brunnen und Laternen-Weg
--   Garnison   -> Festung hinter der Mauer mit Türmen, Kaserne und Soldaten
--   Fluss      -> ein Fluss unter der Mauer, mit Brücke, Pfeilern und Boot
--   Oase       -> Teich mit Palmen, Zelten und Kamelen
--   Pagode     -> Turm mit fünf Dächern
--   Pass       -> Torhaus über der Straße, danach beginnt eine neue Landschaft
--   Drachentor -> riesiges Tor mit drei Durchfahrten und einem Drachen obendrauf
--
-- So funktioniert es:
--   1. Sobald die Landschaft (400 Studs vor dem Bauende) bis zu einem Meilenstein reicht,
--      wird er gebaut: dunkel, Fahnen unten, mit einem großen Schild "Ziel: ...".
--   2. Wird der Abschnitt davor fertig (MauerSlots.AbschnittFertig), wird gefeiert:
--      Feuerwerk, Laternen gehen an, Fahnen gehen hoch, Banner beim Spieler, Belohnung.
--   3. Beim ersten Mal gibt es viel Gold (und manchmal Skillpunkte). Nach einem Rebirth erreicht
--      man dieselben Meilensteine noch einmal, dann gibt es weniger Gold und keine Skillpunkte.
--      Dafür merkt sich das Spiel den "Rekord": den weitesten Abschnitt, den man je gebaut hat.
--   4. Rebirth / Spielstand laden: Alle Meilensteine zeigen danach wieder, ob sie erreicht sind.
--
-- Gespeichert wird nur der Rekord (DataStore.server.luau: stand.Meilensteine).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local MeilensteinConfig = require(ReplicatedStorage.Shared.MeilensteinConfig)
local BauHelfer = require(script.Parent.BauHelfer)
local Fortschritt = require(script.Parent.Fortschritt)
local MauerSlots = require(script.Parent.MauerSlots)
local Parzellen = require(script.Parent.Parzellen)

-- Statistik gibt es erst, wenn Aufträge und Erfolge eingebaut sind
local Statistik = nil
if script.Parent:FindFirstChild("Statistik") then
	local ok, modul = pcall(require, script.Parent.Statistik)
	if ok then
		Statistik = modul
	end
end

local S = GameConfig.MauerStrecke
local ABSCHNITT_LAENGE = S.LaengeInZiegeln * GameConfig.ZiegelGroesse.Z
local MAUER_OBEN = S.FundamentHoehe + S.HoeheInZiegeln * GameConfig.ZiegelGroesse.Y

local Meilensteine = {}

-- Feuert mit (spieler, meilenstein, ersteMal), nachdem gefeiert wurde
Meilensteine.Erreicht = Instance.new("BindableEvent")

----------------------------------------------------------------------
-- Farben
----------------------------------------------------------------------

local ROT = Color3.fromRGB(175, 35, 30)
local DUNKELROT = Color3.fromRGB(120, 25, 25)
local GOLD = Color3.fromRGB(230, 180, 60)
local HOLZ = Color3.fromRGB(110, 75, 45)
local STEIN = Color3.fromRGB(150, 142, 128)
local DUNKELSTEIN = Color3.fromRGB(110, 105, 95)
local WEISS = Color3.fromRGB(235, 228, 210)
local DACH_GRUEN = Color3.fromRGB(50, 95, 80)
local DACH_GRAU = Color3.fromRGB(70, 72, 80)
local LATERNE_AUS = Color3.fromRGB(110, 40, 35)
local LATERNE_AN = Color3.fromRGB(255, 110, 50)

----------------------------------------------------------------------
-- RemoteEvent für das Banner beim Spieler
----------------------------------------------------------------------

local remotesOrdner = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesOrdner then
	remotesOrdner = Instance.new("Folder")
	remotesOrdner.Name = "Remotes"
	remotesOrdner.Parent = ReplicatedStorage
end
local bannerEvent = remotesOrdner:FindFirstChild(MeilensteinConfig.Remote)
if not bannerEvent then
	bannerEvent = Instance.new("RemoteEvent")
	bannerEvent.Name = MeilensteinConfig.Remote
	bannerEvent.Parent = remotesOrdner
end

local hauptOrdner = BauHelfer.neuerOrdner("Meilensteine", workspace)

----------------------------------------------------------------------
-- Bau-Hilfen
----------------------------------------------------------------------

-- Ein festes Teil. ort = Vector3 (Mitte) oder CFrame.
local function T(name, groesse, ort, farbe, material, eltern)
	local teil = Instance.new("Part")
	teil.Name = name
	teil.Size = groesse
	teil.CFrame = if typeof(ort) == "CFrame" then ort else CFrame.new(ort)
	teil.Color = farbe
	teil.Material = material
	teil.Anchored = true
	teil.TopSurface = Enum.SurfaceType.Smooth
	teil.BottomSurface = Enum.SurfaceType.Smooth
	teil.Parent = eltern
	return teil
end

-- Ein stehender Zylinder (Säule, Mast). unten = Mitte der Unterseite
local function saeule(name, hoehe, dicke, unten, farbe, material, eltern)
	local teil = T(name, Vector3.new(hoehe, dicke, dicke), CFrame.new(unten + Vector3.new(0, hoehe / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), farbe, material, eltern)
	teil.Shape = Enum.PartType.Cylinder
	return teil
end

local function kugel(name, groesse, mitte, farbe, material, eltern)
	local teil = T(name, Vector3.new(groesse, groesse, groesse), mitte, farbe, material, eltern)
	teil.Shape = Enum.PartType.Ball
	return teil
end

-- Ein chinesisches Satteldach aus zwei schrägen Platten, First und hochgebogenen Ecken.
-- unten = Mitte der Dach-Unterkante. laenge = entlang des Firsts, tiefe = quer dazu.
-- entlangX = true: First zeigt in X-Richtung, sonst in Z-Richtung.
local function dach(unten, laenge, tiefe, farbe, entlangX, eltern)
	local neigung = math.rad(24)
	local halb = tiefe / 2 + 1 -- 1 Stud Überstand
	local plattenLaenge = halb / math.cos(neigung)
	local hoehe = (tiefe / 2) * math.tan(neigung)
	for _, seite in { -1, 1 } do
		local versatz = seite * tiefe / 4
		local mitte = unten + Vector3.new(0, hoehe / 2, 0)
		if entlangX then
			T("Dach", Vector3.new(laenge + 2, 0.6, plattenLaenge), CFrame.new(mitte + Vector3.new(0, 0, versatz)) * CFrame.Angles(seite * neigung, 0, 0), farbe, Enum.Material.Slate, eltern)
		else
			T("Dach", Vector3.new(plattenLaenge, 0.6, laenge + 2), CFrame.new(mitte + Vector3.new(versatz, 0, 0)) * CFrame.Angles(0, 0, -seite * neigung), farbe, Enum.Material.Slate, eltern)
		end
	end
	local first = unten + Vector3.new(0, hoehe + 0.3, 0)
	local richtung = if entlangX then Vector3.new(1, 0, 0) else Vector3.new(0, 0, 1)
	T("First", if entlangX then Vector3.new(laenge + 2.4, 0.8, 0.8) else Vector3.new(0.8, 0.8, laenge + 2.4), first, GOLD, Enum.Material.SmoothPlastic, eltern)
	-- Hochgebogene Enden am First
	for _, s in { -1, 1 } do
		local ende = first + richtung * s * (laenge / 2 + 1.4) + Vector3.new(0, 0.5, 0)
		local winkel = if entlangX then CFrame.Angles(0, 0, s * math.rad(-35)) else CFrame.Angles(s * math.rad(35), 0, 0)
		T("Spitze", Vector3.new(1.4, 0.5, 1.4), CFrame.new(ende) * winkel, GOLD, Enum.Material.SmoothPlastic, eltern)
	end
	return hoehe
end

-- Ein Eintrag pro gebautem Meilenstein: Modell, Laternen, Fahnen, Schild
-- Jede Mauerspur (Parzelle) hat ihre eigenen Meilensteine. Gebaut wird nur an Spuren,
-- auf denen gerade ein Spieler baut. Alle Bau-Funktionen bauen so, als läge die Spur bei Z = 0;
-- danach wird alles um die Lage der Spur verschoben (siehe verschieben).
local gebaut = {} -- [parzelle] = { [Abschnitt] = eintrag }
local spurVersatz = 0 -- Z der Spur, an der gerade gebaut wird (für platzMachen)

local function laterne(position, eintrag, eltern)
	local teil = T("Laterne", Vector3.new(1.2, 1.6, 1.2), position, LATERNE_AUS, Enum.Material.SmoothPlastic, eltern)
	teil.CanCollide = false
	T("Kappe", Vector3.new(1.4, 0.25, 1.4), position + Vector3.new(0, 0.9, 0), GOLD, Enum.Material.Metal, eltern).CanCollide = false
	local licht = Instance.new("PointLight")
	licht.Color = Color3.fromRGB(255, 150, 80)
	licht.Range = 14
	licht.Brightness = 1.5
	licht.Enabled = false
	licht.Parent = teil
	table.insert(eintrag.Lichter, teil)
	return teil
end

-- Laterne an einem Pfahl (für Wege)
local function laternenPfahl(fuss, eintrag, eltern)
	saeule("Pfahl", 6, 0.5, fuss, DUNKELROT, Enum.Material.Wood, eltern)
	T("Arm", Vector3.new(0.3, 0.3, 1.6), fuss + Vector3.new(0, 6, 0.6), DUNKELROT, Enum.Material.Wood, eltern)
	laterne(fuss + Vector3.new(0, 4.9, 1.2), eintrag, eltern)
end

-- Ein Fahnenmast. Die Fahne hängt unten und geht hoch, wenn der Meilenstein erreicht ist.
local function fahne(fuss, hoehe, farbe, eintrag, eltern)
	saeule("Mast", hoehe, 0.35, fuss, HOLZ, Enum.Material.Wood, eltern)
	kugel("Knauf", 0.7, fuss + Vector3.new(0, hoehe + 0.2, 0), GOLD, Enum.Material.Metal, eltern)
	local oben = CFrame.new(fuss + Vector3.new(0, hoehe - 1.2, 1.7))
	local unten = CFrame.new(fuss + Vector3.new(0, 2, 1.7))
	local tuch = T("Fahne", Vector3.new(0.15, 2, 3.2), unten, farbe, Enum.Material.Fabric, eltern)
	tuch.CanCollide = false
	table.insert(eintrag.Fahnen, { Teil = tuch, Oben = oben, Unten = unten })
end

-- Eine einfache Figur (Soldat, Dorfbewohner): Beine, Körper, Kopf, Hut
local function figur(fuss, blick, farbe, mitSpeer, eltern)
	local m = Instance.new("Model")
	m.Name = "Figur"
	m.Parent = eltern
	local basis = CFrame.new(fuss) * CFrame.Angles(0, blick, 0)
	T("Beine", Vector3.new(1.4, 2, 0.8), basis * CFrame.new(0, 1, 0), Color3.fromRGB(50, 45, 40), Enum.Material.Fabric, m)
	T("Koerper", Vector3.new(1.8, 2, 1), basis * CFrame.new(0, 3, 0), farbe, Enum.Material.Fabric, m)
	kugel("Kopf", 1.2, (basis * CFrame.new(0, 4.6, 0)).Position, Color3.fromRGB(235, 200, 160), Enum.Material.SmoothPlastic, m)
	local hut = T("Hut", Vector3.new(0.4, 2, 2), basis * CFrame.new(0, 5.25, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(200, 170, 90), Enum.Material.Fabric, m)
	hut.Shape = Enum.PartType.Cylinder
	if mitSpeer then
		saeule("Speer", 7, 0.2, (basis * CFrame.new(1.2, 0, 0)).Position, HOLZ, Enum.Material.Wood, m)
		T("Spitze", Vector3.new(0.3, 0.9, 0.3), basis * CFrame.new(1.2, 7.3, 0), Color3.fromRGB(190, 190, 200), Enum.Material.Metal, m)
	end
	for _, teil in m:GetDescendants() do
		if teil:IsA("BasePart") then
			teil.CanCollide = false
		end
	end
	return m
end

-- Ein Haus mit Wänden, Tür, Fenstern und Dach. mitte = Mitte am Boden, tuerRichtung = -1 / 1 (Z)
local function haus(mitte, breite, tiefe, hoehe, wandFarbe, dachFarbe, tuerRichtung, eintrag, eltern)
	local m = Instance.new("Model")
	m.Name = "Haus"
	m.Parent = eltern
	T("Sockel", Vector3.new(breite + 1, 0.6, tiefe + 1), mitte + Vector3.new(0, 0.3, 0), DUNKELSTEIN, Enum.Material.Cobblestone, m)
	T("Waende", Vector3.new(breite, hoehe, tiefe), mitte + Vector3.new(0, 0.6 + hoehe / 2, 0), wandFarbe, Enum.Material.Plaster, m)
	-- Rote Balken an den Ecken
	for _, ecke in { Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
		T("Balken", Vector3.new(0.8, hoehe, 0.8), mitte + Vector3.new(ecke.X * breite / 2, 0.6 + hoehe / 2, ecke.Z * tiefe / 2), ROT, Enum.Material.Wood, m)
	end
	local front = mitte.Z + tuerRichtung * (tiefe / 2 + 0.05)
	T("Tuer", Vector3.new(2.4, 4, 0.2), Vector3.new(mitte.X, 2.6, front), DUNKELROT, Enum.Material.Wood, m)
	for _, x in { -breite / 3, breite / 3 } do
		local fenster = T("Fenster", Vector3.new(1.8, 1.6, 0.2), Vector3.new(mitte.X + x, 0.6 + hoehe * 0.6, front), Color3.fromRGB(70, 60, 45), Enum.Material.SmoothPlastic, m)
		table.insert(eintrag.Fenster, fenster)
	end
	dach(mitte + Vector3.new(0, 0.6 + hoehe, 0), breite, tiefe, dachFarbe, true, m)
	laterne(Vector3.new(mitte.X + 2, 0.6 + hoehe * 0.7, front + tuerRichtung * 0.8), eintrag, m)
	return m
end

----------------------------------------------------------------------
-- Platz machen: Bäume und Büsche, die im Weg stehen, verschwinden
----------------------------------------------------------------------

local function istLandOrdner(ordner)
	return ordner and (ordner.Name == "Natur" or string.match(ordner.Name, "^Land%d+$") ~= nil)
end

local function platzMachen(mitte, groesse)
	local parameter = OverlapParams.new()
	parameter.FilterType = Enum.RaycastFilterType.Exclude
	parameter.FilterDescendantsInstances = { hauptOrdner }
	local weg = {}
	for _, teil in workspace:GetPartBoundsInBox(CFrame.new(mitte + Vector3.new(0, 0, spurVersatz)), groesse, parameter) do
		-- Hochgehen bis zum Ding direkt im Natur- bzw. Land-Ordner
		local ding = teil
		while ding.Parent and ding.Parent ~= workspace and not istLandOrdner(ding.Parent) do
			ding = ding.Parent
		end
		if istLandOrdner(ding.Parent) and ding.Name ~= "Boden" and ding.Name ~= "Fluss" and ding.Name ~= "Asphalt" and ding.Name ~= "Mittelstreifen" then
			weg[ding] = true
		end
	end
	for ding in weg do
		ding:Destroy()
	end
end

----------------------------------------------------------------------
-- Die Meilensteine bauen. Jede Funktion bekommt: x (Ort an der Mauer), eintrag, ordner
-- Süden = +Z (hinter der Straße), Norden = -Z (hinter der Mauer).
-- Die Straße liegt bei Z = -8 bis 8, die Mauer bei Z = -20 bis -8.
----------------------------------------------------------------------

local Bauer = {}

function Bauer.Rastplatz(x, eintrag, o)
	local mitte = Vector3.new(x, 0, 34)
	platzMachen(mitte, Vector3.new(40, 30, 34))
	T("Boden", Vector3.new(22, 1, 16), mitte + Vector3.new(0, 0.5, 0), HOLZ, Enum.Material.WoodPlanks, o)
	for _, ecke in { Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
		saeule("Pfeiler", 8, 1, mitte + Vector3.new(ecke.X * 10, 1, ecke.Z * 7), ROT, Enum.Material.Wood, o)
		laterne(mitte + Vector3.new(ecke.X * 10, 7.4, ecke.Z * 7.9), eintrag, o)
	end
	dach(mitte + Vector3.new(0, 9, 0), 22, 16, DACH_GRUEN, true, o)
	-- Tische mit Teekannen und Hocker
	for _, tx in { -5, 5 } do
		T("Tisch", Vector3.new(4, 0.4, 3), mitte + Vector3.new(tx, 3.2, 0), HOLZ, Enum.Material.Wood, o)
		saeule("Bein", 2, 0.6, mitte + Vector3.new(tx, 1, 0), HOLZ, Enum.Material.Wood, o)
		kugel("Teekanne", 0.9, mitte + Vector3.new(tx, 3.8, 0), Color3.fromRGB(240, 240, 235), Enum.Material.SmoothPlastic, o)
		for _, hz in { -2.5, 2.5 } do
			saeule("Hocker", 1.6, 1.4, mitte + Vector3.new(tx, 1, hz), HOLZ, Enum.Material.Wood, o)
		end
	end
	figur(mitte + Vector3.new(8, 1, 4), math.rad(180), Color3.fromRGB(90, 120, 160), false, o)
	fahne(mitte + Vector3.new(-14, 0, -6), 14, ROT, eintrag, o)
	return mitte + Vector3.new(0, 22, 0)
end

-- Ein Ehrentor über der Straße. breite = so viele Durchfahrten (1 oder 3)
local function ehrentor(x, eintrag, o, gross)
	local zNord, zSued = -9, 10
	local hoehe = if gross then 22 else 16
	local balkenFarbe = if gross then GOLD else ROT
	local mitteZ = (zNord + zSued) / 2
	local spannweite = zSued - zNord
	local pfosten = { zNord, zSued }
	if gross then
		-- Zwei Seiten-Durchgänge südlich der Straße
		pfosten = { zNord, zSued, zSued + 8 }
	end
	for _, z in pfosten do
		T("Fuss", Vector3.new(3, 2, 3), Vector3.new(x, 1, z), STEIN, Enum.Material.Granite, o)
		saeule("Pfosten", hoehe, 1.6, Vector3.new(x, 2, z), ROT, Enum.Material.Wood, o)
	end
	local ende = if gross then zSued + 8 else zSued
	local gesamt = ende - zNord
	local mitte = (zNord + ende) / 2
	T("Balken", Vector3.new(1.4, 1.4, gesamt + 3), Vector3.new(x, hoehe - 2, mitte), balkenFarbe, Enum.Material.Wood, o)
	T("Balken", Vector3.new(1.6, 1.6, gesamt + 5), Vector3.new(x, hoehe + 1.2, mitte), ROT, Enum.Material.Wood, o)
	dach(Vector3.new(x, hoehe + 2, mitte), gesamt + 5, 5, if gross then GOLD else DACH_GRUEN, false, o)
	-- Namenstafel in der Mitte, auf beiden Seiten lesbar
	local tafel = T("Tafel", Vector3.new(0.6, 2.6, 8), Vector3.new(x, hoehe - 0.3, mitteZ), Color3.fromRGB(30, 50, 90), Enum.Material.SmoothPlastic, o)
	for _, seite in { Enum.NormalId.Left, Enum.NormalId.Right } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = seite
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 30
		gui.Parent = tafel
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.Antique
		text.TextScaled = true
		text.TextColor3 = GOLD
		text.Text = eintrag.Meilenstein.Name
		text.Parent = gui
	end
	-- Laternen unter dem Balken, Fahnen oben
	for _, z in { mitteZ - spannweite / 3, mitteZ + spannweite / 3 } do
		T("Schnur", Vector3.new(0.1, 1.5, 0.1), Vector3.new(x, hoehe - 3.4, z), Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, o).CanCollide = false
		laterne(Vector3.new(x, hoehe - 4.8, z), eintrag, o)
	end
	for _, z in pfosten do
		fahne(Vector3.new(x + 1.5, 2, z), hoehe - 2, if gross then GOLD else ROT, eintrag, o)
	end
	-- Steinlöwen neben dem Tor
	for _, dx in { -4, 4 } do
		local loewe = Vector3.new(x + dx, 0, zSued + 3)
		T("Sockel", Vector3.new(2.2, 2, 2.2), loewe + Vector3.new(0, 1, 0), STEIN, Enum.Material.Granite, o)
		T("Loewe", Vector3.new(1.8, 2, 1.6), loewe + Vector3.new(0, 3, 0), DUNKELSTEIN, Enum.Material.Granite, o)
		kugel("Kopf", 1.6, loewe + Vector3.new(0, 4.6, 0), DUNKELSTEIN, Enum.Material.Granite, o)
	end
	return Vector3.new(x, hoehe + 14, mitteZ)
end

function Bauer.Tor(x, eintrag, o)
	-- Mitten im Abschnitt davor, damit es nicht in einem Wachturm steht
	local torX = x - ABSCHNITT_LAENGE / 2
	platzMachen(Vector3.new(torX, 10, 14), Vector3.new(24, 30, 20))
	return ehrentor(torX, eintrag, o, false)
end

function Bauer.Dorf(x, eintrag, o)
	local mitte = Vector3.new(x, 0, 56)
	platzMachen(mitte + Vector3.new(0, 10, 0), Vector3.new(100, 40, 80))
	-- Weg von der Straße ins Dorf, mit Laternen
	T("Weg", Vector3.new(6, 0.2, 40), Vector3.new(x, 0.1, 28), Color3.fromRGB(170, 150, 120), Enum.Material.Cobblestone, o)
	for _, z in { 16, 30 } do
		laternenPfahl(Vector3.new(x - 4, 0, z), eintrag, o)
		laternenPfahl(Vector3.new(x + 4, 0, z), eintrag, o)
	end
	-- Dorfplatz mit Brunnen
	T("Platz", Vector3.new(30, 0.2, 22), mitte + Vector3.new(0, 0.1, 0), Color3.fromRGB(170, 150, 120), Enum.Material.Cobblestone, o)
	saeule("Brunnen", 2.4, 5, mitte, STEIN, Enum.Material.Cobblestone, o)
	saeule("Wasser", 2.5, 4, mitte, Color3.fromRGB(70, 130, 190), Enum.Material.Glass, o).Transparency = 0.3
	for _, dx in { -2, 2 } do
		saeule("Stuetze", 5, 0.4, mitte + Vector3.new(dx, 2.4, 0), HOLZ, Enum.Material.Wood, o)
	end
	dach(mitte + Vector3.new(0, 7.2, 0), 5, 4, DACH_GRAU, true, o)
	-- Fünf Häuser rund um den Platz
	local wand = { WEISS, Color3.fromRGB(225, 205, 170), WEISS, Color3.fromRGB(215, 195, 165), WEISS }
	local plaetze = {
		{ Vector3.new(-26, 0, -4), 1 },
		{ Vector3.new(26, 0, -4), 1 },
		{ Vector3.new(-22, 0, 22), -1 },
		{ Vector3.new(0, 0, 24), -1 },
		{ Vector3.new(22, 0, 22), -1 },
	}
	for i, p in plaetze do
		haus(mitte + p[1], 12, 9, 7 + (i % 2) * 2, wand[i], if i == 4 then ROT else DACH_GRAU, p[2], eintrag, o)
	end
	-- Ein paar Dorfbewohner
	figur(mitte + Vector3.new(5, 0.2, 3), math.rad(200), Color3.fromRGB(70, 110, 80), false, o)
	figur(mitte + Vector3.new(-6, 0.2, -5), math.rad(40), Color3.fromRGB(150, 70, 60), false, o)
	figur(mitte + Vector3.new(-2, 0.2, 8), math.rad(120), Color3.fromRGB(80, 90, 150), false, o)
	fahne(mitte + Vector3.new(12, 0, -10), 16, ROT, eintrag, o)
	return mitte + Vector3.new(0, 24, 0)
end

function Bauer.Garnison(x, eintrag, o)
	-- Hinter der Mauer (Norden): ein Hof mit Mauern, Ecktürmen und einer Kaserne
	local mitte = Vector3.new(x - 10, 0, -62)
	platzMachen(mitte + Vector3.new(0, 10, 0), Vector3.new(70, 40, 70))
	local b, t = 52, 52 -- Größe des Hofs
	T("Hof", Vector3.new(b, 0.3, t), mitte + Vector3.new(0, 0.15, 0), Color3.fromRGB(160, 145, 120), Enum.Material.Ground, o)
	for _, seite in { -1, 1 } do
		T("Hofmauer", Vector3.new(b, 7, 2), mitte + Vector3.new(0, 3.5, seite * t / 2), STEIN, Enum.Material.Brick, o)
		if seite == -1 then
			T("Hofmauer", Vector3.new(2, 7, t), mitte + Vector3.new(seite * b / 2, 3.5, 0), STEIN, Enum.Material.Brick, o)
		else
			-- Osten: Tor in der Hofmauer
			for _, s in { -1, 1 } do
				T("Hofmauer", Vector3.new(2, 7, t / 2 - 4), mitte + Vector3.new(b / 2, 3.5, s * (t / 4 + 2)), STEIN, Enum.Material.Brick, o)
			end
			T("Torbogen", Vector3.new(2.4, 2, 9), mitte + Vector3.new(b / 2, 8, 0), DUNKELSTEIN, Enum.Material.Brick, o)
		end
	end
	for _, ecke in { Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
		local p = mitte + Vector3.new(ecke.X * b / 2, 0, ecke.Z * t / 2)
		T("Eckturm", Vector3.new(6, 12, 6), p + Vector3.new(0, 6, 0), STEIN, Enum.Material.Brick, o)
		dach(p + Vector3.new(0, 12, 0), 6, 6, DUNKELROT, true, o)
		fahne(p + Vector3.new(0, 14, 0), 6, Color3.fromRGB(40, 60, 140), eintrag, o)
	end
	-- Kaserne
	local kaserne = mitte + Vector3.new(-6, 0, -12)
	T("Kaserne", Vector3.new(28, 8, 12), kaserne + Vector3.new(0, 4, 0), Color3.fromRGB(190, 170, 140), Enum.Material.Plaster, o)
	dach(kaserne + Vector3.new(0, 8, 0), 28, 12, DACH_GRAU, true, o)
	for i = -1, 1 do
		local fenster = T("Fenster", Vector3.new(2, 2, 0.2), kaserne + Vector3.new(i * 8, 4.5, 6.05), Color3.fromRGB(70, 60, 45), Enum.Material.SmoothPlastic, o)
		table.insert(eintrag.Fenster, fenster)
	end
	-- Waffenständer und Soldaten in Reih und Glied
	for i = 0, 5 do
		figur(mitte + Vector3.new(-12 + i * 4, 0.3, 6), math.rad(90), Color3.fromRGB(150, 40, 35), true, o)
	end
	for _, z in { -6, 10 } do
		laternenPfahl(mitte + Vector3.new(14, 0, z), eintrag, o)
	end
	-- Großes Kohlebecken in der Mitte
	saeule("Becken", 1.6, 3, mitte + Vector3.new(14, 0, 2), DUNKELSTEIN, Enum.Material.Metal, o)
	laterne(mitte + Vector3.new(14, 2.2, 2), eintrag, o)
	return mitte + Vector3.new(0, 26, 0)
end

function Bauer.Fluss(x, eintrag, o)
	-- Der Fluss selbst (Wasser, Flussbett) kommt von Landschaften.luau, unter der Mitte des Abschnitts
	local fx = x - ABSCHNITT_LAENGE / 2
	local breite = 20
	-- Straßenbrücke: Fahrbahn unter dem Asphalt, Geländer, Pfeiler
	local laenge = breite + 10
	T("Fahrbahn", Vector3.new(laenge, 1, 18), Vector3.new(fx, -0.5, 0), HOLZ, Enum.Material.WoodPlanks, o)
	for _, seite in { -1, 1 } do
		local z = if seite == -1 then -8.5 else 9
		T("Gelaender", Vector3.new(laenge, 0.4, 0.4), Vector3.new(fx, 2.6, z), ROT, Enum.Material.Wood, o)
		for i = 0, 4 do
			local px = fx - laenge / 2 + 1 + i * (laenge - 2) / 4
			T("Pfosten", Vector3.new(0.6, 3, 0.6), Vector3.new(px, 1.4, z), ROT, Enum.Material.Wood, o)
			if i == 0 or i == 4 then
				laterne(Vector3.new(px, 3.7, z), eintrag, o)
			end
		end
		for _, dx in { -5, 5 } do
			T("Pfeiler", Vector3.new(2, 9, 2), Vector3.new(fx + dx, -5, seite * 6), Color3.fromRGB(100, 70, 40), Enum.Material.Wood, o)
		end
	end
	-- Steinbögen unter der Mauer
	for _, dx in { -breite / 2 + 1, 0, breite / 2 - 1 } do
		T("Mauerpfeiler", Vector3.new(3, 10, S.DickeInZiegeln * GameConfig.ZiegelGroesse.X + 4), Vector3.new(fx + dx, -5, S.MitteZ), DUNKELSTEIN, Enum.Material.Cobblestone, o)
	end
	-- Ein kleines Boot auf dem Wasser
	local boot = Vector3.new(fx, -1, 44)
	T("Rumpf", Vector3.new(4, 1.2, 10), boot, HOLZ, Enum.Material.WoodPlanks, o)
	T("Bug", Vector3.new(3, 1, 2), boot + Vector3.new(0, 0.4, 5.5), HOLZ, Enum.Material.WoodPlanks, o)
	saeule("Mast", 7, 0.3, boot + Vector3.new(0, 0.6, 0), HOLZ, Enum.Material.Wood, o)
	T("Segel", Vector3.new(0.1, 5, 4), boot + Vector3.new(0, 4.5, -1.8), Color3.fromRGB(230, 220, 190), Enum.Material.Fabric, o)
	figur(boot + Vector3.new(0, 0.6, 3), 0, Color3.fromRGB(90, 80, 60), false, o)
	-- Fahnen an beiden Brückenenden
	fahne(Vector3.new(fx - laenge / 2 - 1, 0, 11), 12, ROT, eintrag, o)
	fahne(Vector3.new(fx + laenge / 2 + 1, 0, 11), 12, ROT, eintrag, o)
	return Vector3.new(fx, MAUER_OBEN + 16, 0)
end

local function palme(fuss, o)
	local hoehe = 12
	for i = 0, 4 do
		local teil = saeule("Stamm", hoehe / 5 + 0.2, 1.1 - i * 0.1, fuss + Vector3.new(i * 0.4, i * hoehe / 5, 0), Color3.fromRGB(130, 100, 60), Enum.Material.Wood, o)
		teil.CanCollide = i == 0
	end
	local krone = fuss + Vector3.new(2, hoehe, 0)
	for i = 0, 5 do
		local winkel = i * math.pi / 3
		local blatt = T("Blatt", Vector3.new(1.6, 0.2, 6), CFrame.new(krone) * CFrame.Angles(0, winkel, 0) * CFrame.new(0, -0.8, 3) * CFrame.Angles(math.rad(-20), 0, 0), Color3.fromRGB(70, 140, 60), Enum.Material.Grass, o)
		blatt.CanCollide = false
	end
end

local function kamel(fuss, blick, o)
	local m = Instance.new("Model")
	m.Name = "Kamel"
	m.Parent = o
	local farbe = Color3.fromRGB(190, 150, 100)
	local basis = CFrame.new(fuss) * CFrame.Angles(0, blick, 0)
	for _, b in { Vector3.new(-1, 0, -1.6), Vector3.new(1, 0, -1.6), Vector3.new(-1, 0, 1.6), Vector3.new(1, 0, 1.6) } do
		T("Bein", Vector3.new(0.6, 4, 0.6), basis * CFrame.new(b.X * 0.8, 2, b.Z), farbe, Enum.Material.Fabric, m)
	end
	T("Koerper", Vector3.new(2.4, 2, 5), basis * CFrame.new(0, 5, 0), farbe, Enum.Material.Fabric, m)
	kugel("Hoecker", 2.4, (basis * CFrame.new(0, 6.2, 0)).Position, farbe, Enum.Material.Fabric, m)
	T("Hals", Vector3.new(0.9, 3, 0.9), basis * CFrame.new(0, 6.4, -2.8) * CFrame.Angles(math.rad(-25), 0, 0), farbe, Enum.Material.Fabric, m)
	T("Kopf", Vector3.new(1, 1, 2), basis * CFrame.new(0, 8, -3.8), farbe, Enum.Material.Fabric, m)
	T("Decke", Vector3.new(2.6, 0.3, 2), basis * CFrame.new(0, 6.05, 1.2), ROT, Enum.Material.Fabric, m)
	for _, teil in m:GetChildren() do
		teil.CanCollide = false
	end
end

function Bauer.Oase(x, eintrag, o)
	local mitte = Vector3.new(x, 0, 52)
	platzMachen(mitte + Vector3.new(0, 10, 0), Vector3.new(90, 40, 70))
	-- Teich
	local teich = saeule("Teich", 0.3, 20, mitte + Vector3.new(-12, 0, 6), Color3.fromRGB(60, 150, 190), Enum.Material.Glass, o)
	teich.Transparency = 0.2
	teich.CanCollide = false
	saeule("Ufer", 0.2, 23, mitte + Vector3.new(-12, 0, 6), Color3.fromRGB(110, 150, 70), Enum.Material.Grass, o)
	for i = 0, 4 do
		local w = i * math.pi * 2 / 5
		palme(mitte + Vector3.new(-12 + math.cos(w) * 13, 0, 6 + math.sin(w) * 13), o)
	end
	-- Karawanserei: Hof mit Arkaden
	local k = mitte + Vector3.new(20, 0, 4)
	T("Hof", Vector3.new(26, 0.3, 26), k + Vector3.new(0, 0.15, 0), Color3.fromRGB(200, 170, 120), Enum.Material.Sandstone, o)
	for _, s in { -1, 1 } do
		T("Wand", Vector3.new(26, 6, 2), k + Vector3.new(0, 3, s * 13), Color3.fromRGB(210, 180, 130), Enum.Material.Sandstone, o)
	end
	T("Wand", Vector3.new(2, 6, 26), k + Vector3.new(13, 3, 0), Color3.fromRGB(210, 180, 130), Enum.Material.Sandstone, o)
	for _, s in { -1, 1 } do
		T("Wand", Vector3.new(2, 6, 9), k + Vector3.new(-13, 3, s * 8.5), Color3.fromRGB(210, 180, 130), Enum.Material.Sandstone, o)
	end
	T("Torbogen", Vector3.new(2.4, 2, 8), k + Vector3.new(-13, 7, 0), ROT, Enum.Material.Wood, o)
	dach(k + Vector3.new(4, 6, 0), 16, 26, DACH_GRUEN, false, o)
	-- Zelte (Pyramiden aus zwei Platten) und Kamele
	for i, z in { -6, 8 } do
		local zelt = mitte + Vector3.new(-34, 0, z)
		dach(zelt, 6, 7, if i == 1 then Color3.fromRGB(200, 60, 50) else Color3.fromRGB(230, 210, 160), true, o)
	end
	kamel(mitte + Vector3.new(-26, 0, -14), math.rad(70), o)
	kamel(mitte + Vector3.new(-20, 0, -18), math.rad(110), o)
	kamel(mitte + Vector3.new(4, 0, 26), math.rad(-30), o)
	figur(mitte + Vector3.new(-22, 0, -12), math.rad(250), Color3.fromRGB(200, 190, 160), false, o)
	for _, z in { -10, 18 } do
		laternenPfahl(k + Vector3.new(-16, 0, z), eintrag, o)
	end
	fahne(k + Vector3.new(13, 6, 13), 8, Color3.fromRGB(40, 120, 70), eintrag, o)
	fahne(k + Vector3.new(13, 6, -13), 8, Color3.fromRGB(40, 120, 70), eintrag, o)
	return mitte + Vector3.new(0, 26, 0)
end

function Bauer.Pagode(x, eintrag, o)
	local mitte = Vector3.new(x, 0, 50)
	platzMachen(mitte + Vector3.new(0, 20, 0), Vector3.new(50, 60, 50))
	T("Sockel", Vector3.new(24, 2, 24), mitte + Vector3.new(0, 1, 0), STEIN, Enum.Material.Granite, o)
	T("Treppe", Vector3.new(6, 1, 4), mitte + Vector3.new(0, 0.5, -14), STEIN, Enum.Material.Granite, o)
	local y = 2
	for stufe = 0, 4 do
		local b = 16 - stufe * 2.4
		local h = 6 - stufe * 0.4
		T("Stockwerk", Vector3.new(b, h, b), mitte + Vector3.new(0, y + h / 2, 0), if stufe % 2 == 0 then ROT else WEISS, Enum.Material.Wood, o)
		-- Breites Dach mit vier hochgebogenen Ecken
		local dachY = y + h
		T("Dach", Vector3.new(b + 5, 0.8, b + 5), mitte + Vector3.new(0, dachY + 0.4, 0), DACH_GRUEN, Enum.Material.Slate, o)
		T("Dachmitte", Vector3.new(b + 1, 0.8, b + 1), mitte + Vector3.new(0, dachY + 1.1, 0), DACH_GRUEN, Enum.Material.Slate, o)
		for _, ecke in { Vector3.new(-1, 0, -1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, 1) } do
			local p = mitte + Vector3.new(ecke.X * (b / 2 + 2.3), dachY + 1, ecke.Z * (b / 2 + 2.3))
			T("Ecke", Vector3.new(1, 1.4, 1), p, GOLD, Enum.Material.SmoothPlastic, o)
			laterne(p + Vector3.new(0, -2.2, 0), eintrag, o)
		end
		y = dachY + 1.5
	end
	saeule("Spitze", 6, 0.8, mitte + Vector3.new(0, y, 0), GOLD, Enum.Material.Metal, o)
	for i = 0, 2 do
		kugel("Ring", 1.6 - i * 0.3, mitte + Vector3.new(0, y + 1.5 + i * 1.5, 0), GOLD, Enum.Material.Metal, o)
	end
	fahne(mitte + Vector3.new(-14, 0, -14), 14, ROT, eintrag, o)
	fahne(mitte + Vector3.new(14, 0, -14), 14, ROT, eintrag, o)
	figur(mitte + Vector3.new(4, 0, -17), math.rad(180), Color3.fromRGB(220, 150, 40), false, o)
	return mitte + Vector3.new(0, y + 16, 0)
end

function Bauer.Pass(x, eintrag, o)
	-- Ein Torhaus über der Straße, direkt neben dem Wachturm. Dahinter: neue Landschaft
	local px = x + S.TurmBreite / 2
	platzMachen(Vector3.new(px, 10, 18), Vector3.new(30, 30, 30))
	local hoehe = 14
	-- Südlicher Turm
	T("Torturm", Vector3.new(12, hoehe, 12), Vector3.new(px, hoehe / 2, 16), STEIN, Enum.Material.Brick, o)
	dach(Vector3.new(px, hoehe + 6, 16), 12, 12, DUNKELROT, true, o)
	for _, ecke in { -1, 1 } do
		saeule("Pfosten", 5, 0.6, Vector3.new(px + ecke * 5, hoehe, 16 + 5), DUNKELROT, Enum.Material.Wood, o)
		saeule("Pfosten", 5, 0.6, Vector3.new(px + ecke * 5, hoehe, 16 - 5), DUNKELROT, Enum.Material.Wood, o)
	end
	T("Boden", Vector3.new(12, 1, 12), Vector3.new(px, hoehe + 0.5, 16), DUNKELSTEIN, Enum.Material.Slate, o)
	-- Bogen über die Straße bis zur Mauer
	T("Bogen", Vector3.new(10, 4, 20), Vector3.new(px, hoehe - 1, 0), STEIN, Enum.Material.Brick, o)
	for z = -8, 8, 4 do
		T("Zinne", Vector3.new(1.5, 1.5, 1.5), Vector3.new(px - 4.5, hoehe + 1.75, z), STEIN, Enum.Material.Brick, o)
		T("Zinne", Vector3.new(1.5, 1.5, 1.5), Vector3.new(px + 4.5, hoehe + 1.75, z), STEIN, Enum.Material.Brick, o)
	end
	-- Tafel mit der neuen Landschaft
	local naechste = MeilensteinConfig.landschaftFuerAbschnitt(eintrag.Meilenstein.Abschnitt + 1)
	local tafel = T("Tafel", Vector3.new(10.4, 2.4, 12), Vector3.new(px, hoehe - 1, 0), Color3.fromRGB(30, 50, 90), Enum.Material.SmoothPlastic, o)
	tafel.Size = Vector3.new(10.4, 2.4, 14)
	for _, seite in { Enum.NormalId.Left, Enum.NormalId.Right } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = seite
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 25
		gui.Parent = tafel
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.Antique
		text.TextScaled = true
		text.TextColor3 = GOLD
		text.Text = if seite == Enum.NormalId.Left then naechste.Name else eintrag.Meilenstein.Name
		text.Parent = gui
	end
	for _, z in { -6, 6 } do
		laterne(Vector3.new(px - 5.6, hoehe - 4, z), eintrag, o)
		laterne(Vector3.new(px + 5.6, hoehe - 4, z), eintrag, o)
	end
	fahne(Vector3.new(px - 4, hoehe + 1, 10), 8, GOLD, eintrag, o)
	fahne(Vector3.new(px + 4, hoehe + 1, 10), 8, GOLD, eintrag, o)
	figur(Vector3.new(px - 7, 0, 10), math.rad(90), Color3.fromRGB(150, 40, 35), true, o)
	figur(Vector3.new(px + 7, 0, 10), math.rad(-90), Color3.fromRGB(150, 40, 35), true, o)
	return Vector3.new(px, hoehe + 22, 4)
end

function Bauer.Drachentor(x, eintrag, o)
	local torX = x - ABSCHNITT_LAENGE / 2
	platzMachen(Vector3.new(torX, 15, 20), Vector3.new(40, 50, 44))
	local oben = ehrentor(torX, eintrag, o, true)
	-- Ein langer Drache schlängelt sich über das Tor
	local start = Vector3.new(torX, 27, -10)
	for i = 0, 16 do
		local z = -10 + i * 1.8
		local y = 27 + math.sin(i * 0.7) * 2
		local farbe = if i % 2 == 0 then ROT else GOLD
		kugel("Drache", 2.6 - i * 0.08, Vector3.new(torX, y, z), farbe, Enum.Material.SmoothPlastic, o)
	end
	local kopf = start + Vector3.new(0, 1, -2)
	T("Kopf", Vector3.new(3, 2.4, 3.4), kopf, ROT, Enum.Material.SmoothPlastic, o)
	T("Maul", Vector3.new(2.4, 1, 2), kopf + Vector3.new(0, -0.8, -2), GOLD, Enum.Material.SmoothPlastic, o)
	for _, s in { -1, 1 } do
		T("Horn", Vector3.new(0.4, 2.4, 0.4), CFrame.new(kopf + Vector3.new(s * 1, 2, 0.8)) * CFrame.Angles(math.rad(-30), 0, s * math.rad(-20)), GOLD, Enum.Material.Metal, o)
		local auge = kugel("Auge", 0.6, kopf + Vector3.new(s * 1.55, 0.4, -1), Color3.fromRGB(255, 220, 60), Enum.Material.SmoothPlastic, o)
		table.insert(eintrag.Lichter, auge)
	end
	-- Viele Laternen entlang der Straße
	for dx = -24, 24, 12 do
		if dx ~= 0 then
			laternenPfahl(Vector3.new(torX + dx, 0, 11), eintrag, o)
		end
	end
	return oben + Vector3.new(0, 8, 0)
end

----------------------------------------------------------------------
-- Schild über dem Meilenstein: "Ziel: ..." oder der Name in Gold
----------------------------------------------------------------------

local function schildBauen(position, eintrag)
	local halter = T("Schild", Vector3.new(1, 1, 1), position, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, eintrag.Ordner)
	halter.Transparency = 1
	halter.CanCollide = false
	halter.CanQuery = false
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(320, 70)
	gui.MaxDistance = 900 -- von weitem sichtbar: das ist das nächste Ziel
	gui.LightInfluence = 0
	gui.Parent = halter
	local titel = Instance.new("TextLabel")
	titel.Name = "Titel"
	titel.Size = UDim2.new(1, 0, 0.6, 0)
	titel.BackgroundTransparency = 1
	titel.Font = Enum.Font.GothamBlack
	titel.TextScaled = true
	titel.TextStrokeTransparency = 0
	titel.Parent = gui
	local unter = Instance.new("TextLabel")
	unter.Name = "Unter"
	unter.Position = UDim2.fromScale(0, 0.6)
	unter.Size = UDim2.new(1, 0, 0.4, 0)
	unter.BackgroundTransparency = 1
	unter.Font = Enum.Font.GothamBold
	unter.TextScaled = true
	unter.TextStrokeTransparency = 0
	unter.TextColor3 = Color3.new(1, 1, 1)
	unter.Parent = gui
	eintrag.Schild = gui
end

----------------------------------------------------------------------
-- Erreicht oder nicht: Laternen, Fenster, Fahnen, Schild
----------------------------------------------------------------------

local function zustandSetzen(eintrag, erreicht, animiert)
	if eintrag.Erreicht == erreicht then
		return
	end
	eintrag.Erreicht = erreicht
	for _, teil in eintrag.Lichter do
		teil.Material = if erreicht then Enum.Material.Neon else Enum.Material.SmoothPlastic
		if teil.Name == "Laterne" then
			teil.Color = if erreicht then LATERNE_AN else LATERNE_AUS
		end
		local licht = teil:FindFirstChildWhichIsA("PointLight")
		if licht then
			licht.Enabled = erreicht
		end
		-- Ab jetzt schaltet der Tag-Nacht-Wechsel diese Laternen (falls eingebaut)
		if erreicht then
			CollectionService:AddTag(teil, "Nachtlicht")
		else
			CollectionService:RemoveTag(teil, "Nachtlicht")
		end
	end
	for _, fenster in eintrag.Fenster do
		fenster.Material = if erreicht then Enum.Material.Neon else Enum.Material.SmoothPlastic
		fenster.Color = if erreicht then Color3.fromRGB(255, 215, 130) else Color3.fromRGB(70, 60, 45)
	end
	for i, f in eintrag.Fahnen do
		local ziel = if erreicht then f.Oben else f.Unten
		if animiert then
			task.delay(i * 0.15, function()
				TweenService:Create(f.Teil, TweenInfo.new(2.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = ziel }):Play()
			end)
		else
			f.Teil.CFrame = ziel
		end
	end
	local m = eintrag.Meilenstein
	if eintrag.Schild then
		local titel, unter = eintrag.Schild.Titel, eintrag.Schild.Unter
		if erreicht then
			titel.Text = m.Name
			titel.TextColor3 = Color3.fromRGB(255, 215, 90)
			unter.Text = "Meilenstein erreicht"
			eintrag.Schild.MaxDistance = 250
		else
			titel.Text = "Ziel: " .. m.Name
			titel.TextColor3 = Color3.fromRGB(255, 255, 255)
			unter.Text = "Baue Abschnitt " .. m.Abschnitt .. " fertig"
			eintrag.Schild.MaxDistance = 900
		end
	end
end

----------------------------------------------------------------------
-- Bauen, wenn die Landschaft so weit reicht
----------------------------------------------------------------------

local naechsteNummer = {} -- [parzelle] = bis hierher wurde schon geschaut

-- Wie viele Abschnitte hat der Spieler auf dieser Spur fertig? (0, wenn sie frei ist)
local function fertigAufSpur(parzelle)
	local spieler = Parzellen.besitzer(parzelle)
	return if spieler then MauerSlots.fertigeAbschnitte(spieler) else 0
end

-- Alles im Ordner (gebaut wie bei Z = 0) an die richtige Spur schieben
local function verschieben(eintrag, dz)
	if dz == 0 then
		return
	end
	local v = Vector3.new(0, 0, dz)
	for _, teil in eintrag.Ordner:GetDescendants() do
		if teil:IsA("BasePart") then
			teil.CFrame += v
		end
	end
	for _, f in eintrag.Fahnen do
		f.Oben += v
		f.Unten += v
	end
end

local function bauen(m, parzelle)
	local dz = GameConfig.parzelleZ(parzelle)
	local eintrag = {
		Meilenstein = m,
		Parzelle = parzelle,
		Ordner = BauHelfer.neuerOrdner(m.Id .. "_" .. m.Art .. "_" .. parzelle, hauptOrdner),
		Lichter = {},
		Fenster = {},
		Fahnen = {},
		Erreicht = nil,
	}
	local bauer = Bauer[m.Art] or Bauer.Rastplatz
	spurVersatz = dz
	local ok, schildOrt = pcall(bauer, MeilensteinConfig.ortX(m), eintrag, eintrag.Ordner)
	spurVersatz = 0
	if not ok then
		warn("[Meilensteine] Konnte " .. m.Name .. " nicht bauen: " .. tostring(schildOrt))
		schildOrt = Vector3.new(MeilensteinConfig.ortX(m), 30, 20)
	end
	schildBauen(schildOrt, eintrag)
	verschieben(eintrag, dz)
	gebaut[parzelle] = gebaut[parzelle] or {}
	gebaut[parzelle][m.Abschnitt] = eintrag
	zustandSetzen(eintrag, m.Abschnitt <= fertigAufSpur(parzelle), false)
end

local function neueBauenAufSpur(parzelle)
	if not Parzellen.besitzer(parzelle) then
		return -- freie Spur: keine Meilensteine
	end
	local bisX = MauerSlots.landschaftBisX()
	gebaut[parzelle] = gebaut[parzelle] or {}
	while true do
		local nummer = naechsteNummer[parzelle] or 1
		-- Erst bauen, wenn auch hinter dem Meilenstein schon Boden liegt
		if MeilensteinConfig.abschnittEndeX(nummer) + 70 > bisX then
			break
		end
		local m = MeilensteinConfig.bei(nummer)
		if m and not gebaut[parzelle][nummer] then
			bauen(m, parzelle)
		end
		naechsteNummer[parzelle] = nummer + 1
	end
end

local function neueBauen()
	for parzelle in Parzellen.alle() do
		neueBauenAufSpur(parzelle)
	end
end

-- Die Spur ist frei geworden: ihre Meilensteine abreißen
local function spurAbreissen(parzelle)
	for _, eintrag in gebaut[parzelle] or {} do
		eintrag.Ordner:Destroy()
	end
	gebaut[parzelle] = nil
	naechsteNummer[parzelle] = nil
end

----------------------------------------------------------------------
-- Feiern: Feuerwerk
----------------------------------------------------------------------

local FEUERWERK_FARBEN = {
	Color3.fromRGB(255, 80, 60),
	Color3.fromRGB(255, 210, 60),
	Color3.fromRGB(80, 200, 255),
	Color3.fromRGB(120, 255, 120),
	Color3.fromRGB(230, 110, 255),
}

local function rakete(start, farbe)
	local hoehe = math.random(35, 55)
	local teil = T("Rakete", Vector3.new(0.6, 0.6, 0.6), start, farbe, Enum.Material.Neon, workspace)
	teil.CanCollide = false
	teil.CanQuery = false
	teil.CanTouch = false
	local spur = Instance.new("Trail")
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.3, 0)
	a0.Parent = teil
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.3, 0)
	a1.Parent = teil
	spur.Attachment0 = a0
	spur.Attachment1 = a1
	spur.Lifetime = 0.5
	spur.Color = ColorSequence.new(farbe)
	spur.LightEmission = 1
	spur.Parent = teil
	local flug = TweenService:Create(teil, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = start + Vector3.new(math.random(-6, 6), hoehe, math.random(-6, 6)) })
	flug:Play()
	flug.Completed:Connect(function()
		teil.Transparency = 1
		local funken = Instance.new("ParticleEmitter")
		funken.Color = ColorSequence.new(farbe, Color3.new(1, 1, 1))
		funken.LightEmission = 1
		funken.Size = NumberSequence.new(0.8, 0)
		funken.Lifetime = NumberRange.new(1, 1.6)
		funken.Speed = NumberRange.new(18, 28)
		funken.SpreadAngle = Vector2.new(180, 180)
		funken.Acceleration = Vector3.new(0, -12, 0)
		funken.Drag = 1.5
		funken.Rate = 0
		funken.Parent = teil
		funken:Emit(70)
		local blitz = Instance.new("PointLight")
		blitz.Color = farbe
		blitz.Range = 40
		blitz.Brightness = 4
		blitz.Parent = teil
		TweenService:Create(blitz, TweenInfo.new(1), { Brightness = 0 }):Play()
	end)
	Debris:AddItem(teil, 4)
end

local function feuerwerk(mitte, anzahl)
	task.spawn(function()
		for _ = 1, anzahl do
			local start = mitte + Vector3.new(math.random(-20, 20), 0, math.random(-10, 10))
			rakete(start, FEUERWERK_FARBEN[math.random(1, #FEUERWERK_FARBEN)])
			task.wait(math.random(15, 40) / 100)
		end
	end)
end

----------------------------------------------------------------------
-- Rekord pro Spieler und Belohnung
----------------------------------------------------------------------

local rekord = {} -- [spieler] = weitester je fertig gebauter Abschnitt

function Meilensteine.rekord(spieler)
	return rekord[spieler] or 0
end

local function abschnittFertig(spieler, nummer)
	-- Zustand aller gebauten Meilensteine stimmt danach wieder
	local parzelle = GameConfig.parzelleVon(spieler)
	local eintrag = gebaut[parzelle] and gebaut[parzelle][nummer]
	local m = MeilensteinConfig.bei(nummer)
	local ersteMal = nummer > (rekord[spieler] or 0)
	rekord[spieler] = math.max(rekord[spieler] or 0, nummer)
	if not m then
		return
	end
	if not eintrag then
		-- Sollte nicht passieren (wird lange vorher gebaut), aber sicher ist sicher
		bauen(m, parzelle)
		eintrag = gebaut[parzelle][nummer]
	end
	zustandSetzen(eintrag, true, true)
	local ort = Vector3.new(MeilensteinConfig.ortX(m), 0, 20 + GameConfig.parzelleZ(parzelle))
	feuerwerk(ort, if m.Art == "Drachentor" then 40 else 18)

	-- Belohnung
	local gold, punkte = MeilensteinConfig.belohnung(m, ersteMal)
	local goldWert = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if goldWert then
		goldWert.Value += gold
	end
	if punkte > 0 then
		local daten = Fortschritt.holen(spieler)
		daten.Skilltree.Punkte += punkte
		Fortschritt.aktualisieren(spieler)
	end
	if Statistik then
		pcall(Statistik.zaehlen, spieler, "Meilensteine", 1)
		pcall(Statistik.zaehlen, spieler, "GoldVerdient", gold)
	end

	local art = MeilensteinConfig.Arten[m.Art] or MeilensteinConfig.Arten.Rastplatz
	local naechster = MeilensteinConfig.naechsterNach(nummer)
	bannerEvent:FireClient(spieler, {
		Name = m.Name,
		Text = art.Text,
		Gold = gold,
		Skillpunkte = punkte,
		ErsteMal = ersteMal,
		Naechster = naechster and naechster.Name,
		NaechsterAbschnitt = naechster and naechster.Abschnitt,
	})
	Meilensteine.Erreicht:Fire(spieler, m, ersteMal)
end

-- Gespeichert wird nur der Rekord
function Meilensteine.speichern(spieler)
	return { Rekord = rekord[spieler] or 0 }
end

function Meilensteine.laden(spieler, daten)
	local wert = type(daten) == "table" and daten.Rekord
	if type(wert) == "number" then
		rekord[spieler] = math.max(rekord[spieler] or 0, math.floor(wert))
	end
end

----------------------------------------------------------------------
-- Start
----------------------------------------------------------------------

function Meilensteine.starten()
	neueBauen()
	MauerSlots.LandschaftGebaut.Event:Connect(neueBauen)
	MauerSlots.AbschnittFertig.Event:Connect(function(spieler, nummer)
		neueBauen()
		abschnittFertig(spieler, nummer)
	end)
	-- Spielstand geladen oder Rebirth: alle Meilensteine zeigen, ob sie erreicht sind
	MauerSlots.Geladen.Event:Connect(function(spieler)
		local parzelle = GameConfig.parzelleVon(spieler)
		neueBauenAufSpur(parzelle)
		local fertig = MauerSlots.fertigeAbschnitte(spieler)
		for nummer, eintrag in gebaut[parzelle] or {} do
			zustandSetzen(eintrag, nummer <= fertig, false)
		end
	end)
	MauerSlots.Entfernt.Event:Connect(function(_, parzelle)
		spurAbreissen(parzelle)
	end)
	Players.PlayerRemoving:Connect(function(spieler)
		-- Erst etwas später vergessen: DataStore speichert beim Verlassen noch
		task.delay(10, function()
			if not spieler.Parent then
				rekord[spieler] = nil
			end
		end)
	end)
	print("[Server] Meilensteine bereit")
end

return Meilensteine
