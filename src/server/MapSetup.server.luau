-- MapSetup: Baut beim Spielstart die Grundkarte aus einfachen Teilen (Parts).
-- Alles ist erst mal ein Platzhalter ("Greybox"). Schöne Modelle kommen später.
--
-- Die Karte hat drei Bereiche:
--   1. Steinbruch      -> hier baut der Spieler Stein ab
--   2. Verarbeitung    -> hier wird Stein an der Werkbank zu Ziegeln
--   3. Mauer-Baustelle -> hier setzt der Spieler die Ziegel auf die (endlose) Mauer
--
-- Wichtig: Dieses Skript läuft nur, wenn du in Studio auf "Spielen" drückst.
-- Nach dem Stoppen ist die Karte wieder weg. Das ist so gewollt.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Zonen = GameConfig.Zonen

local BauHelfer = require(script.Parent.BauHelfer)
local Stadt = require(script.Parent.Stadt)
local Grube = require(script.Parent.Grube)
local Werkstatt = require(script.Parent.Werkstatt)
local Ausschmueckung = require(script.Parent.Ausschmueckung)
local Landstrassen = require(script.Parent.Landstrassen)

-- Werkzeuge zum Bauen (siehe BauHelfer.luau)
local zufall = BauHelfer.zufall
local neuesTeil = BauHelfer.neuesTeil
local neuerOrdner = BauHelfer.neuerOrdner
local neuesSchild = BauHelfer.neuesSchild
local zufallsAuswahl = BauHelfer.zufallsAuswahl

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

-- Jede Parzelle hat von jedem Steinbruch eine eigene Grube (siehe Grube.luau, GameConfig.Parzellen)
local Parzellen = GameConfig.Parzellen
local gruben = {}
for parzelle = 1, Parzellen.Anzahl do
	for _, bruch in GameConfig.Steinbrueche do
		table.insert(gruben, Grube.neu(bruch, parzelle))
	end
end

----------------------------------------------------------------------
-- Boden, Fluss, Brücke und Straße
----------------------------------------------------------------------

local flussX = GameConfig.FlussX
local flussBreite = GameConfig.FlussBreite
local strassenBreite = GameConfig.StrassenBreite
local westRand = Zonen.Steinbruch.Position.X - 100 -- westliches Ende der Karte
local ostRand = Zonen.Mauer.Position.X + 100 -- östliches Ende der Karte
local kartenTiefe = GameConfig.KartenTiefe -- Ausdehnung von Nord nach Süd (Z), Platz für alle Parzellen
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

-- Zwei Wiesen: eine westlich und eine östlich vom Fluss.
-- In der westlichen sind Löcher für die Gruben der Steinbrüche.
local bodenWestBisX = flussX - flussBreite / 2
local grubenLoecher = {}
for _, grube in gruben do
	table.insert(grubenLoecher, { Mitte = grube.Mitte, Groesse = grube:lochMitWand() })
end
BauHelfer.platteMitLoechern(
	"BodenWest",
	Vector3.new((westRand + bodenWestBisX) / 2, -5, 0),
	Vector3.new(bodenWestBisX - westRand, 10, kartenTiefe),
	grubenLoecher,
	grasFarbe,
	Enum.Material.Grass,
	karte
)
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

BauHelfer.alsStrasse(neuesTeil(
	"Fahrbahn",
	Vector3.new(brueckenLaenge, 1, brueckenBreite),
	Vector3.new(flussX, -0.2, 0), -- Oberkante bei 0.3, fast genau auf Straßenhöhe
	holz,
	Enum.Material.WoodPlanks,
	brueckeOrdner
))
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

-- Die Hauptstraße: gepflasterte Steinstraße (siehe BauHelfer.strasse).
-- Breit genug, damit später Autos darauf fahren können.
local strasseOrdner = neuerOrdner("Strasse", karte)

local function strasse(vonX, bisX)
	BauHelfer.strasse(Vector3.new((vonX + bisX) / 2, 0, 0), bisX - vonX, strassenBreite, true, strasseOrdner)
end

local strassenStart = Parzellen.SammelStrasseWestX - strassenBreite / 2
local strassenEnde = Parzellen.SammelStrasseOstX - strassenBreite / 2
strasse(strassenStart, flussX - brueckenLaenge / 2) -- von den Steinbrüchen bis zur Brücke
strasse(flussX + brueckenLaenge / 2, strassenEnde) -- von der Brücke durch die Stadt zur Mauer

