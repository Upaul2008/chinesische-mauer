-- GameConfig: Wo liegen die Bereiche der Karte, und wie groß sind sie?
-- Andere Skripte (Abbauen, Verarbeiten, Mauerbau, Läden) lesen diese Werte später aus.
--
-- Benutzen in einem anderen Skript:
--   local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
--   print(GameConfig.Zonen.Steinbruch.Position)
--
-- Koordinaten: X geht von West (minus) nach Ost (plus).
-- Die Straße führt: Steinbruch -> Brücke über den Fluss -> Stadt mit Werkbank -> Mauer.

local GameConfig = {}

-- Die Bereiche der Karte.
-- Position = Mitte des Bereichs auf dem Boden, Groesse = Breite (X), Höhe (Y), Länge (Z).
GameConfig.Zonen = {
	Steinbruch = {
		Name = "Steinbruch",
		Position = Vector3.new(-928, 0, 0), -- Alter Steinbruch, Z = 0 (jede Parzelle hat ihre eigene Reihe)
		Groesse = Vector3.new(70, 0, 80),
	},
	-- Die Werkbank steht auf dem Stadtplatz, einem Häuserblock nördlich der Hauptstraße.
	Verarbeitung = {
		Name = "Verarbeitung",
		Position = Vector3.new(45, 0, -50),
		Groesse = Vector3.new(40, 0, 40),
	},
	-- Arbeiterlager mit Steinlager, direkt östlich vom Steinbruch, nördlich der Straße
	-- Position gilt für Parzelle 1 auf Höhe Z = 0: jede Parzelle hat ihr eigenes (GameConfig.arbeiterlagerMitte)
	Arbeiterlager = {
		Name = "Arbeiterlager",
		Position = Vector3.new(-566, 0, -14),
		Groesse = Vector3.new(30, 0, 24),
	},
	Stadt = {
		Name = "Mauerstadt",
		Position = Vector3.new(0, 0, 0),
		Groesse = Vector3.new(400, 0, 300),
	},
	Mauer = {
		Name = "Mauer-Baustelle",
		Position = Vector3.new(450, 0, 0),
		Groesse = Vector3.new(30, 0, 130),
	},
}

-- Fluss zwischen Steinbruch und Stadt, mit einer Brücke für die Straße.
GameConfig.FlussX = -450 -- Mitte des Flusses
GameConfig.FlussBreite = 40

-- Hauptstraße (breit genug für Autos)
GameConfig.StrassenBreite = 16

-- Parzellen: Jeder Spieler auf dem Server bekommt eine eigene Parzelle. Das ist ein Streifen
-- quer über die Karte (von West nach Ost): im Westen eine eigene Reihe Steinbrüche mit Arbeiterlager,
-- im Osten eine eigene Mauerspur mit Straße. Die Stadt in der Mitte teilen sich alle.
-- Wichtig: In den Spieleinstellungen (Creator Dashboard > Orte > Servergröße) höchstens
-- so viele Spieler pro Server erlauben, wie es Parzellen gibt.
GameConfig.Parzellen = {
	Anzahl = 6,
	Abstand = 160, -- so weit liegen zwei Parzellen auseinander (Nord-Süd, Studs, Vielfaches von 4)
	SammelStrasseWestX = -520, -- Nord-Süd-Straße, die alle Steinbruch-Reihen mit der Hauptstraße verbindet
	SammelStrasseOstX = 436, -- Nord-Süd-Straße, die alle Mauerspuren mit der Hauptstraße verbindet
	ReiheStrasseVersatz = 52, -- so weit südlich der Grubenmitte läuft die Straße der Steinbruch-Reihe
	Farben = {
		Color3.fromRGB(200, 60, 50),
		Color3.fromRGB(60, 120, 200),
		Color3.fromRGB(70, 160, 70),
		Color3.fromRGB(220, 170, 40),
		Color3.fromRGB(150, 80, 180),
		Color3.fromRGB(230, 120, 40),
	},
}

-- Landstraßen: Jede Parzelle hat eine eigene Brücke über den Fluss. Die Straße der Steinbruch-Reihe
-- geht geradeaus über die Brücke und dann schräg zur Stadt (Parzellen im Norden zur Nordstraße der
-- Stadt, Parzellen im Süden zur Südstraße). So ist der Weg auch von den äußeren Parzellen nicht viel
-- länger. Eine Parzelle, deren Reihe direkt neben der Hauptstraße liegt, benutzt die große Brücke.
-- Gebaut von src/server/Landstrassen.luau.
GameConfig.Landstrassen = {
	Breite = 12, -- wie die Straßen der Steinbruch-Reihen
	BrueckenBreite = 14,
	KnotenX = -240, -- hier treffen sich die Landstraßen vor der Stadt (dann geht es geradeaus in die Stadt)
	MinAbstandHauptstrasse = 40, -- liegt die Reihe näher an der Hauptstraße, gibt es keine eigene Brücke
}

-- Mitte (Nord-Süd) der Parzelle nummer: -400, -240, -80, 80, 240, 400
function GameConfig.parzelleZ(nummer)
	local P = GameConfig.Parzellen
	return (nummer - (P.Anzahl + 1) / 2) * P.Abstand
end

-- Welche Parzelle hat dieser Spieler? (setzt src/server/Parzellen.luau, 1 bis Anzahl)
function GameConfig.parzelleVon(spieler)
	return spieler:GetAttribute("Parzelle") or 1
end

-- Zu welcher Parzelle gehört dieser Z-Wert? (die nächste)
function GameConfig.parzelleBeiZ(z)
	local P = GameConfig.Parzellen
	return math.clamp(math.round(z / P.Abstand + (P.Anzahl + 1) / 2), 1, P.Anzahl)
end

-- So tief (Nord-Süd) ist die Karte: Platz für alle Parzellen mit ihren Meilensteinen
GameConfig.KartenTiefe = (GameConfig.Parzellen.Anzahl + 1) * GameConfig.Parzellen.Abstand + 20

-- Hier erscheint der Spieler zuerst (an der Kreuzung vor den Steinbrüchen).
-- Danach bringt ihn src/server/Parzellen.luau zu seiner eigenen Steinbruch-Reihe.
GameConfig.SpawnPosition = Vector3.new(-505, 0, 14)

-- Straßennetz der Stadt: Hier liegen die Straßen.
-- Zwischen je zwei Straßen entsteht ein Häuserblock. Die Straße bei Z = 0 ist die Hauptstraße.
-- Mehr Zahlen eintragen = größere Stadt (Abstand am besten 90 bei X und 100 bei Z lassen).
GameConfig.StadtStrassenX = { -180, -90, 0, 90, 180 } -- Straßen von Nord nach Süd
GameConfig.StadtStrassenZ = { -100, 0, 100 } -- Straßen von Ost nach West

-- Läden in der Stadt, alle an der Hauptstraße rund um den Stadtplatz.
-- Was man dort kaufen kann, kommt in einem späteren Schritt.
-- X = Mitte des Grundstücks, Seite = -1: nördlich der Hauptstraße, 1: südlich.
-- Der Fahrzeughändler steht in der Mitte eines Blocks und bekommt den ganzen Block (große Halle).
GameConfig.Laeden = {
	{ Id = "Fahrzeuge", Name = "Wagenhändler", X = -135, Seite = -1, Farbe = Color3.fromRGB(70, 110, 180) },
	{ Id = "Werkzeuge", Name = "Werkzeugladen", X = -26.5, Seite = -1, Farbe = Color3.fromRGB(190, 90, 60) },
	{ Id = "Upgrades", Name = "Upgrades", X = 26.5, Seite = 1, Farbe = Color3.fromRGB(90, 160, 90) },
	{ Id = "Faehigkeiten", Name = "Fähigkeiten", X = 63.5, Seite = 1, Farbe = Color3.fromRGB(150, 90, 170) },
	{ Id = "Antiquitaeten", Name = "Antiquitäten", X = -63.5, Seite = -1, Farbe = Color3.fromRGB(150, 120, 70) },
	-- Das Kasino ist wie der Fahrzeughändler ein großes Haus (Mitte des Blocks), gegenüber vom Händler
	{ Id = "Kasino", Name = "Kasino", X = -135, Seite = 1, Farbe = Color3.fromRGB(150, 25, 35) },
}

-- Alle Läden kann man betreten. Drinnen stehen die Sachen zum Anschauen auf Sockeln,
-- hinten an der Theke steht der Verkäufer ("Einkaufen" mit E).
-- Auch an jedem Ausstellungsstück kann man mit E das Ladenfenster öffnen.
GameConfig.LadenInnen = {
	AuslageDrehen = 0.6, -- so schnell drehen sich die Sachen auf den Sockeln (Bogenmaß pro Sekunde, 0 = gar nicht)
	SchildSichtweite = 28, -- ab so viel Abstand (Studs) sieht man die Preisschilder über den Sachen
}

-- Ein Ziegel: 1 breit, 1 hoch, 2 lang.
GameConfig.ZiegelGroesse = Vector3.new(1, 1, 2)

-- Die (fast) endlose Mauer. Sie beginnt östlich der Stadt und läuft nach Osten in die Landschaft.
-- Sie wächst in Abschnitten: Ist ein Abschnitt voll, wird sofort der nächste angebaut.
-- Nach jedem dritten Abschnitt steht ein Wachturm. Neben der Mauer läuft die Straße weiter,
-- damit man mit dem Auto zum Bauende fahren kann.
-- Damit das Spiel nicht langsam wird, werden fertige Abschnitte weiter hinten
-- zu einem einzigen Block zusammengefasst (sieht von weitem gleich aus).
GameConfig.MauerStrecke = {
	StartX = 460, -- hier beginnt die Mauer (westliches Ende, direkt hinter dem Start-Turm)
	MitteZ = -14, -- Mittellinie der Mauer (nördlich der Straße, die bei Z = 0 liegt)
	LaengeInZiegeln = 15, -- so viele Ziegel hintereinander hat ein Abschnitt (15 Ziegel = 30 Studs)
	HoeheInZiegeln = 8, -- so viele Lagen übereinander
	DickeInZiegeln = 4, -- so viele Ziegel nebeneinander (Dicke der Mauer)
	FundamentHoehe = 1, -- flacher Steinsockel unter der Mauer
	TurmAlle = 3, -- nach so vielen Abschnitten kommt ein Wachturm
	TurmBreite = 10, -- so lang ist ein Wachturm entlang der Mauer (Studs)
	TurmHoehe = 14, -- so hoch ist ein Wachturm
	DetailAbschnitte = 2, -- so viele fertige Abschnitte hinter dem Bauende behalten ihre einzelnen Ziegel
	LandschaftVoraus = 400, -- so weit (Studs) vor dem Bauende sind Wiese und Straße schon da
	MeterProStud = 1, -- für die Anzeige: 1 Stud = 1 Meter
}

-- Natur: so viele Pflanzen werden zufällig auf der Wiese verteilt.
GameConfig.AnzahlBaeume = 160
GameConfig.AnzahlBuesche = 140
GameConfig.AnzahlBlumen = 220

-- Abbauen in der Grube.
-- Ein Klick gräbt eine runde Kuhle in den Stein. Je mehr Kraft, desto größer die Kuhle
-- und desto mehr Steine bekommt man.
-- Spätere Upgrades und Werkzeuge verändern diese Werte pro Spieler.
-- Jeder Spieler bekommt beim Beitreten eine eigene Kopie als "Attribut"
-- (Tragkraft, Kraft), die Upgrades und Werkzeuge dann erhöhen können.
GameConfig.Abbau = {
	Tragkraft = 20, -- so viele Steine (alle Arten zusammen) kann man am Anfang tragen
	Kraft = 1, -- Stärke eines Schlags: doppelte Kraft = doppelt so viel Stein pro Klick
	Abklingzeit = 0.7, -- Sekunden Pause zwischen zwei Schlägen
	Reichweite = 18, -- so nah (in Studs) muss man an der Stelle stehen
	Radius = 2.5, -- Radius der Kuhle bei Kraft 1 (in Studs). Unter 2,5 nimmt Terrain kaum noch etwas weg!
	VolumenProStein = 30, -- so viel abgegrabener Stein (in Kubik-Studs) ergibt 1 Stein im Inventar
}

-- Steinarten: Normaler Rohstein liegt überall, seltenere Steine findet man nur tiefer unten.
-- Wert = so viel Gold gibt ein Ziegel aus diesem Stein, wenn man ihn auf die Mauer setzt.
-- Materialien = aus diesen Terrain-Materialien besteht die Steinart in der Grube.
--   Achtung: Terrain kennt nur bestimmte Materialien (z. B. Rock, Slate, Basalt, Sandstone,
--   Limestone, Salt). Granite und Marble gibt es nur für Parts, nicht für Terrain!
--   Darum bekommen Granit, Marmor und Jade ähnlich aussehende Terrain-Materialien, umgefärbt.
--   Jedes Terrain-Material darf nur zu EINER Steinart gehören (die Farbe gilt überall).
-- Farbe = so sieht die Steinart aus (auch in der Anzeige oben rechts).
-- Haerte = wie schwer der Stein abzubauen ist. Haerte 2 = man braucht doppelt so viel
--   abgegrabenen Stein (doppelt so viele Schläge) für 1 Stein im Inventar. Edle Steine sind
--   viel mehr wert, sollen aber Arbeit kosten, damit man nicht zu schnell reich wird.
--   Gilt auch für Dynamit und die Steinhauer (Mitarbeiter).
GameConfig.Steinarten = {
	{
		Id = "Rohstein",
		Name = "Rohstein",
		Haerte = 1,
		Wert = 3,
		Farbe = Color3.fromRGB(150, 145, 135),
		Materialien = { Enum.Material.Rock, Enum.Material.Slate, Enum.Material.Basalt },
	},
	{ Id = "Sandstein", Name = "Sandstein", Haerte = 1.3, Wert = 5, Farbe = Color3.fromRGB(215, 185, 130), Materialien = { Enum.Material.Sandstone } },
	{ Id = "Granit", Name = "Granit", Haerte = 2, Wert = 8, Farbe = Color3.fromRGB(175, 105, 95), Materialien = { Enum.Material.Concrete } },
	{ Id = "Marmor", Name = "Marmor", Haerte = 2.8, Wert = 12, Farbe = Color3.fromRGB(235, 235, 228), Materialien = { Enum.Material.Limestone } },
	{ Id = "Jade", Name = "Jade", Haerte = 4, Wert = 18, Farbe = Color3.fromRGB(80, 170, 110), Materialien = { Enum.Material.Glacier } },
	{ Id = "Lavastein", Name = "Lavastein", Haerte = 5, Wert = 25, Farbe = Color3.fromRGB(70, 40, 35), Materialien = { Enum.Material.CrackedLava } },
	-- Edle Steine: gibt es nur in den neuen Steinbrüchen (siehe GameConfig.Steinbrueche unten).
	-- ZiegelProStein = so viele Ziegel macht die Werkstatt aus EINEM Stein (ohne Angabe: 1).
	{ Id = "Obsidian", Name = "Obsidian", Haerte = 10, Wert = 35, ZiegelProStein = 2, Farbe = Color3.fromRGB(45, 35, 60), Materialien = { Enum.Material.Asphalt } },
	{ Id = "Bernstein", Name = "Bernstein", Haerte = 12, Wert = 45, ZiegelProStein = 2, Farbe = Color3.fromRGB(235, 145, 40), Materialien = { Enum.Material.Salt } },
	{ Id = "Saphir", Name = "Saphir", Haerte = 15, Wert = 60, ZiegelProStein = 2, Farbe = Color3.fromRGB(45, 85, 210), Materialien = { Enum.Material.Cobblestone } },
	{ Id = "Mondstein", Name = "Mondstein", Haerte = 25, Wert = 80, ZiegelProStein = 3, Farbe = Color3.fromRGB(185, 215, 245), Materialien = { Enum.Material.Snow } },
	{ Id = "Rubin", Name = "Rubin", Haerte = 32, Wert = 110, ZiegelProStein = 3, Farbe = Color3.fromRGB(205, 30, 55), Materialien = { Enum.Material.Pavement } },
	{ Id = "Drachenstein", Name = "Drachenstein", Haerte = 55, Wert = 160, ZiegelProStein = 4, Farbe = Color3.fromRGB(150, 50, 210), Materialien = { Enum.Material.Brick } },
}

-- Wie hart ist diese Steinart? (ohne Angabe: 1)
function GameConfig.haerte(id)
	local art = GameConfig.steinart(id)
	return art and art.Haerte or 1
end

