-- KasinoBau: baut das Kasino in der Stadt (gegenüber vom Fahrzeughändler).
-- Wird von Stadt.luau aufgerufen: KasinoBau.bauen(modell, basis, info, maxBreite, maxTiefe)
--
-- Drinnen (von der Tür aus gesehen):
--   links an der Wand   Spielautomaten  (Tag "Kasino", Spiel = "Automat")
--   links Mitte         Roulette-Tisch  (Spiel = "Roulette", Tag "KasinoRoulette" für Kessel und Kugel)
--   rechts vorne        Münzwurf-Tisch  (Tag "Kasino", Spiel = "Muenze")
--   rechts hinten       Blackjack-Tisch (Spiel = "Blackjack")
--   hinten an der Wand  das große Glücksrad (Tag "KasinoRad") mit Pult davor (Spiel = "Rad")
--   rechts vorne        eine Tafel mit den Regeln
-- Gespielt wird nur mit Gold aus dem Spiel. Die Regeln stehen in GameConfig.Kasino,
-- das Spielen selbst passiert in Kasino.server.luau und Kasino.client.luau.
--
-- Wie in Stadt.luau: x = quer, y = hoch, z = von der Straße (0) nach hinten.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Ladeneinrichtung = require(script.Parent.Ladeneinrichtung)
local Deko = require(script.Parent.Deko)

local teil = Ladeneinrichtung.teil

local KasinoBau = {}

local GOLD = Color3.fromRGB(230, 185, 60)
local ROT = Color3.fromRGB(150, 25, 35)
local DUNKELROT = Color3.fromRGB(90, 15, 20)
local SCHWARZ = Color3.fromRGB(25, 22, 25)
local FILZ = Color3.fromRGB(30, 110, 60)

local HOEHE = 14
local RAD_RADIUS = 4.6

-- Ein Text auf einer Seite eines Teils
local function aufschrift(t, text, farbe, schrift, seite)
	local oberflaeche = Instance.new("SurfaceGui")
	oberflaeche.Face = seite or Enum.NormalId.Front
	oberflaeche.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	oberflaeche.PixelsPerStud = 40
	oberflaeche.LightInfluence = 0
	oberflaeche.Parent = t
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextScaled = true
	l.TextWrapped = true
	l.Font = schrift or Enum.Font.GothamBold
	l.TextColor3 = farbe
	l.Parent = oberflaeche
	return l
end

local function spielPlatz(t, spiel)
	t:SetAttribute("Spiel", spiel)
	CollectionService:AddTag(t, GameConfig.Tags.Kasino)
end

local function lichtKugel(name, basis, lokal, farbe, gruppe, eltern)
	local kugel = teil(name, Vector3.new(0.6, 0.6, 0.6), basis, lokal, farbe, Enum.Material.Neon, eltern, Enum.PartType.Ball)
	kugel.CanCollide = false
	kugel.CastShadow = false
	kugel:SetAttribute("Gruppe", gruppe)
	CollectionService:AddTag(kugel, GameConfig.Tags.KasinoLicht)
	return kugel
end

----------------------------------------------------------------------
-- Spielautomat (vorne = -Z von cf)
----------------------------------------------------------------------