-- Zwei Sammelstraßen von Nord nach Süd: Im Westen verbindet eine alle Steinbruch-Reihen mit der
-- Hauptstraße, im Osten eine alle Mauerspuren.
local ersteZ = GameConfig.parzelleZ(1)
local letzteZ = GameConfig.parzelleZ(Parzellen.Anzahl)
do
	local vonZ = ersteZ + Parzellen.ReiheStrasseVersatz - strassenBreite / 2
	local bisZ = letzteZ + Parzellen.ReiheStrasseVersatz + strassenBreite / 2
	BauHelfer.strasse(Vector3.new(Parzellen.SammelStrasseWestX, 0, (vonZ + bisZ) / 2), bisZ - vonZ, strassenBreite, false, strasseOrdner)
	vonZ, bisZ = ersteZ - strassenBreite / 2, letzteZ + strassenBreite / 2
	BauHelfer.strasse(Vector3.new(Parzellen.SammelStrasseOstX, 0, (vonZ + bisZ) / 2), bisZ - vonZ, strassenBreite, false, strasseOrdner)
end

-- Jede Parzelle hat eine eigene Brücke über den Fluss und eine Landstraße zur Stadt
-- (außer der Parzelle direkt an der Hauptstraße, siehe Landstrassen.luau)
Landstrassen.bauen(karte)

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
-- ZONE 1: Steinbrüche
-- Felsboden mit großen Felsen am Rand und einer Grube zum Abbauen in der Mitte.
-- Der alte Steinbruch liegt am Ende der Hauptstraße. Die neuen liegen nördlich und südlich
-- der Hauptstraße, jeweils mit einer eigenen Zufahrt. Gesperrte haben einen Zaun um die Grube,
-- an dem man sie freischaltet (siehe Steinbrueche.server.luau).
----------------------------------------------------------------------

local steinbruch = Zonen.Steinbruch
local halbeBreite = steinbruch.Groesse.X / 2
local halbeLaenge = steinbruch.Groesse.Z / 2
local zufahrten = {} -- { x, vonZ, bisZ } für die Natur-Sperrbereiche

-- Zaun um eine gesperrte Grube. Die Seite zur Straße hat das Schild zum Freischalten.
-- Ist der Steinbruch freigeschaltet, macht der Client den Zaun für dich durchsichtig und durchlässig.
local function zaunBauen(grube, strassenSeite, ordner)
	local bruch = grube.Bruch
	local zaun = neuerOrdner("Zaun", ordner)
	local loch = grube:lochMitWand()
	local abstand = 2.5
	local breite, laenge = loch.X + abstand * 2, loch.Z + abstand * 2
	local hoehe = 8
	local holz = Color3.fromRGB(115, 80, 50)
	local seiten = {
		{ Vector3.new(0, 0, -laenge / 2), Vector3.new(breite, hoehe, 0.6), -1 },
		{ Vector3.new(0, 0, laenge / 2), Vector3.new(breite, hoehe, 0.6), 1 },
		{ Vector3.new(-breite / 2, 0, 0), Vector3.new(0.6, hoehe, laenge), 0 },
		{ Vector3.new(breite / 2, 0, 0), Vector3.new(0.6, hoehe, laenge), 0 },
	}
	for _, seite in seiten do
		local teil = neuesTeil("Zaun", seite[2], grube.Mitte + seite[1] + Vector3.new(0, hoehe / 2, 0), holz, Enum.Material.WoodPlanks, zaun)
		teil.Transparency = 0.15
		teil:SetAttribute("SteinbruchId", bruch.Id)
		teil:SetAttribute("Parzelle", grube.Parzelle)
		CollectionService:AddTag(teil, "SteinbruchZaun")

		if seite[3] == strassenSeite then
			-- Schild und Knopf zum Freischalten auf der Straßenseite
			local tafel = Instance.new("SurfaceGui")
			tafel.Name = "Tafel"
			tafel.Face = if strassenSeite > 0 then Enum.NormalId.Back else Enum.NormalId.Front
			tafel.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			tafel.PixelsPerStud = 30
			tafel.Parent = teil
			local text = Instance.new("TextLabel")
			text.Size = UDim2.fromScale(1, 1)
			text.BackgroundTransparency = 1
			text.TextScaled = true
			text.Font = Enum.Font.GothamBold
			text.TextColor3 = Color3.fromRGB(255, 235, 190)
			text.TextStrokeTransparency = 0.3
			text.RichText = true
			local bedingung = if (bruch.BrauchtRebirths or 0) > 0 then " · ab " .. bruch.BrauchtRebirths .. " Rebirth" else ""
			text.Text = "GESPERRT: " .. bruch.Name .. "\n" .. bruch.Preis .. " Gold" .. bedingung
			text.Parent = tafel

			local knopf = Instance.new("ProximityPrompt")
			knopf.Name = "Freischalten"
			knopf.ActionText = "Freischalten (" .. bruch.Preis .. " Gold)"
			knopf.ObjectText = bruch.Name
			knopf.HoldDuration = 0.6
			knopf.MaxActivationDistance = 12
			knopf.RequiresLineOfSight = false
			knopf.KeyboardKeyCode = Enum.KeyCode.E
			knopf.Parent = teil
		end
	end