-- Durchschnittliche Härte beim Graben in einer Lage eines Steinbruchs: so viel länger dauert
-- ein Stein dort als in weichem Rohstein (die Steinhauer rechnen damit, siehe Automatik.luau).
function GameConfig.lagenHaerte(bruch, lageNummer)
	local lage = bruch.Lagen[math.clamp(lageNummer or 1, 1, #bruch.Lagen)]
	local rest, steineProVolumen = 1, 0
	for id, anteil in lage.Seltene do
		steineProVolumen += anteil / GameConfig.haerte(id)
		rest -= anteil
	end
	local grund = GameConfig.steinartVonMaterial(lage.Material)
	steineProVolumen += math.max(0, rest) / GameConfig.haerte(grund and grund.Id or "Rohstein")
	return 1 / math.max(0.001, steineProVolumen)
end

-- So viele Ziegel ergibt ein Stein dieser Art in der Werkstatt (normale Steine: 1)
function GameConfig.ziegelProStein(id)
	local art = GameConfig.steinart(id)
	return art and art.ZiegelProStein or 1
end

-- Steinart über ihre Id finden, z. B. GameConfig.steinart("Granit").Wert
function GameConfig.steinart(id)
	for _, art in GameConfig.Steinarten do
		if art.Id == id then
			return art
		end
	end
	return nil
end

-- Zu welcher Steinart gehört ein Terrain-Material? (z. B. Slate -> Rohstein)
function GameConfig.steinartVonMaterial(material)
	for _, art in GameConfig.Steinarten do
		if table.find(art.Materialien, material) then
			return art
		end
	end
	return nil
end

-- Die Grube im Steinbruch: ein Loch im Boden, gefüllt mit Stein (Roblox-Terrain).
-- Terrain besteht aus Würfeln mit 4 Studs Kantenlänge ("Voxel"), darum sind alle Maße
-- hier Vielfache von 4.
GameConfig.Grube = {
	Breite = 48, -- Ost-West in Studs (Vielfaches von 4)
	Laenge = 48, -- Nord-Süd in Studs (Vielfaches von 4)
	Nachwachsen = false, -- true = abgegrabene Stellen füllen sich nach einer Weile wieder
	NachwachsZeit = 45, -- Sekunden, bis eine abgegrabene Stelle wieder voll ist (nur wenn Nachwachsen = true)
	FundVerschwindetNach = 120, -- Sekunden, bis ein liegengelassener Fund wieder weg ist
	-- Neu füllen: Ist so viel der Grube weggegraben (0.6 = 60 %), wird sie komplett neu gefüllt.
	-- Die seltenen Steine liegen danach woanders. Wer in der Grube steht, wird vorher rausgestellt.
	NeuFuellenAb = 0.6, -- 1 = nie neu füllen
	NeuFuellenWarnung = 10, -- so viele Sekunden vorher kommt eine Warnung

	-- Die Lagen von oben nach unten, jede 4 Studs dick. Mehr Einträge = tiefere Grube.
	-- Material = Gestein für normalen Rohstein in dieser Lage (wird nach unten dunkler).
	-- Seltene = Chance, dass ein Stück der Lage aus einer besseren Steinart ist (0.15 = 15 %).
	-- FundChance = Chance auf einen Fund pro abgebautem Stein in dieser Lage.
	Lagen = {
		{ Material = Enum.Material.Rock, Seltene = {}, FundChance = 0.02 },
		{ Material = Enum.Material.Rock, Seltene = { Sandstein = 0.15 }, FundChance = 0.025 },
		{ Material = Enum.Material.Slate, Seltene = { Sandstein = 0.2, Granit = 0.08 }, FundChance = 0.03 },
		{ Material = Enum.Material.Slate, Seltene = { Sandstein = 0.1, Granit = 0.2, Marmor = 0.04 }, FundChance = 0.04 },
		{ Material = Enum.Material.Basalt, Seltene = { Granit = 0.2, Marmor = 0.12 }, FundChance = 0.05 },
		{ Material = Enum.Material.Basalt, Seltene = { Granit = 0.1, Marmor = 0.2, Jade = 0.05 }, FundChance = 0.06 },
		{ Material = Enum.Material.Basalt, Seltene = { Marmor = 0.15, Jade = 0.12, Lavastein = 0.04 }, FundChance = 0.07 },
		{ Material = Enum.Material.Basalt, Seltene = { Jade = 0.15, Lavastein = 0.1 }, FundChance = 0.08 },
	},
}

----------------------------------------------------------------------
-- Steinbrüche: Die alte Grube ist gratis. Die anderen muss man mit Gold freischalten
-- (am Zaun um die Grube). Je teurer, desto tiefer die Grube und desto edler der Stein.
-- Freigeschaltete Steinbrüche bleiben auch nach einem Rebirth offen.
--   Position      = Mitte der Grube auf dem Boden
--   Groesse       = Felsboden rund um die Grube (Breite X, -, Länge Z)
--   Breite/Laenge = Größe des Lochs in Studs (Vielfache von 4)
--   Lagen         = wie bei GameConfig.Grube.Lagen: von oben nach unten, je 4 Studs dick.
--                   Material = Grundgestein der Lage, Seltene = Chancen auf bessere Steine
--   Preis         = Gold zum Freischalten (0 = von Anfang an offen)
--   BrauchtRebirths = so oft muss man schon neu angefangen haben (ohne Angabe: 0)
--   BrauchtWerkzeug = der Stein ist so hart, dass man mindestens dieses Werkzeug braucht
--                   (Id aus GameConfig.Werkzeuge; bessere Werkzeuge gehen auch). Dynamit geht immer.
--   Boden/Fels    = Farbe von Felsboden und Felsbrocken
----------------------------------------------------------------------
local M = Enum.Material
GameConfig.Steinbrueche = {
	{
		Id = "Alt",
		Name = "Alter Steinbruch",
		Position = Vector3.new(-928, 0, 0), -- X in der Reihe, Z kommt von der Parzelle
		Groesse = Vector3.new(70, 0, 80),
		Breite = 48,
		Laenge = 48,
		Lagen = nil, -- = GameConfig.Grube.Lagen (wird unten eingetragen)
		Preis = 0,
		Boden = Color3.fromRGB(110, 108, 104),
		Fels = Color3.fromRGB(120, 115, 110),
	},
	{
		Id = "Canyon",
		BrauchtWerkzeug = "Schaufel",
		Name = "Roter Canyon",
		Text = "Granit und Marmor, tief unten Obsidian und Bernstein (2 Ziegel pro Stein). Harter Stein: braucht mindestens eine Schaufel.",
		Position = Vector3.new(-828, 0, 0),
		Groesse = Vector3.new(70, 0, 76),
		Breite = 48,
		Laenge = 48,
		Preis = 800,
		Boden = Color3.fromRGB(165, 95, 70),
		Fels = Color3.fromRGB(170, 85, 60),
		Lagen = {
			{ Material = M.Concrete, Seltene = { Marmor = 0.1 }, FundChance = 0.03 },
			{ Material = M.Concrete, Seltene = { Marmor = 0.2 }, FundChance = 0.035 },
			{ Material = M.Concrete, Seltene = { Marmor = 0.2, Jade = 0.08 }, FundChance = 0.04 },
			{ Material = M.Limestone, Seltene = { Jade = 0.15, Obsidian = 0.04 }, FundChance = 0.045 },
			{ Material = M.Limestone, Seltene = { Jade = 0.15, Lavastein = 0.08, Obsidian = 0.08 }, FundChance = 0.05 },
			{ Material = M.Limestone, Seltene = { Lavastein = 0.12, Obsidian = 0.12, Bernstein = 0.03 }, FundChance = 0.06 },
			{ Material = M.Limestone, Seltene = { Lavastein = 0.1, Obsidian = 0.15, Bernstein = 0.08 }, FundChance = 0.07 },
			{ Material = M.Limestone, Seltene = { Obsidian = 0.2, Bernstein = 0.12 }, FundChance = 0.08 },
		},
	},
	{
		Id = "Gletscher",
		BrauchtWerkzeug = "Spitzhacke",
		Name = "Mondberg",
		Text = "Marmor und Jade, tief unten Saphir und Mondstein (2 bis 3 Ziegel pro Stein). Sehr harter Stein: braucht mindestens eine Spitzhacke.",
		Position = Vector3.new(-728, 0, 0),
		Groesse = Vector3.new(70, 0, 76),
		Breite = 48,
		Laenge = 48,
		Preis = 25000,
		Boden = Color3.fromRGB(200, 205, 215),
		Fels = Color3.fromRGB(170, 180, 195),
		Lagen = {
			{ Material = M.Limestone, Seltene = { Jade = 0.15 }, FundChance = 0.03 },
			{ Material = M.Limestone, Seltene = { Jade = 0.2, Obsidian = 0.05 }, FundChance = 0.035 },
			{ Material = M.Limestone, Seltene = { Jade = 0.2, Obsidian = 0.1 }, FundChance = 0.04 },
			{ Material = M.Limestone, Seltene = { Obsidian = 0.15, Bernstein = 0.08 }, FundChance = 0.045 },
			{ Material = M.Asphalt, Seltene = { Bernstein = 0.15, Saphir = 0.04 }, FundChance = 0.05 },
			{ Material = M.Asphalt, Seltene = { Bernstein = 0.15, Saphir = 0.08 }, FundChance = 0.055 },
			{ Material = M.Asphalt, Seltene = { Saphir = 0.12, Mondstein = 0.03 }, FundChance = 0.06 },
			{ Material = M.Asphalt, Seltene = { Saphir = 0.15, Mondstein = 0.06 }, FundChance = 0.07 },
			{ Material = M.Asphalt, Seltene = { Saphir = 0.15, Mondstein = 0.1 }, FundChance = 0.08 },
			{ Material = M.Asphalt, Seltene = { Saphir = 0.15, Mondstein = 0.15 }, FundChance = 0.09 },
		},
	},
	{
		Id = "Vulkan",
		BrauchtWerkzeug = "Bohrer",
		Name = "Feuerberg",
		Text = "Lava und Obsidian, tief unten Rubin und Drachenstein (bis 4 Ziegel pro Stein). Braucht 2 Rebirths und mindestens einen Bohrer.",
		Position = Vector3.new(-628, 0, 0),
		Groesse = Vector3.new(64, 0, 76),
		Breite = 48,
		Laenge = 48,
		Preis = 500000,
		BrauchtRebirths = 2,
		Boden = Color3.fromRGB(55, 45, 45),
		Fels = Color3.fromRGB(70, 50, 45),
		Lagen = {
			{ Material = M.CrackedLava, Seltene = { Obsidian = 0.15 }, FundChance = 0.03 },
			{ Material = M.CrackedLava, Seltene = { Obsidian = 0.2, Bernstein = 0.08 }, FundChance = 0.035 },
			{ Material = M.CrackedLava, Seltene = { Bernstein = 0.15, Saphir = 0.08 }, FundChance = 0.04 },
			{ Material = M.Asphalt, Seltene = { Saphir = 0.15, Mondstein = 0.05 }, FundChance = 0.045 },
			{ Material = M.Asphalt, Seltene = { Saphir = 0.1, Mondstein = 0.1, Rubin = 0.03 }, FundChance = 0.05 },
			{ Material = M.Asphalt, Seltene = { Mondstein = 0.12, Rubin = 0.06 }, FundChance = 0.055 },
			{ Material = M.Asphalt, Seltene = { Mondstein = 0.1, Rubin = 0.1 }, FundChance = 0.06 },
			{ Material = M.Asphalt, Seltene = { Rubin = 0.12, Drachenstein = 0.03 }, FundChance = 0.065 },
			{ Material = M.Asphalt, Seltene = { Rubin = 0.15, Drachenstein = 0.05 }, FundChance = 0.07 },
			{ Material = M.Asphalt, Seltene = { Rubin = 0.15, Drachenstein = 0.08 }, FundChance = 0.08 },
			{ Material = M.Asphalt, Seltene = { Rubin = 0.15, Drachenstein = 0.1 }, FundChance = 0.09 },
			{ Material = M.Asphalt, Seltene = { Rubin = 0.15, Drachenstein = 0.15 }, FundChance = 0.1 },
		},
	},
}
GameConfig.Steinbrueche[1].Lagen = GameConfig.Grube.Lagen
GameConfig.Steinbrueche[1].Breite = GameConfig.Grube.Breite
GameConfig.Steinbrueche[1].Laenge = GameConfig.Grube.Laenge

-- Reicht das Werkzeug (Id) für den Stein in diesem Steinbruch? Gibt außerdem das nötige Werkzeug zurück.
function GameConfig.werkzeugReicht(bruch, werkzeugId)
	if not bruch.BrauchtWerkzeug then
		return true, nil
	end
	local function rang(id)
		for i, w in GameConfig.Werkzeuge do
			if w.Id == id then
				return i
			end
		end
		return 0
	end
	return rang(werkzeugId) >= rang(bruch.BrauchtWerkzeug), GameConfig.werkzeug(bruch.BrauchtWerkzeug)
end

-- Steinbruch über seine Id finden
function GameConfig.steinbruch(id)
	for _, bruch in GameConfig.Steinbrueche do
		if bruch.Id == id then
			return bruch
		end
	end
	return nil
end

-- Mitte eines Steinbruchs in einer Parzelle (jede Parzelle hat alle Steinbrüche in einer Reihe)
function GameConfig.bruchMitte(bruch, parzelle)
	return Vector3.new(bruch.Position.X, 0, GameConfig.parzelleZ(parzelle or 1))
end

-- Mitte des Arbeiterlagers einer Parzelle
function GameConfig.arbeiterlagerMitte(parzelle)
	local p = GameConfig.Zonen.Arbeiterlager.Position
	return Vector3.new(p.X, 0, GameConfig.parzelleZ(parzelle or 1) + p.Z)
end

-- Unterste und oberste Ecke der Grube eines Steinbruchs (Grube.luau rechnet genauso)
function GameConfig.grubenEcken(bruch, parzelle)
	local p = GameConfig.bruchMitte(bruch, parzelle)
	local tiefe = #bruch.Lagen * 4
	return Vector3.new(p.X - bruch.Breite / 2, -tiefe, p.Z - bruch.Laenge / 2), Vector3.new(p.X + bruch.Breite / 2, 0, p.Z + bruch.Laenge / 2)
end

-- In welcher Grube liegt dieser Punkt? Gibt den Steinbruch und die Parzelle zurück (oder nil).
-- Etwas Spielraum nach oben und unten.
function GameConfig.steinbruchBei(punkt)
	local parzelle = GameConfig.parzelleBeiZ(punkt.Z)
	for _, bruch in GameConfig.Steinbrueche do
		local min, max = GameConfig.grubenEcken(bruch, parzelle)
		if punkt.X >= min.X and punkt.X <= max.X and punkt.Z >= min.Z and punkt.Z <= max.Z and punkt.Y >= min.Y - 1 and punkt.Y <= max.Y + 2 then
			return bruch, parzelle
		end
	end
	return nil
end

-- Darf dieser Spieler in dem Steinbruch graben? (Server und Client fragen beide)
-- Der Server schreibt die freigeschalteten als Attribut "Steinbrueche" an den Spieler, z. B. ",Canyon,".
function GameConfig.steinbruchFrei(spieler, bruch)
	if bruch.Preis == 0 then
		return true
	end
	local frei = spieler:GetAttribute("Steinbrueche") or ""
	return string.find(frei, "," .. bruch.Id .. ",", 1, true) ~= nil
end

-- Leitern in der Grube.
-- Feste Leitern stehen an allen vier Ecken und in der Mitte jeder Wand (jeweils in einem freien Schacht).
-- Dazu kann man überall in der Grube mit der Taste L (oder dem Knopf) eine eigene Leiter aufstellen:
-- Sie reicht von deinen Füßen bis ganz nach oben.
GameConfig.Leiter = {
	Taste = Enum.KeyCode.L,
	Dauer = 120, -- Sekunden, bis eine aufgestellte Leiter wieder verschwindet
	Pause = 1.5, -- Sekunden zwischen zwei Leitern
	Remote = "LeiterAufstellen", -- Client -> Server: "Stell mir hier eine Leiter auf"
}

-- Funde: Dinge, die man beim Graben zufällig findet.
-- Gewicht = wie oft er vorkommt (höher = häufiger). Wert = Preis im Antiquitätenladen (kommt später).
GameConfig.Funde = {
	{ Id = "Stiefel", Name = "Alter Stiefel", Gewicht = 50, Wert = 5 },
	{ Id = "Muenze", Name = "Alte Münze", Gewicht = 30, Wert = 15 },
	{ Id = "Vase", Name = "Tonvase", Gewicht = 15, Wert = 40 },
	{ Id = "Schatztruhe", Name = "Schatztruhe", Gewicht = 5, Wert = 200 },
}

----------------------------------------------------------------------
-- Verarbeitung an der Werkbank: Rohsteine werden zu Ziegeln (1 Stein = 1 Ziegel)
----------------------------------------------------------------------
-- Man legt alle Steine auf einmal in die Werkbank (eine "Ladung"). Dann kommen drei Schritte,
-- jeder mit einem kleinen Spiel:
--   1. Schmelzen: schnell tippen (Leertaste oder Knopf), damit der Blasebalg das Feuer anheizt.
--                 Nur wenn das Feuer heiß genug ist, schmilzt der Stein weiter.
--   2. Formen:    gedrückt halten (Leertaste oder Knopf), die Presse drückt den Stein in Form.
--   3. Abkühlen:  warten. Dabei darf man weggehen, z. B. schon wieder graben.
-- Danach holt man die Ziegel ab, oder veredelt sie vorher (Polieren oder Verzaubern).
-- Veredeln geht mit einem Knopfdruck, dauert aber länger und muss erst im Skilltree
-- (Zweig "Handwerk") freigeschaltet werden. Veredelte Ziegel bringen mehr Gold an der Mauer.
--
-- Wie lange ein Schritt dauert (in Sekunden):
--   Basis + ProStein * Anzahl Steine, aber höchstens Max.
--   Upgrades und Fähigkeiten ("Werkbank ausbauen", "Geübte Hände") machen alle Schritte schneller.
--
-- Fertige Ziegel landen in Inventar.Ziegel.<Steinart> (z. B. Inventar.Ziegel.Granit),
-- veredelte in Inventar.Ziegel.<Steinart>_<Veredelung> (z. B. Inventar.Ziegel.Granit_Poliert).
-- Ziegel zählen NICHT zur Tragkraft, nur Rohsteine.
GameConfig.Verarbeitung = {
	-- Grundwert für das Tempo der Werkbank. Fortschritt.luau setzt daraus das Attribut
	-- "ZeitProStein" (Upgrades senken es). Halbe ZeitProStein = alle Schritte doppelt so schnell.
	ZeitProStein = 2,
	-- So viele Rohsteine passen am Anfang auf einmal in den Schmelzofen. Am Anfang verarbeitet man
	-- fast jeden Stein einzeln. Das Upgrade "Größerer Schmelzofen" (Upgrades-Laden) verdoppelt den Platz
	-- mit jeder Stufe: 2, 4, 8, 16, ... (siehe GameConfig.ofenPlatz)
	OfenPlatz = 2,
	Reichweite = 10, -- so nah (in Studs) muss man an der Werkbank stehen, damit "Verarbeiten" erscheint

	Schmelzen = {
		Basis = 4,
		ProStein = 0.2,
		Max = 15,
		HitzeProTipp = 0.1, -- so viel heißer wird das Feuer bei jedem Tipp (0.1 = 10 %)
		Abkuehlen = 0.35, -- so viel kälter wird es jede Sekunde von selbst
		MindestHitze = 0.6, -- ab dieser Hitze schmilzt der Stein (0.6 = 60 %)
	},
	Formen = { Basis = 3, ProStein = 0.1, Max = 10 },
	Abkuehlen = { Basis = 5, ProStein = 0.2, Max = 20 },

	-- Veredeln (wahlweise, nach dem Abkühlen).
	--   Faktor      = so viel mal Gold bringt der Ziegel an der Mauer (1.5 = 50 % mehr)
	--   Faehigkeit  = so heißt die Fähigkeit im Skilltree, die das freischaltet
	Veredelungen = {
		{ Id = "Poliert", Name = "Polieren", Faktor = 1.5, Basis = 3, ProStein = 0.15, Max = 12, Faehigkeit = "Polieren", Farbe = Color3.fromRGB(120, 190, 230) },
		{ Id = "Verzaubert", Name = "Verzaubern", Faktor = 2.5, Basis = 6, ProStein = 0.3, Max = 25, Faehigkeit = "Verzaubern", Farbe = Color3.fromRGB(180, 110, 230) },
	},
}

-- Die Werkstatt: ein eigenes Haus auf dem Stadtplatz. Jeder Schritt hat seine eigene Ecke,
-- und an jeder Ecke kann man diesen Schritt mit Gold verbessern (siehe GameConfig.Upgrades,
-- die Upgrades mit "Station"). Der Ablauf geht im Uhrzeigersinn durchs Haus.
--   Ecke = wo die Station steht: { X, Z } mit -1/1 (X: -1 = West, Z: -1 = Nord)
--   Schritte = welche Schritte an dieser Station passieren
GameConfig.Werkstatt = {
	Groesse = 40, -- Breite und Länge des Hauses (in Studs)
	WandHoehe = 16,
	Stationen = {
		{ Id = "Ofen", Name = "Schmelzofen", Nummer = 1, Ecke = { -1, -1 }, Schritte = { "Schmelzen" }, Farbe = Color3.fromRGB(255, 120, 40) },
		{ Id = "Presse", Name = "Formpresse", Nummer = 2, Ecke = { 1, -1 }, Schritte = { "Formen" }, Farbe = Color3.fromRGB(150, 150, 210) },
		{ Id = "Kuehlbecken", Name = "Kühlbecken", Nummer = 3, Ecke = { 1, 1 }, Schritte = { "Abkuehlen", "Fertig" }, Farbe = Color3.fromRGB(90, 170, 230) },
		{ Id = "Veredelung", Name = "Veredelungstisch", Nummer = 4, Ecke = { -1, 1 }, Schritte = { "Poliert", "Verzaubert" }, Farbe = Color3.fromRGB(180, 110, 230) },
	},
}

-- Station über ihre Id finden, z. B. GameConfig.station("Ofen").Name
function GameConfig.station(id)
	for _, station in GameConfig.Werkstatt.Stationen do
		if station.Id == id then
			return station
		end
	end
	return nil
end

-- An welcher Station passiert dieser Schritt? (z. B. "Formen" -> Presse)
function GameConfig.stationFuerSchritt(phase)
	for _, station in GameConfig.Werkstatt.Stationen do
		if table.find(station.Schritte, phase) then
			return station
		end
	end
	return nil
end

-- Veredelung über ihre Id finden, z. B. GameConfig.veredelung("Poliert").Faktor
function GameConfig.veredelung(id)
	for _, veredelung in GameConfig.Verarbeitung.Veredelungen do
		if veredelung.Id == id then
			return veredelung
		end
	end
	return nil
end

-- Name der Zahl im Ordner Inventar.Ziegel, z. B. ("Granit", nil) -> "Granit",
-- ("Granit", "Poliert") -> "Granit_Poliert"
function GameConfig.ziegelName(steinartId, veredelungId)
	if veredelungId then
		return steinartId .. "_" .. veredelungId
	end
	return steinartId
end

-- Wie lange dauert ein Schritt für so viele Steine? (ohne Upgrades)
function GameConfig.schrittDauer(schritt, anzahl)
	return math.min(schritt.Max, schritt.Basis + schritt.ProStein * anzahl)
end

-- Mauerbau: Ziegel auf die Mauer setzen und dafür Gold bekommen.
-- Gold pro Ziegel = "Wert" der Steinart (siehe GameConfig.Steinarten oben).
-- Gesetzt wird immer der wertvollste Ziegel, den man dabeihat.
-- Jeder Abschnitt füllt sich Lage für Lage von unten nach oben, in jeder Lage von West nach Ost.
GameConfig.Mauer = {
	Reichweite = 14, -- so nah (in Studs) muss man am nächsten freien Platz stehen
	ZeitProZiegel = 0.04, -- Sekunden zwischen zwei Ziegeln bei "Alle setzen" (Upgrades machen es schneller)
	AlleSetzenMaxSekunden = 8, -- "Alle setzen" dauert nie länger: Bei vielen Ziegeln geht es entsprechend schneller
	AlleSetzenHalten = 0.3, -- so lange (Sekunden) muss man R halten für "Alle setzen"
	SpielerlisteZeigen = false, -- false = die Roblox-Spielerliste oben rechts ausblenden (sonst verdeckt sie das Inventar)
}

-- Werkzeuge aus dem Werkzeugladen in der Stadt, vom schwächsten zum stärksten.
-- Jedes Werkzeug fühlt sich anders an:
--   Faust bis Spitzhacke: Die Kuhle wird mit jedem Werkzeug deutlich größer.
--   Bohrer: kleinere Kuhle, aber fast keine Pause. Maustaste gedrückt halten = Dauerbohren.
--   Grabmaschine: Du sitzt in einer Kabine mit großem Bohrer. Große Kuhle, kaum Pause, weite Reichweite.
--
--   Art           = wie das Werkzeug aussieht (Faust, Schraubenzieher, Schaufel, Spitzhacke, Bohrer, Maschine)
--   Preis         = einmal zahlen, dann ist das Werkzeug freigeschaltet
--   NachkaufPreis = ein neues Werkzeug derselben Sorte, wenn das alte kaputt ist (viel billiger)
--   Haltbarkeit   = so viele Schläge hält es (0 = hält ewig, nur die Faust)
--   Radius        = Größe der Kuhle in Studs (unter 2,5 nimmt Terrain kaum etwas weg!)
--   Abklingzeit   = Sekunden Pause zwischen zwei Schlägen
--   Halten        = true: Maustaste gedrückt halten gräbt immer weiter
--   Reichweite    = so weit weg (in Studs) darf die Stelle sein
--   UpgradePreis  = Preis für die erste Upgrade-Stufe dieses Werkzeugs (siehe GameConfig.WerkzeugUpgrade)
--   BrauchtFaehigkeit = erst kaufbar, wenn diese Fähigkeit im Skilltree gelernt ist
--   Gold          = so viel mal Gold bringt jeder Ziegel, sobald man dieses Werkzeug besitzt.
--                   Bessere Werkzeuge schlagen sauberere Steine, daraus werden wertvollere Ziegel.
--                   Es zählt immer das beste Werkzeug, das man hat (auch wenn man es nicht in der Hand hält).
--                   So merkt man einen großen Kauf sofort am Gold. Jede Upgrade-Stufe des Werkzeugs gibt
--                   noch mal WerkzeugUpgrade.Gold dazu (malgenommen).
-- Ist ein Werkzeug kaputt, nimmt man automatisch das beste andere, das man noch hat.
--
-- WerkzeugAbnutzung = false: Werkzeuge gehen nie kaputt (Haltbarkeit wird dann nicht benutzt).
-- Einmal kaufen reicht. Mit true kommt die alte Abnutzung zurück.
GameConfig.WerkzeugAbnutzung = false
GameConfig.Werkzeuge = {
	{ Id = "Faust", Name = "Faust", Art = "Faust", Preis = 0, NachkaufPreis = 0, Haltbarkeit = 0, Gold = 1, Radius = 2.5, Abklingzeit = 0.8, Reichweite = 14, UpgradePreis = 10, Farbe = Color3.fromRGB(230, 180, 140) },
	{ Id = "Schraubenzieher", Name = "Schraubenzieher", Art = "Schraubenzieher", Preis = 30, NachkaufPreis = 6, Haltbarkeit = 200, Gold = 1.2, Radius = 2.9, Abklingzeit = 0.7, Reichweite = 16, UpgradePreis = 20, Farbe = Color3.fromRGB(220, 60, 50) },
	{ Id = "Schaufel", Name = "Schaufel", Art = "Schaufel", Preis = 150, NachkaufPreis = 25, Haltbarkeit = 300, Gold = 1.5, Radius = 3.5, Abklingzeit = 0.7, Reichweite = 18, UpgradePreis = 60, Farbe = Color3.fromRGB(150, 155, 160) },
	{ Id = "Spitzhacke", Name = "Spitzhacke", Art = "Spitzhacke", Preis = 700, NachkaufPreis = 100, Haltbarkeit = 400, Gold = 1.8, Radius = 4.3, Abklingzeit = 0.6, Reichweite = 18, UpgradePreis = 250, Farbe = Color3.fromRGB(90, 120, 160) },
	{ Id = "Bohrer", Name = "Bohrer", Art = "Bohrer", Preis = 3500, NachkaufPreis = 400, Haltbarkeit = 3000, Gold = 2.2, Radius = 3.0, Abklingzeit = 0.12, Halten = true, Reichweite = 16, UpgradePreis = 1000, Farbe = Color3.fromRGB(240, 170, 30), BrauchtFaehigkeit = "Meisterschmied" },
	{ Id = "Grabmaschine", Name = "Grabmaschine", Art = "Maschine", Preis = 15000, NachkaufPreis = 1500, Haltbarkeit = 5000, Gold = 2.7, Radius = 5.0, Abklingzeit = 0.15, Halten = true, Reichweite = 26, UpgradePreis = 4000, Farbe = Color3.fromRGB(245, 200, 40), BrauchtFaehigkeit = "Drachenschmiede" },
	-- Ab dem 1., 2. und 4. Rebirth (über den Skilltree, Zweig Abbau): Jadehacke, Kaiserbohrer, Drachenhacke
	{ Id = "Jadehacke", Name = "Jadehacke", Art = "Spitzhacke", Preis = 40000, NachkaufPreis = 4000, Haltbarkeit = 8000, Gold = 3.2, Radius = 6.5, Abklingzeit = 0.3, Reichweite = 22, UpgradePreis = 10000, Farbe = Color3.fromRGB(70, 200, 140), BrauchtFaehigkeit = "Jadeschmied" },
	{ Id = "Kaiserbohrer", Name = "Kaiserbohrer", Art = "Bohrer", Preis = 150000, NachkaufPreis = 15000, Haltbarkeit = 12000, Gold = 4, Radius = 4.5, Abklingzeit = 0.07, Halten = true, Reichweite = 24, UpgradePreis = 40000, Farbe = Color3.fromRGB(230, 60, 50), BrauchtFaehigkeit = "Kaiserschmied" },
	{ Id = "Drachenhacke", Name = "Drachenhacke", Art = "Spitzhacke", Preis = 1500000, NachkaufPreis = 150000, Haltbarkeit = 20000, Gold = 5, Radius = 8, Abklingzeit = 0.3, Reichweite = 28, UpgradePreis = 300000, Farbe = Color3.fromRGB(200, 30, 40), BrauchtFaehigkeit = "Drachenschmied" },
}

-- Jedes Werkzeug kann man im Werkzeugladen einzeln verbessern (Stufe 0 bis MaxStufe).
-- Pro Stufe: größere Kuhle, kürzere Pause, hält länger. Der Preis steigt mit jeder Stufe.
-- Preis einer Stufe = UpgradePreis des Werkzeugs * PreisFaktor ^ (schon gekaufte Stufen)
GameConfig.WerkzeugUpgrade = {
	MaxStufe = 5,
	PreisFaktor = 1.8,
	Radius = 0.06, -- +6 % Kuhlengröße pro Stufe
	Abklingzeit = -0.06, -- 6 % kürzere Pause pro Stufe
	Haltbarkeit = 0.25, -- hält 25 % länger pro Stufe
	Gold = 0.05, -- jede Stufe: Ziegel bringen 5 % mehr Gold (malgenommen mit dem Gold des Werkzeugs)
}

-- Gold-Faktor durch Werkzeuge: das beste Werkzeug, das man besitzt, mit seiner Upgrade-Stufe.
-- frei = { [WerkzeugId] = true }, stufen = { [WerkzeugId] = Stufe }
function GameConfig.werkzeugGold(frei, stufen)
	local bester = 1
	for _, werkzeug in GameConfig.Werkzeuge do
		if frei[werkzeug.Id] then
			local wert = (werkzeug.Gold or 1) * (1 + GameConfig.WerkzeugUpgrade.Gold) ^ ((stufen or {})[werkzeug.Id] or 0)
			bester = math.max(bester, wert)
		end
	end
	return bester
end

-- Dynamit: kann man im Werkzeugladen immer kaufen, Stange für Stange.
-- In der Grube mit der Taste T auf die Stelle werfen, auf die die Maus zeigt.
GameConfig.Dynamit = {
	Preis = 20, -- Gold pro Stange
	Radius = 8, -- so groß ist das Loch nach der Explosion
	Zuendzeit = 2, -- Sekunden bis zum Knall
	Wurfweite = 45, -- so weit weg darf die Stelle sein
	Taste = Enum.KeyCode.T,
}

-- Was kostet die nächste Upgrade-Stufe dieses Werkzeugs?
function GameConfig.werkzeugUpgradePreis(werkzeug, stufe)
	return math.floor(werkzeug.UpgradePreis * GameConfig.WerkzeugUpgrade.PreisFaktor ^ stufe + 0.5)
end

-- So viele Schläge hält ein Werkzeug auf dieser Upgrade-Stufe (0 = ewig)
-- Hält dieses Werkzeug ewig? (Faust immer, alle anderen, wenn die Abnutzung aus ist)
function GameConfig.werkzeugEwig(werkzeug)
	return werkzeug.Haltbarkeit == 0 or not GameConfig.WerkzeugAbnutzung
end

function GameConfig.werkzeugHaltbarkeit(werkzeug, stufe)
	return math.floor(werkzeug.Haltbarkeit * (1 + GameConfig.WerkzeugUpgrade.Haltbarkeit * (stufe or 0)) + 0.5)
end

-- Werkzeug über seine Id finden, z. B. GameConfig.werkzeug("Schaufel").Radius
function GameConfig.werkzeug(id)
	for _, werkzeug in GameConfig.Werkzeuge do
		if werkzeug.Id == id then
			return werkzeug
		end
	end
	return nil
end

-- Rune über ihre Id finden (siehe GameConfig.Runen in src/shared/SkilltreeConfig.luau)
function GameConfig.rune(id)
	for _, rune in GameConfig.Runen.Liste do
		if rune.Id == id then
			return rune
		end
	end
	return nil
end

-- Was kostet die nächste Stufe dieser Rune auf diesem Werkzeug? (rabatt: 1 = voller Preis)
function GameConfig.runenPreis(werkzeug, rune, stufe, rabatt)
	local r = GameConfig.Runen
	local grund = math.max(r.MinPreis, werkzeug.Preis * r.WerkzeugAnteil) * rune.Preis
	return math.floor(grund * r.PreisFaktor ^ (stufe or 0) * (rabatt or 1) + 0.5)
end

-- Kraft über ihre Id finden (siehe GameConfig.Kraefte in src/shared/SkilltreeConfig.luau)
function GameConfig.kraft(id)
	for _, kraft in GameConfig.Kraefte do
		if kraft.Id == id then
			return kraft
		end
	end
	return nil
end

-- Grundwerte, die nicht vom Werkzeug kommen (Fähigkeiten verändern sie)
GameConfig.Laufen = 16 -- normales Lauftempo in Roblox

-- Skilltree, Runen (Werkzeuge verzaubern) und aktive Kräfte stehen in einer eigenen Datei:
-- src/shared/SkilltreeConfig.luau (dort ist auch erklärt, was jede Wirkung macht).
local SkilltreeConfig = require(script.Parent.SkilltreeConfig)
GameConfig.Skilltree = SkilltreeConfig.Skilltree
GameConfig.Runen = SkilltreeConfig.Runen
GameConfig.Kraefte = SkilltreeConfig.Kraefte
GameConfig.KraftRemote = "KraftNutzen" -- Client -> Server: "Ich löse diese Kraft aus" (Kraefte.server.luau)

-- Upgrades im Laden "Upgrades": mit Gold Stufe für Stufe ausbauen.
-- Anders als der Skilltree werden Upgrades bei einem späteren Rebirth zurückgesetzt.
--   MaxStufe   = höchste Stufe
--   Preis      = Preis für Stufe 1, jede weitere kostet PreisFaktor-mal so viel
--   ProStufe   = Wirkung pro Stufe (gleiche Namen wie bei den Fähigkeiten im Skilltree)
-- Upgrades und Fähigkeiten wirken zusammen: Prozente werden malgenommen, Zahlen addiert.
GameConfig.Upgrades = {
	{ Id = "Rucksack", Name = "Größerer Rucksack", MaxStufe = 30, Preis = 25, PreisFaktor = 1.35, ProStufe = { Tragkraft = 5 } },
	{ Id = "Kiepe", Name = "Lastenkiepe", MaxStufe = 15, Preis = 2000, PreisFaktor = 1.5, AbLevel = 8, ProStufe = { Tragkraft = 10 } },
	-- Wagen-Upgrades: die gibt es NUR beim Wagenhändler (Fahrzeughändler), nicht im Upgrades-Laden.
	-- Sie gelten für alle deine Wagen.
	--   Ladeplatz = +0.05 heißt 5 % mehr Platz   FahrTempo = +0.06 heißt 6 % schneller
	--   FahrAnzug = +0.12 heißt 12 % schneller anfahren und etwas besser lenken
	{ Id = "Laderaum", Station = "Wagenhaendler", Name = "Größere Ladefläche", Text = "Höhere Bordwände: mehr Steine pro Fahrt", MaxStufe = 20, Preis = 300, PreisFaktor = 1.45, AbLevel = 2, ProStufe = { Ladeplatz = 0.05 } },
	{ Id = "Motor", Station = "Wagenhaendler", Name = "Kräftigere Zugtiere", Text = "Besseres Futter: deine Tiere laufen schneller", MaxStufe = 15, Preis = 400, PreisFaktor = 1.5, AbLevel = 3, ProStufe = { FahrTempo = 0.06 } },
	{ Id = "Raeder", Station = "Wagenhaendler", Name = "Eisenbeschlagene Räder", Text = "Schneller anfahren, bremsen und enger lenken", MaxStufe = 10, Preis = 350, PreisFaktor = 1.55, AbLevel = 2, ProStufe = { FahrAnzug = 0.12 } },
	{ Id = "Ofen", Name = "Größerer Schmelzofen", MaxStufe = 12, Preis = 40, PreisFaktor = 1.9, ProStufe = { OfenPlatz = 1 } },
	{ Id = "Griff", Name = "Fester Griff", MaxStufe = 10, Preis = 60, PreisFaktor = 1.7, ProStufe = { Kraft = 0.08 } },
	{ Id = "Schuhe", Name = "Bessere Schuhe", MaxStufe = 8, Preis = 30, PreisFaktor = 1.6, ProStufe = { Laufen = 1 } },
	{ Id = "Werkbank", Name = "Werkbank ausbauen", MaxStufe = 15, Preis = 40, PreisFaktor = 1.6, ProStufe = { ZeitProStein = -0.055 } },
	{ Id = "Kelle", Name = "Bessere Kelle", MaxStufe = 5, Preis = 50, PreisFaktor = 1.8, ProStufe = { ZeitProZiegel = -0.1 } },
	-- Mehr Upgrades (Skilltree-Wirkungen erklärt in src/shared/SkilltreeConfig.luau)
	{ Id = "Sprungfedern", Name = "Sprungfedern", MaxStufe = 5, Preis = 150, PreisFaktor = 1.8, AbLevel = 4, ProStufe = { Springen = 1 } },
	{ Id = "Amulett", Name = "Glücksamulett", MaxStufe = 10, Preis = 250, PreisFaktor = 1.6, AbLevel = 5, ProStufe = { Funde = 0.1 } },
	{ Id = "Pulverfass", Name = "Pulverfass", MaxStufe = 8, Preis = 400, PreisFaktor = 1.7, AbLevel = 7, ProStufe = { DynamitRadius = 0.08 } },
	{ Id = "Waage", Name = "Händlerwaage", MaxStufe = 10, Preis = 300, PreisFaktor = 1.6, AbLevel = 6, ProStufe = { FundWert = 0.1 } },
	{ Id = "Zwillingshammer", Name = "Zwillingshammer", MaxStufe = 10, Preis = 3000, PreisFaktor = 1.7, AbLevel = 14, ProStufe = { Doppelschlag = 0.01 } },
	{ Id = "Goldwaage", Name = "Goldene Waage", MaxStufe = 20, Preis = 8000, PreisFaktor = 1.55, AbRebirth = 1, ProStufe = { Gold = 0.03 } },
	{ Id = "Kraftelixier", Name = "Kraftelixier", MaxStufe = 10, Preis = 5000, PreisFaktor = 1.7, AbRebirth = 1, ProStufe = { KraftDauer = 0.05 } },
	{ Id = "Kaiserrucksack", Name = "Kaiserlicher Rucksack", MaxStufe = 25, Preis = 20000, PreisFaktor = 1.4, AbRebirth = 2, ProStufe = { Tragkraft = 10 } },

	-- Upgrades in der Werkstatt: Die kauft man direkt an der Station (nicht im Upgrades-Laden).
	--   ZeitSchmelzen/ZeitFormen/ZeitAbkuehlen/ZeitVeredeln = -0.07 heißt dieser Schritt 7 % kürzer
	--   Blasebalg = +0.1 heißt jeder Tipp heizt 10 % mehr    VeredelGold = +0.05 heißt veredelte Ziegel +5 % Gold
	{ Id = "Blasebalg", Station = "Ofen", Name = "Größerer Blasebalg", MaxStufe = 10, Preis = 30, PreisFaktor = 1.6, ProStufe = { Blasebalg = 0.12, ZeitSchmelzen = -0.05 } },
	{ Id = "Presse", Station = "Presse", Name = "Stärkere Presse", MaxStufe = 10, Preis = 30, PreisFaktor = 1.6, ProStufe = { ZeitFormen = -0.07 } },
	{ Id = "Kuehlung", Station = "Kuehlbecken", Name = "Eiskaltes Wasser", MaxStufe = 10, Preis = 40, PreisFaktor = 1.6, ProStufe = { ZeitAbkuehlen = -0.07 } },
	{ Id = "Feinschliff", Station = "Veredelung", Name = "Meisterliche Veredelung", MaxStufe = 10, Preis = 80, PreisFaktor = 1.7, ProStufe = { ZeitVeredeln = -0.05, VeredelGold = 0.05 } },

	-- Upgrades im Arbeiterlager (für die Mitarbeiter, siehe GameConfig.Mitarbeiter)
	--   HauerTempo = +0.15 heißt Steinhauer 15 % schneller   HauerLage = +1 heißt eine Lage tiefer (seltenere Steine)
	--   TraegerLadung = +10 Steine pro Fahrt                 TraegerTempo = +0.12 heißt Träger 12 % schneller
	--   LagerGroesse = +100 Platz im Steinlager
	{ Id = "Hacken", Station = "Arbeiterlager", Name = "Bessere Hacken", Text = "Steinhauer arbeiten schneller", MaxStufe = 10, Preis = 8000, PreisFaktor = 1.5, ProStufe = { HauerTempo = 0.15 } },
	{ Id = "Tiefer", Station = "Arbeiterlager", Name = "Tiefer graben", Text = "Steinhauer finden seltenere Steine", MaxStufe = 7, Preis = 20000, PreisFaktor = 1.8, ProStufe = { HauerLage = 1 } },
	{ Id = "Karren", Station = "Arbeiterlager", Name = "Größere Körbe", Text = "Träger nehmen mehr Steine mit", MaxStufe = 10, Preis = 10000, PreisFaktor = 1.5, ProStufe = { TraegerLadung = 10 } },
	{ Id = "Schritte", Station = "Arbeiterlager", Name = "Flinke Träger", Text = "Träger laufen schneller", MaxStufe = 8, Preis = 12000, PreisFaktor = 1.5, ProStufe = { TraegerTempo = 0.12 } },
	{ Id = "Steinlager", Station = "Arbeiterlager", Name = "Größeres Steinlager", Text = "Mehr Platz im Steinlager", MaxStufe = 10, Preis = 6000, PreisFaktor = 1.5, ProStufe = { LagerGroesse = 100 } },

	-- Upgrades in der Fabrik (siehe GameConfig.Fabrik). Kaufen kann man sie im Fabrik-Fenster,
	-- das man überall mit der Taste K (Handy: Knopf "Fabrik") öffnen kann.
	-- Fabrik-Upgrades wirken exponentiell (siehe GameConfig.FabrikWachstum), darum steigen ihre Preise auch stark.
	--   Gruppe = dieses Upgrade macht alle Maschinen dieser Gruppe größer (mehr Steine gleichzeitig)
	{ Id = "Baender", Station = "Fabrik", Name = "Schnellere Bänder", Text = "Fließbänder laufen 15 % schneller (jede Stufe)", MaxStufe = 10, Preis = 20000, PreisFaktor = 1.8, ProStufe = {} },
	{ Id = "Motoren", Station = "Fabrik", Name = "Stärkere Motoren", Text = "Alle Maschinen arbeiten 15 % schneller (jede Stufe)", MaxStufe = 12, Preis = 25000, PreisFaktor = 1.9, ProStufe = {} },
	{ Id = "Paletten", Station = "Fabrik", Name = "Größere Paletten", Text = "Doppelt so viele Steine pro Palette (jede Stufe). Lohnt sich, wenn die Maschinen mehr auf einmal schaffen.", MaxStufe = 10, Preis = 30000, PreisFaktor = 2.3, ProStufe = {} },
	{ Id = "Fabriklager", Station = "Fabrik", Name = "Größeres Fabriklager", Text = "Doppelt so viel Platz für Rohsteine (jede Stufe)", MaxStufe = 10, Preis = 15000, PreisFaktor = 2.1, ProStufe = {} },
	{ Id = "OfenKammer", Station = "Fabrik", Gruppe = "Ofen", Name = "Größere Brennkammer", Text = "Alle Öfen schmelzen 50 % mehr Steine gleichzeitig (jede Stufe)", MaxStufe = 8, Preis = 30000, PreisFaktor = 2.0, ProStufe = {} },
	{ Id = "PresseFormen", Station = "Fabrik", Gruppe = "Presse", Name = "Mehr Pressformen", Text = "Alle Pressen formen 50 % mehr Ziegel gleichzeitig (jede Stufe)", MaxStufe = 8, Preis = 30000, PreisFaktor = 2.0, ProStufe = {} },
	{ Id = "KuehlerBecken", Station = "Fabrik", Gruppe = "Kuehler", Name = "Größere Kühlbecken", Text = "Alle Kühler kühlen 50 % mehr Ziegel gleichzeitig (jede Stufe)", MaxStufe = 8, Preis = 30000, PreisFaktor = 2.0, ProStufe = {} },
	{ Id = "PolierScheiben", Station = "Fabrik", Gruppe = "Polierer", Name = "Mehr Polierscheiben", Text = "Poliermaschinen polieren 50 % mehr Ziegel gleichzeitig (jede Stufe)", MaxStufe = 8, Preis = 120000, PreisFaktor = 2.0, ProStufe = {} },
	{ Id = "ZauberRunen", Station = "Fabrik", Gruppe = "Zauberer", Name = "Stärkere Runen", Text = "Zaubermaschinen verzaubern 50 % mehr Ziegel gleichzeitig (jede Stufe)", MaxStufe = 8, Preis = 350000, PreisFaktor = 2.0, ProStufe = {} },
}

-- Wie stark jede Stufe der Fabrik-Upgrades wirkt (malgenommen, also exponentiell)
GameConfig.FabrikWachstum = {
	Baender = 0.85, -- Bandzeit mal 0,85 pro Stufe (15 % schneller)
	Motoren = 0.85, -- Maschinenzeit mal 0,85 pro Stufe
	Kammer = 1.5, -- Kapazität (Steine gleichzeitig) mal 1,5 pro Stufe der Gruppen-Upgrades
	Paletten = 2, -- Steine pro Palette mal 2 pro Stufe
	Lager = 2, -- Fabriklager mal 2 pro Stufe
}

-- Das Upgrade, das man an dieser Werkstatt-Station kaufen kann (oder nil)
function GameConfig.stationsUpgrade(stationId)
	for _, upgrade in GameConfig.Upgrades do
		if upgrade.Station == stationId then
			return upgrade
		end
	end
	return nil
end

function GameConfig.upgrade(id)
	for _, upgrade in GameConfig.Upgrades do
		if upgrade.Id == id then
			return upgrade
		end
	end
	return nil
end

-- Was kostet die nächste Stufe, wenn das Upgrade schon auf "stufe" ist?
function GameConfig.upgradePreis(upgrade, stufe)
	return math.floor(upgrade.Preis * upgrade.PreisFaktor ^ stufe + 0.5)
end

----------------------------------------------------------------------
-- Level: steigt mit jedem Ziegel, den man in die Mauer setzt (zählt für immer, auch nach Rebirth).
-- Jeder Level-Aufstieg gibt Skillpunkte. Skillpunkte kann man NICHT mehr mit Gold kaufen.
-- Manche Fahrzeuge, Upgrades und Fähigkeiten gibt es erst ab einem bestimmten Level (AbLevel).
--   Ziegel für Level L = Basis * (L - 1) ^ Exponent
--   Beispiel mit Basis 15, Exponent 1.6: Level 2 = 15 Ziegel, Level 10 = 505, Level 20 = 1667
----------------------------------------------------------------------
GameConfig.Level = {
	Basis = 15,
	Exponent = 1.6,
	PunkteProLevel = 1, -- Skillpunkte bei jedem Level-Aufstieg
	BonusAlle = 5, -- alle so viele Level gibt es Extra-Punkte ...
	BonusPunkte = 1, -- ... so viele
	MaxLevel = 200,
}

-- So viele gesetzte Ziegel braucht man für dieses Level
function GameConfig.ziegelFuerLevel(level)
	if level <= 1 then
		return 0
	end
	local l = GameConfig.Level
	return math.floor(l.Basis * (level - 1) ^ l.Exponent)
end

-- Welches Level hat man mit so vielen gesetzten Ziegeln?
function GameConfig.levelAus(ziegel)
	local level = 1
	while level < GameConfig.Level.MaxLevel and ziegel >= GameConfig.ziegelFuerLevel(level + 1) do
		level += 1
	end
	return level
end

-- Skillpunkte für den Aufstieg auf dieses Level
function GameConfig.punkteFuerLevel(level)
	local l = GameConfig.Level
	return l.PunkteProLevel + (if level % l.BonusAlle == 0 then l.BonusPunkte else 0)
end

-- So viele Steine passen in den Schmelzofen (stufe = Stufe des Upgrades "Ofen")
function GameConfig.ofenPlatz(stufe)
	return GameConfig.Verarbeitung.OfenPlatz * 2 ^ (stufe or 0)
end

-- Fähigkeit über ihre Id finden
function GameConfig.faehigkeit(id)
	for _, faehigkeit in GameConfig.Skilltree.Faehigkeiten do
		if faehigkeit.Id == id then
			return faehigkeit
		end
	end
	return nil
end

-- Was kostet der nächste Skillpunkt, wenn man schon "gekauft" Punkte gekauft hat?
function GameConfig.skillpunktPreis(gekauft)
	local baum = GameConfig.Skilltree
	return math.floor(baum.PunktPreis * baum.PunktPreisFaktor ^ gekauft + 0.5)
end

-- Rebirth: Wenn die Mauer lang genug ist und du genug Ziegel selbst gesetzt hast, kannst du am
-- Rebirth-Altar neben der Mauer neu anfangen. Der Rebirth kostet außerdem Gold (eine Opfergabe).
-- Zurückgesetzt werden: Gold, Steine, Ziegel, Funde, Werkstatt, Werkzeuge, Upgrades und die Mauer.
-- Es bleiben: Skilltree (mit allen Skillpunkten), Fahrzeuge, Steinbrüche und die Zahl der Rebirths.
-- Jeder Rebirth wird teurer, wirkt aber auch stärker, und er schaltet Neues frei
-- (alles mit AbRebirth im Skilltree, bei Upgrades und Werkzeugen; siehe GameConfig.rebirthFreischaltungen).
GameConfig.Rebirth = {
	-- Gold pro Ziegel: Jeder Rebirth legt mehr drauf als der davor:
	-- 1. Rebirth +50 %, 2. +75 %, 3. +100 %, ... (zusammen: x1,5, x2,25, x3,25, x4,5, x6, ...)
	GoldBonusErster = 0.5,
	GoldBonusPlus = 0.25,
	-- Kaiserlicher Segen: Jeder Rebirth macht dich auch schneller, und jeder spätere noch mehr.
	-- Nach r Rebirths: Tragkraft + TragkraftProRebirth * (1 + 2 + ... + r), Werkstatt mal
	-- (1 - WerkstattProRebirth) ^ r, Lauftempo + LaufenProRebirth * r (siehe GameConfig.rebirthWirkung)
	TragkraftProRebirth = 15,
	WerkstattProRebirth = 0.08,
	LaufenProRebirth = 1,
	-- Skillpunkte geschenkt: beim 1. Rebirth 3, beim 2. Rebirth 4, beim 3. Rebirth 5, ...
	SkillpunkteProRebirth = 3,
	SkillpunkteMehrProRebirth = 1,
	-- Bedingungen für den nächsten Rebirth (r = so viele Rebirths hat man schon):
	--   Mauer:  Abschnitte = ZielAbschnitte * ZielFaktor ^ r   (10, 18, 31, 54, 94, 164, ...)
	--   Ziegel: so viele Ziegel musst du seit dem letzten Rebirth selbst gesetzt haben
	--           (Abschnitte * Ziegel pro Abschnitt * ZielZiegelAnteil)
	--   Gold:   GoldPreis * GoldPreisFaktor ^ r   (50.000, 400.000, 3,2 Mio., 25,6 Mio., ...), wird beim Rebirth bezahlt
	ZielAbschnitte = 10,
	ZielFaktor = 1.75,
	ZielZiegelAnteil = 1,
	GoldPreis = 50000,
	GoldPreisFaktor = 8,
	AltarPosition = Vector3.new(412, 0, -50), -- hier steht der Altar (neben dem Anfang der Mauer)
}

-- So viele fertige Abschnitte braucht man für den nächsten Rebirth
function GameConfig.rebirthZiel(rebirths)
	local r = GameConfig.Rebirth
	return math.floor(r.ZielAbschnitte * r.ZielFaktor ^ (rebirths or 0) + 0.5)
end

-- So viele Ziegel muss man seit dem letzten Rebirth selbst gesetzt haben
function GameConfig.rebirthZiegel(rebirths)
	local s = GameConfig.MauerStrecke
	local proAbschnitt = s.LaengeInZiegeln * s.HoeheInZiegeln * s.DickeInZiegeln
	return math.floor(GameConfig.rebirthZiel(rebirths) * proAbschnitt * GameConfig.Rebirth.ZielZiegelAnteil + 0.5)
end

-- So viel Gold kostet der nächste Rebirth
function GameConfig.rebirthPreis(rebirths)
	local r = GameConfig.Rebirth
	return math.floor(r.GoldPreis * r.GoldPreisFaktor ^ (rebirths or 0) + 0.5)
end

-- Skillpunkte für diesen Rebirth (nummer = der wievielte Rebirth seit dem Prestige, ab 1)
function GameConfig.rebirthSkillpunkte(nummer)
	local r = GameConfig.Rebirth
	return r.SkillpunkteProRebirth + math.max(0, (nummer or 1) - 1) * r.SkillpunkteMehrProRebirth
end

-- Gold-Faktor nur aus den Rebirths (ohne Prestige)
function GameConfig.rebirthGoldFaktor(rebirths)
	local r = GameConfig.Rebirth
	local faktor = 1
	for i = 1, (rebirths or 0) do
		faktor += r.GoldBonusErster + r.GoldBonusPlus * (i - 1)
	end
	return faktor
end

-- Kaiserlicher Segen nach so vielen Rebirths: Wirkung wie bei Fähigkeiten,
-- z. B. { Tragkraft = 45, ZeitProStein = -0.15, Laufen = 2 } nach 2 Rebirths
function GameConfig.rebirthWirkung(rebirths)
	local r = GameConfig.Rebirth
	local n = rebirths or 0
	if n <= 0 then
		return {}
	end
	return {
		Tragkraft = r.TragkraftProRebirth * n * (n + 1) / 2,
		ZeitProStein = (1 - r.WerkstattProRebirth) ^ n - 1,
		Laufen = r.LaufenProRebirth * n,
	}
end

-- Was schaltet dieser Rebirth frei? (rebirthsGesamt = Zahl nach dem Rebirth, z. B. 1 für den ersten)
-- Gibt eine Liste von Texten zurück, z. B. { "Fähigkeit: Vorarbeiter (Betrieb)", "Werkzeug: Jadehacke" }
function GameConfig.rebirthFreischaltungen(rebirthsGesamt)
	local liste = {}
	for _, zweig in GameConfig.Skilltree.Zweige do
		if zweig.AbRebirth == rebirthsGesamt then
			table.insert(liste, "Neuer Skilltree-Reiter: " .. zweig.Name)
		end
	end
	local zweigName = {}
	for _, zweig in GameConfig.Skilltree.Zweige do
		zweigName[zweig.Id] = zweig.Name
	end
	for _, f in GameConfig.Skilltree.Faehigkeiten do
		if f.AbRebirth == rebirthsGesamt then
			table.insert(liste, "Fähigkeit: " .. f.Name .. " (" .. (zweigName[f.Zweig] or f.Zweig) .. ")")
		end
	end
	for _, w in GameConfig.Werkzeuge do
		local f = w.BrauchtFaehigkeit and GameConfig.faehigkeit(w.BrauchtFaehigkeit)
		if f and f.AbRebirth == rebirthsGesamt then
			table.insert(liste, "Werkzeug: " .. w.Name)
		end
	end
	for _, u in GameConfig.Upgrades do
		if u.AbRebirth == rebirthsGesamt then
			table.insert(liste, "Upgrade: " .. u.Name)
		end
	end
	for _, b in GameConfig.Steinbrueche or {} do
		if b.BrauchtRebirths == rebirthsGesamt then
			table.insert(liste, "Steinbruch: " .. b.Name)
		end
	end
	return liste
end

-- Kaisersiegel: Bei jedem Rebirth bekommt man Kaisersiegel. Damit kauft man am Rebirth-Altar
-- (Reiter "Siegel-Laden") Boni, die bei jedem Rebirth bleiben. Erst ein Prestige setzt sie zurück.
-- Siegel pro Rebirth = SiegelBasis + SiegelProExtraAbschnitt * (Abschnitte über dem Ziel),
-- mal (1 + Prestige * Prestige.SiegelBonusProPrestige). Wer länger baut, bekommt also mehr.
-- Die große Szene (src/client/Verwandlung.client.luau), Zeiten in Sekunden.
--   Blitz = dann zerspringt der Kristall, und der Server setzt alles zurück
--   Dauer = so lange geht die ganze Szene
GameConfig.Rebirth.Verwandlung = { Blitz = 5, Dauer = 9 }
-- Hier steht die Figur dabei: vor dem Altar, Blick nach Süden (relativ zum Altar)
GameConfig.Rebirth.BuehneVersatz = Vector3.new(0, 3, 15)

GameConfig.Rebirth.SiegelBasis = 3
GameConfig.Rebirth.SiegelProExtraAbschnitt = 1

-- Die Boni im Siegel-Laden. Wirkung pro Stufe (gleiche Namen wie bei Skilltree und Upgrades):
--   StartGold   = so viel Gold hat man direkt nach jedem Rebirth
--   WerkzeugeBehalten = 1 heißt: freigeschaltete Werkzeuge bleiben beim Rebirth (Upgrades nicht)
-- Preis für Stufe 1 = Preis, jede weitere Stufe kostet PreisPlus Siegel mehr.
GameConfig.SiegelBoni = {
	{ Id = "Startkapital", Name = "Startkapital", MaxStufe = 5, Preis = 2, PreisPlus = 1, ProStufe = { StartGold = 250 }, Text = "+250 Gold direkt nach jedem Rebirth" },
	{ Id = "Kaisergold", Name = "Kaisergold", MaxStufe = 5, Preis = 3, PreisPlus = 2, ProStufe = { Gold = 0.1 }, Text = "+10 % Gold pro Ziegel" },
	{ Id = "Lastesel", Name = "Lastesel", MaxStufe = 5, Preis = 2, PreisPlus = 1, ProStufe = { Tragkraft = 10 }, Text = "+10 Steine Tragkraft" },
	{ Id = "FlinkeHaende", Name = "Flinke Hände", MaxStufe = 5, Preis = 3, PreisPlus = 2, ProStufe = { Abklingzeit = -0.05 }, Text = "5 % kürzere Pause zwischen Schlägen" },
	{ Id = "Meisterbrenner", Name = "Meisterbrenner", MaxStufe = 5, Preis = 3, PreisPlus = 2, ProStufe = { ZeitProStein = -0.06 }, Text = "Werkstatt 6 % schneller" },
	{ Id = "Schatzsucher", Name = "Schatzsucher", MaxStufe = 3, Preis = 2, PreisPlus = 2, ProStufe = { Funde = 0.15 }, Text = "+15 % öfter Funde in der Grube" },
	{ Id = "Werkzeugerbe", Name = "Werkzeug-Erbe", MaxStufe = 1, Preis = 10, PreisPlus = 0, ProStufe = { WerkzeugeBehalten = 1 }, Text = "Freigeschaltete Werkzeuge bleiben beim Rebirth (ganz neu, ohne Upgrades)" },
}

function GameConfig.siegelBonus(id)
	for _, bonus in GameConfig.SiegelBoni do
		if bonus.Id == id then
			return bonus
		end
	end
	return nil
end

-- Was kostet Stufe (stufe + 1) dieses Bonus?
function GameConfig.siegelPreis(bonus, stufe)
	return bonus.Preis + bonus.PreisPlus * stufe
end

-- Verzauberungsstufen: nur ein Name und eine Farbe für die Anzeige, je nach Zahl der Rebirths
GameConfig.Verzauberungsstufen = {
	{ Ab = 0, Name = "Gewöhnliche Steine", Farbe = Color3.fromRGB(170, 160, 150) },
	{ Ab = 1, Name = "Bronze-Zauber", Farbe = Color3.fromRGB(205, 127, 50) },
	{ Ab = 3, Name = "Silber-Zauber", Farbe = Color3.fromRGB(200, 205, 215) },
	{ Ab = 6, Name = "Gold-Zauber", Farbe = Color3.fromRGB(255, 200, 60) },
	{ Ab = 10, Name = "Jade-Zauber", Farbe = Color3.fromRGB(80, 210, 140) },
	{ Ab = 15, Name = "Drachen-Zauber", Farbe = Color3.fromRGB(230, 60, 60) },
}

function GameConfig.verzauberungsstufe(rebirths)
	local beste = GameConfig.Verzauberungsstufen[1]
	for _, stufe in GameConfig.Verzauberungsstufen do
		if (rebirths or 0) >= stufe.Ab then
			beste = stufe
		end
	end
	return beste
end

-- Prestige: die Stufe über dem Rebirth. Nach genug Rebirths kann man am Altar Prestige machen.
-- Zurückgesetzt wird alles, was ein Rebirth zurücksetzt, und dazu: die Rebirths (die Verzauberung
-- fängt wieder bei x1 an), die Kaisersiegel und alle Siegel-Boni.
-- Es bleiben: Skilltree mit Skillpunkten, Fahrzeuge, freigeschaltete Steinbrüche, Fabrik.
-- Dafür gibt es für immer: mehr Gold, mehr Siegel pro Rebirth, Skillpunkte, einen Titel
-- über dem Kopf und eine leuchtende Aura in der Farbe deiner Prestige-Stufe.
GameConfig.Prestige = {
	ZielRebirths = 6, -- so viele Rebirths braucht das erste Prestige ...
	MehrRebirthsProPrestige = 1, -- ... und jedes weitere so viele mehr (6, 7, 8, ...)
	GoldBonusProPrestige = 1.5, -- Gold pro Ziegel mal (1 + Prestige * 1,5): x2,5, x4, x5,5, ...
	SiegelBonusProPrestige = 0.5, -- +50 % Kaisersiegel pro Rebirth für jedes Prestige
	SkillpunkteProPrestige = 5,
	Verwandlung = { Blitz = 6.5, Dauer = 11.5 }, -- wie GameConfig.Rebirth.Verwandlung, nur größer
	Titel = {
		{ Name = "Baumeister", Farbe = Color3.fromRGB(120, 200, 255) },
		{ Name = "Mandarin", Farbe = Color3.fromRGB(90, 230, 150) },
		{ Name = "General", Farbe = Color3.fromRGB(255, 170, 60) },
		{ Name = "Kanzler", Farbe = Color3.fromRGB(255, 90, 90) },
		{ Name = "Kaiser", Farbe = Color3.fromRGB(255, 215, 0) },
	},
}

function GameConfig.prestigeZiel(prestige)
	local p = GameConfig.Prestige
	return p.ZielRebirths + (prestige or 0) * p.MehrRebirthsProPrestige
end

-- Titel und Farbe für diese Prestige-Stufe (ab der letzten bleibt es beim höchsten Titel)
function GameConfig.prestigeTitel(prestige)
	if (prestige or 0) <= 0 then
		return nil
	end
	local liste = GameConfig.Prestige.Titel
	return liste[math.min(prestige, #liste)]
end

-- Gold-Faktor aus Rebirths und Prestige zusammen
function GameConfig.verzauberungsFaktor(rebirths, prestige)
	return GameConfig.rebirthGoldFaktor(rebirths) * (1 + (prestige or 0) * GameConfig.Prestige.GoldBonusProPrestige)
end

-- So viele Kaisersiegel gibt ein Rebirth mit dieser Mauer
function GameConfig.siegelFuerRebirth(abschnitte, ziel, prestige)
	local r = GameConfig.Rebirth
	local extra = math.max(0, (abschnitte or 0) - (ziel or 0))
	local menge = (r.SiegelBasis + extra * r.SiegelProExtraAbschnitt) * (1 + (prestige or 0) * GameConfig.Prestige.SiegelBonusProPrestige)
	return math.floor(menge)
end

-- Spielstand speichern (DataStore): Gold, Inventar, Funde, Mauer und Spieler-Werte.
-- Gespeichert wird beim Verlassen, beim Herunterfahren des Servers und zwischendurch automatisch.
-- In Roblox Studio klappt das nur, wenn das Spiel veröffentlicht ist und unter
-- Spieleinstellungen -> Sicherheit "Studio-Zugriff auf API-Dienste" eingeschaltet ist.
GameConfig.DataStore = {
	Name = "Spielstand", -- Name des Speichers bei Roblox
	Version = 2, -- Version hochzählen = alle fangen mit einem leeren Spielstand neu an (alte Daten bleiben liegen)
	AutoSpeichernSekunden = 120, -- alle so viele Sekunden zwischendurch speichern (0 = nur beim Verlassen)
	InStudioSpeichern = true, -- false = in Studio nichts laden und speichern (jeder Test startet leer)
	-- true = Studio hat eigene Spielstände und Bestenlisten. Tests in Studio können dann keine echten
	-- Spielstände mehr verändern. false = Studio benutzt die echten Daten (nur wenn man sie wirklich braucht!)
	StudioEigenerSpeicher = true,
	VersucheProZugriff = 5, -- so oft wird ein Speicherzugriff probiert, wenn Roblox gerade gestört ist
	-- Ein Spielstand gehört immer nur einem Server gleichzeitig. Ist er noch auf einem anderen Server
	-- offen, wartet das Laden höchstens so lange und übernimmt ihn dann (der andere ist wohl abgestürzt).
	SperreWartenSekunden = 40,
}

-- Name eines Speichers bei Roblox, z. B. speicherName("Spielstand") -> "Spielstand_v2"
-- (in Studio "Spielstand_v2_Studio", siehe StudioEigenerSpeicher)
function GameConfig.speicherName(basis)
	local e = GameConfig.DataStore
	local studio = e.StudioEigenerSpeicher and game:GetService("RunService"):IsStudio()
	return basis .. "_v" .. e.Version .. (if studio then "_Studio" else "")
end

-- Bestenlisten über alle Server (siehe src/server/Bestenliste.luau).
-- Ehrentafeln stehen auf dem Stadtplatz vor der Werkstatt und im Kasino.
-- Die Listen fangen neu an, wenn GameConfig.DataStore.Version hochgezählt wird.
GameConfig.Bestenliste = {
	Plaetze = 10, -- so viele Namen stehen auf jeder Tafel
	LesenSekunden = 60, -- so oft holt der Server die besten Spieler aller Server
	SchreibenSekunden = 120, -- so oft schreibt er die Zahlen seiner Spieler hinein (und beim Verlassen)
	TafelSekunden = 5, -- so oft werden die Tafeln mit den Spielern dieses Servers aufgefrischt
	Listen = {
		{ Id = "Gold", Titel = "Reichste Baumeister", Untertitel = "Verdientes Gold insgesamt", Einheit = "Gold", Zeichen = "金" },
		{ Id = "Mauer", Titel = "Längste Mauer", Untertitel = "Gebaute Mauer insgesamt (alle Rebirths)", Einheit = "m", Zeichen = "城" },
		-- Hängt im Kasino. "Kasino" gibt es nur, wenn GameConfig.Kasino.Spielbar an ist, sonst "Steine".
		{ Id = "Kasino", Titel = "Glückspilze", Untertitel = "Größter Gewinn in einem Kasino-Spiel", Einheit = "Gold", Zeichen = "福", KasinoSpielbar = true },
		{ Id = "Steine", Titel = "Fleißigste Bergleute", Untertitel = "Abgebaute Steine insgesamt", Einheit = "Steine", Zeichen = "石", KasinoSpielbar = false },
	},
	-- Stadtplatz: Versatz von der Mitte der Werkstatt (GameConfig.Zonen.Verarbeitung), Schrift nach Süden
	Stadtplatz = {
		{ Liste = "Gold", Versatz = Vector3.new(-27, 0.2, 29) },
		{ Liste = "Mauer", Versatz = Vector3.new(27, 0.2, 29) },
	},
	-- Kasino: an der Rückwand, X = von der Tür aus gesehen (minus = links)
	Kasino = { X = -17, WandAbstand = 0.85, HausHoehe = 14 },
}

-- Nur zum Testen in Roblox Studio (im veröffentlichten Spiel gilt das nie):
GameConfig.Test = {
	UnendlichTragen = false, -- true = unendlich großer Rucksack, false = normale Tragkraft (zum Ein- und Ausschalten gibt es auch den Testmodus, Taste P)
	GoldTaste = true, -- true = mit der Taste H bekommst du Gold (zum Testen der Läden)
	GoldMenge = 100000, -- so viel Gold gibt die Taste H
	RebirthOhneMauer = true, -- true = Rebirth geht in Studio auch, wenn die Mauer noch nicht lang genug ist
	PrestigeOhneRebirths = true, -- true = Prestige geht in Studio auch ohne genug Rebirths
}

----------------------------------------------------------------------
-- Automatisierung, Teil 1: Mitarbeiter
----------------------------------------------------------------------
-- Im Arbeiterlager am Steinbruch stellt man Mitarbeiter ein (erst nach der Fähigkeit
-- "Vorarbeiter" im Skilltree, Zweig "Betrieb"). Sie arbeiten von selbst, auch wenn du woanders bist:
--   Steinhauer: hauen am Rand der Grube Steine ab und legen sie ins Steinlager.
--               Aus dem Steinlager kannst du die Steine auch selbst nehmen ("Steine nehmen").
--   Träger:     bringen Steine in Körben an einer Schulterstange vom Steinlager zur Fabrik (ins Fabriklager).
-- Die Upgrades für die Mitarbeiter stehen bei GameConfig.Upgrades (die mit Station = "Arbeiterlager").
--   Preis       = Preis für den ersten Mitarbeiter, jeder weitere kostet PreisFaktor-mal so viel
--   Max         = so viele kann man höchstens einstellen
-- Ein Rebirth entlässt alle Mitarbeiter und leert die Lager. Die Fabrik mit ihren Maschinen bleibt.
GameConfig.Mitarbeiter = {
	BrauchtFaehigkeit = "Vorarbeiter",
	Arten = {
		{ Id = "Steinhauer", Name = "Steinhauer", Preis = 25000, PreisFaktor = 1.35, Max = 10, Farbe = Color3.fromRGB(190, 90, 60), Text = "Haut Steine in deinem besten Steinbruch und legt sie ins Steinlager." },
		{ Id = "Traeger", Name = "Träger", Preis = 30000, PreisFaktor = 1.4, Max = 8, Farbe = Color3.fromRGB(70, 130, 190), Text = "Trägt Steine in zwei Körben vom Steinlager zur Fabrik." },
	},
	SteineProMinute = 20, -- so viele Steine haut ein Steinhauer pro Minute (ohne Upgrades)
	TraegerLadung = 40, -- so viele Steine nimmt ein Träger pro Fahrt mit
	TraegerTempo = 24, -- so schnell läuft ein Träger (Studs pro Sekunde, Spieler: 16)
	LagerGroesse = 200, -- so viele Steine passen ins Steinlager am Steinbruch
	-- Während du nicht im Spiel bist, arbeiten Mitarbeiter und Fabrik weiter, aber höchstens so lange.
	-- Beim Wiederkommen zeigt ein Fenster, was in der Zeit passiert ist.
	OfflineMaxSekunden = 3 * 60 * 60, -- 3 Stunden
}

function GameConfig.mitarbeiterArt(id)
	for _, art in GameConfig.Mitarbeiter.Arten do
		if art.Id == id then
			return art
		end
	end
	return nil
end

-- Was kostet der nächste Mitarbeiter, wenn man schon "anzahl" davon hat?
function GameConfig.mitarbeiterPreis(art, anzahl)
	return math.floor(art.Preis * art.PreisFaktor ^ anzahl + 0.5)
end

----------------------------------------------------------------------
-- Automatisierung, Teil 2: die Fabrik
----------------------------------------------------------------------
-- Eine große Halle zwischen Stadt und Mauer. Man kauft sie einmal (nach der Fähigkeit
-- "Fabrikant"), dann kauft man Maschinen und Fließbänder und stellt sie selbst auf ein Raster.
-- Die Steine kommen links aus der Steinannahme (aus dem Fabriklager) und müssen rechts
-- in der Ziegelkiste ankommen. Dazwischen baust du die Strecke: Fließbänder und Maschinen.
-- Eine Maschine verarbeitet nur, was zu ihr passt (z. B. der Ofen nur Steine), alles andere
-- schiebt sie einfach weiter. Die Reihenfolge muss also stimmen:
--   Stein -> Schmelzofen -> Formpresse -> Kühler -> Ziegel (-> Poliermaschine / Zaubermaschine)
-- Kommt etwas Unfertiges in der Ziegelkiste an, geht es als Rohstein zurück ins Fabriklager.
-- Ohne Minispiele, dafür von ganz allein. Fertige Ziegel holt man an der Fabrik ab.
--   Zelle   = Größe eines Rasterfelds (Studs)     Breite/Tiefe = so viele Felder hat das Raster
--   Reihe   = in dieser Reihe (von Norden gezählt) liegen Steinannahme und Ziegelkiste
--   BandZeit = Sekunden, bis eine Palette ein Feld weiter ist (ohne Upgrades)
--   Stapel  = so viele Steine liegen auf einer Palette (ohne Upgrades)
--   Maschinen: Von = was hineinkommt, Zu = was herauskommt
--     Zeit        = Sekunden für einen Durchgang
--     Kapazitaet  = so viele Steine schafft die Maschine in einem Durchgang (ohne Upgrades).
--                   Eine Palette mit mehr Steinen braucht mehrere Durchgänge: 5 Steine in einem
--                   Ofen mit Kapazität 2 = 3 Durchgänge. Die Upgrades mit "Gruppe" machen sie größer.
--     Gruppe      = Maschinen derselben Gruppe machen dasselbe (Schmelzofen, Hochofen, Drachenofen)
--                   und teilen sich die Kapazitäts-Upgrades. Bessere Stufen gibt es erst ab Level (AbLevel).
--     Bau         = welches Modell gebaut wird (in Fabrik.server.luau), Stufe = 1, 2, 3 (Schmuck am Modell)
GameConfig.Fabrik = {
	-- Jede Parzelle hat ihre eigene Fabrikhalle (GameConfig.fabrikMitte): alle stehen in einer Reihe
	-- zwischen Stadt und Mauer bei X = HallenX, jede auf der Höhe ihrer Parzelle (Z = parzelleZ + VersatzZ).
	-- Vor dem Tor (Nordwand) führt eine Zufahrt nach Osten zur Sammelstraße an der Mauer.
	HallenX = 270,
	VersatzZ = 8, -- etwas nach Süden: die Zufahrt von Halle 4 liegt so nicht auf den Fahnen an der Hauptstraße
	Preis = 150000,
	BrauchtFaehigkeit = "Fabrikant",
	Zelle = 6,
	Breite = 8,
	Tiefe = 14, -- so viele Reihen hat die Halle ganz ausgebaut (siehe Ausbau)
	Reihe = 3,
	BandZeit = 1.2,
	Stapel = 5,
	LagerGroesse = 500, -- so viele Rohsteine passen ins Fabriklager
	Reichweite = 12, -- so nah muss man am Fabrik-Pult stehen
	Rand = 12, -- so viel Platz (Studs) ist in der Halle rund um das Raster
	WandHoehe = 18,
	-- Hallenausbau: Am Anfang sind nur die ersten StartTiefe Reihen frei (von Norden gezählt).
	-- Jeder Ausbau gibt ProStufe Reihen dazu (nach Süden). Preise = was jeder Ausbau kostet.
	-- Der Ausbau bleibt bei Rebirth und Prestige (wie die Maschinen).
	Ausbau = {
		StartTiefe = 6,
		ProStufe = 2,
		Preise = { 250000, 1500000, 8000000, 40000000 },
		AbLevel = { 28, 36, 45, 55 },
	},
	-- Strom: Ofen, Presse und Co. brauchen Strom (Feld "Strom"). Den erzeugen Dampfgeneratoren
	-- ("Erzeugt"). Ist zu wenig Strom da, arbeiten alle Maschinen langsamer (halb so viel Strom
	-- = halb so schnell). Ganz ohne Generator arbeiten sie gar nicht. Generatoren stehen im Raster,
	-- aber Paletten können nicht über sie fahren. Man muss also Platz für sie einplanen.
	-- Verteiler: schickt Paletten abwechselnd geradeaus, nach links und nach rechts. Damit baut man
	-- mehrere Straßen nebeneinander (eine Straße allein ist so schnell wie ihre langsamste Maschine).
	Maschinen = {
		{ Id = "Band", Name = "Fließband", Preis = 500, Farbe = Color3.fromRGB(60, 62, 70), Text = "Schiebt Paletten in Pfeilrichtung weiter." },
		{ Id = "Ofen", Name = "Schmelzofen", Gruppe = "Ofen", Bau = "Ofen", Stufe = 1, Preis = 20000, Von = "Stein", Zu = "Geschmolzen", Zeit = 4, Kapazitaet = 2, Strom = 4, Farbe = Color3.fromRGB(150, 70, 50), Text = "Schmilzt Steine. Klein: nur 2 Steine auf einmal." },
		{ Id = "Hochofen", Name = "Hochofen", Gruppe = "Ofen", Bau = "Ofen", Stufe = 2, AbLevel = 35, Preis = 400000, Von = "Stein", Zu = "Geschmolzen", Zeit = 3, Kapazitaet = 8, Strom = 10, Farbe = Color3.fromRGB(175, 60, 35), Text = "Großer Ofen: 8 Steine auf einmal, schneller." },
		{ Id = "Drachenofen", Name = "Drachenofen", Gruppe = "Ofen", Bau = "Ofen", Stufe = 3, AbLevel = 50, Preis = 5000000, Von = "Stein", Zu = "Geschmolzen", Zeit = 2, Kapazitaet = 30, Strom = 25, Farbe = Color3.fromRGB(200, 40, 30), Text = "Der Ofen der Kaiser: 30 Steine auf einmal." },
		{ Id = "Presse", Name = "Formpresse", Gruppe = "Presse", Bau = "Presse", Stufe = 1, Preis = 20000, Von = "Geschmolzen", Zu = "Geformt", Zeit = 3, Kapazitaet = 2, Strom = 3, Farbe = Color3.fromRGB(110, 110, 160), Text = "Presst geschmolzenen Stein in Ziegelform. Nur 2 Formen." },
		{ Id = "Dampfpresse", Name = "Dampfpresse", Gruppe = "Presse", Bau = "Presse", Stufe = 2, AbLevel = 35, Preis = 400000, Von = "Geschmolzen", Zu = "Geformt", Zeit = 2.5, Kapazitaet = 8, Strom = 8, Farbe = Color3.fromRGB(90, 100, 190), Text = "Mit Dampfkraft: 8 Formen auf einmal." },
		{ Id = "Kaiserpresse", Name = "Kaiserpresse", Gruppe = "Presse", Bau = "Presse", Stufe = 3, AbLevel = 50, Preis = 5000000, Von = "Geschmolzen", Zu = "Geformt", Zeit = 1.5, Kapazitaet = 30, Strom = 20, Farbe = Color3.fromRGB(70, 80, 220), Text = "Presst 30 Ziegel auf einmal." },
		{ Id = "Kuehler", Name = "Kühler", Gruppe = "Kuehler", Bau = "Kuehler", Stufe = 1, Preis = 20000, Von = "Geformt", Zu = "Ziegel", Zeit = 4, Kapazitaet = 2, Strom = 3, Farbe = Color3.fromRGB(70, 140, 200), Text = "Kühlt die Formen ab, dann sind es fertige Ziegel. Nur 2 auf einmal." },
		{ Id = "Kuehlturm", Name = "Kühlturm", Gruppe = "Kuehler", Bau = "Kuehler", Stufe = 2, AbLevel = 35, Preis = 400000, Von = "Geformt", Zu = "Ziegel", Zeit = 3, Kapazitaet = 8, Strom = 8, Farbe = Color3.fromRGB(60, 160, 220), Text = "Kühlt 8 Ziegel auf einmal." },
		{ Id = "Frostkammer", Name = "Frostkammer", Gruppe = "Kuehler", Bau = "Kuehler", Stufe = 3, AbLevel = 50, Preis = 5000000, Von = "Geformt", Zu = "Ziegel", Zeit = 2, Kapazitaet = 30, Strom = 20, Farbe = Color3.fromRGB(150, 220, 250), Text = "Eiskalt: 30 Ziegel auf einmal." },
		{ Id = "Polierer", Name = "Poliermaschine", Gruppe = "Polierer", Bau = "Polierer", Stufe = 1, Preis = 100000, Von = "Ziegel", Zu = "Poliert", Zeit = 4, Kapazitaet = 2, Strom = 5, BrauchtFaehigkeit = "Polieren", Farbe = Color3.fromRGB(120, 190, 230), Text = "Poliert Ziegel: +50 % Gold. 2 auf einmal." },
		{ Id = "Zauberer", Name = "Zaubermaschine", Gruppe = "Zauberer", Bau = "Zauberer", Stufe = 1, Preis = 300000, Von = "Ziegel", Zu = "Verzaubert", Zeit = 6, Kapazitaet = 1, Strom = 8, BrauchtFaehigkeit = "Verzaubern", Farbe = Color3.fromRGB(180, 110, 230), Text = "Verzaubert Ziegel: +150 % Gold. Einer nach dem anderen." },
		{ Id = "Verteiler", Name = "Verteiler", Preis = 8000, Farbe = Color3.fromRGB(190, 150, 60), Text = "Schickt Paletten abwechselnd geradeaus, links und rechts weiter. Für mehrere Straßen nebeneinander." },
		{ Id = "Generator", Name = "Dampfgenerator", Bau = "Generator", Stufe = 1, Preis = 15000, Erzeugt = 10, Farbe = Color3.fromRGB(95, 95, 100), Text = "Erzeugt 10 Strom für die Maschinen. Paletten können nicht darüber fahren." },
		{ Id = "Grossgenerator", Name = "Großer Generator", Bau = "Generator", Stufe = 2, AbLevel = 35, Preis = 350000, Erzeugt = 50, Farbe = Color3.fromRGB(120, 110, 90), Text = "Erzeugt 50 Strom. Für die großen Maschinen." },
	},
	-- Module: kleine Zusatzteile, die man in eine einzelne Maschine einbaut (im Baumodus: Modul
	-- auswählen, auf die Maschine klicken, bestätigen). Nur in Maschinen, die etwas verarbeiten
	-- (Öfen, Pressen, Kühler, Polier- und Zaubermaschinen). Höchstens MaxModule pro Maschine.
	-- Baut man die Maschine ab, kommen ihre Module zurück in den Vorrat.
	--   Zeit = Durchgang dauert so viel mal so lange   Kapazitaet = so viel mal so viele Steine auf einmal
	--   Strom = braucht so viel mal so viel Strom       Glueck = Chance auf doppelt so viele Ziegel pro Palette
	MaxModule = 2,
	Module = {
		{ Id = "Turbo", Name = "Turbomodul", Preis = 60000, AbLevel = 30, Zeit = 0.6, Farbe = Color3.fromRGB(230, 90, 40), Text = "Diese Maschine arbeitet 40 % schneller." },
		{ Id = "Kammer", Name = "Erweiterungskammer", Preis = 80000, AbLevel = 32, Kapazitaet = 2, Farbe = Color3.fromRGB(70, 150, 90), Text = "Diese Maschine schafft doppelt so viele Steine auf einmal." },
		{ Id = "Sparer", Name = "Dampfsparer", Preis = 40000, AbLevel = 30, Strom = 0.5, Farbe = Color3.fromRGB(120, 170, 200), Text = "Diese Maschine braucht nur halb so viel Strom." },
		{ Id = "Glueck", Name = "Glücksmodul", Preis = 500000, AbLevel = 45, Glueck = 0.15, Farbe = Color3.fromRGB(240, 200, 50), Text = "15 % Chance, dass eine Palette doppelt so viele Ziegel gibt." },
	},
	-- Aussehen der Paletten auf dem Band je nach Zustand
	Zustaende = {
		Stein = { Name = "Stein" },
		Geschmolzen = { Name = "Geschmolzen", Farbe = Color3.fromRGB(255, 130, 40), Neon = true },
		Geformt = { Name = "Geformt", Farbe = Color3.fromRGB(200, 90, 50) },
		Ziegel = { Name = "Ziegel" },
		Poliert = { Name = "Poliert", Veredelung = "Poliert" },
		Verzaubert = { Name = "Verzaubert", Veredelung = "Verzaubert" },
	},
}

-- Mitte eines Rasterfelds in der Fabrik (x = 1 bis Breite von West nach Ost, z = 1 bis Tiefe von Nord nach Süd).
-- x = 0 ist die Steinannahme, x = Breite + 1 die Ziegelkiste (beide in der Reihe GameConfig.Fabrik.Reihe).
-- parzelle: wessen Halle (jede Parzelle hat ihre eigene, siehe GameConfig.fabrikMitte), ohne Angabe 1.
function GameConfig.fabrikZellenMitte(x, z, parzelle)
	local f = GameConfig.Fabrik
	local m = GameConfig.fabrikMitte(parzelle)
	return Vector3.new(m.X + (x - 0.5 - f.Breite / 2) * f.Zelle, m.Y, m.Z + (z - 0.5 - f.Tiefe / 2) * f.Zelle)
end

-- Mitte der Fabrikhalle einer Parzelle (Boden, Y = 0)
function GameConfig.fabrikMitte(parzelle)
	local f = GameConfig.Fabrik
	return Vector3.new(f.HallenX, 0, GameConfig.parzelleZ(parzelle or 1) + f.VersatzZ)
end

-- Außenmaße einer Halle: Breite (Ost-West) und Tiefe (Nord-Süd) in Studs
function GameConfig.fabrikHallenGroesse()
	local f = GameConfig.Fabrik
	return f.Breite * f.Zelle + 2 * f.Rand, f.Tiefe * f.Zelle + 2 * f.Rand
end

-- Die Zufahrt vor dem Tor: Z der Straße (Ost-West, vom Tor bis zur Sammelstraße an der Mauer)
function GameConfig.fabrikZufahrtZ(parzelle)
	local _, tiefe = GameConfig.fabrikHallenGroesse()
	return GameConfig.fabrikMitte(parzelle).Z - tiefe / 2 - 9
end

-- Wo keine Bäume, Häuser oder Deko hin dürfen: jede Halle mit Rand und ihre Zufahrt
-- Liste von { vonX, bisX, vonZ, bisZ }
function GameConfig.fabrikSperrBereiche()
	local breite, tiefe = GameConfig.fabrikHallenGroesse()
	local liste = {}
	for k = 1, GameConfig.Parzellen.Anzahl do
		local m = GameConfig.fabrikMitte(k)
		local z = GameConfig.fabrikZufahrtZ(k)
		table.insert(liste, { m.X - breite / 2 - 10, m.X + breite / 2 + 10, z - 16, m.Z + tiefe / 2 + 10 })
		table.insert(liste, { m.X, GameConfig.Parzellen.SammelStrasseOstX, z - 10, z + 10 })
	end
	return liste
end

-- Zu welcher Halle gehört diese Stelle? Gibt die Parzelle zurück (oder nil, wenn man in keiner ist)
-- rand = so viel Studs darf man außerhalb der Wände stehen
function GameConfig.fabrikHalleBei(position, rand)
	local breite, tiefe = GameConfig.fabrikHallenGroesse()
	rand = rand or 0
	for k = 1, GameConfig.Parzellen.Anzahl do
		local m = GameConfig.fabrikMitte(k)
		if math.abs(position.X - m.X) <= breite / 2 + rand and math.abs(position.Z - m.Z) <= tiefe / 2 + rand then
			return k
		end
	end
	return nil
end

-- Welches Rasterfeld liegt an dieser Stelle? Gibt x, z zurück (kann außerhalb des Rasters sein).
function GameConfig.fabrikZelleBei(position, parzelle)
	local f = GameConfig.Fabrik
	local m = GameConfig.fabrikMitte(parzelle)
	local x = math.floor((position.X - m.X) / f.Zelle + f.Breite / 2) + 1
	local z = math.floor((position.Z - m.Z) / f.Zelle + f.Tiefe / 2) + 1
	return x, z
end

-- Richtung 0 = Osten (+X), 1 = Süden (+Z), 2 = Westen, 3 = Norden
GameConfig.FabrikRichtungen = { [0] = { 1, 0 }, [1] = { 0, 1 }, [2] = { -1, 0 }, [3] = { 0, -1 } }

function GameConfig.maschine(id)
	for _, maschine in GameConfig.Fabrik.Maschinen do
		if maschine.Id == id then
			return maschine
		end
	end
	return nil
end

-- Das Kapazitäts-Upgrade für diese Maschinen-Gruppe (z. B. "Ofen" -> "Größere Brennkammer") oder nil
function GameConfig.gruppenUpgrade(gruppe)
	for _, upgrade in GameConfig.Upgrades do
		if upgrade.Gruppe and upgrade.Gruppe == gruppe then
			return upgrade
		end
	end
	return nil
end

-- So viele Steine schafft diese Maschine auf einmal (stufen = die Upgrade-Stufen des Spielers)
function GameConfig.maschinenKapazitaet(maschine, stufen)
	if not maschine.Kapazitaet then
		return math.huge
	end
	local upgrade = maschine.Gruppe and GameConfig.gruppenUpgrade(maschine.Gruppe)
	local stufe = upgrade and stufen and stufen[upgrade.Id] or 0
	return math.max(1, math.floor(maschine.Kapazitaet * GameConfig.FabrikWachstum.Kammer ^ stufe + 0.001))
end

-- So lange braucht die Maschine für eine Palette mit "anzahl" Steinen
-- (faktor = Tempo-Faktor aus Upgrades und Strom, kleiner = schneller)
function GameConfig.paletteZeit(maschine, anzahl, kapazitaet, faktor)
	local durchgaenge = math.max(1, math.ceil(anzahl / math.max(1, kapazitaet)))
	return maschine.Zeit * faktor * durchgaenge
end

function GameConfig.fabrikModul(id)
	for _, modul in GameConfig.Fabrik.Module do
		if modul.Id == id then
			return modul
		end
	end
	return nil
end

-- Module einer Maschine: gespeichert als Text "Turbo,Kammer" (geht in den DataStore). Gibt eine Liste zurück.
function GameConfig.modulListe(text)
	local liste = {}
	if type(text) == "string" then
		for id in string.gmatch(text, "[^,]+") do
			if GameConfig.fabrikModul(id) and #liste < GameConfig.Fabrik.MaxModule then
				table.insert(liste, id)
			end
		end
	end
	return liste
end

-- Was die Module zusammen bewirken: { Zeit, Kapazitaet, Strom (alles Faktoren), Glueck (Chance) }
function GameConfig.modulWirkung(text)
	local w = { Zeit = 1, Kapazitaet = 1, Strom = 1, Glueck = 0 }
	for _, id in GameConfig.modulListe(text) do
		local modul = GameConfig.fabrikModul(id)
		w.Zeit *= modul.Zeit or 1
		w.Kapazitaet *= modul.Kapazitaet or 1
		w.Strom *= modul.Strom or 1
		w.Glueck += modul.Glueck or 0
	end
	return w
end

-- So viele Reihen der Fabrik sind frei (ausbau = wie oft ausgebaut)
function GameConfig.fabrikTiefe(ausbau)
	local a = GameConfig.Fabrik.Ausbau
	return math.min(GameConfig.Fabrik.Tiefe, a.StartTiefe + a.ProStufe * math.clamp(ausbau or 0, 0, #a.Preise))
end

-- Namen der RemoteEvents (Nachrichten zwischen Client und Server).
-- Der Server legt sie in ReplicatedStorage im Ordner "Remotes" an.
GameConfig.Remotes = {
	SteinAbbauen = "SteinAbbauen", -- Client -> Server: "Ich habe auf diese Stelle in der Grube geklickt"
	AbbauMeldung = "AbbauMeldung", -- Server -> Client: kurzer Hinweis, z. B. "Inventar voll!"
	WerkbankOeffnen = "WerkbankOeffnen", -- Server -> Client: "Zeig das Werkbank-Fenster"
	WerkbankAktion = "WerkbankAktion", -- Client -> Server: "Einlegen", "Schmelzen", "Formen", "Abholen", "Poliert", "Verzaubert"
	ZiegelGesetzt = "ZiegelGesetzt", -- Server -> Client: "Ziegel liegt hier, du hast so viel Gold bekommen"
	LadenOeffnen = "LadenOeffnen", -- Server -> Client: "Zeig das Fenster dieses Ladens" (Werkzeuge, Faehigkeiten)
	FortschrittDaten = "FortschrittDaten", -- Server -> Client: deine Werkzeuge und dein Skilltree
	LadenAktion = "LadenAktion", -- Client -> Server: "Ich will das kaufen / ausrüsten / lernen / verkaufen"
	TestGold = "TestGold", -- Client -> Server: nur in Studio, 1000 Gold zum Testen
	DynamitWerfen = "DynamitWerfen", -- Client -> Server: "Wirf eine Stange Dynamit an diese Stelle"
	RebirthFenster = "RebirthFenster", -- Server -> Client: "Zeig das Rebirth-Fenster" (mit: ist die Mauer lang genug? wie viele Abschnitte?)
	Verwandlung = "Verwandlung", -- Server -> alle Clients: "Dieser Spieler verwandelt sich gerade" (die große Szene)
	RebirthBestaetigen = "RebirthBestaetigen", -- Client -> Server: "Ja, ich will neu anfangen"
	RebirthAktion = "RebirthAktion", -- Client -> Server: "SiegelKaufen" (mit Bonus-Id) oder "Prestige"
	AutomatikOeffnen = "AutomatikOeffnen", -- Server -> Client: "Zeig das Fenster vom Arbeiterlager / von der Fabrik"
	AutomatikAktion = "AutomatikAktion", -- Client -> Server: einstellen, Upgrade, Fabrik kaufen, Maschine kaufen/aufstellen/abbauen ...
	AutomatikDaten = "AutomatikDaten", -- Server -> Client: deine Mitarbeiter, Lager und Maschinen
	KasinoOeffnen = "KasinoOeffnen", -- Server -> Client: "Zeig das Fenster dieses Kasino-Spiels"
	KasinoSpielen = "KasinoSpielen", -- Client -> Server: "Ich setze so viel Gold auf dieses Spiel"
	KasinoErgebnis = "KasinoErgebnis", -- Server -> Client: "So ist das Spiel ausgegangen"
}

-- Namen ("Tags"), mit denen andere Skripte die Teile finden können.
-- Beispiel: CollectionService:GetTagged(GameConfig.Tags.Steinvorkommen)
GameConfig.Tags = {
	Steinvorkommen = "Steinvorkommen",
	Fund = "Fund", -- ein Fund, der zum Aufheben bereitliegt
	Werkbank = "Werkbank",
	MauerSlot = "MauerSlot",
	Laden = "Laden",
	Auslage = "Auslage", -- Ausstellungsstück im Laden, das sich langsam dreht
	Kasino = "Kasino", -- Spielplatz im Kasino (Attribut "Spiel": Automat, Rad oder Muenze)
	KasinoRad = "KasinoRad", -- das große Glücksrad an der Wand
	KasinoLicht = "KasinoLicht", -- blinkende Lämpchen am Kasino (Attribut "Gruppe": 0 oder 1)
	KasinoRoulette = "KasinoRoulette", -- Roulette-Tisch (darin "Kessel" dreht sich, "Kugel" rollt)
	WagenAnimation = "WagenAnimation", -- Wagen oder Kutsche: Räder drehen sich, Zugtiere laufen
	Strasse = "Strasse", -- Straßen, Brücken und Plätze: dort fahren Wagen schneller (BauHelfer.alsStrasse)
}

----------------------------------------------------------------------
-- Kasino (in der Stadt, gegenüber vom Fahrzeughändler)
----------------------------------------------------------------------
-- Gespielt wird nur mit Gold aus dem Spiel, niemals mit Robux.
-- Damit das Kasino das Spiel nicht kaputt macht, gewinnt auf Dauer immer ein bisschen das Kasino
-- (bei jedem Spiel bleiben im Schnitt nur 1 bis 3 von 100 Gold dort, also fast fair).
-- Mit Glück gewinnt man trotzdem richtig viel. Nachgerechnet wird das in tests/kasino.luau.
--   MinEinsatz  = so wenig muss man mindestens setzen. Nach oben gibt es keine Grenze:
--                 Man tippt seinen Einsatz selbst ein und darf so viel setzen, wie man Gold hat.
--   Schnellwahl = diese Knöpfe stehen neben dem Eingabefeld (dazu "Hälfte", "x2" und "Alles")
GameConfig.Kasino = {
	-- Kann man die Spiele spielen? Roblox verbietet spielbares Glücksspiel, auch wenn es nur um Gold aus dem
	-- Spiel geht (Community Standards, gelesen im Dezember 2026). Darum muss das im veröffentlichten Spiel
	-- false bleiben. Das Kasino ist dann nur Kulisse zum Anschauen (dafür gilt bei Roblox: ab 13 Jahren).
	Spielbar = false,
	MinEinsatz = 10,
	Schnellwahl = { 10, 100, 1000 },
	Reichweite = 14, -- so nah (in Studs) muss man am Automaten, Rad oder Tisch stehen

	-- Münzwurf: Kopf oder Zahl raten. Richtig = Einsatz mal Gewinn zurück.
	-- Im Schnitt bekommt man 0,975 mal den Einsatz zurück.
	Muenze = { Name = "Münzwurf", Gewinn = 1.95, Dauer = 1.6 },

	-- Glücksrad: 12 gleich große Felder, die Zahl ist "mal Einsatz". 0 = alles weg, 1 = Einsatz zurück.
	-- Im Schnitt bekommt man 0,975 mal den Einsatz zurück (Summe der Felder 11,7 geteilt durch 12).
	Rad = { Name = "Glücksrad", Felder = { 5, 0, 0.5, 1, 0, 2, 0.2, 1.5, 0, 1, 0, 0.5 }, Dauer = 4.5 },

	-- Spielautomat: 3 Walzen. Gewicht = wie oft das Bild kommt (höher = häufiger).
	--   Drei gleiche  = Dreier mal Einsatz
	--   Zwei Drachen  = ZweiDrachen mal Einsatz
	--   Zwei gleiche  = Einsatz zurück (ZweiGleiche)
	-- Im Schnitt bekommt man 0,976 mal den Einsatz zurück.
	Automat = {
		Name = "Spielautomat",
		Dauer = 2.6,
		ZweiDrachen = 8,
		ZweiGleiche = 1,
		Bilder = {
			{ Id = "Stein", Name = "Stein", Gewicht = 6, Dreier = 4, Farbe = Color3.fromRGB(150, 145, 135) },
			{ Id = "Ziegel", Name = "Ziegel", Gewicht = 5, Dreier = 7, Farbe = Color3.fromRGB(190, 95, 60) },
			{ Id = "Hacke", Name = "Hacke", Gewicht = 4, Dreier = 15, Farbe = Color3.fromRGB(90, 120, 160) },
			{ Id = "Jade", Name = "Jade", Gewicht = 3, Dreier = 30, Farbe = Color3.fromRGB(80, 170, 110) },
			{ Id = "Gold", Name = "Gold", Gewicht = 2, Dreier = 75, Farbe = Color3.fromRGB(230, 185, 60) },
			{ Id = "Drache", Name = "Drache", Gewicht = 1, Dreier = 100, Farbe = Color3.fromRGB(200, 40, 40) },
		},
	},

	-- Roulette (europäisch, mit einer Null): Die Kugel fällt in eines von 37 Fächern (0 bis 36).
	-- Man setzt auf eine Zahl oder auf eine Gruppe. Gewinn = so viel mal Einsatz (Einsatz inklusive).
	-- Fällt die Kugel auf 0, verlieren alle Gruppen-Wetten. Im Schnitt kommen 0,973 mal Einsatz zurück.
	Roulette = {
		Name = "Roulette",
		Dauer = 6.5,
		Gewinne = {
			Zahl = 36, -- genau diese Zahl
			Rot = 2, Schwarz = 2,
			Gerade = 2, Ungerade = 2,
			Niedrig = 2, Hoch = 2, -- 1 bis 18 / 19 bis 36
			Dutzend = 3, -- 1-12, 13-24, 25-36
		},
		-- Reihenfolge der Fächer im Kessel (wie bei einem echten europäischen Roulette)
		Kessel = { 0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26 },
		Rot = { 1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36 },
	},

	-- Blackjack: Komm näher an 21 als die Bank, ohne drüber zu gehen.
	-- Bube, Dame, König zählen 10, das Ass 1 oder 11. Die Bank zieht bis mindestens 17.
	--   Gewinnen = 2 mal Einsatz zurück, Blackjack (Ass + 10 mit den ersten zwei Karten) = 2,5 mal,
	--   Unentschieden = Einsatz zurück. Verdoppeln: Einsatz verdoppeln, genau eine Karte ziehen.
	--   Wer perfekt spielt, bekommt im Schnitt 0,989 mal den Einsatz zurück, sonst etwas weniger.
	Blackjack = {
		Name = "Blackjack",
		Dauer = 1, -- Pause nach einer Runde
		Gewinn = 2,
		BlackjackGewinn = 2.5,
		BankZiehtBis = 17,
		KartenZeit = 0.55, -- so lange dauert es, bis die Bank die nächste Karte aufdeckt (Animation)
	},
}

-- Ist dieser Einsatz erlaubt? Ganze Zahl, mindestens MinEinsatz. Ob man so viel Gold hat,
-- prüft der Server extra (nach oben gibt es keine feste Grenze).
function GameConfig.kasinoEinsatzGueltig(einsatz)
	return type(einsatz) == "number"
		and einsatz == einsatz -- keine "NaN"-Zahl
		and einsatz < math.huge
		and einsatz == math.floor(einsatz)
		and einsatz >= GameConfig.Kasino.MinEinsatz
end

-- Welche Bestenlisten gibt es gerade?
function GameConfig.bestenListen()
	local listen = {}
	for _, liste in GameConfig.Bestenliste.Listen do
		if liste.KasinoSpielbar == nil or liste.KasinoSpielbar == GameConfig.Kasino.Spielbar then
			table.insert(listen, liste)
		end
	end
	return listen
end

-- Ist diese Roulette-Zahl rot?
function GameConfig.rouletteRot(zahl)
	return table.find(GameConfig.Kasino.Roulette.Rot, zahl) ~= nil
end

-- Gewinnt diese Roulette-Wette bei dieser Zahl? Gibt den Gewinn-Faktor zurück (0 = verloren).
-- Wetten: "Z17" (Zahl 17), "Rot", "Schwarz", "Gerade", "Ungerade", "Niedrig", "Hoch", "D1"/"D2"/"D3" (Dutzend)
function GameConfig.rouletteFaktor(wette, zahl)
	local g = GameConfig.Kasino.Roulette.Gewinne
	local einzeln = tonumber(string.match(wette, "^Z(%d+)$"))
	if einzeln then
		return if einzeln == zahl and einzeln <= 36 then g.Zahl else 0
	end
	if zahl == 0 then
		return 0
	end
	local rot = GameConfig.rouletteRot(zahl)
	local passt = (wette == "Rot" and rot)
		or (wette == "Schwarz" and not rot)
		or (wette == "Gerade" and zahl % 2 == 0)
		or (wette == "Ungerade" and zahl % 2 == 1)
		or (wette == "Niedrig" and zahl <= 18)
		or (wette == "Hoch" and zahl >= 19)
	if passt then
		return g[wette]
	end
	local dutzend = tonumber(string.match(wette, "^D([123])$"))
	if dutzend and math.ceil(zahl / 12) == dutzend then
		return g.Dutzend
	end
	return 0
end

-- Ist das eine erlaubte Roulette-Wette?
function GameConfig.rouletteWetteGueltig(wette)
	if type(wette) ~= "string" then
		return false
	end
	local einzeln = tonumber(string.match(wette, "^Z(%d+)$"))
	if einzeln then
		return einzeln >= 0 and einzeln <= 36
	end
	return GameConfig.Kasino.Roulette.Gewinne[wette] ~= nil and wette ~= "Zahl" and wette ~= "Dutzend"
		or wette == "D1" or wette == "D2" or wette == "D3"
end

----------------------------------------------------------------------
-- Fahrzeuge (Fahrzeughändler in der Stadt)
----------------------------------------------------------------------
-- Alles ist wie im alten China: Karren und Wagen mit Eseln, Ochsen und Pferden (keine Autos).
-- Wie in Roblox-Simulatoren: Ein Fahrzeug kauft man einmal mit Gold, dann gehört es einem für immer.
-- Gekaufte Fahrzeuge ruft man mit der Taste V (oder dem Knopf unten rechts) herbei.
-- Es gibt immer nur EIN Fahrzeug von dir auf der Karte: Rufst du ein anderes, verschwindet das alte.
--   Preis     = Gold beim Händler
--   Tempo     = Höchstgeschwindigkeit in Studs pro Sekunde (zum Vergleich: Laufen = 16)
--   Ladeplatz = so viele Rohsteine passen auf die Ladefläche (0 = keine Ladefläche).
--               Beladen: am geparkten Fahrzeug B drücken, deine Steine fliegen auf die Ladefläche.
--               Abladen: mit dem Fahrzeug zur Werkstatt fahren und dort B drücken.
--   Art       = welches Modell gebaut wird (siehe src/server/FahrzeugModelle.luau):
--               Karren (2 Räder), Wagen (4 Räder), Gespann (großer Wagen), Streitwagen
--   Zugtier   = Esel, Ochse oder Pferd. Tiere = wie viele davor gespannt sind (1 oder 2)
--   Laenge, Breite = Größe der Ladefläche (Studs), Dach = Sonnendach über dem Kutschbock,
--               Fahnen = Fahnen hinten am Wagen
--   Farbe     = Farbe des Holzes oder Lacks
--   AbLevel   = erst ab diesem Level kaufbar (Level steigt mit gesetzten Ziegeln, siehe GameConfig.Level)
-- Laderaum und Tempo kann man im Upgrades-Laden verbessern ("Größere Ladefläche", "Stärkerer Motor").
GameConfig.Fahrzeuge = {
	{ Id = "Handkarren", Name = "Eselskarren", Preis = 150, AbLevel = 1, Tempo = 30, Ladeplatz = 15, Art = "Karren", Zugtier = "Esel", Tiere = 1, Farbe = Color3.fromRGB(150, 105, 60), Text = "Ein kleiner Holzkarren mit Esel. Langsam, aber schneller als Laufen." },
	{ Id = "Bollerwagen", Name = "Ochsenkarren", Preis = 900, AbLevel = 3, Tempo = 36, Ladeplatz = 30, Art = "Karren", Zugtier = "Ochse", Tiere = 1, Laenge = 7.5, Breite = 5.4, Farbe = Color3.fromRGB(120, 70, 40), Text = "Ein starker Ochse zieht einen größeren Karren." },
	{ Id = "Transporter", Name = "Pferdewagen", Preis = 2500, AbLevel = 5, Tempo = 50, Ladeplatz = 45, Art = "Wagen", Zugtier = "Pferd", Tiere = 1, Laenge = 9, Breite = 5.6, Farbe = Color3.fromRGB(170, 125, 75), Text = "Ein Leiterwagen mit einem Pferd. Schneller und mit mehr Platz." },
	{ Id = "Pritschenwagen", Name = "Langer Pferdewagen", Preis = 8000, AbLevel = 9, Tempo = 55, Ladeplatz = 80, Art = "Wagen", Zugtier = "Pferd", Tiere = 2, Laenge = 12, Breite = 6.2, Farbe = Color3.fromRGB(110, 75, 45), Text = "Zwei Pferde ziehen einen langen Wagen." },
	{ Id = "Lastwagen", Name = "Ochsengespann", Preis = 20000, AbLevel = 14, Tempo = 65, Ladeplatz = 140, Art = "Gespann", Zugtier = "Ochse", Tiere = 2, Laenge = 14, Breite = 7.2, Farbe = Color3.fromRGB(140, 40, 35), Text = "Ein schwerer Lastwagen mit zwei Ochsen und hohen Bordwänden." },
	{ Id = "Sportwagen", Name = "Streitwagen", Preis = 50000, AbLevel = 18, Tempo = 110, Ladeplatz = 0, Art = "Streitwagen", Zugtier = "Pferd", Tiere = 2, Farbe = Color3.fromRGB(180, 30, 30), Text = "Zwei Rennpferde ziehen dich superschnell, aber ohne Ladefläche." },
	{ Id = "Kipplaster", Name = "Großes Pferdegespann", Preis = 250000, AbLevel = 22, Tempo = 70, Ladeplatz = 200, Art = "Gespann", Zugtier = "Pferd", Tiere = 2, Laenge = 14.5, Breite = 7.6, Dach = true, Farbe = Color3.fromRGB(70, 95, 120), Text = "Ein großer Wagen mit Sonnendach für richtig viele Steine." },
	{ Id = "Schwerlaster", Name = "Kaiserlicher Ochsenwagen", Preis = 1500000, AbLevel = 32, Tempo = 78, Ladeplatz = 350, Art = "Gespann", Zugtier = "Ochse", Tiere = 2, Laenge = 15, Breite = 8, Dach = true, Fahnen = true, Farbe = Color3.fromRGB(190, 145, 40), Text = "Der größte Wagen im ganzen Reich, mit Fahnen des Kaisers." },
}

-- Kollision (siehe src/server/Kollision.luau): Fahrzeuge fahren durch andere Fahrzeuge und
-- durch Spieler hindurch. Straßen, Häuser und Bäume bleiben fest.
GameConfig.Kollision = {
	Fahrzeuge = "Fahrzeuge", -- Name der Gruppe für alle Fahrzeugteile
	Spieler = "Spieler", -- Name der Gruppe für alle Spielfiguren
	-- Kleine Deko (Büsche, Blumenkübel, Töpfe): Fahrzeuge fahren hindurch statt hängen zu bleiben.
	-- Spielfiguren stoßen weiter dagegen.
	Deko = "Deko",
}

-- Wie sich die Fahrzeuge fahren (für alle gleich)
GameConfig.Fahren = {
	Beschleunigung = 35, -- so schnell (Studs pro Sekunde) wird man jede Sekunde schneller
	Bremsen = 90, -- so stark bremst man (S beim Vorwärtsfahren)
	Rueckwaerts = 0.35, -- rückwärts geht nur so ein Teil der Höchstgeschwindigkeit
	Lenken = 1.6, -- so schnell dreht sich das Fahrzeug beim Lenken (1.6 = etwa 90° pro Sekunde)
	RufenTaste = Enum.KeyCode.V, -- Taste zum Herbeirufen
	RufenPause = 3, -- Sekunden zwischen zwei Mal Rufen
	StufeMax = 3.5, -- so hohe Kanten (Studs) fährt ein Fahrzeug einfach hoch (Bordstein, Rampe, Absatz)
	-- Gerade bleiben: Kippt ein Wagen (Kante, Stoß), richtet er sich so stark wieder auf
	-- (Drehung pro Sekunde je Grad Schräglage, als Bruchteil). 0 = aus.
	Aufrichten = 4,
	SchiefAb = 5, -- ab so vielen Grad Schräglage wird ein geparkter Wagen gerade hingestellt
	EinsteigenPause = 0.2, -- Sekunden nach dem Hinsetzen, bis der Wagen gelöst wird (erst sitzen, dann fahren)
	-- Straße oder Gelände: Auf gepflasterten Straßen und Brücken fährt man schneller als das Tempo
	-- des Wagens, auf Wiese, Erde, Sand und Schnee langsamer. Überall sonst (Felsboden im Steinbruch,
	-- Hallenböden ...) gilt das normale Tempo. Die Grabmaschine hat Ketten: im Gelände kein Abzug.
	StrassenFaktor = 1.25,
	GelaendeFaktor = 0.65,
	GelaendeMaterialien = { "Grass", "LeafyGrass", "Ground", "Mud", "Sand", "Snow", "Salt", "Glacier" },
	-- Namen der RemoteEvents für die Fahrzeuge (liegen wie die anderen in ReplicatedStorage.Remotes)
	RemoteAktion = "FahrzeugAktion", -- Client -> Server: "Kaufen", "Rufen", "Wegschicken", "Daten"
	RemoteDaten = "FahrzeugDaten", -- Server -> Client: was du besitzt, was gerade unterwegs ist
	RemoteFlug = "FahrzeugSteinFlug", -- Server -> alle Clients: "Lass einen Stein von hier nach da fliegen"
}

-- Beladen und Abladen
GameConfig.Beladen = {
	Taste = Enum.KeyCode.B, -- Taste für "Beladen" und "Abladen" (am Fahrzeug)
	Takt = 0.05, -- alle so viele Sekunden fliegt ein Stein (oder bei großen Ladungen eine Handvoll)
	DauerMax = 2, -- länger als so viele Sekunden dauert Beladen oder Abladen nie, egal wie voll
	FlugDauer = 0.35, -- so lange fliegt ein Stein (Sekunden)
	Reichweite = 14, -- so nah muss man beim Beladen am Fahrzeug stehen
	WerkstattRadius = 80, -- Abladen geht nur so nah (in Studs) an der Werkstatt (Mitte des Hauses)
	-- Abladestelle: ein gelbes Feld auf der Straße vor der Werkstatt. Hält man dort an, wird das
	-- Fahrzeug von selbst ausgeladen (die Steine fliegen zu dir ins Inventar).
	AbladestelleX = 45, -- Mitte des Feldes (Z = 0 ist die Mitte der Hauptstraße)
	AbladestelleGroesse = 14, -- so breit und lang ist das Feld (Studs)
	AbladestelleStillstand = 3, -- langsamer als das (Studs pro Sekunde) zählt als "angehalten"
	SichtbareSteine = 200, -- mehr Steine werden auf der Ladefläche nicht gezeigt (sonst ruckelt es)
}

-- Postkutsche (früher Linienbus): fährt nach Fahrplan, kostet nichts. Für den Anfang, wenn man
-- noch keinen Wagen hat. Zwei Pferde ziehen sie, ein Kutscher sitzt vorne auf dem Bock.
-- Er fährt von der Grube durch die Stadt zur Mauer und wieder zurück, dann wartet er an der Grube.
GameConfig.Bus = {
	-- Alle 2 Minuten fährt er an der Grube los. Er ist etwa 1 1/2 Minuten unterwegs und wartet dann
	-- noch eine halbe Minute an der Grube. Öfter wäre nervig: dann führe er ununterbrochen.
	Takt = 120, -- alle so viele Sekunden fährt der Bus an der Grube los (120 = alle 2 Minuten)
	Tempo = 45, -- Studs pro Sekunde
	HalteZeit = 8, -- so lange (Sekunden) wartet er an jeder Haltestelle unterwegs
	WendeZeit = 3, -- so lange dauert das Wenden an den Enden
	Farbe = Color3.fromRGB(165, 30, 30), -- roter Lack der Kutsche
	Anzeige = "Postkutsche  Grube - Stadt - Mauer",
	-- Haltestellen entlang der Hauptstraße (X-Wert). Die erste und die letzte sind die Enden.
	Haltestellen = {
		{ Name = "Steinbrüche", X = -500 },
		{ Name = "Stadt (Werkstatt)", X = 45 },
		{ Name = "Mauer", X = 405 },
	},
}

-- Fahrzeug über seine Id finden, z. B. GameConfig.fahrzeug("Lastwagen").Tempo
function GameConfig.fahrzeug(id)
	for _, fahrzeug in GameConfig.Fahrzeuge do
		if fahrzeug.Id == id then
			return fahrzeug
		end
	end
	return nil
end

return GameConfig
