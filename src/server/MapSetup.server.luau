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

-- Grautöne und Gesteinsarten, aus denen zufällig gewählt wird
local steinFarben = {
	Color3.fromRGB(150, 150, 150), -- hellgrau
	Color3.fromRGB(120, 118, 112), -- mittelgrau
	Color3.fromRGB(95, 92, 88), -- dunkelgrau
	Color3.fromRGB(140, 128, 110), -- graubraun
	Color3.fromRGB(165, 158, 145), -- sandgrau
	Color3.fromRGB(110, 115, 125), -- blaugrau
}
local steinMaterialien = {
	Enum.Material.Rock,
	Enum.Material.Slate,
	Enum.Material.Basalt,
	Enum.Material.Limestone,
	Enum.Material.Granite,
}

-- Wählt einen zufälligen Eintrag aus einer Liste
local function zufallsAuswahl(liste)
	return liste[zufall:NextInteger(1, #liste)]
end

-- Baut einen unregelmäßigen Stein aus 1 bis 3 schräg gedrehten Klötzen.
-- So sieht jeder Stein anders aus (Größe, Form, Farbe, Material).
local function zufallsStein(name, mitte, mindestGroesse, maxGroesse, eltern)
	local stein = Instance.new("Model")
	stein.Name = name
	stein.Parent = eltern

	local farbe = zufallsAuswahl(steinFarben)
	local material = zufallsAuswahl(steinMaterialien)

	for teilNummer = 1, zufall:NextInteger(1, 3) do
		local groesse = Vector3.new(
			zufall:NextNumber(mindestGroesse, maxGroesse),
			zufall:NextNumber(mindestGroesse, maxGroesse),
			zufall:NextNumber(mindestGroesse, maxGroesse)
		)
		-- Die weiteren Klötze sitzen etwas versetzt neben dem ersten
		local versatz = Vector3.zero
		if teilNummer > 1 then
			versatz = Vector3.new(zufall:NextNumber(-1, 1), 0, zufall:NextNumber(-1, 1)) * (maxGroesse / 2)
		end
		local klotz = neuesTeil(
			"Teil" .. teilNummer,
			groesse,
			mitte + versatz + Vector3.new(0, groesse.Y * 0.4, 0), -- etwas im Boden versenkt
			farbe,
			material,
			stein
		)
		klotz.Orientation = Vector3.new(zufall:NextNumber(-25, 25), zufall:NextNumber(0, 180), zufall:NextNumber(-25, 25))
		if teilNummer == 1 then
			stein.PrimaryPart = klotz
		end
	end

	return stein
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
-- Boden, Fluss, Brücke und Straße
----------------------------------------------------------------------

local flussX = GameConfig.FlussX
local flussBreite = GameConfig.FlussBreite
local strassenBreite = GameConfig.StrassenBreite
local westRand = Zonen.Steinbruch.Position.X - 100 -- westliches Ende der Karte
local ostRand = Zonen.Mauer.Position.X + 100 -- östliches Ende der Karte
local kartenTiefe = 400 -- Ausdehnung von Nord nach Süd (Z)
local grasFarbe = Color3.fromRGB(106, 140, 72)

-- Erstellt ein Stück Wiese zwischen zwei X-Werten. Oberkante liegt bei Y = 0.
-- Der Boden ist 10 Studs dick, damit das Flussufer eine richtige Wand hat.
local function wiese(name, vonX, bisX)
	neuesTeil(
		name,
		Vector3.new(bisX - vonX, 10, kartenTiefe),
		Vector3.new((vonX + bisX) / 2, -5, 0),
		grasFarbe,
		Enum.Material.Grass,
		karte
	)
end

-- Zwei Wiesen: eine westlich und eine östlich vom Fluss
wiese("BodenWest", westRand, flussX - flussBreite / 2)
wiese("BodenOst", flussX + flussBreite / 2, ostRand)

-- Der Fluss: ein Flussbett aus Sand und echtes Roblox-Wasser darüber
local flussOrdner = neuerOrdner("Fluss", karte)
neuesTeil(
	"Flussbett",
	Vector3.new(flussBreite, 2, kartenTiefe),
	Vector3.new(flussX, -9, 0),
	Color3.fromRGB(150, 135, 100),
	Enum.Material.Sand,
	flussOrdner
)
workspace.Terrain:FillBlock(
	CFrame.new(flussX, -4.5, 0),
	Vector3.new(flussBreite, 7, kartenTiefe),
	Enum.Material.Water
)

-- Die Brücke: eine Holzfahrbahn mit Geländer und Stützpfeilern
local brueckeOrdner = neuerOrdner("Bruecke", karte)
local brueckenLaenge = flussBreite + 20 -- liegt auf beiden Seiten 10 Studs auf
local brueckenBreite = strassenBreite + 2
local holz = Color3.fromRGB(125, 85, 50)

neuesTeil(
	"Fahrbahn",
	Vector3.new(brueckenLaenge, 1, brueckenBreite),
	Vector3.new(flussX, -0.2, 0), -- Oberkante bei 0.3, fast genau auf Straßenhöhe
	holz,
	Enum.Material.WoodPlanks,
	brueckeOrdner
)
for _, seite in { -1, 1 } do
	-- Geländer links und rechts
	neuesTeil(
		"Gelaender",
		Vector3.new(brueckenLaenge, 3, 1),
		Vector3.new(flussX, 1.8, seite * (brueckenBreite / 2 - 0.5)),
		holz,
		Enum.Material.Wood,
		brueckeOrdner
	)
	-- Pfeiler im Fluss
	for _, pfeilerX in { flussX - 8, flussX + 8 } do
		neuesTeil(
			"Pfeiler",
			Vector3.new(2, 8, 2),
			Vector3.new(pfeilerX, -4.5, seite * (brueckenBreite / 2 - 2)),
			Color3.fromRGB(100, 70, 40),
			Enum.Material.Wood,
			brueckeOrdner
		)
	end
end

-- Die Hauptstraße aus Asphalt, mit weißem Mittelstreifen.
-- Breit genug, damit später Autos darauf fahren können.
local strasseOrdner = neuerOrdner("Strasse", karte)

local function strasse(vonX, bisX)
	neuesTeil(
		"Asphalt",
		Vector3.new(bisX - vonX, 0.2, strassenBreite),
		Vector3.new((vonX + bisX) / 2, 0.1, 0),
		Color3.fromRGB(55, 55, 60),
		Enum.Material.Asphalt,
		strasseOrdner
	)
	-- Gestrichelter Mittelstreifen: alle 12 Studs ein 6 Studs langer Strich
	for x = vonX + 6, bisX - 6, 12 do
		local strich = neuesTeil(
			"Mittelstreifen",
			Vector3.new(6, 0.05, 0.6),
			Vector3.new(x, 0.22, 0),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic,
			strasseOrdner
		)
		strich.CanCollide = false
	end
end

local strassenStart = Zonen.Steinbruch.Position.X + Zonen.Steinbruch.Groesse.X / 2
local strassenEnde = Zonen.Mauer.Position.X - 20
strasse(strassenStart, flussX - brueckenLaenge / 2) -- vom Steinbruch bis zur Brücke
strasse(flussX + brueckenLaenge / 2, strassenEnde) -- von der Brücke durch die Stadt zur Mauer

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
	zufallsStein("Felsbrocken", steinbruch.Position + Vector3.new(x, 0, z), 8, 16, randOrdner)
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

	-- Jeder Stein bekommt eine zufällige Form, Größe, Farbe und Gesteinsart
	local stein = zufallsStein(
		"Steinvorkommen" .. nummer,
		steinbruch.Position + Vector3.new(x, 0.3, z),
		2.5,
		5.5,
		vorkommenOrdner
	)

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

-- Gepflasterter Stadtplatz rund um die Werkbank
neuesTeil(
	"Stadtplatz",
	Vector3.new(verarbeitung.Groesse.X + 20, 0.25, verarbeitung.Groesse.Z + 20),
	verarbeitung.Position + Vector3.new(0, 0.125, 0),
	Color3.fromRGB(175, 165, 150),
	Enum.Material.Cobblestone,
	verarbeitungOrdner
)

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
-- Die Stadt: Häuser und Läden links und rechts der Hauptstraße.
-- In den Läden kann man später Fahrzeuge, Werkzeuge, Upgrades und Fähigkeiten kaufen.
----------------------------------------------------------------------

local stadt = Zonen.Stadt
local stadtOrdner = neuerOrdner("Stadt", karte)
local gehwegAbstand = strassenBreite / 2 + 6 -- Häuser stehen 6 Studs neben der Straße

-- Baut ein einfaches Haus: Wände als Block, ein Dach, eine Tür zur Straße.
-- seite = -1: Haus steht nördlich der Straße, seite = 1: südlich.
-- Wenn ladenText gesetzt ist, kommt ein Schild über die Tür.
local function haus(name, x, seite, breite, tiefe, hoehe, wandFarbe, dachFarbe, ladenText)
	local modell = Instance.new("Model")
	modell.Name = name
	modell.Parent = stadtOrdner

	local mitteZ = seite * (gehwegAbstand + tiefe / 2)
	local vorderZ = seite * gehwegAbstand -- Hauswand, die zur Straße zeigt

	local waende = neuesTeil(
		"Waende",
		Vector3.new(breite, hoehe, tiefe),
		Vector3.new(x, hoehe / 2, mitteZ),
		wandFarbe,
		Enum.Material.Brick,
		modell
	)
	modell.PrimaryPart = waende

	-- Flaches Dach, etwas größer als das Haus
	neuesTeil(
		"Dach",
		Vector3.new(breite + 2, 1, tiefe + 2),
		Vector3.new(x, hoehe + 0.5, mitteZ),
		dachFarbe,
		Enum.Material.Slate,
		modell
	)

	-- Tür (dunkles Rechteck an der Vorderseite)
	neuesTeil(
		"Tuer",
		Vector3.new(5, 7, 0.4),
		Vector3.new(x, 3.5, vorderZ),
		Color3.fromRGB(60, 40, 25),
		Enum.Material.Wood,
		modell
	)

	if ladenText then
		-- Schild über der Tür, mit Text auf der Seite zur Straße
		local schildTafel = neuesTeil(
			"Ladenschild",
			Vector3.new(math.min(breite - 2, 18), 3, 0.5),
			Vector3.new(x, 9.5, vorderZ - seite * 0.3),
			Color3.fromRGB(240, 230, 200),
			Enum.Material.SmoothPlastic,
			modell
		)
		local oberflaeche = Instance.new("SurfaceGui")
		-- Front = Seite Richtung -Z, Back = Seite Richtung +Z
		oberflaeche.Face = if seite == -1 then Enum.NormalId.Back else Enum.NormalId.Front
		oberflaeche.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		oberflaeche.PixelsPerStud = 40
		oberflaeche.Parent = schildTafel

		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Text = ladenText
		text.TextScaled = true
		text.Font = Enum.Font.GothamBold
		text.TextColor3 = Color3.fromRGB(40, 30, 20)
		text.Parent = oberflaeche
	end

	return modell, vorderZ
end

-- Die Läden aus der GameConfig
for _, laden in GameConfig.Laeden do
	local tiefe = 24
	local modell, vorderZ = haus(laden.Id, laden.X, laden.Seite, laden.Breite, tiefe, 12, laden.Farbe, Color3.fromRGB(60, 60, 70), laden.Name)

	-- Unsichtbarer Eingangsbereich vor der Tür: Hier wird später der Laden geöffnet.
	local eingang = neuesTeil(
		"Eingang",
		Vector3.new(6, 6, 4),
		Vector3.new(laden.X, 3, vorderZ - laden.Seite * 2.5),
		Color3.new(1, 1, 1),
		Enum.Material.SmoothPlastic,
		modell
	)
	eingang.Transparency = 1
	eingang.CanCollide = false
	eingang:SetAttribute("LadenId", laden.Id)
	CollectionService:AddTag(eingang, GameConfig.Tags.Laden)
end

-- Normale Wohnhäuser zwischen den Läden, damit es nach Stadt aussieht
local hausFarben = {
	Color3.fromRGB(230, 220, 190),
	Color3.fromRGB(200, 170, 140),
	Color3.fromRGB(220, 200, 160),
	Color3.fromRGB(180, 190, 200),
	Color3.fromRGB(210, 180, 170),
}
local wohnhaeuser = {
	{ x = 105, seite = -1 },
	{ x = -125, seite = 1 },
	{ x = -35, seite = 1 },
	{ x = 10, seite = 1 },
	{ x = 55, seite = 1 },
	{ x = 105, seite = 1 },
}
for nummer, eintrag in wohnhaeuser do
	haus(
		"Wohnhaus" .. nummer,
		eintrag.x,
		eintrag.seite,
		zufall:NextInteger(18, 26),
		zufall:NextInteger(16, 24),
		zufall:NextInteger(9, 16),
		zufallsAuswahl(hausFarben),
		Color3.fromRGB(140, 60, 50),
		nil
	)
end

-- Straßenlaternen an beiden Seiten der Straße
local laternenOrdner = neuerOrdner("Laternen", stadtOrdner)
local stadtWest = stadt.Position.X - stadt.Groesse.X / 2
local stadtOst = stadt.Position.X + stadt.Groesse.X / 2
for x = stadtWest, stadtOst, 40 do
	for _, seite in { -1, 1 } do
		local z = seite * (strassenBreite / 2 + 1.5)
		neuesTeil("Mast", Vector3.new(0.6, 10, 0.6), Vector3.new(x, 5, z), Color3.fromRGB(40, 40, 40), Enum.Material.Metal, laternenOrdner)
		local lampe = neuesTeil("Lampe", Vector3.new(1.5, 1.5, 1.5), Vector3.new(x, 10.5, z), Color3.fromRGB(255, 235, 170), Enum.Material.Neon, laternenOrdner)
		local licht = Instance.new("PointLight")
		licht.Range = 20
		licht.Brightness = 1
		licht.Parent = lampe
	end
end

-- Ortsschilder an beiden Stadteingängen
neuesSchild(stadt.Name, Vector3.new(stadtWest - 10, 14, -strassenBreite), stadtOrdner)
neuesSchild(stadt.Name, Vector3.new(stadtOst + 10, 14, -strassenBreite), stadtOrdner)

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

-- Leere Ziegel-Plätze ("Slots") als 3D-Raster oben auf der Plattform.
-- Lage 1 liegt direkt auf der Plattform, darüber kommen die nächsten Lagen.
-- Jede zweite Lage ist um einen halben Ziegel versetzt (wie bei einer echten Mauer)
-- und hat deshalb einen Ziegel weniger.
-- Jeder Platz ist fast unsichtbar und hat einen leuchtend gelben Rahmen.
local slotOrdner = neuerOrdner("Slots", mauerOrdner)
local ziegel = GameConfig.ZiegelGroesse
local breite = GameConfig.MauerBreiteInZiegeln
local hoehe = GameConfig.MauerHoeheInZiegeln
local laenge = GameConfig.MauerLaengeInZiegeln
local slotFarbe = Color3.fromRGB(255, 220, 60)

local slotNummer = 0
for lage = 1, hoehe do
	local lageOrdner = neuerOrdner("Lage" .. lage, slotOrdner)
	local versetzt = (lage % 2 == 0) -- gerade Lagen sind versetzt
	local anzahlInReihe = laenge
	local startZ = -laenge * ziegel.Z / 2 + ziegel.Z / 2
	if versetzt then
		anzahlInReihe = laenge - 1
		startZ += ziegel.Z / 2
	end

	for reihe = 1, breite do
		for spalte = 1, anzahlInReihe do
			slotNummer += 1
			local position = mauer.Position
				+ Vector3.new(
					(reihe - (breite + 1) / 2) * ziegel.X, -- quer zur Mauer, mittig
					plattformHoehe + (lage - 0.5) * ziegel.Y, -- Höhe der Lage
					startZ + (spalte - 1) * ziegel.Z -- entlang der Mauer
				)

			local slot = neuesTeil("Slot" .. slotNummer, ziegel, position, slotFarbe, Enum.Material.Neon, lageOrdner)
			slot.Transparency = 0.9
			slot.CanCollide = false -- man kann durchlaufen, solange noch kein Ziegel drin ist
			slot.CastShadow = false
			slot:SetAttribute("SlotNummer", slotNummer)
			slot:SetAttribute("Lage", lage)
			slot:SetAttribute("Reihe", reihe)
			slot:SetAttribute("Spalte", spalte)
			slot:SetAttribute("Belegt", false)

			-- Leuchtender Rahmen um den leeren Platz.
			-- Die unterste Lage leuchtet am stärksten, höhere Lagen sind blasser.
			local rahmen = Instance.new("SelectionBox")
			rahmen.Adornee = slot
			rahmen.Color3 = slotFarbe
			rahmen.LineThickness = 0.04
			rahmen.Transparency = if lage == 1 then 0 else 0.7
			rahmen.Parent = slot

			CollectionService:AddTag(slot, GameConfig.Tags.MauerSlot)
		end
	end
end

neuesSchild("Mauer-Baustelle", mauer.Position + Vector3.new(0, plattformHoehe + hoehe * ziegel.Y + 8, 0), mauerOrdner)

----------------------------------------------------------------------
-- Natur: Bäume, Büsche und Blumen zufällig auf der Wiese verteilt.
-- Auf Straße, Fluss, Steinbruch, Stadt und Mauer wird nichts gepflanzt.
----------------------------------------------------------------------

local naturOrdner = neuerOrdner("Natur", karte)

-- Bereiche, in denen keine Pflanzen stehen dürfen: { vonX, bisX, vonZ, bisZ }
local sperrBereiche = {
	{ strassenStart - 10, strassenEnde + 10, -strassenBreite, strassenBreite }, -- Straße mit Rand
	{ flussX - flussBreite / 2 - 4, flussX + flussBreite / 2 + 4, -kartenTiefe, kartenTiefe }, -- Fluss
	{ steinbruch.Position.X - halbeBreite - 10, steinbruch.Position.X + halbeBreite + 10, -halbeLaenge - 10, halbeLaenge + 10 }, -- Steinbruch
	{ stadtWest - 10, stadtOst + 10, -stadt.Groesse.Z / 2, stadt.Groesse.Z / 2 }, -- Stadt
	{ mauer.Position.X - 40, mauer.Position.X + 20, -plattformLaenge / 2 - 10, plattformLaenge / 2 + 10 }, -- Mauer
}

local function istFrei(x, z)
	for _, bereich in sperrBereiche do
		if x > bereich[1] and x < bereich[2] and z > bereich[3] and z < bereich[4] then
			return false
		end
	end
	return true
end

-- Sucht einen zufälligen freien Platz auf der Wiese
local function freierPlatz()
	for _ = 1, 50 do
		local x = zufall:NextNumber(westRand + 5, ostRand - 5)
		local z = zufall:NextNumber(-kartenTiefe / 2 + 5, kartenTiefe / 2 - 5)
		if istFrei(x, z) then
			return Vector3.new(x, 0, z)
		end
	end
	return nil -- kein Platz gefunden (passiert praktisch nie)
end

local blattFarben = {
	Color3.fromRGB(60, 120, 50),
	Color3.fromRGB(80, 140, 60),
	Color3.fromRGB(45, 100, 45),
	Color3.fromRGB(110, 150, 60),
}
local stammFarbe = Color3.fromRGB(100, 70, 45)

-- Laubbaum: runder Stamm mit 1 bis 3 Blätterkugeln
local function laubbaum(ort, eltern)
	local baum = Instance.new("Model")
	baum.Name = "Laubbaum"
	baum.Parent = eltern
	local stammHoehe = zufall:NextNumber(6, 12)
	local stamm = neuesTeil("Stamm", Vector3.new(stammHoehe, 1.5, 1.5), ort + Vector3.new(0, stammHoehe / 2, 0), stammFarbe, Enum.Material.Wood, baum)
	stamm.Shape = Enum.PartType.Cylinder
	stamm.Orientation = Vector3.new(0, 0, 90) -- Zylinder stehen in Roblox sonst quer
	local farbe = zufallsAuswahl(blattFarben)
	for _ = 1, zufall:NextInteger(1, 3) do
		local groesse = zufall:NextNumber(6, 10)
		local versatz = Vector3.new(zufall:NextNumber(-2, 2), zufall:NextNumber(-1, 2), zufall:NextNumber(-2, 2))
		local krone = neuesTeil("Krone", Vector3.new(groesse, groesse, groesse), ort + Vector3.new(0, stammHoehe + 1, 0) + versatz, farbe, Enum.Material.Grass, baum)
		krone.Shape = Enum.PartType.Ball
	end
end

-- Nadelbaum: Stamm mit drei immer kleineren Blöcken übereinander (wie eine Tanne)
local function nadelbaum(ort, eltern)
	local baum = Instance.new("Model")
	baum.Name = "Nadelbaum"
	baum.Parent = eltern
	neuesTeil("Stamm", Vector3.new(1.2, 4, 1.2), ort + Vector3.new(0, 2, 0), stammFarbe, Enum.Material.Wood, baum)
	local farbe = Color3.fromRGB(35, 80, 45)
	local drehung = zufall:NextNumber(0, 90)
	for stufe = 1, 3 do
		local breite = 8 - stufe * 2
		local ebene = neuesTeil("Nadeln", Vector3.new(breite, 3.5, breite), ort + Vector3.new(0, 3 + stufe * 3, 0), farbe, Enum.Material.Grass, baum)
		ebene.Orientation = Vector3.new(0, drehung + stufe * 20, 0)
	end
end

-- Busch: zwei flache Kugeln
local function busch(ort, eltern)
	local modell = Instance.new("Model")
	modell.Name = "Busch"
	modell.Parent = eltern
	local farbe = zufallsAuswahl(blattFarben)
	for _ = 1, 2 do
		local groesse = zufall:NextNumber(2.5, 4.5)
		local kugel = neuesTeil("Blaetter", Vector3.new(groesse, groesse * 0.7, groesse), ort + Vector3.new(zufall:NextNumber(-1, 1), groesse * 0.3, zufall:NextNumber(-1, 1)), farbe, Enum.Material.Grass, modell)
		kugel.Shape = Enum.PartType.Ball
	end
end

-- Blume: dünner Stiel mit einer bunten Blüte. Man kann durch Blumen durchlaufen.
local bluetenFarben = {
	Color3.fromRGB(230, 60, 60), -- rot
	Color3.fromRGB(250, 210, 50), -- gelb
	Color3.fromRGB(240, 240, 240), -- weiß
	Color3.fromRGB(170, 90, 220), -- lila
	Color3.fromRGB(80, 140, 240), -- blau
	Color3.fromRGB(250, 140, 190), -- rosa
}
local function blume(ort, eltern)
	local stiel = neuesTeil("Stiel", Vector3.new(0.2, 1.5, 0.2), ort + Vector3.new(0, 0.75, 0), Color3.fromRGB(70, 130, 50), Enum.Material.Grass, eltern)
	stiel.CanCollide = false
	local bluete = neuesTeil("Bluete", Vector3.new(0.8, 0.4, 0.8), ort + Vector3.new(0, 1.6, 0), zufallsAuswahl(bluetenFarben), Enum.Material.SmoothPlastic, eltern)
	bluete.CanCollide = false
end

local baumOrdner = neuerOrdner("Baeume", naturOrdner)
for _ = 1, GameConfig.AnzahlBaeume do
	local ort = freierPlatz()
	if ort then
		-- etwa jeder dritte Baum ist ein Nadelbaum
		if zufall:NextNumber() < 0.35 then
			nadelbaum(ort, baumOrdner)
		else
			laubbaum(ort, baumOrdner)
		end
	end
end

local buschOrdner = neuerOrdner("Buesche", naturOrdner)
for _ = 1, GameConfig.AnzahlBuesche do
	local ort = freierPlatz()
	if ort then
		busch(ort, buschOrdner)
	end
end

-- Blumen wachsen in kleinen Grüppchen von 3 bis 6 Stück
local blumenOrdner = neuerOrdner("Blumen", naturOrdner)
local gepflanzt = 0
while gepflanzt < GameConfig.AnzahlBlumen do
	local ort = freierPlatz()
	if not ort then
		break
	end
	for _ = 1, zufall:NextInteger(3, 6) do
		blume(ort + Vector3.new(zufall:NextNumber(-3, 3), 0, zufall:NextNumber(-3, 3)), blumenOrdner)
		gepflanzt += 1
	end
end

print("[MapSetup] Karte gebaut: Steinbruch, Fluss mit Brücke, Stadt mit Werkbank, Mauer-Baustelle, Natur")
