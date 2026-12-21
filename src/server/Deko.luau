-- Deko: eine Sammlung kleiner Modelle, mit denen die Karte lebendig aussieht.
-- Lampions, Bänke, Fässer, Kisten, Karren, Marktstände, Bäume, Felsen und das
-- chinesische Dach mit den hochgezogenen Ecken.
--
-- Jede Funktion bekommt einen CFrame (Position und Blickrichtung auf dem Boden)
-- und einen Ordner, in den das Modell kommt. Vorne ist bei allen Modellen -Z
-- (also die Richtung, in die der CFrame schaut).
--
-- Benutzt von HausBau.luau (Häuser) und Ausschmueckung.luau (Plätze, Natur, Baustellen).
--
-- Leuchtende Teile (Lampions, Laternen, Feuer) bekommen den Tag "Nachtlicht".
-- Das Tag-Nacht-System schaltet sie nachts an.

local CollectionService = game:GetService("CollectionService")

local BauHelfer = require(script.Parent.BauHelfer)
local Kollision = require(script.Parent.Kollision)

local Deko = {}

local zufall = BauHelfer.zufall

----------------------------------------------------------------------
-- Farben, die überall gleich sind (damit alles zusammenpasst)
----------------------------------------------------------------------

Deko.Farben = {
	Rot = Color3.fromRGB(170, 35, 30), -- Säulen, Türrahmen
	Dunkelrot = Color3.fromRGB(115, 28, 25),
	Gold = Color3.fromRGB(225, 175, 60),
	Putz = Color3.fromRGB(236, 228, 210), -- helle Hauswand
	Papier = Color3.fromRGB(245, 228, 185), -- Fensterpapier
	Stein = Color3.fromRGB(150, 145, 135),
	SteinDunkel = Color3.fromRGB(105, 100, 95),
	Holz = Color3.fromRGB(115, 75, 45),
	HolzHell = Color3.fromRGB(165, 120, 75),
	HolzDunkel = Color3.fromRGB(70, 45, 30),
	DachGrau = Color3.fromRGB(70, 74, 80),
	DachGruen = Color3.fromRGB(45, 95, 80),
	DachGelb = Color3.fromRGB(215, 160, 45),
	DachBlau = Color3.fromRGB(45, 70, 110),
	Blatt = Color3.fromRGB(70, 125, 55),
	Bluete = Color3.fromRGB(245, 175, 200),
	Stoff = Color3.fromRGB(200, 60, 45),
	Gruenblau = Color3.fromRGB(45, 120, 120), -- bemalte Balken (wie in alten chinesischen Häusern)
	Stroh = Color3.fromRGB(200, 170, 105),
	Lehm = Color3.fromRGB(190, 160, 120),
	Bambus = Color3.fromRGB(150, 165, 80),
}
local F = Deko.Farben

Deko.LAMPION_ROT = Color3.fromRGB(215, 45, 35)
local LICHT_FARBE = Color3.fromRGB(255, 170, 100)

----------------------------------------------------------------------
-- Grundbausteine
----------------------------------------------------------------------

-- Ein festes Teil mit CFrame (statt nur Position)
function Deko.teil(name, groesse, cf, farbe, material, eltern)
	local teil = BauHelfer.neuesTeil(name, groesse, Vector3.zero, farbe, material, eltern)
	teil.CFrame = cf
	return teil
end
local teil = Deko.teil

-- Wie Deko.teil, aber man kann durchlaufen (für kleine Sachen, die nicht im Weg sein sollen)
function Deko.deko(name, groesse, cf, farbe, material, eltern)
	local t = teil(name, groesse, cf, farbe, material, eltern)
	t.CanCollide = false
	t.CastShadow = false
	return t
end
local deko = Deko.deko

-- Keil (schräges Teil). Die schräge Seite zeigt nach vorne (-Z), hinten (+Z) ist es hoch.
function Deko.keil(name, groesse, cf, farbe, material, eltern)
	local k = Instance.new("WedgePart")
	k.Name = name
	k.Size = groesse
	k.CFrame = cf
	k.Color = farbe
	k.Material = material
	k.Anchored = true
	k.TopSurface = Enum.SurfaceType.Smooth
	k.BottomSurface = Enum.SurfaceType.Smooth
	k.Parent = eltern
	return k
end
local keil = Deko.keil

