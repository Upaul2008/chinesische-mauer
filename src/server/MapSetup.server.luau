-- MapSetup: Baut beim Spielstart die Grundkarte aus einfachen Teilen (Parts).
-- Alles ist erst mal ein Platzhalter ("Greybox"). Schöne Modelle kommen später.
--
-- Die Karte hat drei Bereiche:
--   1. Steinbruch      -> hier baut der Spieler Stein ab
--   2. Verarbeitung    -> hier wird Stein an der Werkbank zu Ziegeln
--   3. Mauer-Baustelle -> hier setzt der Spieler die Ziegel auf die Mauer
--
-- Wichtig: Dieses Skript läuft nur, wenn du in Studio auf "Spielen" drückst.
-- Nach dem Stoppen ist die Karte wieder weg. Das ist so gewollt.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Zonen = GameConfig.Zonen

-- Feste Zufallszahlen: Die Steine sehen jedes Mal gleich aus.
local zufall = Random.new(42)

----------------------------------------------------------------------
-- Hilfsfunktionen
----------------------------------------------------------------------

-- Erstellt ein festes (verankertes) Teil mit Größe, Position, Farbe und Material.
local function neuesTeil(name, groesse, position, farbe, material, eltern)
	local teil = Instance.new("Part")
	teil.Name = name
	teil.Size = groesse
	teil.Position = position
	teil.Color = farbe
	teil.Material = material
	teil.Anchored = true -- fällt nicht runter
	teil.TopSurface = Enum.SurfaceType.Smooth
	teil.BottomSurface = Enum.SurfaceType.Smooth
	teil.Parent = eltern
	return teil
end

-- Erstellt einen Ordner, damit im Explorer alles ordentlich sortiert ist.
local function neuerOrdner(name, eltern)
	local ordner = Instance.new("Folder")
	ordner.Name = name
	ordner.Parent = eltern
	return ordner
end

-- Erstellt ein schwebendes Namensschild über einem Bereich.
local function neuesSchild(text, position, eltern)
	-- Unsichtbares Teil, an dem das Schild hängt
	local halter = neuesTeil("Schild", Vector3.new(1, 1, 1), position, Color3.new(1, 1, 1), Enum.Material.Plastic, eltern)
	halter.Transparency = 1
	halter.CanCollide = false

	local schild = Instance.new("BillboardGui")
	schild.Size = UDim2.fromScale(16, 4) -- Größe in Studs, wächst mit der Entfernung mit
	schild.MaxDistance = 300
	schild.Parent = halter

	local beschriftung = Instance.new("TextLabel")
	beschriftung.Size = UDim2.fromScale(1, 1)
	beschriftung.BackgroundTransparency = 1
	beschriftung.Text = text
	beschriftung.TextScaled = true
	beschriftung.Font = Enum.Font.GothamBold
	beschriftung.TextColor3 = Color3.new(1, 1, 1)
	beschriftung.TextStrokeTransparency = 0 -- schwarzer Rand, damit man es gut lesen kann
	beschriftung.Parent = schild
end

----------------------------------------------------------------------
-- Vorbereitung: alte Karte und Standard-Teile von Studio entfernen
----------------------------------------------------------------------

-- Falls es schon eine Karte gibt (z. B. doppelt gestartet), weg damit.
local alteKarte = workspace:FindFirstChild("Karte")
if alteKarte then
	alteKarte:Destroy()
end

-- Die leere Studio-Vorlage hat eine eigene Grundplatte und einen eigenen Spawn.
-- Die entfernen wir nur während des Spiels, damit sie nicht im Weg sind.
-- In deinem gespeicherten Ort bleiben sie erhalten.
local grundplatte = workspace:FindFirstChild("Baseplate")
if grundplatte then
	grundplatte:Destroy()
end
for _, teil in workspace:GetChildren() do
	if teil:IsA("SpawnLocation") then
		teil:Destroy()
	end
end

local karte = neuerOrdner("Karte", workspace)

----------------------------------------------------------------------
-- Boden und Wege
----------------------------------------------------------------------

-- Großer Grasboden unter der ganzen Karte. Oberkante liegt bei Y = 0.
neuesTeil(
	"Boden",
	Vector3.new(360, 2, 200),
	Vector3.new(0, -1, 0),
	Color3.fromRGB(106, 140, 72),
	Enum.Material.Grass,
	karte
)

-- Sandweg, der alle drei Bereiche verbindet (von West nach Ost).
neuesTeil(
	"Weg",
	Vector3.new(230, 0.2, 8),
	Vector3.new(5, 0.1, 0),
	Color3.fromRGB(194, 170, 120),
	Enum.Material.Sand,
	karte
)

----------------------------------------------------------------------
-- Spawn: Hier erscheint der Spieler, direkt neben dem Steinbruch
----------------------------------------------------------------------