local function automat(cf, nummer, eltern)
	local m = Instance.new("Model")
	m.Name = "Spielautomat" .. nummer
	local korpus = teil("Korpus", Vector3.new(3, 4.5, 2.4), cf, CFrame.new(0, 2.25, 0.2), ROT, Enum.Material.SmoothPlastic, m)
	spielPlatz(korpus, "Automat")
	teil("Kopfteil", Vector3.new(3.2, 1.4, 2.6), cf, CFrame.new(0, 5.2, 0.2), GOLD, Enum.Material.Metal, m)
	local streifen = teil("Leuchtstreifen", Vector3.new(3.3, 0.3, 0.2), cf, CFrame.new(0, 5.2, -1.15), Color3.fromRGB(255, 80, 80), Enum.Material.Neon, m)
	streifen:SetAttribute("Gruppe", nummer % 2)
	CollectionService:AddTag(streifen, GameConfig.Tags.KasinoLicht)
	local name = teil("Name", Vector3.new(2.8, 0.9, 0.1), cf, CFrame.new(0, 5.2, -1.05), DUNKELROT, Enum.Material.SmoothPlastic, m)
	aufschrift(name, "DRACHENGOLD", GOLD, Enum.Font.Bangers)

	-- Bildschirm mit drei Walzen
	local schirm = teil("Bildschirm", Vector3.new(2.4, 1.4, 0.1), cf, CFrame.new(0, 3.5, -1.02), SCHWARZ, Enum.Material.Glass, m)
	local oberflaeche = Instance.new("SurfaceGui")
	oberflaeche.Face = Enum.NormalId.Front
	oberflaeche.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	oberflaeche.PixelsPerStud = 40
	oberflaeche.LightInfluence = 0
	oberflaeche.Parent = schirm
	local bilder = GameConfig.Kasino.Automat.Bilder
	for i = 1, 3 do
		local bild = bilder[(nummer + i * 2) % #bilder + 1]
		local feld = Instance.new("TextLabel")
		feld.Position = UDim2.fromScale((i - 1) / 3 + 0.02, 0.1)
		feld.Size = UDim2.fromScale(0.3, 0.8)
		feld.BackgroundColor3 = bild.Farbe
		feld.Text = bild.Name
		feld.TextScaled = true
		feld.Font = Enum.Font.GothamBold
		feld.TextColor3 = Color3.new(1, 1, 1)
		feld.Parent = oberflaeche
	end

	teil("Ablage", Vector3.new(3, 0.3, 1), cf, CFrame.new(0, 2.1, -1.3), GOLD, Enum.Material.Metal, m)
	teil("Knopf", Vector3.new(0.5, 0.2, 0.5), cf, CFrame.new(0.6, 2.3, -1.4), Color3.fromRGB(255, 220, 60), Enum.Material.Neon, m)
	-- Hebel an der Seite
	teil("Hebel", Vector3.new(0.25, 1.6, 0.25), cf, CFrame.new(1.7, 3.6, 0), Color3.fromRGB(180, 180, 185), Enum.Material.Metal, m)
	teil("Hebelkugel", Vector3.new(0.6, 0.6, 0.6), cf, CFrame.new(1.7, 4.5, 0), Color3.fromRGB(220, 30, 30), Enum.Material.SmoothPlastic, m, Enum.PartType.Ball)
	-- Hocker davor
	teil("Hockerbein", Vector3.new(0.3, 1.6, 0.3), cf, CFrame.new(0, 0.8, -3), GOLD, Enum.Material.Metal, m)
	teil("Hocker", Vector3.new(0.4, 1.6, 1.6), cf, CFrame.new(0, 1.7, -3) * CFrame.Angles(0, 0, math.rad(90)), DUNKELROT, Enum.Material.Fabric, m, Enum.PartType.Cylinder)
	m.Parent = eltern
end

----------------------------------------------------------------------
-- Münzwurf-Tisch
----------------------------------------------------------------------

local function muenzTisch(cf, eltern)
	local m = Instance.new("Model")
	m.Name = "Muenztisch"
	teil("Fuss", Vector3.new(3, 1, 1), cf, CFrame.new(0, 1.5, 0) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Metal, m, Enum.PartType.Cylinder)
	teil("Rand", Vector3.new(0.3, 5.4, 5.4), cf, CFrame.new(0, 3.05, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(110, 60, 35), Enum.Material.Wood, m, Enum.PartType.Cylinder)
	local platte = teil("Tisch", Vector3.new(0.3, 5, 5), cf, CFrame.new(0, 3.15, 0) * CFrame.Angles(0, 0, math.rad(90)), FILZ, Enum.Material.Fabric, m, Enum.PartType.Cylinder)
	spielPlatz(platte, "Muenze")
	local muenze = teil("Muenze", Vector3.new(0.25, 1.8, 1.8), cf, CFrame.new(0, 3.45, 0) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Metal, m, Enum.PartType.Cylinder)
	muenze.CanCollide = false
	-- Der Croupier steht hinter dem Tisch
	Ladeneinrichtung.figur(cf * CFrame.new(0, 0, 3.6), Color3.fromRGB(240, 240, 240), m, SCHWARZ)
	-- Zwei Hocker davor
	for _, x in { -1.3, 1.3 } do
		teil("Hockerbein", Vector3.new(0.3, 1.6, 0.3), cf, CFrame.new(x, 0.8, -3.4), GOLD, Enum.Material.Metal, m)
		teil("Hocker", Vector3.new(0.4, 1.6, 1.6), cf, CFrame.new(x, 1.7, -3.4) * CFrame.Angles(0, 0, math.rad(90)), DUNKELROT, Enum.Material.Fabric, m, Enum.PartType.Cylinder)
	end
	m.Parent = eltern
end

----------------------------------------------------------------------
-- Roulette-Tisch (vorne = -Z von cf, der Kessel liegt rechts bei +X)
----------------------------------------------------------------------

local KESSEL_RADIUS = 1.75 -- hier liegen die Fächer

local function rouletteTisch(cf, eltern)
	local m = Instance.new("Model")
	m.Name = "RouletteTisch"
	local holz = Color3.fromRGB(100, 55, 30)
	for _, x in { -4.4, 4.4 } do
		for _, z in { -2, 2 } do
			teil("Bein", Vector3.new(0.5, 2.8, 0.5), cf, CFrame.new(x, 1.4, z), holz, Enum.Material.Wood, m)
		end
	end
	teil("Rand", Vector3.new(10.6, 0.4, 5.6), cf, CFrame.new(0, 2.9, 0), holz, Enum.Material.Wood, m)
	local filz = teil("Tisch", Vector3.new(10, 0.2, 5), cf, CFrame.new(0, 3.1, 0), FILZ, Enum.Material.Fabric, m)
	spielPlatz(filz, "Roulette")

	-- Das Zahlenfeld auf dem Tisch (nur zum Anschauen): 0 und 3 Reihen mit je 12 Zahlen
	local feldBreite, feldTiefe = 0.5, 0.9
	local links = -4.6
	local nullFeld = teil("Feld0", Vector3.new(feldBreite, 0.05, feldTiefe * 3), cf, CFrame.new(links + feldBreite / 2, 3.22, 0), Color3.fromRGB(30, 140, 60), Enum.Material.SmoothPlastic, m)
	nullFeld.CanCollide = false
	for spalte = 1, 12 do
		for reihe = 1, 3 do
			local zahl = (spalte - 1) * 3 + (4 - reihe)
			local farbe = if GameConfig.rouletteRot(zahl) then Color3.fromRGB(190, 30, 35) else Color3.fromRGB(25, 25, 28)
			local feld = teil(
				"Feld" .. zahl,
				Vector3.new(feldBreite - 0.05, 0.05, feldTiefe - 0.05),
				cf,
				CFrame.new(links + feldBreite * (spalte + 0.5), 3.22, (reihe - 2) * feldTiefe),
				farbe,
				Enum.Material.SmoothPlastic,
				m
			)
			feld.CanCollide = false
		end
	end
	-- Ein paar Chips auf dem Tisch
	for i, farbe in { Color3.fromRGB(220, 40, 40), Color3.fromRGB(40, 90, 200), GOLD } do
		for h = 1, 3 + i do
			teil("Chip", Vector3.new(0.12, 0.5, 0.5), cf, CFrame.new(-3 + i * 0.7, 3.2 + h * 0.12, -1.9) * CFrame.Angles(0, 0, math.rad(90)), farbe, Enum.Material.SmoothPlastic, m, Enum.PartType.Cylinder).CanCollide = false
		end
	end

	-- Der Kessel: unten eine feste Schüssel mit Rand, darin dreht sich das Rad mit den Fächern
	local mitte = cf * CFrame.new(2.6, 3.55, 0)
	teil("Schuessel", Vector3.new(0.5, 5, 5), mitte, CFrame.new(0, -0.3, 0) * CFrame.Angles(0, 0, math.rad(90)), holz, Enum.Material.Wood, m, Enum.PartType.Cylinder)
	teil("Laufbahn", Vector3.new(0.1, 4.6, 4.6), mitte, CFrame.new(0, -0.02, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(150, 100, 60), Enum.Material.Wood, m, Enum.PartType.Cylinder)
	for i = 1, 28 do
		local winkel = i * 2 * math.pi / 28
		teil("Kesselrand", Vector3.new(0.6, 0.45, 0.25), mitte, CFrame.Angles(0, winkel, 0) * CFrame.new(0, 0.15, 2.45), holz, Enum.Material.Wood, m).CanCollide = false
	end

	local kessel = Instance.new("Model")
	kessel.Name = "Kessel"
	local reihenfolge = GameConfig.Kasino.Roulette.Kessel
	local schritt = 2 * math.pi / #reihenfolge
	local grund = teil("Grund", Vector3.new(0.12, 2 * KESSEL_RADIUS + 0.7, 2 * KESSEL_RADIUS + 0.7), mitte, CFrame.new(0, 0.02, 0) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Metal, kessel, Enum.PartType.Cylinder)
	grund.CanCollide = false
	for i, zahl in reihenfolge do
		local farbe = if zahl == 0 then Color3.fromRGB(30, 140, 60) elseif GameConfig.rouletteRot(zahl) then Color3.fromRGB(190, 30, 35) else Color3.fromRGB(25, 25, 28)
		local fach = teil("Fach" .. zahl, Vector3.new(0.26, 0.1, 0.6), mitte, CFrame.Angles(0, (i - 1) * schritt, 0) * CFrame.new(0, 0.1, KESSEL_RADIUS), farbe, Enum.Material.SmoothPlastic, kessel)
		fach.CanCollide = false
		aufschrift(fach, tostring(zahl), Color3.new(1, 1, 1), Enum.Font.GothamBold, Enum.NormalId.Top)
	end
	local kegel = teil("Kegel", Vector3.new(0.5, 1.9, 1.9), mitte, CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(120, 70, 35), Enum.Material.Wood, kessel, Enum.PartType.Cylinder)
	kegel.CanCollide = false
	for i = 0, 1 do
		teil("Kreuz", Vector3.new(1.8, 0.12, 0.15), mitte, CFrame.new(0, 0.62, 0) * CFrame.Angles(0, i * math.pi / 2, 0), GOLD, Enum.Material.Metal, kessel).CanCollide = false
	end
	teil("Knauf", Vector3.new(0.35, 0.35, 0.35), mitte, CFrame.new(0, 0.75, 0), GOLD, Enum.Material.Metal, kessel, Enum.PartType.Ball).CanCollide = false
	kessel.WorldPivot = mitte
	kessel.Parent = m

	-- Die Kugel (der Client lässt sie rollen)
	local kugel = teil("Kugel", Vector3.new(0.24, 0.24, 0.24), mitte, CFrame.new(0, 0.25, KESSEL_RADIUS), Color3.fromRGB(250, 250, 250), Enum.Material.SmoothPlastic, m, Enum.PartType.Ball)
	kugel.CanCollide = false
	kugel.CanQuery = false

	m:SetAttribute("KesselRadius", KESSEL_RADIUS)
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CollectionService:AddTag(m, GameConfig.Tags.KasinoRoulette)

	-- Croupier hinter dem Tisch
	Ladeneinrichtung.figur(cf * CFrame.new(0, 0, 3.6), Color3.fromRGB(240, 240, 240), m, SCHWARZ)
	m.Parent = eltern
end

----------------------------------------------------------------------
-- Blackjack-Tisch (vorne = -Z von cf)
----------------------------------------------------------------------

local function blackjackTisch(cf, eltern)
	local m = Instance.new("Model")
	m.Name = "BlackjackTisch"
	local holz = Color3.fromRGB(100, 55, 30)
	teil("Fuss", Vector3.new(6, 2.8, 2), cf, CFrame.new(0, 1.4, 0.5), holz, Enum.Material.Wood, m)
	teil("Rand", Vector3.new(8.6, 0.4, 4.6), cf, CFrame.new(0, 2.9, 0.3), holz, Enum.Material.Wood, m)
	-- vorne rund: ein halber Kreis aus einem Zylinder, der hinten unter dem Rand verschwindet
	teil("Rundung", Vector3.new(0.4, 8.6, 8.6), cf, CFrame.new(0, 2.88, -0.2) * CFrame.Angles(0, 0, math.rad(90)), holz, Enum.Material.Wood, m, Enum.PartType.Cylinder)
	local filz = teil("Tisch", Vector3.new(0.2, 8, 8), cf, CFrame.new(0, 3.05, -0.2) * CFrame.Angles(0, 0, math.rad(90)), FILZ, Enum.Material.Fabric, m, Enum.PartType.Cylinder)
	spielPlatz(filz, "Blackjack")
	-- Rückseite gerade abschneiden: eine Wand aus Holz, an der die Bank steht
	teil("Bankseite", Vector3.new(9, 0.6, 3.6), cf, CFrame.new(0, 3, 3.6), holz, Enum.Material.Wood, m)
	local schrift = teil("Schrift", Vector3.new(5, 0.05, 1.2), cf, CFrame.new(0, 3.17, -1.2), FILZ, Enum.Material.Fabric, m)
	schrift.CanCollide = false
	aufschrift(schrift, "BLACKJACK ZAHLT 3 ZU 2", GOLD, Enum.Font.GothamBold, Enum.NormalId.Top)
	-- Kartenschlitten, Chips und ein paar Karten
	teil("Kartenschlitten", Vector3.new(1, 0.7, 1.6), cf, CFrame.new(2.8, 3.5, 1.5), Color3.fromRGB(40, 20, 20), Enum.Material.Wood, m)
	for i, farbe in { Color3.fromRGB(220, 40, 40), Color3.fromRGB(40, 90, 200), GOLD, Color3.fromRGB(30, 30, 30) } do
		for h = 1, 4 do
			teil("Chip", Vector3.new(0.12, 0.5, 0.5), cf, CFrame.new(-2.5 + i * 0.6, 3.15 + h * 0.12, 2.3) * CFrame.Angles(0, 0, math.rad(90)), farbe, Enum.Material.SmoothPlastic, m, Enum.PartType.Cylinder).CanCollide = false
		end
	end
	for i = 1, 2 do
		local k = teil("Karte", Vector3.new(0.7, 0.03, 1), cf, CFrame.new(-0.4 + i * 0.5, 3.17, 0.6) * CFrame.Angles(0, math.rad(-10 + i * 12), 0), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, m)
		k.CanCollide = false
	end
	-- Hocker für die Spieler
	for _, x in { -2.6, 0, 2.6 } do
		teil("Hockerbein", Vector3.new(0.3, 1.6, 0.3), cf, CFrame.new(x, 0.8, -4.6), GOLD, Enum.Material.Metal, m)
		teil("Hocker", Vector3.new(0.4, 1.6, 1.6), cf, CFrame.new(x, 1.7, -4.6) * CFrame.Angles(0, 0, math.rad(90)), DUNKELROT, Enum.Material.Fabric, m, Enum.PartType.Cylinder)
	end
	Ladeneinrichtung.figur(cf * CFrame.new(0, 0, 4.4), Color3.fromRGB(240, 240, 240), m, SCHWARZ)
	m.Parent = eltern
end

----------------------------------------------------------------------
-- Glücksrad
----------------------------------------------------------------------

-- Ein Dreieck aus zwei Keilen. bc muss die längste Seite sein (oder gleich lang wie die längste).
local function dreieck(a, b, c, dicke, farbe, eltern)
	local ab, ac, bc = b - a, c - a, c - b
	local rechts = ac:Cross(ab).Unit
	local oben = bc:Cross(rechts).Unit
	local hinten = bc.Unit
	local hoehe = math.abs(ab:Dot(oben))
	local function keil(groesse, cf)
		local k = Instance.new("WedgePart")
		k.Name = "Feld"
		k.Size = groesse
		k.CFrame = cf
		k.Color = farbe
		k.Material = Enum.Material.SmoothPlastic
		k.Anchored = true
		k.CanCollide = false
		k.CastShadow = false
		k.Parent = eltern
	end
	keil(Vector3.new(dicke, hoehe, math.abs(ab:Dot(hinten))), CFrame.fromMatrix((a + b) / 2, rechts, oben, hinten))
	keil(Vector3.new(dicke, hoehe, math.abs(ac:Dot(hinten))), CFrame.fromMatrix((a + c) / 2, -rechts, oben, -hinten))
end

local function feldFarbe(wert)
	if wert <= 0 then
		return Color3.fromRGB(45, 40, 45)
	elseif wert < 1 then
		return Color3.fromRGB(60, 110, 190)
	elseif wert == 1 then
		return Color3.fromRGB(60, 160, 80)
	elseif wert < 2 then
		return Color3.fromRGB(150, 80, 190)
	elseif wert < 5 then
		return Color3.fromRGB(230, 120, 40)
	end
	return GOLD
end

local function feldText(wert)
	if wert <= 0 then
		return "0"
	end
	local text = string.format("%.1f", wert):gsub("%.0$", ""):gsub("%.", ",")
	return "x" .. text
end

-- radCf: Mitte des Rads, Z zeigt in den Raum (zum Spieler)
local function gluecksrad(radCf, eltern)
	local m = Instance.new("Model")
	m.Name = "Gluecksrad"
	local felder = GameConfig.Kasino.Rad.Felder
	local anzahl = #felder
	local r = RAD_RADIUS

	local platte = teil("Platte", Vector3.new(0.3, 2 * r + 1.4, 2 * r + 1.4), radCf, CFrame.new(0, 0, -0.3) * CFrame.Angles(0, math.rad(90), 0), GOLD, Enum.Material.Metal, m, Enum.PartType.Cylinder)
	platte.CanCollide = false

	-- Feld i liegt bei Winkel (i - 1) * 360° / anzahl, oben = 0°, im Uhrzeigersinn
	local schritt = 2 * math.pi / anzahl
	local mitte = radCf.Position
	for i, wert in felder do
		local winkel = (i - 1) * schritt
		local links = radCf * Vector3.new(r * math.sin(winkel - schritt / 2), r * math.cos(winkel - schritt / 2), 0)
		local rechts = radCf * Vector3.new(r * math.sin(winkel + schritt / 2), r * math.cos(winkel + schritt / 2), 0)
		dreieck(links, mitte, rechts, 0.3, feldFarbe(wert), m)
		-- Trennlinie zwischen den Feldern
		local linie = teil("Trennlinie", Vector3.new(0.12, r, 0.05), radCf, CFrame.Angles(0, 0, -(winkel - schritt / 2)) * CFrame.new(0, r / 2, 0.17), GOLD, Enum.Material.Metal, m)
		linie.CanCollide = false
		-- Beschriftung
		local schild = teil("Beschriftung", Vector3.new(1.8, 1, 0.05), radCf, CFrame.Angles(0, 0, -winkel) * CFrame.new(0, r * 0.68, 0.18), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, m)
		schild.Transparency = 1
		schild.CanCollide = false
		aufschrift(schild, feldText(wert), Color3.new(1, 1, 1), Enum.Font.GothamBlack, Enum.NormalId.Back)
	end
	-- Lämpchen am Rand
	for i = 1, anzahl * 2 do
		local winkel = (i - 0.5) * math.pi / anzahl
		lichtKugel("Lampe", radCf, CFrame.new((r + 0.35) * math.sin(winkel), (r + 0.35) * math.cos(winkel), 0.1), Color3.fromRGB(255, 230, 150), i % 2, m)
	end
	local achse = teil("Achse", Vector3.new(0.8, 1.4, 1.4), radCf, CFrame.new(0, 0, 0.3) * CFrame.Angles(0, math.rad(90), 0), GOLD, Enum.Material.Metal, m, Enum.PartType.Cylinder)
	achse.CanCollide = false

	m.WorldPivot = radCf
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CollectionService:AddTag(m, GameConfig.Tags.KasinoRad)
	m.Parent = eltern

	-- Der Zeiger oben dreht sich nicht mit
	local zeiger = teil("Zeiger", Vector3.new(1, 1, 0.4), radCf, CFrame.new(0, r + 0.5, 0.4) * CFrame.Angles(0, 0, math.rad(45)), Color3.fromRGB(230, 30, 30), Enum.Material.Neon, eltern)
	zeiger.CanCollide = false
end

----------------------------------------------------------------------
-- Das ganze Kasino
----------------------------------------------------------------------

function KasinoBau.bauen(modell, basis, info, maxBreite, maxTiefe)
	local breite = math.min(64, maxBreite)
	local tiefe = math.min(30, maxTiefe)
	local halb = breite / 2

	Ladeneinrichtung.huelle(modell, basis, breite, tiefe, HOEHE, info.Farbe, {
		glas = Color3.fromRGB(255, 210, 130),
		innen = Color3.fromRGB(120, 25, 30), -- rot lackierte Wände
	})
	-- Großes goldenes Palastdach mit Perle
	Deko.dach(modell, basis * CFrame.new(0, HOEHE, tiefe / 2), breite, tiefe, 7, Deko.Farben.DachGelb, { perle = true, ueberstand = 2.5 })
	-- Steinlöwen bewachen den Eingang
	for _, seite in { -1, 1 } do
		Deko.loewe(basis * CFrame.new(seite * 8, 0, -1.8), modell, 0.6)
	end

	-- Außen: großes Leuchtschild, Lämpchen, Vordach mit goldenen Säulen, roter Teppich
	local schild = teil("Kasinoschild", Vector3.new(24, 3.6, 0.6), basis, CFrame.new(0, HOEHE - 2.6, -0.4), DUNKELROT, Enum.Material.SmoothPlastic, modell)
	aufschrift(schild, "KASINO", Color3.fromRGB(255, 215, 80), Enum.Font.Bangers)
	teil("Schildrahmen", Vector3.new(24.6, 4.2, 0.4), basis, CFrame.new(0, HOEHE - 2.6, -0.2), GOLD, Enum.Material.Metal, modell)
	local nummer = 0
	for x = -halb + 1, halb - 1, 2 do
		nummer += 1
		lichtKugel("Lampe", basis, CFrame.new(x, HOEHE - 0.4, -0.5), if nummer % 2 == 0 then Color3.fromRGB(255, 220, 120) else Color3.fromRGB(255, 90, 90), nummer % 2, modell)
	end
	teil("Vordach", Vector3.new(11, 0.5, 4.5), basis, CFrame.new(0, 8.5, -2), GOLD, Enum.Material.Metal, modell)
	for _, x in { -4.8, 4.8 } do
		teil("Saeule", Vector3.new(0.9, 8.2, 0.9), basis, CFrame.new(x, 4.1, -3.8), GOLD, Enum.Material.Metal, modell)
	end
	teil("Teppich", Vector3.new(6, 0.06, 3), basis, CFrame.new(0, 0.24, -1.5), Color3.fromRGB(180, 20, 30), Enum.Material.Fabric, modell).CanCollide = false

	-- Innen: roter Teppich auf dem ganzen Boden
	teil("Teppichboden", Vector3.new(breite - 2.2, 0.06, tiefe - 2.2), basis, CFrame.new(0, 0.23, tiefe / 2), Color3.fromRGB(120, 20, 30), Enum.Material.Fabric, modell).CanCollide = false
	-- Säulen im Raum
	for _, x in { -12, 12 } do
		for _, z in { 10, 20 } do
			teil("Saeule", Vector3.new(1.4, HOEHE - 0.6, 1.4), basis, CFrame.new(x, HOEHE / 2 - 0.2, z), ROT, Enum.Material.SmoothPlastic, modell)
			teil("Saeulenring", Vector3.new(1.8, 0.5, 1.8), basis, CFrame.new(x, 0.5, z), GOLD, Enum.Material.Metal, modell)
			teil("Saeulenring", Vector3.new(1.8, 0.5, 1.8), basis, CFrame.new(x, HOEHE - 1, z), GOLD, Enum.Material.Metal, modell)
		end
	end
	-- Kronleuchter
	for _, x in { -18, 0, 18 } do
		local leuchter = teil("Kronleuchter", Vector3.new(2, 2, 2), basis, CFrame.new(x, HOEHE - 2.8, tiefe * 0.45), Color3.fromRGB(165, 135, 80), Enum.Material.Neon, modell, Enum.PartType.Ball)
		leuchter.CanCollide = false
		local licht = Instance.new("PointLight")
		licht.Color = Color3.fromRGB(255, 210, 150)
		licht.Range = 20
		licht.Brightness = 0.5
		licht.Parent = leuchter
		teil("Kette", Vector3.new(0.15, 2, 0.15), basis, CFrame.new(x, HOEHE - 1.5, tiefe * 0.45), GOLD, Enum.Material.Metal, modell).CanCollide = false
	end

	-- Lampion-Ketten quer durch den Saal
	for _, z in { 7, 23 } do
		Deko.lampionKette((basis * CFrame.new(-halb + 2, HOEHE - 1.4, z)).Position, (basis * CFrame.new(halb - 2, HOEHE - 1.4, z)).Position, 9, modell, false)
	end

	-- Ein goldener Drache schlängelt sich über die linke Wand (über den Automaten)
	local drache = Instance.new("Model")
	drache.Name = "Drache"
	local wandX = -halb + 1.4
	local glieder = 26
	for i = 0, glieder do
		local z = 4 + i * (tiefe - 8) / glieder
		local y = 10 + math.sin(i * 0.55) * 1.2
		local dicke = 1.1 - i / glieder * 0.6
		teil("Glied", Vector3.new(dicke, dicke, dicke), basis, CFrame.new(wandX, y, z), GOLD, Enum.Material.Metal, drache, Enum.PartType.Ball).CanCollide = false
		if i % 3 == 0 then
			teil("Zacke", Vector3.new(0.2, 0.7, 0.4), basis, CFrame.new(wandX, y + dicke / 2 + 0.2, z), Color3.fromRGB(200, 40, 30), Enum.Material.SmoothPlastic, drache).CanCollide = false
		end
	end
	local kopf = basis * CFrame.new(wandX + 0.2, 10, 3)
	teil("Kopf", Vector3.new(1.4, 1.3, 2), kopf, CFrame.new(), GOLD, Enum.Material.Metal, drache).CanCollide = false
	teil("Maul", Vector3.new(1, 0.5, 1.2), kopf, CFrame.new(0, -0.5, -1.2), Color3.fromRGB(200, 40, 30), Enum.Material.SmoothPlastic, drache).CanCollide = false
	for _, seite in { -1, 1 } do
		teil("Horn", Vector3.new(0.2, 1.2, 0.2), kopf, CFrame.new(seite * 0.4, 1, 0.5) * CFrame.Angles(math.rad(30), 0, 0), Color3.fromRGB(240, 230, 200), Enum.Material.SmoothPlastic, drache).CanCollide = false
		teil("Auge", Vector3.new(0.3, 0.3, 0.3), kopf, CFrame.new(seite * 0.55, 0.3, -0.6), Color3.fromRGB(255, 60, 40), Enum.Material.Neon, drache, Enum.PartType.Ball).CanCollide = false
		teil("Bart", Vector3.new(0.12, 0.12, 2.2), kopf, CFrame.new(seite * 0.5, -0.7, -1.6) * CFrame.Angles(math.rad(-20), 0, 0), GOLD, Enum.Material.Metal, drache).CanCollide = false
	end
	teil("Perle", Vector3.new(1, 1, 1), kopf, CFrame.new(0, -0.3, -2.8), Color3.fromRGB(255, 230, 150), Enum.Material.Neon, drache, Enum.PartType.Ball).CanCollide = false
	drache.Parent = modell

	-- Glückszeichen auf rot-goldenen Rauten an der rechten Wand
	for i, z in { 12, 18, 24 } do
		local raute = teil("Glueckszeichen", Vector3.new(0.15, 2.4, 2.4), basis, CFrame.new(halb - 1.2, 10, z) * CFrame.Angles(math.rad(45), 0, 0), Color3.fromRGB(190, 30, 35), Enum.Material.SmoothPlastic, modell)
		raute.CanCollide = false
		teil("Rautenrand", Vector3.new(0.1, 2.7, 2.7), basis, CFrame.new(halb - 1.12, 10, z) * CFrame.Angles(math.rad(45), 0, 0), GOLD, Enum.Material.Metal, modell).CanCollide = false
		local zeichenTeil = teil("Zeichen", Vector3.new(0.05, 1.8, 1.8), basis, CFrame.new(halb - 1.3, 10, z), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, modell)
		zeichenTeil.Transparency = 1
		zeichenTeil.CanCollide = false
		aufschrift(zeichenTeil, ({ "福", "財", "龍" })[i], GOLD, Enum.Font.GothamBlack, Enum.NormalId.Left)
	end

	local spieleOrdner = Instance.new("Folder")
	spieleOrdner.Name = "Spiele"
	spieleOrdner.Parent = modell

	-- Links: Spielautomaten an der Wand, schauen in den Raum (nach +x)
	local i = 0
	for z = 5, tiefe - 5, 5 do
		i += 1
		automat(basis * CFrame.new(-halb + 2.6, 0.2, z) * CFrame.Angles(0, -math.pi / 2, 0), i, spieleOrdner)
	end

	-- Rechts vorne ein Münzwurf-Tisch, rechts hinten der Blackjack-Tisch
	muenzTisch(basis * CFrame.new(halb - 8, 0.2, 8), spieleOrdner)
	blackjackTisch(basis * CFrame.new(halb - 9.5, 0.2, 20.5), spieleOrdner)

	-- Links in der Mitte der Roulette-Tisch, längs zur Wand, Spieler stehen auf der Raumseite
	rouletteTisch(basis * CFrame.new(-halb + 12.5, 0.2, 15) * CFrame.Angles(0, -math.pi / 2, 0), spieleOrdner)

	-- Hinten: das Glücksrad an der Wand, davor ein Pult
	local radCf = basis * CFrame.new(0, 7.6, tiefe - 2.8) * CFrame.Angles(0, math.pi, 0)
	gluecksrad(radCf, spieleOrdner)
	local pult = teil("Pult", Vector3.new(6, 3.4, 2), basis, CFrame.new(0, 1.9, tiefe - 6), DUNKELROT, Enum.Material.Wood, spieleOrdner)
	spielPlatz(pult, "Rad")
	teil("Pultplatte", Vector3.new(6.4, 0.2, 2.4), basis, CFrame.new(0, 3.7, tiefe - 6), GOLD, Enum.Material.Metal, spieleOrdner)
	local pultSchild = teil("Pultschild", Vector3.new(5, 1.4, 0.1), basis, CFrame.new(0, 2.2, tiefe - 7.05), DUNKELROT, Enum.Material.SmoothPlastic, spieleOrdner)
	aufschrift(pultSchild, "GLÜCKSRAD", GOLD, Enum.Font.Bangers)
	Ladeneinrichtung.figur(basis * CFrame.new(-6.5, 0.2, tiefe - 4.5), Color3.fromRGB(240, 240, 240), spieleOrdner, SCHWARZ)

	-- Rechts vorne an der Wand: die Regeln
	local k = GameConfig.Kasino
	local tafel = teil("Regeln", Vector3.new(0.2, 5, 7), basis, CFrame.new(halb - 1.2, 4.5, 4.5), SCHWARZ, Enum.Material.SmoothPlastic, modell)
	if not k.Spielbar then
		aufschrift(
			tafel,
			"NUR ZUM ANSCHAUEN\n\nAn diesen Tischen wird nicht mehr gespielt.\nSchau dich gern um!\n\nDein Gold steckst du besser in die Mauer.",
			Color3.fromRGB(255, 230, 170),
			Enum.Font.GothamMedium,
			Enum.NormalId.Left
		)
		return
	end
	aufschrift(
		tafel,
		"KASINO-REGELN\n\nNur mit Gold aus dem Spiel, nie mit Robux.\n"
			.. "Einsatz: ab "
			.. k.MinEinsatz
			.. " Gold, nach oben frei\n\n"
			.. "Münzwurf: richtig geraten = x"
			.. string.format("%.1f", k.Muenze.Gewinn):gsub("%.", ",")
			.. "\nGlücksrad: bis x"
			.. math.max(table.unpack(k.Rad.Felder))
			.. "\nAutomat: 3 Drachen = x"
			.. k.Automat.Bilder[#k.Automat.Bilder].Dreier
			.. "\nRoulette: eine Zahl = x"
			.. k.Roulette.Gewinne.Zahl
			.. "\nBlackjack zahlt 3 zu 2"
			.. "\n\nFast fair: Im Schnitt kommen 97 bis 99 von 100 Gold zurück.",
		Color3.fromRGB(255, 230, 170),
		Enum.Font.GothamMedium,
		Enum.NormalId.Left
	)
end

return KasinoBau
