-- WetterConfig: Einstellungen für Tag, Nacht und Wetter.
--
-- Benutzt von:
--   src/server/Wetter.server.luau      (Uhrzeit starten, Wetter auswürfeln)
--   src/server/Nachtlichter.server.luau (Fackeln an der Mauer und an der Grube, Lampen markieren)
--   src/client/TagNacht.client.luau     (Licht, Himmel, Regen, Uhr-Anzeige, Lichter an/aus)
--   src/server/Abbau.server.luau + src/client/Abbau.client.luau (Regen macht den Abbau etwas langsamer)
--
-- Zum Ausprobieren in Roblox Studio: Taste U = 3 Stunden vorspulen, Taste O = nächstes Wetter.

local WetterConfig = {}

----------------------------------------------------------------------
-- Tag und Nacht
----------------------------------------------------------------------

WetterConfig.TagMinuten = 16 -- so viele echte Minuten dauert ein ganzer Tag (mit Nacht)
WetterConfig.NachtAnteil = 0.3 -- so viel davon ist Nacht (18 bis 6 Uhr). 0.3 = knapp 5 Minuten Nacht
WetterConfig.Startzeit = 9 -- um diese Uhrzeit beginnt das Spiel (9 = 9 Uhr morgens)

-- Lichter gehen an, wenn es so dunkel ist (0 = heller Tag, 1 = tiefe Nacht)
WetterConfig.LichterAnAb = 0.35

-- Kleines Licht am eigenen Spieler in der Nacht, damit man in der Grube noch etwas sieht
WetterConfig.SpielerLicht = {
	An = true,
	Reichweite = 16,
	Helligkeit = 0.5,
}

----------------------------------------------------------------------
-- Lichter in der Nacht
----------------------------------------------------------------------
-- Andere Skripte können eigene Lichter einbauen: Ein Teil mit dem CollectionService-Tag
-- "Nachtlicht" leuchtet nur nachts (Neon, PointLight/SpotLight/Fire darin gehen an).
-- Ein Teil mit dem Tag "Nachtfenster" ist ein Fenster, das nachts warm leuchtet.
-- Beispiel: CollectionService:AddTag(lampe, WetterConfig.Tags.Nachtlicht)
WetterConfig.Tags = {
	Nachtlicht = "Nachtlicht",
	Nachtfenster = "Nachtfenster",
}

WetterConfig.FensterAnteil = 0.6 -- so viele Fenster leuchten nachts (0.6 = 60 %), die anderen bleiben dunkel
WetterConfig.FensterFarbe = Color3.fromRGB(200, 155, 95) -- etwas gedämpft, sonst blendet es nachts

-- Lampen nachts: so hell leuchten Neon-Lampen und Lichter (1 = volle Stärke). Kleiner = weniger grell.
WetterConfig.LampenHelligkeit = 0.55
WetterConfig.LichtReichweite = 400 -- Lichter, die weiter weg sind, bleiben aus (spart Leistung)

-- Fackeln entlang der Mauer und rund um die Grube
WetterConfig.Fackeln = {
	MauerAbstand = 3, -- so weit stehen die Fackeln vor der Mauer (Studs)
	GrubeAbstand = 4, -- so weit stehen die Fackeln von den Ecken der Grube weg
}

