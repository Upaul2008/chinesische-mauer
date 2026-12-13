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
-- Spätere Upgrades und Werkzeuge verändern diese Werte pro Spieler.
-- Jeder Spieler bekommt beim Beitreten eine eigene Kopie als "Attribut"
-- (Tragkraft, Kraft), die Upgrades und Werkzeuge dann erhöhen können.
GameConfig.Abbau = {
	Tragkraft = 10, -- so viele Steine (alle Arten zusammen) kann man am Anfang tragen
	Kraft = 1, -- so viel Stein schlägt ein Schlag ab (= so viele Steine bekommt man)
	Abklingzeit = 0.7, -- Sekunden Pause zwischen zwei Schlägen
	Reichweite = 18, -- so nah (in Studs) muss man am Block stehen
}

-- Steinarten: Normaler Rohstein liegt überall, seltenere Steine findet man nur tiefer unten.
-- Wert = so viel mehr Geld gibt ein Ziegel aus diesem Stein beim Platzieren (kommt später).
-- Leben = so viel Stein steckt in einem Block (bei Kraft 1 = so viele Schläge).
GameConfig.Steinarten = {
	{ Id = "Rohstein", Name = "Rohstein", Wert = 1, Leben = 3, Farbe = Color3.fromRGB(150, 145, 135), Material = Enum.Material.Rock },
	{ Id = "Granit", Name = "Granit", Wert = 3, Leben = 4, Farbe = Color3.fromRGB(175, 105, 95), Material = Enum.Material.Granite },
	{ Id = "Marmor", Name = "Marmor", Wert = 8, Leben = 5, Farbe = Color3.fromRGB(235, 235, 228), Material = Enum.Material.Marble },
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

-- Die Grube im Steinbruch: ein rundes Loch im Boden, voll mit Steinblöcken.
-- Jeder Schlag macht einen Block niedriger, bis er weg ist. So gräbt man sich nach unten.
GameConfig.Grube = {
	BlockGroesse = 3, -- jeder Block ist ein Würfel mit dieser Kantenlänge (Studs)
	Radius = 8, -- die Grube ist rund: so viele Blöcke von der Mitte bis zum Rand
	NachwachsZeit = 45, -- Sekunden, bis ein abgebauter Block wieder auftaucht
	FundVerschwindetNach = 120, -- Sekunden, bis ein liegengelassener Fund wieder weg ist

	-- Die Lagen von oben nach unten. Mehr Einträge = tiefere Grube.
	-- Abdunkeln = wie viel dunkler der normale Rohstein in dieser Lage aussieht.
	-- Seltene = Chance, dass ein Block aus einer besseren Steinart ist (0.15 = 15 %).
	-- FundChance = Chance auf einen Fund, wenn ein Block ganz abgebaut ist.
	Lagen = {
		{ Abdunkeln = 0, Seltene = {}, FundChance = 0.04 },
		{ Abdunkeln = 0.12, Seltene = { Granit = 0.15 }, FundChance = 0.06 },
		{ Abdunkeln = 0.22, Seltene = { Granit = 0.2, Marmor = 0.06 }, FundChance = 0.09 },
		{ Abdunkeln = 0.3, Seltene = { Granit = 0.2, Marmor = 0.15 }, FundChance = 0.12 },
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

-- Nur zum Testen in Roblox Studio (im veröffentlichten Spiel gilt das nie):
GameConfig.Test = {
	UnendlichTragen = true, -- true = unendlich großer Rucksack, false = normale Tragkraft
}

-- Namen der RemoteEvents (Nachrichten zwischen Client und Server).
-- Der Server legt sie in ReplicatedStorage im Ordner "Remotes" an.
GameConfig.Remotes = {
	SteinAbbauen = "SteinAbbauen", -- Client -> Server: "Ich habe auf diesen Block geklickt"
	AbbauMeldung = "AbbauMeldung", -- Server -> Client: kurzer Hinweis, z. B. "Inventar voll!"
}

-- Namen ("Tags"), mit denen andere Skripte die Teile finden können.
-- Beispiel: CollectionService:GetTagged(GameConfig.Tags.Steinvorkommen)
GameConfig.Tags = {
	Steinvorkommen = "Steinvorkommen", -- die abbaubaren Blöcke in der Grube
	Fund = "Fund", -- ein Fund, der zum Aufheben bereitliegt
	Werkbank = "Werkbank",
	MauerSlot = "MauerSlot",
	Laden = "Laden",
}

return GameConfig
