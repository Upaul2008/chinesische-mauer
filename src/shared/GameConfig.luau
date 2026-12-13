-- GameConfig: Wo liegen die Bereiche der Karte, und wie groß sind sie?
-- Andere Skripte (Abbauen, Verarbeiten, Mauerbau) lesen diese Werte später aus.
--
-- Benutzen in einem anderen Skript:
--   local GameConfig = require(game.ReplicatedStorage.Shared.GameConfig)
--   print(GameConfig.Zonen.Steinbruch.Position)
--
-- Koordinaten: X geht von West (minus) nach Ost (plus).
-- Der Weg führt: Spawn -> Steinbruch -> Verarbeitung -> Mauer.

local GameConfig = {}

-- Die drei Bereiche der Karte.
-- Position = Mitte des Bereichs auf dem Boden, Groesse = Breite (X), Höhe (Y), Länge (Z).
GameConfig.Zonen = {
	Steinbruch = {
		Name = "Steinbruch",
		Position = Vector3.new(-110, 0, 0),
		Groesse = Vector3.new(70, 0, 80),
	},
	Verarbeitung = {
		Name = "Verarbeitung",
		Position = Vector3.new(0, 0, 0),
		Groesse = Vector3.new(40, 0, 40),
	},
	Mauer = {
		Name = "Mauer-Baustelle",
		Position = Vector3.new(120, 0, 0),
		Groesse = Vector3.new(30, 0, 130),
	},
}

-- Hier erscheint der Spieler (am Rand des Steinbruchs).
GameConfig.SpawnPosition = Vector3.new(-65, 0, 0)

-- Steinbruch: so viele abbaubare Steine gibt es.
GameConfig.AnzahlSteinvorkommen = 8

-- Mauer: die erhöhte Plattform, auf der gebaut wird.
GameConfig.MauerPlattformHoehe = 6 -- so hoch ist die Plattform (in Studs)
GameConfig.MauerPlattformBreite = 16 -- Breite der Plattform (X)
GameConfig.MauerPlattformLaenge = 120 -- Länge der Plattform (Z)

-- Ein Ziegel: 2 breit, 2 hoch, 4 lang.
GameConfig.ZiegelGroesse = Vector3.new(2, 2, 4)

-- So viele leere Ziegel-Plätze gibt es in der ersten Reihe der Mauer.
GameConfig.AnzahlMauerSlots = 24

-- Namen ("Tags"), mit denen andere Skripte die Teile finden können.
-- Beispiel: CollectionService:GetTagged(GameConfig.Tags.Steinvorkommen)
GameConfig.Tags = {
	Steinvorkommen = "Steinvorkommen",
	Werkbank = "Werkbank",
	MauerSlot = "MauerSlot",
}

return GameConfig