----------------------------------------------------------------------
-- Wetter
----------------------------------------------------------------------
-- Gewicht    = wie oft das Wetter kommt (größer = öfter)
-- Minuten    = so lange hält es an (zufällig zwischen den beiden Zahlen)
-- AbbauFaktor= so viel länger dauert die Pause zwischen zwei Schlägen (1.15 = 15 % langsamer)
-- Hinweis    = kurzer Text in der Uhr-Anzeige
-- Aussehen:
--   Helligkeit = wie hell die Sonne scheint (1 = normal)
--   Wolken     = wie viel Himmel bedeckt ist (0 bis 1), WolkenDunkel = graue Wolken (0 bis 1)
--   Dunst      = Nebel in der Luft (0 = klar, 1 = sehr neblig)
--   Regen      = wie stark es regnet (0 = gar nicht, 1 = stark)
--   Blitze     = true = ab und zu blitzt es
--   LichterAn  = true = Lampen gehen auch am Tag an, weil es so dunkel ist
WetterConfig.Arten = {
	{
		Id = "Sonnig",
		Name = "Sonnig",
		Symbol = "☀️",
		Gewicht = 4,
		Minuten = { 4, 7 },
		AbbauFaktor = 1,
		Helligkeit = 1,
		Wolken = 0.3,
		WolkenDunkel = 0,
		Dunst = 0,
		Regen = 0,
	},
	{
		Id = "Bewoelkt",
		Name = "Bewölkt",
		Symbol = "☁️",
		Gewicht = 3,
		Minuten = { 3, 5 },
		AbbauFaktor = 1,
		Helligkeit = 0.8,
		Wolken = 0.75,
		WolkenDunkel = 0.3,
		Dunst = 0.15,
		Regen = 0,
	},
	{
		Id = "Regen",
		Name = "Regen",
		Symbol = "🌧️",
		Gewicht = 2,
		Minuten = { 2, 4 },
		AbbauFaktor = 1.15,
		Hinweis = "Nasser Stein: Abbau etwas langsamer",
		Helligkeit = 0.6,
		Wolken = 0.9,
		WolkenDunkel = 0.6,
		Dunst = 0.3,
		Regen = 0.7,
	},
	{
		Id = "Gewitter",
		Name = "Gewitter",
		Symbol = "⛈️",
		Gewicht = 1,
		Minuten = { 1.5, 3 },
		AbbauFaktor = 1.25,
		Hinweis = "Gewitter: Abbau langsamer",
		Helligkeit = 0.4,
		Wolken = 1,
		WolkenDunkel = 0.85,
		Dunst = 0.35,
		Regen = 1,
		Blitze = true,
		LichterAn = true,
	},
	{
		Id = "Nebel",
		Name = "Nebel",
		Symbol = "🌫️",
		Gewicht = 1.5,
		Minuten = { 2, 4 },
		AbbauFaktor = 1,
		Helligkeit = 0.75,
		Wolken = 0.6,
		WolkenDunkel = 0.2,
		Dunst = 1,
		Regen = 0,
		LichterAn = true,
	},
}

-- Nach einem Gewitter scheint fast immer erst einmal die Sonne
WetterConfig.NachGewitter = "Sonnig"

function WetterConfig.art(id)
	for _, art in WetterConfig.Arten do
		if art.Id == id then
			return art
		end
	end
	return WetterConfig.Arten[1]
end

----------------------------------------------------------------------
-- Uhrzeit ausrechnen (Server und Client rechnen gleich)
----------------------------------------------------------------------

local function tagSekunden()
	return WetterConfig.TagMinuten * 60
end

-- Welche Uhrzeit (0 bis 24) ist es, wenn der Tag zur Serverzeit tagStart begonnen hat?
-- Der Tag (6 bis 18 Uhr) läuft langsamer als die Nacht, damit man meistens im Hellen spielt.
function WetterConfig.uhrzeit(serverZeit, tagStart)
	local n = WetterConfig.NachtAnteil
	local t = ((serverZeit - tagStart) / tagSekunden()) % 1
	if t < 1 - n then
		return 6 + 12 * t / (1 - n)
	end
	return (18 + 12 * (t - (1 - n)) / n) % 24
end

-- Welchen tagStart braucht man, damit es JETZT diese Uhrzeit ist?
function WetterConfig.tagStartFuer(serverZeit, uhrzeit)
	local n = WetterConfig.NachtAnteil
	local t
	local stunden = (uhrzeit - 6) % 24 -- Stunden seit 6 Uhr morgens
	if stunden < 12 then
		t = stunden / 12 * (1 - n)
	else
		t = (1 - n) + (stunden - 12) / 12 * n
	end
	return serverZeit - t * tagSekunden()
end

-- Wie dunkel ist es um diese Uhrzeit? 0 = heller Tag, 1 = tiefe Nacht, dazwischen Dämmerung
function WetterConfig.nachtWert(uhrzeit)
	if uhrzeit >= 7 and uhrzeit <= 17.5 then
		return 0
	elseif uhrzeit >= 19.5 or uhrzeit <= 5 then
		return 1
	elseif uhrzeit < 7 then
		return (7 - uhrzeit) / 2
	end
	return (uhrzeit - 17.5) / 2
end

-- Wetter-Test in Studio (Client -> Server)
WetterConfig.TestRemote = "WetterTest"

return WetterConfig