end

-- Schild am Anfang jeder Parzelle: Wem gehört sie? (Parzellen.server.luau schreibt den Namen hinein)
local function parzellenSchild(parzelle, position, ordner)
	local farbe = Parzellen.Farben[parzelle] or Color3.new(1, 1, 1)
	local pfahl = neuesTeil("Parzellenpfahl", Vector3.new(1, 9, 1), position + Vector3.new(0, 4.5, 0), Color3.fromRGB(120, 30, 30), Enum.Material.Wood, ordner)
	local fahne = neuesTeil("Parzellenfahne", Vector3.new(0.2, 3, 5), position + Vector3.new(0, 7.5, 2.6), farbe, Enum.Material.Fabric, ordner)
	fahne.CanCollide = false
	pfahl:SetAttribute("Parzelle", parzelle)
	CollectionService:AddTag(pfahl, "ParzellenSchild")
	local gui = Instance.new("BillboardGui")
	gui.Name = "Besitzer"
	gui.Size = UDim2.fromOffset(260, 56)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 7, 0)
	gui.MaxDistance = 260
	gui.Parent = pfahl
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.TextScaled = true
	text.TextColor3 = farbe:Lerp(Color3.new(1, 1, 1), 0.45)
	text.TextStrokeTransparency = 0
	text.Text = "Parzelle " .. parzelle .. ": frei"
	text.Parent = gui
	return pfahl
end

for parzelle = 1, Parzellen.Anzahl do
	local reiheOrdner = neuerOrdner("Steinbrueche_" .. parzelle, karte)
	local reiheZ = GameConfig.parzelleZ(parzelle)
	local strasseZ = reiheZ + Parzellen.ReiheStrasseVersatz
	local westX = GameConfig.Steinbrueche[1].Position.X - GameConfig.Steinbrueche[1].Groesse.X / 2 - 6
	-- Straße der Reihe: vom Alten Steinbruch bis zur Sammelstraße
	BauHelfer.strasse(Vector3.new((westX + Parzellen.SammelStrasseWestX) / 2, 0, strasseZ), Parzellen.SammelStrasseWestX - westX, strassenBreite - 4, true, reiheOrdner)
	table.insert(zufahrten, { westX, Parzellen.SammelStrasseWestX, strasseZ - strassenBreite / 2, strasseZ + strassenBreite / 2 })
	parzellenSchild(parzelle, Vector3.new(Parzellen.SammelStrasseWestX - 14, 0, strasseZ + strassenBreite / 2 + 2), reiheOrdner)

	for nummer, bruch in GameConfig.Steinbrueche do
		local grube = Grube.von(bruch.Id, parzelle)
		local mitte = grube.Mitte
		local ordner = neuerOrdner(bruch.Id, reiheOrdner)
		local hb, hl = bruch.Groesse.X / 2, bruch.Groesse.Z / 2

		-- Felsboden (mit Loch für die Grube)
		BauHelfer.platteMitLoch("Felsboden", mitte + Vector3.new(0, 0.15, 0), Vector3.new(bruch.Groesse.X, 0.3, bruch.Groesse.Z), mitte, grube:lochMitWand(), bruch.Boden, Enum.Material.Slate, ordner)

		-- Felsbrocken am Nordrand (die Straße läuft im Süden), am Anfang und Ende der Reihe auch an der Seite
		local randOrdner = neuerOrdner("Felswand", ordner)
		local function felsbrocken(x, z)
			local brocken = zufallsStein("Felsbrocken", mitte + Vector3.new(x, 0, z), 8, 16, randOrdner)
			if nummer > 1 then
				for _, teil in brocken:GetChildren() do
					teil.Color = bruch.Fels:Lerp(Color3.new(0, 0, 0), zufall:NextNumber(0, 0.25))
				end
			end
		end
		for x = -hb, hb, 12 do
			felsbrocken(x, -hl)
		end
		if nummer == 1 then
			for z = -hl + 12, hl - 12, 12 do
				felsbrocken(-hb, z)
			end
		end

		-- Die Grube in der Mitte: hier baut der Spieler Stein ab (siehe Grube.luau)
		grube:bauen(ordner)
		if bruch.Preis > 0 then
			zaunBauen(grube, 1, ordner)
		end
	end