local spawn = Instance.new("SpawnLocation")
spawn.Name = "Spawn"
spawn.Size = Vector3.new(8, 1, 8)
spawn.Position = GameConfig.SpawnPosition + Vector3.new(0, 0.5, 0)
spawn.Anchored = true
spawn.Neutral = true -- jeder Spieler darf hier spawnen
spawn.Duration = 0 -- kein Schutzschild nach dem Spawnen
spawn.Color = Color3.fromRGB(80, 160, 230)
spawn.Material = Enum.Material.SmoothPlastic
spawn.TopSurface = Enum.SurfaceType.Smooth
spawn.Parent = karte

----------------------------------------------------------------------
-- ZONE 1: Steinbruch
-- Grauer Felsboden mit großen Felsen am Rand und abbaubaren Steinen in der Mitte.
----------------------------------------------------------------------

local steinbruch = Zonen.Steinbruch
local steinbruchOrdner = neuerOrdner("Steinbruch", karte)

-- Felsboden
neuesTeil(
	"Felsboden",
	Vector3.new(steinbruch.Groesse.X, 0.3, steinbruch.Groesse.Z),
	steinbruch.Position + Vector3.new(0, 0.15, 0),
	Color3.fromRGB(110, 108, 104),
	Enum.Material.Slate,
	steinbruchOrdner
)

-- Felswände: große Felsbrocken an der Nord-, Süd- und Westseite.
-- Die Ostseite bleibt offen, damit man vom Weg aus hineinlaufen kann.
local randOrdner = neuerOrdner("Felswand", steinbruchOrdner)
local halbeBreite = steinbruch.Groesse.X / 2
local halbeLaenge = steinbruch.Groesse.Z / 2

local function felsbrocken(x, z)
	local hoehe = zufall:NextNumber(10, 18)
	local brocken = neuesTeil(
		"Felsbrocken",
		Vector3.new(zufall:NextNumber(10, 14), hoehe, zufall:NextNumber(10, 14)),
		steinbruch.Position + Vector3.new(x, hoehe / 2, z),
		Color3.fromRGB(90, 88, 85),
		Enum.Material.Rock,
		randOrdner
	)
	-- leicht drehen, damit es natürlicher aussieht
	brocken.Orientation = Vector3.new(0, zufall:NextNumber(0, 90), 0)
end

for x = -halbeBreite, halbeBreite, 10 do
	felsbrocken(x, -halbeLaenge) -- Nordseite
	felsbrocken(x, halbeLaenge) -- Südseite
end
for z = -halbeLaenge + 10, halbeLaenge - 10, 10 do
	felsbrocken(-halbeBreite, z) -- Westseite
end

-- Abbaubare Steine ("Steinvorkommen"). Später klickt der Spieler darauf, um Stein abzubauen.
local vorkommenOrdner = neuerOrdner("Steinvorkommen", steinbruchOrdner)
for nummer = 1, GameConfig.AnzahlSteinvorkommen do
	-- Steine in zwei Reihen verteilen, mit etwas Zufall
	local spalte = (nummer - 1) % 4 -- 0 bis 3
	local reihe = math.floor((nummer - 1) / 4) -- 0 oder 1
	local x = -18 + spalte * 12 + zufall:NextNumber(-2, 2)
	local z = -12 + reihe * 24 + zufall:NextNumber(-3, 3)

	local stein = neuesTeil(
		"Steinvorkommen" .. nummer,
		Vector3.new(5, 4, 5),
		steinbruch.Position + Vector3.new(x, 2.3, z),
		Color3.fromRGB(150, 150, 150),
		Enum.Material.Rock,
		vorkommenOrdner
	)
	stein.Orientation = Vector3.new(zufall:NextNumber(-10, 10), zufall:NextNumber(0, 90), zufall:NextNumber(-10, 10))

	-- Klick-Erkennung: Der Mauszeiger wird zur Hand, wenn man auf den Stein zeigt.
	-- Was beim Klicken passiert, baut der nächste Schritt (Abbauen).
	local klick = Instance.new("ClickDetector")
	klick.MaxActivationDistance = 16
	klick.Parent = stein

	CollectionService:AddTag(stein, GameConfig.Tags.Steinvorkommen)
end

neuesSchild("Steinbruch", steinbruch.Position + Vector3.new(halbeBreite - 5, 14, 0), steinbruchOrdner)

----------------------------------------------------------------------
-- ZONE 2: Verarbeitungsbereich
-- Holzboden mit einer Werkbank, an der Stein zu Ziegeln wird.
----------------------------------------------------------------------

local verarbeitung = Zonen.Verarbeitung
local verarbeitungOrdner = neuerOrdner("Verarbeitung", karte)

-- Holzboden
neuesTeil(
	"Holzboden",
	Vector3.new(verarbeitung.Groesse.X, 0.3, verarbeitung.Groesse.Z),
	verarbeitung.Position + Vector3.new(0, 0.15, 0),
	Color3.fromRGB(160, 120, 80),
	Enum.Material.WoodPlanks,
	verarbeitungOrdner
)