-- Zylinder, der aufrecht steht (Roblox-Zylinder liegen sonst quer)
function Deko.saeule(name, durchmesser, hoehe, unten, farbe, material, eltern)
	local t = teil(name, Vector3.new(hoehe, durchmesser, durchmesser), CFrame.new(unten + Vector3.new(0, hoehe / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), farbe, material, eltern)
	t.Shape = Enum.PartType.Cylinder
	return t
end
local saeule = Deko.saeule

function Deko.kugel(name, durchmesser, mitte, farbe, material, eltern)
	local t = teil(name, Vector3.new(durchmesser, durchmesser, durchmesser), CFrame.new(mitte), farbe, material, eltern)
	t.Shape = Enum.PartType.Ball
	return t
end
local kugel = Deko.kugel

function Deko.modell(name, eltern)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = eltern
	return m
end
local modell = Deko.modell

-- Ein Teil zum Leuchten markieren. mitLicht = true hängt ein PointLight dran
-- (nicht jede Lampe bekommt eins, sonst wird das Spiel langsam).
function Deko.nachtlicht(t, mitLicht, reichweite, farbe)
	CollectionService:AddTag(t, "Nachtlicht")
	if mitLicht then
		local licht = Instance.new("PointLight")
		licht.Color = farbe or LICHT_FARBE
		licht.Range = reichweite or 16
		licht.Brightness = 1.2
		licht.Shadows = false
		licht.Parent = t
	end
	return t
end
local nachtlicht = Deko.nachtlicht

----------------------------------------------------------------------
-- Das chinesische Dach
----------------------------------------------------------------------

-- cf = Mitte oben auf den Wänden (da, wo das Dach anfängt), -Z ist vorne.
-- breite (X) und tiefe (Z) = Größe des Hauses darunter, hoehe = wie hoch der First ist.
-- optionen (alles freiwillig):
--   ueberstand  = so weit ragt das Dach über die Wände (Standard 2)
--   material    = Dachmaterial (Standard: Dachziegel)
--   firstFarbe  = Farbe von First und Ecken (Standard: dunkler als das Dach)
--   ohneEcken   = true: keine hochgezogenen Ecken (für kleine Dächer)
--   walm        = true: Walmdach (alle vier Seiten schräg, z. B. für Pagoden und Tore)
--   stroh       = true: Strohdach (dick, ohne Ziegelrippen und ohne hochgezogene Ecken)
--   ohneDetails = true: keine Ziegelrippen und keine Holzkonsolen (für kleine Dächer)
--   perle       = true: goldene Perle in der Mitte des Firsts
function Deko.dach(eltern, cf, breite, tiefe, hoehe, farbe, optionen)
	optionen = optionen or {}
	if optionen.stroh then
		return Deko.strohdach(eltern, cf, breite, tiefe, hoehe, farbe, optionen)
	end
	local u = optionen.ueberstand or 2
	local material = optionen.material or Enum.Material.ClayRoofTiles
	local firstFarbe = optionen.firstFarbe or farbe:Lerp(Color3.new(0, 0, 0), 0.35)
	local m = modell("Dach", eltern)

	local b = breite + 2 * u
	local t = tiefe + 2 * u

	if optionen.walm then
		-- Walmdach (alle Seiten schräg), vereinfacht als drei immer kleinere Stufen
		for stufe = 1, 3 do
			local anteil = 1 - (stufe - 1) * 0.3
			teil("Dach", Vector3.new(b * anteil, hoehe / 3, t * anteil), cf * CFrame.new(0, hoehe / 3 * (stufe - 0.5), 0), farbe, material, m)
		end
		teil("First", Vector3.new(b * 0.3, 0.7, t * 0.3), cf * CFrame.new(0, hoehe + 0.35, 0), firstFarbe, Enum.Material.Slate, m)
	else
		-- Satteldach: zwei Keile Rücken an Rücken
		keil("Dach", Vector3.new(b, hoehe, t / 2), cf * CFrame.new(0, hoehe / 2, -t / 4), farbe, material, m)
		keil("Dach", Vector3.new(b, hoehe, t / 2), cf * CFrame.new(0, hoehe / 2, t / 4) * CFrame.Angles(0, math.pi, 0), farbe, material, m)
		-- First (oberste Kante) mit hochgebogenen Enden
		teil("First", Vector3.new(b + 0.4, 0.8, 1), cf * CFrame.new(0, hoehe + 0.25, 0), firstFarbe, Enum.Material.Slate, m)
		for _, seite in { -1, 1 } do
			teil("FirstEnde", Vector3.new(0.9, 2.2, 1), cf * CFrame.new(seite * (b / 2 + 0.1), hoehe + 0.9, 0) * CFrame.Angles(0, 0, seite * math.rad(-25)), firstFarbe, Enum.Material.Slate, m)
			-- kleine Drachenfigur auf dem First-Ende (Kopf und Schwanz)
			teil("Firstfigur", Vector3.new(0.7, 0.7, 0.7), cf * CFrame.new(seite * (b / 2 - 1.4), hoehe + 1, 0), firstFarbe, Enum.Material.Slate, m)
			teil("Firstfigur", Vector3.new(0.4, 1, 0.4), cf * CFrame.new(seite * (b / 2 - 2), hoehe + 1.1, 0) * CFrame.Angles(0, 0, seite * math.rad(30)), firstFarbe, Enum.Material.Slate, m)
		end
		if optionen.perle then
			kugel("Perle", 1.4, (cf * CFrame.new(0, hoehe + 1.3, 0)).Position, F.Gold, Enum.Material.Metal, m)
			for _, seite in { -1, 1 } do
				teil("Flamme", Vector3.new(0.3, 1.2, 0.5), cf * CFrame.new(seite * 0.9, hoehe + 1.2, 0) * CFrame.Angles(0, 0, seite * math.rad(-35)), F.Gold, Enum.Material.Metal, m)
			end
		end

		-- Ziegelrippen: runde Ziegelreihen, die die Dachschräge hinunterlaufen
		if not optionen.ohneDetails then
			local winkel = math.atan2(hoehe, t / 2)
			local schraege = math.sqrt(hoehe * hoehe + (t / 2) ^ 2)
			local rippenFarbe = farbe:Lerp(Color3.new(0, 0, 0), 0.18)
			for _, seite in { 0, 1 } do
				local seiteCf = cf * CFrame.Angles(0, seite * math.pi, 0)
				local mitteSchraege = seiteCf * CFrame.new(0, hoehe / 2, -t / 4) * CFrame.Angles(-winkel, 0, 0)
				for x = -b / 2 + 0.9, b / 2 - 0.9, 1.6 do
					deko("Ziegelrippe", Vector3.new(0.45, 0.35, schraege - 0.6), mitteSchraege * CFrame.new(x, 0.17, 0), rippenFarbe, material, m)
				end
			end
		end
	end

	-- Holzkonsolen (Dougong) unter dem Dachrand vorne und hinten, bunt bemalt
	if not optionen.ohneDetails then
		local abstand = math.max(1.8, breite / math.max(1, math.floor(breite / 2.4)))
		for _, seite in { 0, 1 } do
			local seiteCf = cf * CFrame.Angles(0, seite * math.pi, 0)
			for x = -breite / 2 + 0.6, breite / 2 - 0.5, abstand do
				deko("Konsole", Vector3.new(0.7, 0.6, 1.4), seiteCf * CFrame.new(x, -0.55, -tiefe / 2 - 0.5), F.Gruenblau, Enum.Material.Wood, m)
				deko("Konsolenkopf", Vector3.new(0.9, 0.35, 0.5), seiteCf * CFrame.new(x, -0.1, -tiefe / 2 - 1.1), F.Gold:Lerp(F.Rot, 0.3), Enum.Material.Wood, m)
			end
		end
	end

	-- Traufe: ein flacher Rand rundherum, der nach außen leicht nach oben geht (das "Geschwungene")
	local randBreite = 1.6
	local neigung = math.rad(14)
	for i = 0, 3 do
		local quer = (i % 2 == 0)
		local laenge = if quer then b else t
		local abstand = if quer then t / 2 else b / 2
		local seiteCf = cf * CFrame.Angles(0, i * math.pi / 2, 0)
		teil("Traufe", Vector3.new(laenge + 0.2, 0.35, randBreite), seiteCf * CFrame.new(0, 0.15, -abstand - randBreite / 2 + 0.3) * CFrame.Angles(neigung, 0, 0), farbe, material, m)
		-- dunkle Kante darunter (sieht aus wie Dachbalken)
		deko("Traufbalken", Vector3.new(laenge - 0.4, 0.4, 0.5), seiteCf * CFrame.new(0, -0.15, -abstand + 0.4), F.HolzDunkel, Enum.Material.Wood, m)
	end

	-- Hochgezogene Ecken: an jeder Ecke ein kleiner Zipfel, der schräg nach oben zeigt
	if not optionen.ohneEcken then
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local eckPunkt = cf * CFrame.new(sx * (b / 2 + 0.6), 0.5, sz * (t / 2 + 0.6))
				local richtung = CFrame.lookAt(eckPunkt.Position, (cf * CFrame.new(sx * (b / 2 + 5), 2.2, sz * (t / 2 + 5))).Position)
				teil("Eckzipfel", Vector3.new(0.7, 0.5, 2.6), richtung * CFrame.new(0, 0, -0.8), firstFarbe, Enum.Material.Slate, m)
				teil("Eckspitze", Vector3.new(0.5, 0.9, 0.5), richtung * CFrame.new(0, 0.35, -2.1), firstFarbe, Enum.Material.Slate, m)
			end
		end
	end
	return m
end

-- Strohdach: dickes, weiches Dach aus Stroh mit Bündeln am First (für Bauernhäuser)
function Deko.strohdach(eltern, cf, breite, tiefe, hoehe, farbe, optionen)
	local u = optionen.ueberstand or 1.6
	local m = modell("Strohdach", eltern)
	farbe = farbe or F.Stroh
	local b = breite + 2 * u
	local t = tiefe + 2 * u
	keil("Stroh", Vector3.new(b, hoehe, t / 2), cf * CFrame.new(0, hoehe / 2, -t / 4), farbe, Enum.Material.Fabric, m)
	keil("Stroh", Vector3.new(b, hoehe, t / 2), cf * CFrame.new(0, hoehe / 2, t / 4) * CFrame.Angles(0, math.pi, 0), farbe, Enum.Material.Fabric, m)
	-- dicker, ausgefranster Rand unten
	for _, seite in { 0, 1 } do
		local seiteCf = cf * CFrame.Angles(0, seite * math.pi, 0)
		teil("Strohrand", Vector3.new(b + 0.4, 0.9, 1.4), seiteCf * CFrame.new(0, 0.1, -t / 2 + 0.5), farbe:Lerp(Color3.new(0, 0, 0), 0.12), Enum.Material.Fabric, m)
		-- Strohbündel, die über den Rand hängen
		for x = -b / 2 + 0.8, b / 2 - 0.8, 1.4 do
			deko("Halme", Vector3.new(0.9, 0.7, 0.5), seiteCf * CFrame.new(x, -0.4, -t / 2 + 0.1) * CFrame.Angles(math.rad(zufall:NextNumber(-15, 15)), 0, math.rad(zufall:NextNumber(-10, 10))), farbe:Lerp(Color3.new(1, 1, 1), 0.1), Enum.Material.Fabric, m)
		end
	end
	-- First: dicke Strohrolle, mit Seilen festgebunden
	local rolle = teil("Firstrolle", Vector3.new(b, 1.4, 1.4), cf * CFrame.new(0, hoehe + 0.2, 0), farbe:Lerp(Color3.new(0, 0, 0), 0.2), Enum.Material.Fabric, m)
	rolle.Shape = Enum.PartType.Cylinder
	for x = -b / 2 + 1, b / 2 - 1, 2.5 do
		deko("Seil", Vector3.new(0.25, 1.6, 1.6), cf * CFrame.new(x, hoehe + 0.2, 0), F.HolzDunkel, Enum.Material.Fabric, m).Shape = Enum.PartType.Cylinder
	end
	-- Holzlatten auf dem Dach, die das Stroh festhalten
	local winkel = math.atan2(hoehe, t / 2)
	local schraege = math.sqrt(hoehe * hoehe + (t / 2) ^ 2)
	for _, seite in { 0, 1 } do
		local mitteSchraege = cf * CFrame.Angles(0, seite * math.pi, 0) * CFrame.new(0, hoehe / 2, -t / 4) * CFrame.Angles(-winkel, 0, 0)
		for _, x in { -b / 3, 0, b / 3 } do
			deko("Latte", Vector3.new(0.3, 0.25, schraege - 1), mitteSchraege * CFrame.new(x, 0.15, 0), F.Holz, Enum.Material.Wood, m)
		end
	end
	return m
end

----------------------------------------------------------------------
-- Kleine Hausdetails (Bambus, Krüge, Brennholz, Chili-Ketten ...)
----------------------------------------------------------------------

-- Bambuszaun von a nach b: dicht stehende grüne Stangen mit Querlatte
function Deko.bambusZaun(a, b, eltern, hoehe)
	local m = modell("Bambuszaun", eltern)
	hoehe = hoehe or 4
	local laenge = (b - a).Magnitude
	local richtung = CFrame.lookAt(a, b)
	for d = 0.3, laenge, 0.75 do
		local h = hoehe + zufall:NextNumber(-0.3, 0.3)
		teil("Stange", Vector3.new(0.4, h, 0.4), richtung * CFrame.new(0, h / 2, -d), F.Bambus:Lerp(Color3.fromRGB(190, 180, 110), zufall:NextNumber(0, 0.5)), Enum.Material.SmoothPlastic, m)
	end
	for _, y in { hoehe * 0.3, hoehe * 0.75 } do
		teil("Querlatte", Vector3.new(0.25, 0.25, laenge), richtung * CFrame.new(0.3, y, -laenge / 2), F.HolzDunkel, Enum.Material.Wood, m)
	end
	return m
end

-- Großer Tonkrug (Wasser oder Reiswein)
function Deko.krug(boden, eltern, groesse)
	local m = modell("Krug", eltern)
	local g = groesse or 1
	local farbe = ({ Color3.fromRGB(90, 60, 40), Color3.fromRGB(60, 50, 45), Color3.fromRGB(130, 80, 50) })[zufall:NextInteger(1, 3)]
	kugel("Bauch", 2.4 * g, boden + Vector3.new(0, 1.2 * g, 0), farbe, Enum.Material.Slate, m)
	saeule("Hals", 1.3 * g, 0.6 * g, boden + Vector3.new(0, 2.2 * g, 0), farbe, Enum.Material.Slate, m)
	saeule("Deckel", 1.5 * g, 0.2 * g, boden + Vector3.new(0, 2.8 * g, 0), F.Holz, Enum.Material.Wood, m).CanCollide = false
	return m
end

-- Brennholz-Stapel an der Hauswand. cf schaut von der Wand weg.
function Deko.brennholz(cf, eltern)
	local m = modell("Brennholz", eltern)
	for reihe = 0, 3 do
		for i = 0, 4 - (reihe % 2) do
			local x = -2 + i * 1 + (reihe % 2) * 0.5
			local scheit = teil("Scheit", Vector3.new(2, 0.9, 0.9), cf * CFrame.new(x, 0.45 + reihe * 0.8, 0) * CFrame.Angles(0, math.rad(90), 0), F.HolzHell:Lerp(F.Holz, zufall:NextNumber(0, 1)), Enum.Material.Wood, m)
			scheit.Shape = Enum.PartType.Cylinder
		end
	end
	teil("Holzdach", Vector3.new(5.6, 0.3, 2.6), cf * CFrame.new(0, 3.6, 0.2) * CFrame.Angles(math.rad(-15), 0, 0), F.Stroh, Enum.Material.Fabric, m)
	return m
end

-- Kette aus getrockneten Chilis oder Maiskolben, die von oben herabhängt
function Deko.trockenKette(oben, eltern, mais)
	local m = modell(if mais then "Maiskette" else "Chilikette", eltern)
	deko("Schnur", Vector3.new(0.1, 3.2, 0.1), CFrame.new(oben - Vector3.new(0, 1.6, 0)), F.HolzDunkel, Enum.Material.Fabric, m)
	for i = 1, if mais then 4 else 9 do
		local y = -0.35 * i * (if mais then 2 else 1)
		if mais then
			deko("Mais", Vector3.new(0.6, 1.3, 0.6), CFrame.new(oben + Vector3.new(0, y, 0)) * CFrame.Angles(0, i, math.rad(10)), Color3.fromRGB(240, 190, 60), Enum.Material.SmoothPlastic, m)
		else
			deko("Chili", Vector3.new(0.3, 0.7, 0.3), CFrame.new(oben + Vector3.new(math.sin(i * 2) * 0.2, y, math.cos(i * 2) * 0.2)) * CFrame.Angles(0, 0, math.sin(i) * 0.4), Color3.fromRGB(200, 30, 25), Enum.Material.SmoothPlastic, m)
		end
	end
	return m
end

-- Kleine Bambus-Gruppe direkt am Haus (3 bis 5 Halme)
function Deko.bambusEcke(boden, eltern)
	return Deko.bambus(boden, eltern, zufall:NextInteger(3, 5))
end

----------------------------------------------------------------------
-- Lampions und Laternen
----------------------------------------------------------------------

-- Roter Papier-Lampion. oben = Aufhängepunkt. Gibt das leuchtende Teil zurück.
function Deko.lampion(oben, eltern, mitLicht, farbe)
	local m = modell("Lampion", eltern)
	farbe = farbe or Deko.LAMPION_ROT
	deko("Schnur", Vector3.new(0.12, 0.8, 0.12), CFrame.new(oben + Vector3.new(0, -0.4, 0)), F.HolzDunkel, Enum.Material.SmoothPlastic, m)
	deko("Deckel", Vector3.new(0.9, 0.25, 0.9), CFrame.new(oben + Vector3.new(0, -0.9, 0)), F.Gold, Enum.Material.SmoothPlastic, m)
	local koerper = kugel("Lampion", 1.6, oben + Vector3.new(0, -1.75, 0), farbe, Enum.Material.SmoothPlastic, m)
	koerper.CanCollide = false
	deko("Boden", Vector3.new(0.9, 0.25, 0.9), CFrame.new(oben + Vector3.new(0, -2.6, 0)), F.Gold, Enum.Material.SmoothPlastic, m)
	deko("Quaste", Vector3.new(0.25, 0.9, 0.25), CFrame.new(oben + Vector3.new(0, -3.2, 0)), F.Gold, Enum.Material.Fabric, m)
	nachtlicht(koerper, mitLicht, 18)
	m:SetAttribute("Oben", oben)
	CollectionService:AddTag(m, "Pendelt") -- pendelt im Wind (src/client/Umgebung.client.luau)
	return koerper
end

-- Kette aus Lampions zwischen zwei Punkten (hängt leicht durch)
function Deko.lampionKette(von, bis, anzahl, eltern, mitLicht)
	local m = modell("LampionKette", eltern)
	local durchhang = 1.5
	local function punkt(a)
		return von:Lerp(bis, a) - Vector3.new(0, durchhang * 4 * a * (1 - a), 0)
	end
	-- Schnur in ein paar geraden Stücken
	local stuecke = 6
	for i = 0, stuecke - 1 do
		local p1, p2 = punkt(i / stuecke), punkt((i + 1) / stuecke)
		deko("Schnur", Vector3.new(0.1, 0.1, (p2 - p1).Magnitude), CFrame.lookAt((p1 + p2) / 2, p2), F.HolzDunkel, Enum.Material.SmoothPlastic, m)
	end
	for i = 1, anzahl do
		local a = i / (anzahl + 1)
		-- nur der mittlere Lampion bekommt ein echtes Licht
		Deko.lampion(punkt(a), m, mitLicht and i == math.ceil(anzahl / 2))
	end
	return m
end

-- Straßenlaterne im chinesischen Stil: Steinsockel, roter Mast, Laternenhäuschen mit Dach
function Deko.strassenLaterne(boden, eltern)
	local m = modell("Laterne", eltern)
	teil("Sockel", Vector3.new(1.6, 1, 1.6), CFrame.new(boden + Vector3.new(0, 0.5, 0)), F.SteinDunkel, Enum.Material.Granite, m)
	teil("Mast", Vector3.new(0.6, 9, 0.6), CFrame.new(boden + Vector3.new(0, 5.5, 0)), F.Dunkelrot, Enum.Material.Wood, m)
	teil("Kragen", Vector3.new(1.4, 0.4, 1.4), CFrame.new(boden + Vector3.new(0, 10, 0)), F.HolzDunkel, Enum.Material.Wood, m)
	local glas = teil("Lampe", Vector3.new(1.2, 1.6, 1.2), CFrame.new(boden + Vector3.new(0, 11, 0)), Color3.fromRGB(255, 225, 160), Enum.Material.Neon, m)
	nachtlicht(glas, true, 22, Color3.fromRGB(255, 215, 150))
	for _, x in { -0.6, 0.6 } do
		for _, z in { -0.6, 0.6 } do
			deko("Stab", Vector3.new(0.18, 1.6, 0.18), CFrame.new(boden + Vector3.new(x, 11, z)), F.HolzDunkel, Enum.Material.Wood, m)
		end
	end
	local dachCf = CFrame.new(boden + Vector3.new(0, 11.8, 0))
	keil("Dach", Vector3.new(2.4, 0.9, 1.2), dachCf * CFrame.new(0, 0.45, -0.6), F.DachGrau, Enum.Material.Slate, m)
	keil("Dach", Vector3.new(2.4, 0.9, 1.2), dachCf * CFrame.new(0, 0.45, 0.6) * CFrame.Angles(0, math.pi, 0), F.DachGrau, Enum.Material.Slate, m)
	deko("Spitze", Vector3.new(0.35, 0.6, 0.35), dachCf * CFrame.new(0, 1.2, 0), F.Gold, Enum.Material.SmoothPlastic, m)
	return m
end

-- Steinlaterne (für Gärten und Tempel), wie eine kleine Pagode aus Stein
function Deko.steinLaterne(boden, eltern)
	local m = modell("Steinlaterne", eltern)
	teil("Fuss", Vector3.new(1.8, 0.6, 1.8), CFrame.new(boden + Vector3.new(0, 0.3, 0)), F.SteinDunkel, Enum.Material.Granite, m)
	teil("Saeule", Vector3.new(0.8, 2.4, 0.8), CFrame.new(boden + Vector3.new(0, 1.8, 0)), F.Stein, Enum.Material.Granite, m)
	teil("Teller", Vector3.new(1.8, 0.4, 1.8), CFrame.new(boden + Vector3.new(0, 3.2, 0)), F.Stein, Enum.Material.Granite, m)
	local licht = teil("Licht", Vector3.new(1.1, 1.1, 1.1), CFrame.new(boden + Vector3.new(0, 3.95, 0)), Color3.fromRGB(255, 215, 140), Enum.Material.Neon, m)
	nachtlicht(licht, false)
	teil("Hut", Vector3.new(2.4, 0.5, 2.4), CFrame.new(boden + Vector3.new(0, 4.75, 0)) * CFrame.Angles(0, math.rad(45), 0), F.Stein, Enum.Material.Granite, m)
	teil("Knopf", Vector3.new(0.6, 0.6, 0.6), CFrame.new(boden + Vector3.new(0, 5.3, 0)), F.Stein, Enum.Material.Granite, m)
	return m
end

----------------------------------------------------------------------
-- Möbel und Kleinkram
----------------------------------------------------------------------

function Deko.bank(cf, eltern)
	local m = modell("Bank", eltern)
	teil("Sitz", Vector3.new(5, 0.4, 1.6), cf * CFrame.new(0, 1.6, 0), F.HolzHell, Enum.Material.WoodPlanks, m)
	teil("Lehne", Vector3.new(5, 1.4, 0.3), cf * CFrame.new(0, 2.6, 0.75) * CFrame.Angles(math.rad(-10), 0, 0), F.HolzHell, Enum.Material.WoodPlanks, m)
	for _, x in { -2, 2 } do
		teil("Bein", Vector3.new(0.5, 1.4, 1.4), cf * CFrame.new(x, 0.7, 0), F.SteinDunkel, Enum.Material.Granite, m)
	end
	return m
end

function Deko.fass(boden, eltern, farbe)
	local m = modell("Fass", eltern)
	local f = farbe or F.Holz
	local koerper = saeule("Fass", 2.2, 2.8, boden, f, Enum.Material.Wood, m)
	koerper.CFrame = koerper.CFrame * CFrame.Angles(zufall:NextNumber(0, 6), 0, 0)
	for _, y in { 0.5, 2.3 } do
		saeule("Reifen", 2.35, 0.25, boden + Vector3.new(0, y, 0), Color3.fromRGB(60, 60, 60), Enum.Material.Metal, m).CanCollide = false
	end
	return m
end

function Deko.kiste(cf, groesse, eltern)
	local m = modell("Kiste", eltern)
	groesse = groesse or 2.4
	teil("Kiste", Vector3.new(groesse, groesse, groesse), cf * CFrame.new(0, groesse / 2, 0), F.HolzHell, Enum.Material.WoodPlanks, m)
	-- dunkle Leisten an den Kanten vorne und hinten
	for _, z in { -1, 1 } do
		deko("Leiste", Vector3.new(groesse + 0.1, 0.3, 0.1), cf * CFrame.new(0, groesse - 0.15, z * (groesse / 2 + 0.02)), F.Holz, Enum.Material.Wood, m)
		deko("Leiste", Vector3.new(groesse + 0.1, 0.3, 0.1), cf * CFrame.new(0, 0.15, z * (groesse / 2 + 0.02)), F.Holz, Enum.Material.Wood, m)
		deko("Kreuz", Vector3.new(0.3, groesse * 1.3, 0.1), cf * CFrame.new(0, groesse / 2, z * (groesse / 2 + 0.03)) * CFrame.Angles(0, 0, math.rad(45)), F.Holz, Enum.Material.Wood, m)
	end
	return m
end

-- Ein kleiner Stapel aus Kisten und Fässern
function Deko.stapel(cf, eltern)
	local m = modell("Stapel", eltern)
	Deko.kiste(cf * CFrame.new(-1.3, 0, 0) * CFrame.Angles(0, math.rad(zufall:NextNumber(-10, 10)), 0), 2.4, m)
	Deko.kiste(cf * CFrame.new(1.3, 0, 0.2) * CFrame.Angles(0, math.rad(zufall:NextNumber(-10, 10)), 0), 2.2, m)
	Deko.kiste(cf * CFrame.new(-0.6, 2.4, 0) * CFrame.Angles(0, math.rad(zufall:NextNumber(-20, 20)), 0), 1.8, m)
	Deko.fass((cf * CFrame.new(0.2, 0, 2.4)).Position, m)
	return m
end

-- Holzkarren mit zwei Rädern und Ladung (steine = true: mit Steinbrocken)
function Deko.karren(cf, eltern, steine)
	local m = modell("Karren", eltern)
	teil("Ladeflaeche", Vector3.new(3.6, 0.4, 5), cf * CFrame.new(0, 2, 0), F.HolzHell, Enum.Material.WoodPlanks, m)
	for _, x in { -1.7, 1.7 } do
		teil("Seitenbrett", Vector3.new(0.3, 1.2, 5), cf * CFrame.new(x, 2.8, 0), F.Holz, Enum.Material.WoodPlanks, m)
		local rad = teil("Rad", Vector3.new(0.4, 3.2, 3.2), cf * CFrame.new(x * 1.2, 1.6, 0.3), F.HolzDunkel, Enum.Material.Wood, m)
		rad.Shape = Enum.PartType.Cylinder
		teil("Nabe", Vector3.new(0.5, 0.8, 0.8), cf * CFrame.new(x * 1.25, 1.6, 0.3), Color3.fromRGB(60, 60, 60), Enum.Material.Metal, m).Shape = Enum.PartType.Cylinder
		-- Deichsel zum Ziehen
		teil("Griff", Vector3.new(0.3, 0.3, 4), cf * CFrame.new(x * 0.8, 1.6, -4) * CFrame.Angles(math.rad(-12), 0, 0), F.Holz, Enum.Material.Wood, m)
	end
	teil("Rueckbrett", Vector3.new(3.6, 1.2, 0.3), cf * CFrame.new(0, 2.8, 2.4), F.Holz, Enum.Material.WoodPlanks, m)
	if steine then
		for i = 1, 4 do
			local g = zufall:NextNumber(1, 1.6)
			teil("Stein", Vector3.new(g, g * 0.8, g), cf * CFrame.new(zufall:NextNumber(-0.8, 0.8), 2.6 + g * 0.3, -1.8 + i * 0.9) * CFrame.Angles(zufall:NextNumber(0, 1), zufall:NextNumber(0, 3), 0), F.Stein, Enum.Material.Slate, m)
		end
	else
		Deko.kiste(cf * CFrame.new(0, 2.2, 1), 1.8, m)
		saeule("Sack", 1.4, 1.2, (cf * CFrame.new(0.3, 2.2, -1.2)).Position, Color3.fromRGB(200, 180, 140), Enum.Material.Fabric, m)
	end
	return m
end

-- Blumenkübel aus Stein mit Busch oder Blumen
function Deko.kuebel(boden, eltern, blumen)
	local m = modell("Kuebel", eltern)
	teil("Kuebel", Vector3.new(2.6, 1.6, 2.6), CFrame.new(boden + Vector3.new(0, 0.8, 0)), F.Stein, Enum.Material.Granite, m)
	teil("Rand", Vector3.new(3, 0.3, 3), CFrame.new(boden + Vector3.new(0, 1.65, 0)), F.SteinDunkel, Enum.Material.Granite, m)
	local busch = kugel("Busch", 2.6, boden + Vector3.new(0, 2.4, 0), F.Blatt, Enum.Material.LeafyGrass, m)
	busch.CanCollide = false
	if blumen then
		local farben = { Color3.fromRGB(230, 60, 70), Color3.fromRGB(250, 200, 60), Color3.fromRGB(245, 170, 200) }
		for i = 1, 4 do
			local w = i * math.pi / 2 + 0.4
			kugel("Bluete", 0.7, boden + Vector3.new(math.cos(w) * 0.9, 3.2, math.sin(w) * 0.9), farben[(i % 3) + 1], Enum.Material.SmoothPlastic, m).CanCollide = false
		end
	end
	Kollision.deko(m) -- Wagen fahren hindurch, statt hängen zu bleiben
	return m
end

-- Blumentopf (klein, für Fensterbänke und Hauseingänge)
function Deko.topf(boden, eltern)
	local m = modell("Topf", eltern)
	saeule("Topf", 1.3, 1.1, boden, Color3.fromRGB(150, 80, 50), Enum.Material.Slate, m)
	kugel("Pflanze", 1.5, boden + Vector3.new(0, 1.6, 0), F.Blatt, Enum.Material.LeafyGrass, m).CanCollide = false
	Kollision.deko(m)
	return m
end

-- Steinlöwe (Wächterfigur vor Toren). Schaut nach vorne (-Z). massstab = Größe (1 = normal).
function Deko.loewe(cf, eltern, massstab)
	local s = massstab or 1
	local m = modell("Steinloewe", eltern)
	local stein = Color3.fromRGB(175, 170, 160)
	local function an(x, y, z)
		return cf * CFrame.new(x * s, y * s, z * s)
	end
	teil("Sockel", Vector3.new(2.6, 2, 3.6) * s, an(0, 1, 0), F.SteinDunkel, Enum.Material.Granite, m)
	teil("Koerper", Vector3.new(2, 2, 2.8) * s, an(0, 3, 0.3), stein, Enum.Material.Granite, m)
	teil("Brust", Vector3.new(1.8, 2.2, 1.2) * s, an(0, 3.9, -0.8), stein, Enum.Material.Granite, m)
	kugel("Kopf", 2.2 * s, an(0, 5.4, -0.9).Position, stein, Enum.Material.Granite, m)
	-- Mähne: Locken als kleine Kugeln
	for i = 0, 5 do
		local w = i / 5 * math.pi
		kugel("Locke", 0.8 * s, an(math.cos(w) * 1.1, 5.4 + math.sin(w) * 1.1, -0.4).Position, stein:Lerp(Color3.new(0, 0, 0), 0.15), Enum.Material.Granite, m)
	end
	teil("Maul", Vector3.new(1.2, 0.5, 0.6) * s, an(0, 5, -1.9), stein:Lerp(Color3.new(0, 0, 0), 0.2), Enum.Material.Granite, m)
	kugel("Ball", 1 * s, an(0.7, 2.5, -1.6).Position, stein, Enum.Material.Granite, m)
	return m
end

-- Holzzaun von a nach b (Bodenpunkte)
function Deko.zaun(a, b, eltern, farbe)
	local m = modell("Zaun", eltern)
	farbe = farbe or F.Holz
	local laenge = (b - a).Magnitude
	local richtung = CFrame.lookAt(a, b)
	local anzahl = math.max(1, math.floor(laenge / 4))
	for i = 0, anzahl do
		teil("Pfosten", Vector3.new(0.5, 3, 0.5), richtung * CFrame.new(0, 1.5, -laenge * i / anzahl), farbe, Enum.Material.Wood, m)
	end
	for _, y in { 1.2, 2.4 } do
		teil("Latte", Vector3.new(0.25, 0.35, laenge), richtung * CFrame.new(0, y, -laenge / 2), farbe, Enum.Material.Wood, m)
	end
	return m
end

-- Fahne an einem Mast (Wimpel im chinesischen Stil)
function Deko.fahne(boden, eltern, farbe, hoehe)
	local m = modell("Fahne", eltern)
	hoehe = hoehe or 14
	teil("Mast", Vector3.new(0.5, hoehe, 0.5), CFrame.new(boden + Vector3.new(0, hoehe / 2, 0)), F.HolzDunkel, Enum.Material.Wood, m)
	deko("Spitze", Vector3.new(0.7, 0.7, 0.7), CFrame.new(boden + Vector3.new(0, hoehe + 0.3, 0)), F.Gold, Enum.Material.SmoothPlastic, m)
	deko("Stange", Vector3.new(3.4, 0.25, 0.25), CFrame.new(boden + Vector3.new(1.7, hoehe - 0.6, 0)), F.HolzDunkel, Enum.Material.Wood, m)
	-- Das Tuch besteht aus Streifen, damit es im Wind weht (src/client/Umgebung.client.luau)
	local oben = boden + Vector3.new(1.75, hoehe - 0.8, 0)
	for i = 1, 6 do
		local streifen = deko("Tuch" .. i, Vector3.new(3.2, 1.06, 0.1), CFrame.new(oben - Vector3.new(0, i - 0.5, 0)), farbe or F.Stoff, Enum.Material.Fabric, m)
		streifen.CastShadow = i % 2 == 0
	end
	deko("Saum", Vector3.new(3.2, 0.4, 0.15), CFrame.new(oben - Vector3.new(0, 5.8, 0)), F.Gold, Enum.Material.Fabric, m)
	m:SetAttribute("Oben", oben)
	CollectionService:AddTag(m, "WehendeFahne")
	return m
end

-- Wegweiser mit zwei Pfeilen. texte = { "Steinbruch", "Mauer" }, cf schaut die Straße entlang.
function Deko.wegweiser(cf, texte, eltern)
	local m = modell("Wegweiser", eltern)
	teil("Pfahl", Vector3.new(0.6, 7, 0.6), cf * CFrame.new(0, 3.5, 0), F.Holz, Enum.Material.Wood, m)
	for i, text in texte do
		local seite = if i % 2 == 1 then -1 else 1
		local schild = teil("Pfeil", Vector3.new(4.4, 1, 0.3), cf * CFrame.new(seite * 2, 6.4 - i * 1.3, 0), F.HolzHell, Enum.Material.WoodPlanks, m)
		for _, flaeche in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = flaeche
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 40
			gui.Parent = schild
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.TextScaled = true
			label.Font = Enum.Font.GothamBold
			label.TextColor3 = F.HolzDunkel
			local pfeil = if (seite == -1) == (flaeche == Enum.NormalId.Front) then "‹ " .. text else text .. " ›"
			label.Text = pfeil
			label.Parent = gui
		end
	end
	return m
end

-- Brunnen mit Holzdach und Eimer
function Deko.brunnen(boden, eltern)
	local m = modell("Brunnen", eltern)
	local ring = saeule("Ring", 5, 2.4, boden, F.Stein, Enum.Material.Cobblestone, m)
	ring.Name = "Ring"
	local wasser = saeule("Wasser", 4, 0.2, boden + Vector3.new(0, 2, 0), Color3.fromRGB(60, 110, 140), Enum.Material.Glass, m)
	wasser.CanCollide = false
	for _, x in { -2.2, 2.2 } do
		teil("Pfosten", Vector3.new(0.5, 5.5, 0.5), CFrame.new(boden + Vector3.new(x, 2.75, 0)), F.Holz, Enum.Material.Wood, m)
	end
	local walze = teil("Walze", Vector3.new(4.6, 0.6, 0.6), CFrame.new(boden + Vector3.new(0, 4.4, 0)), F.HolzDunkel, Enum.Material.Wood, m)
	walze.Shape = Enum.PartType.Cylinder
	deko("Seil", Vector3.new(0.12, 1.6, 0.12), CFrame.new(boden + Vector3.new(0, 3.5, 0)), Color3.fromRGB(190, 170, 120), Enum.Material.Fabric, m)
	saeule("Eimer", 0.8, 0.8, boden + Vector3.new(0, 2.4, 0), F.Holz, Enum.Material.Wood, m).CanCollide = false
	Deko.dach(m, CFrame.new(boden + Vector3.new(0, 5.5, 0)), 4.4, 3, 1.4, F.DachGrau, { ueberstand = 0.8, ohneEcken = true, ohneDetails = true })
	return m
end

----------------------------------------------------------------------
-- Marktstand
----------------------------------------------------------------------

local waren = {
	{ Color3.fromRGB(230, 120, 40), Enum.Material.SmoothPlastic, true }, -- Orangen
	{ Color3.fromRGB(200, 40, 40), Enum.Material.SmoothPlastic, true }, -- Äpfel
	{ Color3.fromRGB(110, 170, 60), Enum.Material.SmoothPlastic, true }, -- Kohl
	{ Color3.fromRGB(240, 230, 200), Enum.Material.SmoothPlastic, true }, -- Dampfnudeln
	{ Color3.fromRGB(70, 110, 170), Enum.Material.Fabric, false }, -- Stoffballen
	{ Color3.fromRGB(190, 60, 120), Enum.Material.Fabric, false },
	{ Color3.fromRGB(150, 110, 70), Enum.Material.Wood, false }, -- Holzschalen
}
local standDaecher = {
	Color3.fromRGB(200, 55, 45),
	Color3.fromRGB(230, 170, 50),
	Color3.fromRGB(60, 120, 150),
	Color3.fromRGB(80, 140, 80),
	Color3.fromRGB(240, 235, 220),
}

-- Marktstand: Theke mit Waren, Stoffdach, Lampion. cf schaut zur Kundschaft (-Z).
function Deko.marktstand(cf, eltern)
	local m = modell("Marktstand", eltern)
	local breite, tiefe = 7, 4.5
	teil("Theke", Vector3.new(breite, 3, 1.4), cf * CFrame.new(0, 1.5, -tiefe / 2 + 0.7), F.HolzHell, Enum.Material.WoodPlanks, m)
	teil("Platte", Vector3.new(breite + 0.4, 0.3, 1.8), cf * CFrame.new(0, 3.1, -tiefe / 2 + 0.7), F.Holz, Enum.Material.Wood, m)
	for _, x in { -breite / 2, breite / 2 } do
		for _, z in { -tiefe / 2, tiefe / 2 } do
			teil("Pfosten", Vector3.new(0.4, 7, 0.4), cf * CFrame.new(x, 3.5, z), F.Holz, Enum.Material.Wood, m)
		end
	end
	-- Waren auf der Theke
	local ware = waren[zufall:NextInteger(1, #waren)]
	if ware[3] then
		for i = 0, 5 do
			local x = -breite / 2 + 0.9 + i * (breite - 1.8) / 5
			kugel("Ware", 0.8, (cf * CFrame.new(x, 3.7, -tiefe / 2 + 0.5)).Position, ware[1], ware[2], m).CanCollide = false
			kugel("Ware", 0.8, (cf * CFrame.new(x + 0.3, 3.7, -tiefe / 2 + 1.1)).Position, ware[1], ware[2], m).CanCollide = false
		end
	else
		for i = 0, 3 do
			local x = -breite / 2 + 1.2 + i * (breite - 2.4) / 3
			local rolle = teil("Ware", Vector3.new(1.6, 0.8, 0.8), cf * CFrame.new(x, 3.65, -tiefe / 2 + 0.7), ware[1]:Lerp(Color3.new(1, 1, 1), i * 0.12), ware[2], m)
			rolle.Shape = Enum.PartType.Cylinder
			rolle.CanCollide = false
		end
	end
	-- Ware hinten im Regal
	Deko.kiste(cf * CFrame.new(-2, 0, tiefe / 2 - 1), 1.6, m)
	Deko.kiste(cf * CFrame.new(2, 0, tiefe / 2 - 1), 1.6, m)
	-- Stoffdach (schräg, vorne tiefer)
	local dachFarbe = standDaecher[zufall:NextInteger(1, #standDaecher)]
	local tuch = teil("Stoffdach", Vector3.new(breite + 1.2, 0.2, tiefe + 1.6), cf * CFrame.new(0, 7.2, 0) * CFrame.Angles(math.rad(-12), 0, 0), dachFarbe, Enum.Material.Fabric, m)
	tuch.CanCollide = false
	-- Zacken vorne am Dach
	for i = 0, 4 do
		local x = -breite / 2 + 0.2 + i * (breite + 0.6) / 4 - 0.4
		deko("Zacke", Vector3.new(1.2, 0.7, 0.1), cf * CFrame.new(x, 6.4, -tiefe / 2 - 0.75), if i % 2 == 0 then dachFarbe else Color3.new(1, 1, 1), Enum.Material.Fabric, m)
	end
	Deko.lampion((cf * CFrame.new(breite / 2 - 0.3, 6.3, -tiefe / 2 - 0.4)).Position, m, false)
	return m
end

----------------------------------------------------------------------
-- Pflanzen und Felsen
----------------------------------------------------------------------

-- Kirschbaum: geschwungener Stamm mit rosa Blütenwolken
function Deko.kirschbaum(boden, eltern, farbe)
	local m = modell("Kirschbaum", eltern)
	local h = zufall:NextNumber(7, 10)
	local neigung = zufall:NextNumber(-12, 12)
	local dreh = zufall:NextNumber(0, 360)
	local basis = CFrame.new(boden) * CFrame.Angles(0, math.rad(dreh), 0)
	teil("Stamm", Vector3.new(1.3, h * 0.6, 1.3), basis * CFrame.Angles(0, 0, math.rad(neigung)) * CFrame.new(0, h * 0.3, 0), Color3.fromRGB(85, 55, 45), Enum.Material.Wood, m)
	local oben = basis * CFrame.Angles(0, 0, math.rad(neigung)) * CFrame.new(0, h * 0.6, 0)
	for _, ast in { -35, 30 } do
		teil("Ast", Vector3.new(0.8, h * 0.45, 0.8), oben * CFrame.Angles(math.rad(ast * 0.3), 0, math.rad(ast)) * CFrame.new(0, h * 0.2, 0), Color3.fromRGB(85, 55, 45), Enum.Material.Wood, m)
	end
	farbe = farbe or F.Bluete
	-- Blütenwolken: unten größer und kräftiger, oben kleiner und heller (wirkt wie von der Sonne beschienen)
	for i = 1, 9 do
		local w = i * 2.4 -- goldener Winkel: gleichmäßig rundherum
		local hoch = (i - 1) / 8
		local g = zufall:NextNumber(3.6, 4.8) * (1.1 - hoch * 0.35)
		local weit = 3.3 * (1 - hoch * 0.75)
		local p = (oben * CFrame.new(math.cos(w) * weit, h * 0.16 + hoch * 3.6 + zufall:NextNumber(-0.3, 0.3), math.sin(w) * weit)).Position
		local ton = farbe:Lerp(Color3.new(1, 1, 1), 0.08 + hoch * 0.4)
		local wolke = kugel("Blueten", g, p, ton, Enum.Material.Fabric, m)
		wolke.CanCollide = false
		wolke.CastShadow = i % 2 == 1
	end
	return m
end

-- Chinesische Kiefer: schiefer Stamm mit flachen, waagrechten Nadel-Polstern
function Deko.kiefer(boden, eltern)
	local m = modell("Kiefer", eltern)
	local h = zufall:NextNumber(10, 15)
	local basis = CFrame.new(boden) * CFrame.Angles(0, math.rad(zufall:NextNumber(0, 360)), 0)
	local stamm = basis * CFrame.Angles(0, 0, math.rad(zufall:NextNumber(-10, 10)))
	teil("Stamm", Vector3.new(1.4, h, 1.4), stamm * CFrame.new(0, h / 2, 0), Color3.fromRGB(95, 70, 55), Enum.Material.Wood, m)
	for i = 1, 4 do
		local y = h * (0.45 + i * 0.13)
		local w = i * 2.2
		local weit = 3.5 - i * 0.4
		local p = stamm * CFrame.new(math.cos(w) * weit, y, math.sin(w) * weit)
		teil("Ast", Vector3.new(0.5, 0.5, weit), stamm * CFrame.new(math.cos(w) * weit / 2, y - 0.4, math.sin(w) * weit / 2) * CFrame.Angles(0, -w + math.pi / 2, 0), Color3.fromRGB(95, 70, 55), Enum.Material.Wood, m)
		local polster = teil("Nadeln", Vector3.new(6 - i * 0.6, 1.3, 4.5 - i * 0.4), p * CFrame.Angles(0, -w, 0), Color3.fromRGB(40, 85, 55), Enum.Material.LeafyGrass, m)
		polster.CanCollide = false
	end
	return m
end

-- Bambus: ein Büschel aus dünnen, grünen Halmen
function Deko.bambus(boden, eltern, anzahl)
	local m = modell("Bambus", eltern)
	anzahl = anzahl or zufall:NextInteger(5, 9)
	for _ = 1, anzahl do
		local p = boden + Vector3.new(zufall:NextNumber(-2, 2), 0, zufall:NextNumber(-2, 2))
		local h = zufall:NextNumber(9, 15)
		local neigung = CFrame.Angles(math.rad(zufall:NextNumber(-6, 6)), 0, math.rad(zufall:NextNumber(-6, 6)))
		local halm = CFrame.new(p) * neigung
		teil("Halm", Vector3.new(0.45, h, 0.45), halm * CFrame.new(0, h / 2, 0), Color3.fromRGB(120, 160, 70), Enum.Material.SmoothPlastic, m)
		deko("Blaetter", Vector3.new(2.2, 1.6, 2.2), halm * CFrame.new(0, h - 0.4, 0) * CFrame.Angles(0, zufall:NextNumber(0, 3), 0), Color3.fromRGB(85, 140, 55), Enum.Material.LeafyGrass, m)
	end
	return m
end

-- Trauerweide (am Fluss): Stamm, runde Krone und herabhängende Zweige
function Deko.weide(boden, eltern)
	local m = modell("Weide", eltern)
	local h = zufall:NextNumber(8, 11)
	saeule("Stamm", 1.6, h, boden, Color3.fromRGB(90, 75, 55), Enum.Material.Wood, m)
	local gruen = Color3.fromRGB(120, 160, 70)
	kugel("Krone", 8, boden + Vector3.new(0, h + 1, 0), gruen, Enum.Material.LeafyGrass, m).CanCollide = false
	for i = 1, 8 do
		local w = i / 8 * math.pi * 2
		local l = zufall:NextNumber(4, 6.5)
		deko("Zweige", Vector3.new(1.6, l, 0.6), CFrame.new(boden + Vector3.new(math.cos(w) * 3.6, h + 1 - l / 2, math.sin(w) * 3.6)) * CFrame.Angles(0, -w, 0), gruen:Lerp(Color3.new(0, 0, 0), 0.1), Enum.Material.LeafyGrass, m)
	end
	return m
end

-- Felsgruppe aus 2 bis 4 schräg liegenden Brocken
function Deko.felsen(boden, groesse, eltern, farbe)
	local m = modell("Felsen", eltern)
	farbe = farbe or Color3.fromRGB(130, 128, 120)
	for i = 1, zufall:NextInteger(2, 4) do
		local g = groesse * zufall:NextNumber(0.4, 1)
		local p = boden + Vector3.new(zufall:NextNumber(-1, 1) * groesse * 0.6, g * 0.25, zufall:NextNumber(-1, 1) * groesse * 0.6)
		teil("Fels", Vector3.new(g, g * zufall:NextNumber(0.5, 0.9), g * zufall:NextNumber(0.7, 1.2)), CFrame.new(p) * CFrame.Angles(math.rad(zufall:NextNumber(-20, 20)), math.rad(zufall:NextNumber(0, 180)), math.rad(zufall:NextNumber(-20, 20))), farbe:Lerp(Color3.new(1, 1, 1), zufall:NextNumber(-0.1, 0.12)), if i == 1 then Enum.Material.Rock else Enum.Material.Slate, m)
	end
	return m
end

-- Grasbüschel (zum Durchlaufen)
function Deko.gras(boden, eltern)
	local m = modell("Gras", eltern)
	for i = 1, 3 do
		deko("Halm", Vector3.new(0.6, 1.4, 0.15), CFrame.new(boden + Vector3.new(0, 0.6, 0)) * CFrame.Angles(math.rad(zufall:NextNumber(-20, 20)), i * 1.05, 0), Color3.fromRGB(95, 140, 60), Enum.Material.LeafyGrass, m)
	end
	return m
end

-- Schilf am Ufer
function Deko.schilf(boden, eltern)
	local m = modell("Schilf", eltern)
	for _ = 1, 5 do
		local p = boden + Vector3.new(zufall:NextNumber(-1, 1), 0, zufall:NextNumber(-1, 1))
		local h = zufall:NextNumber(2.5, 4.5)
		local cf = CFrame.new(p) * CFrame.Angles(math.rad(zufall:NextNumber(-10, 10)), 0, math.rad(zufall:NextNumber(-10, 10)))
		deko("Halm", Vector3.new(0.15, h, 0.15), cf * CFrame.new(0, h / 2, 0), Color3.fromRGB(110, 140, 60), Enum.Material.SmoothPlastic, m)
		deko("Kolben", Vector3.new(0.35, 0.9, 0.35), cf * CFrame.new(0, h - 0.3, 0), Color3.fromRGB(110, 70, 40), Enum.Material.Fabric, m)
	end
	return m
end

return Deko
