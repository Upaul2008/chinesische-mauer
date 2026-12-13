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
		Position = Vector3.new(-900, 0, 0),
		Groesse = Vector3.new(70, 0, 80),
	},
	-- Die Werkbank steht auf dem Stadtplatz, einem Häuserblock nördlich der Hauptstraße.
	Verarbeitung = {
		Name = "Verarbeitung",
		Position = Vector3.new(45, 0, -50),
		Groesse = Vector3.new(40, 0, 40),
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

-- Hier erscheint der Spieler (an der Straße neben dem Steinbruch).
GameConfig.SpawnPosition = Vector3.new(-850, 0, 0)

-- Straßennetz der Stadt: Hier liegen die Straßen.
-- Zwischen je zwei Straßen entsteht ein Häuserblock. Die Straße bei Z = 0 ist die Hauptstraße.
-- Mehr Zahlen eintragen = größere Stadt (Abstand am besten 90 bei X und 100 bei Z lassen).
GameConfig.StadtStrassenX = { -180, -90, 0, 90, 180 } -- Straßen von Nord nach Süd
GameConfig.StadtStrassenZ = { -100, 0, 100 } -- Straßen von Ost nach West

-- Läden in der Stadt, alle an der Hauptstraße rund um den Stadtplatz.
-- Was man dort kaufen kann, kommt in einem späteren Schritt.
-- X = Mitte des Grundstücks, Seite = -1: nördlich der Hauptstraße, 1: südlich.
-- Der Fahrzeughändler steht in der Mitte eines Blocks und bekommt die ganze Reihe plus Parkplatz.
GameConfig.Laeden = {
	{ Id = "Fahrzeuge", Name = "Fahrzeughändler", X = -135, Seite = -1, Farbe = Color3.fromRGB(70, 110, 180) },
	{ Id = "Werkzeuge", Name = "Werkzeugladen", X = -26.5, Seite = -1, Farbe = Color3.fromRGB(190, 90, 60) },
	{ Id = "Upgrades", Name = "Upgrades", X = 26.5, Seite = 1, Farbe = Color3.fromRGB(90, 160, 90) },
	{ Id = "Faehigkeiten", Name = "Fähigkeiten", X = 63.5, Seite = 1, Farbe = Color3.fromRGB(150, 90, 170) },
}

-- Mauer: die erhöhte Plattform, auf der gebaut wird.
GameConfig.MauerPlattformHoehe = 6 -- so hoch ist die Plattform (in Studs)
GameConfig.MauerPlattformBreite = 16 -- Breite der Plattform (X)
GameConfig.MauerPlattformLaenge = 120 -- Länge der Plattform (Z)

-- Ein Ziegel: 1 breit, 1 hoch, 2 lang.
GameConfig.ZiegelGroesse = Vector3.new(1, 1, 2)

-- Die Mauer ist ein 3D-Raster aus leeren Ziegel-Plätzen ("Slots"):
GameConfig.MauerBreiteInZiegeln = 4 -- so viele Ziegel nebeneinander (Dicke der Mauer)
GameConfig.MauerHoeheInZiegeln = 8 -- so viele Lagen übereinander
GameConfig.MauerLaengeInZiegeln = 30 -- so viele Ziegel hintereinander
-- Jede zweite Lage ist um einen halben Ziegel versetzt, wie bei einer echten Mauer.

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
	Tragkraft = 10, -- so viele Steine (alle Arten zusammen) kann man am Anfang tragen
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
GameConfig.Steinarten = {
	{
		Id = "Rohstein",
		Name = "Rohstein",
		Wert = 1,
		Farbe = Color3.fromRGB(150, 145, 135),
		Materialien = { Enum.Material.Rock, Enum.Material.Slate, Enum.Material.Basalt },
	},
	{ Id = "Sandstein", Name = "Sandstein", Wert = 2, Farbe = Color3.fromRGB(215, 185, 130), Materialien = { Enum.Material.Sandstone } },
	{ Id = "Granit", Name = "Granit", Wert = 4, Farbe = Color3.fromRGB(175, 105, 95), Materialien = { Enum.Material.Concrete } },
	{ Id = "Marmor", Name = "Marmor", Wert = 8, Farbe = Color3.fromRGB(235, 235, 228), Materialien = { Enum.Material.Limestone } },
	{ Id = "Jade", Name = "Jade", Wert = 15, Farbe = Color3.fromRGB(80, 170, 110), Materialien = { Enum.Material.Glacier } },
	{ Id = "Lavastein", Name = "Lavastein", Wert = 30, Farbe = Color3.fromRGB(70, 40, 35), Materialien = { Enum.Material.CrackedLava } },
}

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

-- Funde: Dinge, die man beim Graben zufällig findet.
-- Gewicht = wie oft er vorkommt (höher = häufiger). Wert = Preis im Antiquitätenladen (kommt später).
GameConfig.Funde = {
	{ Id = "Stiefel", Name = "Alter Stiefel", Gewicht = 50, Wert = 5 },
	{ Id = "Muenze", Name = "Alte Münze", Gewicht = 30, Wert = 15 },
	{ Id = "Vase", Name = "Tonvase", Gewicht = 15, Wert = 40 },
	{ Id = "Schatztruhe", Name = "Schatztruhe", Gewicht = 5, Wert = 200 },
}

-- Verarbeitung an der Werkbank: Rohsteine werden zu Ziegeln (1 Stein = 1 Ziegel).
-- Man legt alle Steine auf einmal in die Werkbank. Sie arbeitet sie nacheinander ab,
-- auch während man schon wieder in der Grube gräbt. Jeder fertige Ziegel landet sofort
-- im Inventar (Inventar.Ziegel.Rohstein, Inventar.Ziegel.Granit, ...).
-- Ziegel zählen NICHT zur Tragkraft, nur Rohsteine.
-- Jeder Spieler bekommt "ZeitProStein" als eigenes Attribut, damit Upgrades sie später senken können.
GameConfig.Verarbeitung = {
	ZeitProStein = 2, -- so viele Sekunden braucht die Werkbank für einen Stein
	Reichweite = 10, -- so nah (in Studs) muss man an der Werkbank stehen, damit "Verarbeiten" erscheint
}

-- Mauerbau: Ziegel auf die Mauer setzen und dafür Gold bekommen.
-- Gold pro Ziegel = "Wert" der Steinart (siehe GameConfig.Steinarten oben).
-- Gesetzt wird immer der wertvollste Ziegel, den man dabeihat.
-- Die Mauer füllt sich Lage für Lage von unten nach oben, in jeder Lage von einem Ende zum anderen.
GameConfig.Mauer = {
	Reichweite = 12, -- so nah (in Studs) muss man am nächsten freien Platz stehen
	ZeitProZiegel = 0.08, -- Sekunden zwischen zwei Ziegeln bei "Alle setzen"
	AlleSetzenHalten = 0.6, -- so lange (Sekunden) muss man R halten für "Alle setzen"
	SpielerlisteZeigen = false, -- false = die Roblox-Spielerliste oben rechts ausblenden (sonst verdeckt sie das Inventar)
}

-- Spielstand speichern (DataStore): Gold, Inventar, Funde, Mauer und Spieler-Werte.
-- Gespeichert wird beim Verlassen, beim Herunterfahren des Servers und zwischendurch automatisch.
-- In Roblox Studio klappt das nur, wenn das Spiel veröffentlicht ist und unter
-- Spieleinstellungen -> Sicherheit "Studio-Zugriff auf API-Dienste" eingeschaltet ist.
GameConfig.DataStore = {
	Name = "Spielstand", -- Name des Speichers bei Roblox
	Version = 1, -- Version hochzählen = alle fangen mit einem leeren Spielstand neu an (alte Daten bleiben liegen)
	AutoSpeichernSekunden = 120, -- alle so viele Sekunden zwischendurch speichern (0 = nur beim Verlassen)
	InStudioSpeichern = true, -- false = in Studio nichts laden und speichern (jeder Test startet leer)
}

-- Nur zum Testen in Roblox Studio (im veröffentlichten Spiel gilt das nie):
GameConfig.Test = {
	UnendlichTragen = true, -- true = unendlich großer Rucksack, false = normale Tragkraft
}

-- Namen der RemoteEvents (Nachrichten zwischen Client und Server).
-- Der Server legt sie in ReplicatedStorage im Ordner "Remotes" an.
GameConfig.Remotes = {
	SteinAbbauen = "SteinAbbauen", -- Client -> Server: "Ich habe auf diese Stelle in der Grube geklickt"
	AbbauMeldung = "AbbauMeldung", -- Server -> Client: kurzer Hinweis, z. B. "Inventar voll!"
	WerkbankOeffnen = "WerkbankOeffnen", -- Server -> Client: "Zeig das Werkbank-Fenster"
	VerarbeitungStarten = "VerarbeitungStarten", -- Client -> Server: "Leg meine Steine in die Werkbank"
	ZiegelGesetzt = "ZiegelGesetzt", -- Server -> Client: "Ziegel liegt hier, du hast so viel Gold bekommen"
}

-- Namen ("Tags"), mit denen andere Skripte die Teile finden können.
-- Beispiel: CollectionService:GetTagged(GameConfig.Tags.Steinvorkommen)
GameConfig.Tags = {
	Steinvorkommen = "Steinvorkommen",
	Fund = "Fund", -- ein Fund, der zum Aufheben bereitliegt
	Werkbank = "Werkbank",
	MauerSlot = "MauerSlot",
	Laden = "Laden",
}

return GameConfig