-- Werkbank: eine Tischplatte auf vier Beinen
local werkbank = Instance.new("Model")
werkbank.Name = "Werkbank"
werkbank.Parent = verarbeitungOrdner

local holzfarbe = Color3.fromRGB(120, 80, 45)
local tischMitte = verarbeitung.Position + Vector3.new(0, 0, -8)

local platte = neuesTeil(
	"Tischplatte",
	Vector3.new(10, 1, 5),
	tischMitte + Vector3.new(0, 4.1, 0),
	holzfarbe,
	Enum.Material.Wood,
	werkbank
)
werkbank.PrimaryPart = platte

for _, ecke in { Vector3.new(-4.3, 0, -2), Vector3.new(4.3, 0, -2), Vector3.new(-4.3, 0, 2), Vector3.new(4.3, 0, 2) } do
	neuesTeil(
		"Tischbein",
		Vector3.new(1, 3.3, 1),
		tischMitte + ecke + Vector3.new(0, 1.95, 0),
		holzfarbe,
		Enum.Material.Wood,
		werkbank
	)
end

CollectionService:AddTag(werkbank, GameConfig.Tags.Werkbank)

neuesSchild("Verarbeitung", verarbeitung.Position + Vector3.new(0, 14, -8), verarbeitungOrdner)

----------------------------------------------------------------------
-- ZONE 3: Mauer-Baustelle
-- Eine lange erhöhte Steinplattform mit Treppe.
-- Oben sind leere Ziegel-Plätze gelb umrandet: Dort kommen die Ziegel hin.
----------------------------------------------------------------------

local mauer = Zonen.Mauer
local mauerOrdner = neuerOrdner("Mauer", karte)

local plattformHoehe = GameConfig.MauerPlattformHoehe
local plattformBreite = GameConfig.MauerPlattformBreite
local plattformLaenge = GameConfig.MauerPlattformLaenge

-- Die Plattform (Fundament der Mauer)
neuesTeil(
	"Plattform",
	Vector3.new(plattformBreite, plattformHoehe, plattformLaenge),
	mauer.Position + Vector3.new(0, plattformHoehe / 2, 0),
	Color3.fromRGB(170, 160, 140),
	Enum.Material.Cobblestone,
	mauerOrdner
)

-- Treppe an der Westseite: Stufen von je 1 Stud Höhe, damit man hochlaufen kann.
local treppe = neuerOrdner("Treppe", mauerOrdner)
local stufenTiefe = 2
for stufe = 1, plattformHoehe do
	-- Stufe 1 ist ganz unten und am weitesten weg, die letzte Stufe direkt an der Plattform.
	local abstand = plattformBreite / 2 + (plattformHoehe - stufe + 0.5) * stufenTiefe
	neuesTeil(
		"Stufe" .. stufe,
		Vector3.new(stufenTiefe, stufe, 10),
		mauer.Position + Vector3.new(-abstand, stufe / 2, 0),
		Color3.fromRGB(150, 140, 120),
		Enum.Material.Cobblestone,
		treppe
	)
end

-- Leere Ziegel-Plätze ("Slots") in einer Reihe oben auf der Plattform.
-- Jeder Platz ist fast unsichtbar und hat einen leuchtend gelben Rahmen.
local slotOrdner = neuerOrdner("Slots", mauerOrdner)
local ziegel = GameConfig.ZiegelGroesse
local anzahl = GameConfig.AnzahlMauerSlots
local reiheLaenge = anzahl * ziegel.Z
local startZ = -reiheLaenge / 2 + ziegel.Z / 2

for nummer = 1, anzahl do
	local slot = neuesTeil(
		"Slot" .. nummer,
		ziegel,
		mauer.Position + Vector3.new(0, plattformHoehe + ziegel.Y / 2, startZ + (nummer - 1) * ziegel.Z),
		Color3.fromRGB(255, 220, 60),
		Enum.Material.Neon,
		slotOrdner
	)
	slot.Transparency = 0.85
	slot.CanCollide = false -- man kann durchlaufen, solange noch kein Ziegel drin ist
	slot:SetAttribute("SlotNummer", nummer)
	slot:SetAttribute("Belegt", false)

	-- Leuchtender Rahmen um den leeren Platz
	local rahmen = Instance.new("SelectionBox")
	rahmen.Adornee = slot
	rahmen.Color3 = Color3.fromRGB(255, 220, 60)
	rahmen.LineThickness = 0.08
	rahmen.Parent = slot

	CollectionService:AddTag(slot, GameConfig.Tags.MauerSlot)
end

neuesSchild("Mauer-Baustelle", mauer.Position + Vector3.new(0, plattformHoehe + 12, 0), mauerOrdner)

print("[MapSetup] Karte gebaut: Steinbruch, Verarbeitung, Mauer-Baustelle")