end
----------------------------------------------------------------------
-- ZONE 2: Verarbeitungsbereich
-- Die Werkstatt auf dem Stadtplatz, in der Stein zu Ziegeln wird.
----------------------------------------------------------------------

local verarbeitung = Zonen.Verarbeitung
local verarbeitungOrdner = neuerOrdner("Verarbeitung", karte)

-- Gepflasterter Stadtplatz rund um die Werkstatt (zählt beim Fahren als Straße)
BauHelfer.alsStrasse(neuesTeil(
	"Stadtplatz",
	Vector3.new(verarbeitung.Groesse.X + 20, 0.25, verarbeitung.Groesse.Z + 20),
	verarbeitung.Position + Vector3.new(0, 0.125, 0),
	Color3.fromRGB(175, 165, 150),
	Enum.Material.Cobblestone,
	verarbeitungOrdner
))

-- Holzboden
neuesTeil(
	"Holzboden",
	Vector3.new(verarbeitung.Groesse.X, 0.3, verarbeitung.Groesse.Z),
	verarbeitung.Position + Vector3.new(0, 0.15, 0),
	Color3.fromRGB(160, 120, 80),
	Enum.Material.WoodPlanks,
	verarbeitungOrdner
)

-- Die Werkstatt: ein Haus mit vier Stationen in den Ecken (siehe Werkstatt.luau)
Werkstatt.bauen(verarbeitungOrdner)

----------------------------------------------------------------------
-- Die Stadt mit Straßennetz, Häusern und Läden (siehe Stadt.luau)
----------------------------------------------------------------------

Stadt.bauen(karte)
local stadt = Zonen.Stadt

-- Deko für die ganze Karte: Stadtplatz, Stadttore, Fluss, Lager, Bauernhof, Garten,
-- Tempel, Berge und mehr Natur (siehe Ausschmueckung.luau)
Ausschmueckung.bauen(karte)

----------------------------------------------------------------------
-- ZONE 3: Mauer-Baustelle
-- Die Mauer selbst (endlos, mit Wachtürmen, Wiese und Straße nach Osten)
-- baut src/server/MauerSlots.luau.
----------------------------------------------------------------------

local mauerStrecke = GameConfig.MauerStrecke

----------------------------------------------------------------------
-- Natur: Bäume, Büsche und Blumen zufällig auf der Wiese verteilt.
-- Auf Straße, Fluss, Steinbruch, Stadt und Mauer wird nichts gepflanzt.
----------------------------------------------------------------------

local naturOrdner = neuerOrdner("Natur", karte)

