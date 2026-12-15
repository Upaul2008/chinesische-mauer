-- GrabmaschineConfig: Einstellungen für die fahrbare Grabmaschine (das letzte Werkzeug).
--
-- Die Grabmaschine ist kein Werkzeug in der Hand, sondern ein kleines Kettenfahrzeug:
--   - Du steigst ein (Taste X, Knopf "Weg" auf dem Handy, oder einfach in die Grube klicken).
--   - W/S fährt vor und zurück, A/D dreht die Maschine (auch im Stand, sie hat Ketten).
--   - Mit der Maus (Handy: Knopf "Graben") bohrst du wie bisher, nur eben aus der Kabine heraus.
--   - Leertaste (Handy: Springen) = aussteigen. Die Maschine bleibt dann stehen, wo sie ist.
-- Server: src/server/Grabmaschine.luau (Modell, Ein- und Aussteigen)
-- Client: src/client/Grabmaschine.client.luau (Fahren, Bohrer drehen, Hinweis unten)

return {
	Tempo = 20, -- Höchsttempo vorwärts (Studs pro Sekunde). Ein Karren fährt ungefähr 30.
	Rueckwaerts = 0.6, -- rückwärts geht so ein Teil davon
	Beschleunigung = 30, -- so schnell wird sie jede Sekunde schneller
	Bremsen = 70,
	Drehen = 1.5, -- so schnell dreht sie sich (1.5 = gut 85° pro Sekunde), auch im Stand
	StufeMax = 3.5, -- so hohe Kanten fährt sie einfach hoch (Kraterränder in der Grube)
	EinsteigenWeite = 40, -- steht deine Maschine so nah, steigst du direkt ein, statt sie neu zu holen
	PlatzNachOben = 9, -- so viel Platz (Studs) braucht sie über dir (in Läden geht es nicht)
	Pause = 1.5, -- Sekunden zwischen zweimal Rufen
	-- Collision Groups: Fahrzeuge stoßen nicht gegen andere Fahrzeuge und nicht gegen Spieler.
	-- (Dieselben Namen benutzt auch das Fahrzeug-Skript, damit alles zusammenpasst.)
	KollisionFahrzeuge = "Fahrzeuge",
	KollisionSpieler = "Spieler",
}
