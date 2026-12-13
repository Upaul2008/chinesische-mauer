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
	-- Die Werkbank steht auf dem Stadtplatz, nördlich der Hauptstraße.
	Verarbeitung = {
		Name = "Verarbeitung",
		Position = Vector3.new(0, 0, -40),
		Groesse = Vector3.new(40, 0, 40),
	},
	Stadt = {
		Name = "Mauerstadt",
		Position = Vector3.new(0, 0, 0),
		Groesse = Vector3.new(280, 0, 160),
	},
	Mauer = {
		Name = "Mauer-Baustelle",
		Position = Vector3.new(350, 0, 0),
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

-- Läden in der Stadt. Was man dort kaufen kann, kommt in einem späteren Schritt.
-- Seite = -1: nördlich der Straße, Seite = 1: südlich der Straße.
GameConfig.Laeden = {
	{ Id = "Fahrzeuge", Name = "Fahrzeughändler", X = -110, Seite = -1, Breite = 36, Farbe = Color3.fromRGB(70, 110, 180) },
	{ Id = "Werkzeuge", Name = "Werkzeugladen", X = -60, Seite = -1, Breite = 24, Farbe = Color3.fromRGB(190, 90, 60) },
	{ Id = "Upgrades", Name = "Upgrades", X = 60, Seite = -1, Breite = 24, Farbe = Color3.fromRGB(90, 160, 90) },
	{ Id = "Faehigkeiten", Name = "Fähigkeiten", X = -80, Seite = 1, Breite = 28, Farbe = Color3.fromRGB(150, 90, 170) },
}

-- Steinbruch: so viele abbaubare Steine gibt es.
GameConfig.AnzahlSteinvorkommen = 8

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

-- Namen ("Tags"), mit denen andere Skripte die Teile finden können.
-- Beispiel: CollectionService:GetTagged(GameConfig.Tags.Steinvorkommen)
GameConfig.Tags = {
	Steinvorkommen = "Steinvorkommen",
	Werkbank = "Werkbank",
	MauerSlot = "MauerSlot",
	Laden = "Laden",
}

return GameConfig