-- Bereiche, in denen keine Pflanzen stehen dürfen: { vonX, bisX, vonZ, bisZ }
local sperrBereiche = {
	{ strassenStart - 10, strassenEnde + 10, -strassenBreite, strassenBreite }, -- Straße mit Rand
	{ flussX - flussBreite / 2 - 4, flussX + flussBreite / 2 + 4, -kartenTiefe, kartenTiefe }, -- Fluss
	{ steinbruch.Position.X - halbeBreite - 20, Parzellen.SammelStrasseWestX + 12, ersteZ - 60, letzteZ + 70 }, -- alle Steinbruch-Reihen
	{ Parzellen.SammelStrasseOstX - 12, Parzellen.SammelStrasseOstX + 12, ersteZ - 10, letzteZ + 10 }, -- Sammelstraße an der Mauer
	{ stadt.Position.X - stadt.Groesse.X / 2 - 10, stadt.Position.X + stadt.Groesse.X / 2 + 10, -stadt.Groesse.Z / 2 - 10, stadt.Groesse.Z / 2 + 10 }, -- Stadt
	{ mauerStrecke.StartX - mauerStrecke.TurmBreite - 10, ostRand + 10, ersteZ + mauerStrecke.MitteZ - 15, letzteZ + 14 }, -- alle Mauerspuren
	{ GameConfig.Rebirth.AltarPosition.X - 12, GameConfig.Rebirth.AltarPosition.X + 12, GameConfig.Rebirth.AltarPosition.Z - 12, GameConfig.Rebirth.AltarPosition.Z + 12 }, -- Rebirth-Altar
	{ -- Fabrik mit Weg zur Straße (Fabrik.server.luau)
		GameConfig.Fabrik.Position.X - (GameConfig.Fabrik.Breite * GameConfig.Fabrik.Zelle) / 2 - GameConfig.Fabrik.Rand - 10,
		GameConfig.Fabrik.Position.X + (GameConfig.Fabrik.Breite * GameConfig.Fabrik.Zelle) / 2 + GameConfig.Fabrik.Rand + 10,
		0,
		GameConfig.Fabrik.Position.Z + (GameConfig.Fabrik.Tiefe * GameConfig.Fabrik.Zelle) / 2 + GameConfig.Fabrik.Rand + 10,
	},
}

-- Die Straßen der Steinbruch-Reihen
for _, zufahrt in zufahrten do
	table.insert(sperrBereiche, { zufahrt[1] - 2, zufahrt[2] + 2, zufahrt[3] - 2, zufahrt[4] + 2 })
end

-- Brücken und Landstraßen der Parzellen
for _, bereich in Landstrassen.sperrBereiche() do
	table.insert(sperrBereiche, bereich)
end

-- Plätze, die die Ausschmückung belegt (Bauernhof, Garten, Tempel, Lager ...)
for _, bereich in Ausschmueckung.sperrBereiche() do
	table.insert(sperrBereiche, bereich)
end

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

-- Busch: zwei flache Kugeln. Man kann (und fährt) durch Büsche hindurch, wie bei der übrigen Deko.
local function busch(ort, eltern)
	local modell = Instance.new("Model")
	modell.Name = "Busch"
	modell.Parent = eltern
	local farbe = zufallsAuswahl(blattFarben)
	for _ = 1, 2 do
		local groesse = zufall:NextNumber(2.5, 4.5)
		local kugel = neuesTeil("Blaetter", Vector3.new(groesse, groesse * 0.7, groesse), ort + Vector3.new(zufall:NextNumber(-1, 1), groesse * 0.3, zufall:NextNumber(-1, 1)), farbe, Enum.Material.Grass, modell)
		kugel.Shape = Enum.PartType.Ball
		kugel.CanCollide = false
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

-- Die Schilder an den Parzellen zeigen, wem sie gerade gehören
local ParzellenVergabe = require(script.Parent.Parzellen)
local function schilderAktualisieren()
	for _, pfahl in CollectionService:GetTagged("ParzellenSchild") do
		local nummer = pfahl:GetAttribute("Parzelle")
		local besitzer = nummer and ParzellenVergabe.besitzer(nummer)
		local gui = pfahl:FindFirstChild("Besitzer")
		local text = gui and gui:FindFirstChild("Text")
		if text then
			text.Text = "Parzelle " .. nummer .. ": " .. (besitzer and besitzer.DisplayName or "frei")
		end
	end
end
ParzellenVergabe.Zugewiesen.Event:Connect(schilderAktualisieren)
ParzellenVergabe.Freigegeben.Event:Connect(schilderAktualisieren)
schilderAktualisieren()

print("[MapSetup] Karte gebaut: Steinbruch, Fluss mit Brücke, Stadt mit Werkbank, Mauer-Baustelle, Natur")
