-- HausBau: die Wohnhäuser der Mauerstadt im chinesischen Stil.
-- Wird von Stadt.luau benutzt: HausBau.zufallsHaus(modell, basis, maxBreite, maxTiefe)
--
-- Jedes Haus wird in seinem eigenen Koordinatensystem gebaut (wie in Stadt.luau):
--   x = quer (links/rechts), y = hoch, z = von der Vorderseite (0) nach hinten.
--   Die Vorderseite (-Z) zeigt zur Straße.
--
-- Es gibt 6 Haustypen. Jeder bekommt zufällig Größe, Wand- und Dachfarbe:
--   1. Wohnhaus        (1 Stockwerk, Veranda mit roten Säulen, geschwungenes Dach)
--   2. Teehaus         (2 Stockwerke, Balkon, zwei Dächer übereinander, viele Lampions)
--   3. Kaufmannshaus   (unten offener Laden mit Theke und Waren, oben Wohnung)
--   4. Hofhaus         (Mauer mit Tor, dahinter Haupthalle und Hof mit Baum)
--   5. Pagode          (Turm mit 3 bis 5 Stockwerken, selten)
--   6. Bauernhaus      (Lehmwände, Strohdach, Bambuszaun, Brennholz, Chili-Ketten)
--
-- Wie oft welcher Typ vorkommt, steht unten in TYPEN (Gewicht = wie häufig).

local BauHelfer = require(script.Parent.BauHelfer)
local Deko = require(script.Parent.Deko)

local HausBau = {}

local zufall = BauHelfer.zufall
local zufallsAuswahl = BauHelfer.zufallsAuswahl
local F = Deko.Farben
local teil = Deko.teil
local deko = Deko.deko

local STOCKWERK = 9

local wandFarben = {
	F.Putz,
	Color3.fromRGB(225, 210, 180), -- Ocker hell
	Color3.fromRGB(215, 205, 195), -- Grau-Beige
	Color3.fromRGB(240, 235, 225), -- Weiß
	Color3.fromRGB(200, 170, 140), -- Lehm
}
local dachFarben = {
	F.DachGrau,
	F.DachGrau,
	F.DachGrau,
	Color3.fromRGB(90, 85, 80),
	F.DachGruen,
	F.DachBlau,
}
local saeulenFarben = { F.Rot, F.Rot, F.Dunkelrot, Color3.fromRGB(100, 60, 35) }

-- Wörter auf den Ladenschildern der Kaufmannshäuser
local ladenWoerter = { "Reis", "Seide", "Tee", "Nudeln", "Gewürze", "Töpferei", "Fächer", "Papier", "Kräuter", "Teigtaschen", "Laternen", "Schmied" }

----------------------------------------------------------------------
-- Bauteile
----------------------------------------------------------------------

-- Fenster mit Holzgitter und Papier. cf = Mitte des Fensters auf der Wand, -Z zeigt nach draußen.
local function fenster(m, cf, b, h)
	teil("Fensterrahmen", Vector3.new(b + 0.6, h + 0.6, 0.2), cf * CFrame.new(0, 0, -0.05), F.HolzDunkel, Enum.Material.Wood, m)
	local papier = deko("Fenster", Vector3.new(b, h, 0.15), cf * CFrame.new(0, 0, -0.15), F.Papier, Enum.Material.SmoothPlastic, m)
	papier.CastShadow = false
	-- Gitter: zwei senkrechte und eine waagrechte Sprosse
	for _, x in { -b / 6, b / 6 } do
		deko("Sprosse", Vector3.new(0.15, h, 0.1), cf * CFrame.new(x, 0, -0.27), F.HolzDunkel, Enum.Material.Wood, m)
	end
	deko("Sprosse", Vector3.new(b, 0.15, 0.1), cf * CFrame.new(0, 0, -0.27), F.HolzDunkel, Enum.Material.Wood, m)
	-- Fensterbank
	teil("Fensterbank", Vector3.new(b + 1, 0.3, 0.6), cf * CFrame.new(0, -h / 2 - 0.45, -0.3), F.HolzDunkel, Enum.Material.Wood, m)
	local wurf = zufall:NextNumber()
	if wurf < 0.3 then
		-- Bambusrollo: halb heruntergelassen, oben aufgerollt
		local rolle = deko("Rollo", Vector3.new(b + 0.6, 0.5, 0.5), cf * CFrame.new(0, h / 2 + 0.35, -0.45), F.Bambus:Lerp(F.Stroh, 0.6), Enum.Material.Wood, m)
		rolle.Shape = Enum.PartType.Cylinder
		deko("Rollo", Vector3.new(b + 0.2, h * 0.45, 0.08), cf * CFrame.new(0, h * 0.27, -0.4), F.Stroh, Enum.Material.Fabric, m)
	elseif wurf < 0.55 then
		-- Blumenkasten unter dem Fenster
		deko("Blumenkasten", Vector3.new(b, 0.7, 0.8), cf * CFrame.new(0, -h / 2 - 0.9, -0.7), F.Holz, Enum.Material.WoodPlanks, m)
		local farben = { Color3.fromRGB(230, 60, 70), Color3.fromRGB(250, 200, 60), Color3.fromRGB(245, 170, 200), Color3.fromRGB(240, 240, 240) }
		for x = -b / 2 + 0.5, b / 2 - 0.4, 0.8 do
			Deko.kugel("Bluete", 0.6, (cf * CFrame.new(x, -h / 2 - 0.35, -0.7)).Position, zufallsAuswahl(farben), Enum.Material.SmoothPlastic, m).CanCollide = false
		end
	end
end

-- Doppeltür mit Rahmen, Türknöpfen, Namenstafel und roten Spruchbändern. cf = unten Mitte, -Z = draußen.
local function tuer(m, cf, saeulenFarbe)
	teil("Tuerrahmen", Vector3.new(5.4, 7.6, 0.3), cf * CFrame.new(0, 3.8, -0.05), saeulenFarbe, Enum.Material.Wood, m)
	for _, x in { -1.15, 1.15 } do
		teil("Tuer", Vector3.new(2.2, 6.8, 0.3), cf * CFrame.new(x, 3.4, -0.2), F.Dunkelrot, Enum.Material.Wood, m)
		Deko.kugel("Tuerknopf", 0.35, (cf * CFrame.new(x * 0.4, 3.6, -0.45)).Position, F.Gold, Enum.Material.Metal, m).CanCollide = false
		-- Spruchbänder links und rechts der Tür (rot mit goldenem Rand)
		deko("Spruchband", Vector3.new(0.8, 5, 0.12), cf * CFrame.new(x * 2.55, 3.6, -0.2), Color3.fromRGB(200, 30, 30), Enum.Material.Fabric, m)
		-- Glückszeichen: rote Raute mit goldenem Rand auf jedem Türflügel
		deko("Glueckszeichen", Vector3.new(1.1, 1.1, 0.1), cf * CFrame.new(x, 4.6, -0.4) * CFrame.Angles(0, 0, math.rad(45)), F.Gold, Enum.Material.SmoothPlastic, m)
		deko("Glueckszeichen", Vector3.new(0.85, 0.85, 0.1), cf * CFrame.new(x, 4.6, -0.45) * CFrame.Angles(0, 0, math.rad(45)), Color3.fromRGB(200, 30, 30), Enum.Material.SmoothPlastic, m)
		-- Türnägel (goldene Knöpfe in Reihen)
		for _, y in { 1.6, 2.6 } do
			for _, dx in { -0.6, 0, 0.6 } do
				deko("Tuernagel", Vector3.new(0.25, 0.25, 0.12), cf * CFrame.new(x + dx, y, -0.4), F.Gold, Enum.Material.Metal, m)
			end
		end
	end
	-- Querband über der Tür
	deko("Querband", Vector3.new(5.2, 0.7, 0.12), cf * CFrame.new(0, 7.2, -0.25), Color3.fromRGB(200, 30, 30), Enum.Material.Fabric, m)
	deko("Tafel", Vector3.new(3.2, 1, 0.2), cf * CFrame.new(0, 8.1, -0.2), Color3.fromRGB(35, 30, 30), Enum.Material.Wood, m)
	deko("Tafelrand", Vector3.new(3.5, 1.3, 0.12), cf * CFrame.new(0, 8.1, -0.1), F.Gold, Enum.Material.SmoothPlastic, m)
end

-- Steinsockel mit Treppe vorne. Gibt die Höhe zurück.
local function sockel(m, basis, breite, tiefe, hoehe)
	teil("Sockel", Vector3.new(breite, hoehe, tiefe), basis * CFrame.new(0, hoehe / 2, tiefe / 2), F.Stein, Enum.Material.Cobblestone, m)
	teil("Sockelkante", Vector3.new(breite + 0.3, 0.3, tiefe + 0.3), basis * CFrame.new(0, hoehe - 0.15, tiefe / 2), F.SteinDunkel, Enum.Material.Granite, m)
	-- Treppenstufen vor der Tür
	local stufen = math.max(1, math.floor(hoehe / 0.5 + 0.5))
	for i = 1, stufen do
		local h = hoehe * i / stufen
		teil("Stufe", Vector3.new(6, h, 0.8), basis * CFrame.new(0, h / 2, -(stufen - i) * 0.8 - 0.4), F.SteinDunkel, Enum.Material.Granite, m)
	end
	return hoehe
end

-- Ein Stockwerk: Wandblock, rote Eckpfosten, Balken oben, Fenster ringsum, Tür vorne.
-- vorneZ = wo die Wand vorne steht, unten = Höhe des Fußbodens
local function stockwerk(m, basis, breite, tiefe, vorneZ, unten, hoehe, wandFarbe, saeulenFarbe, mitTuer)
	local mitteZ = vorneZ + tiefe / 2
	teil("Waende", Vector3.new(breite, hoehe, tiefe), basis * CFrame.new(0, unten + hoehe / 2, mitteZ), wandFarbe, Enum.Material.Plaster, m)
	-- dunkler Streifen unten an der Wand
	teil("Wandsockel", Vector3.new(breite + 0.2, 1.2, tiefe + 0.2), basis * CFrame.new(0, unten + 0.6, mitteZ), F.SteinDunkel, Enum.Material.Slate, m)
	-- Balken oben rundherum
	teil("Balken", Vector3.new(breite + 0.5, 0.9, tiefe + 0.5), basis * CFrame.new(0, unten + hoehe - 0.45, mitteZ), saeulenFarbe, Enum.Material.Wood, m)
	-- Pfosten an den Ecken
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			teil("Eckpfosten", Vector3.new(0.9, hoehe, 0.9), basis * CFrame.new(sx * breite / 2, unten + hoehe / 2, mitteZ + sz * tiefe / 2), saeulenFarbe, Enum.Material.Wood, m)
		end
	end

	-- Fenster vorne und hinten
	local spalten = math.max(1, math.floor((breite - 2) / 6))
	local fy = unten + hoehe * 0.55
	for s = 1, spalten do
		local x = (s - (spalten + 1) / 2) * 6
		if not (mitTuer and math.abs(x) < 4.5) then
			fenster(m, basis * CFrame.new(x, fy, vorneZ), 3.2, 3.2)
		end
		fenster(m, basis * CFrame.new(x, fy, vorneZ + tiefe) * CFrame.Angles(0, math.pi, 0), 3.2, 3.2)
	end
	-- Fenster an den Seiten
	local seitenSpalten = math.max(1, math.floor((tiefe - 2) / 7))
	for s = 1, seitenSpalten do
		local z = mitteZ + (s - (seitenSpalten + 1) / 2) * 7
		fenster(m, basis * CFrame.new(-breite / 2, fy, z) * CFrame.Angles(0, -math.pi / 2, 0), 3.2, 3.2)
		fenster(m, basis * CFrame.new(breite / 2, fy, z) * CFrame.Angles(0, math.pi / 2, 0), 3.2, 3.2)
	end

	if mitTuer then
		tuer(m, basis * CFrame.new(0, unten, vorneZ), saeulenFarbe)
	end
end

-- Veranda: rote Säulen vorne mit Querbalken, darunter Holzboden
local function veranda(m, basis, breite, tiefe, unten, hoehe, saeulenFarbe)
	local anzahl = if breite > 18 then 4 else 3
	for i = 0, anzahl - 1 do
		local x = -breite / 2 + 0.6 + i * (breite - 1.2) / (anzahl - 1)
		if math.abs(x) > 3.2 then -- nicht direkt vor der Tür
			Deko.saeule("Saeule", 0.9, hoehe, (basis * CFrame.new(x, unten, 0.6)).Position, saeulenFarbe, Enum.Material.Wood, m)
			teil("Saeulenfuss", Vector3.new(1.3, 0.5, 1.3), basis * CFrame.new(x, unten + 0.25, 0.6), F.SteinDunkel, Enum.Material.Granite, m)
		end
	end
	teil("Querbalken", Vector3.new(breite, 0.8, 0.7), basis * CFrame.new(0, unten + hoehe - 0.4, 0.6), saeulenFarbe, Enum.Material.Wood, m)
	-- Holzverzierung unter dem Querbalken (Gitterfries)
	-- Bemaltes Fries unter dem Querbalken (blau-grün mit goldenen Streifen) und geschnitzte Eckstützen
	deko("Fries", Vector3.new(breite - 1.2, 0.9, 0.25), basis * CFrame.new(0, unten + hoehe - 1.25, 0.6), F.Gruenblau, Enum.Material.Wood, m)
	for _, y in { -0.85, -1.65 } do
		deko("Goldstreifen", Vector3.new(breite - 1.2, 0.15, 0.3), basis * CFrame.new(0, unten + hoehe + y, 0.6), F.Gold, Enum.Material.SmoothPlastic, m)
	end
	for i = 0, anzahl - 1 do
		local x = -breite / 2 + 0.6 + i * (breite - 1.2) / (anzahl - 1)
		for _, seite in { -1, 1 } do
			if math.abs(x + seite * 1) < breite / 2 - 0.3 then
				deko("Eckstuetze", Vector3.new(1.6, 0.35, 0.3), basis * CFrame.new(x + seite * 0.8, unten + hoehe - 2.2, 0.6) * CFrame.Angles(0, 0, seite * math.rad(-35)), F.Gold:Lerp(F.Rot, 0.4), Enum.Material.Wood, m)
			end
		end
	end
	teil("Verandaboden", Vector3.new(breite, 0.2, tiefe), basis * CFrame.new(0, unten + 0.1, tiefe / 2), F.HolzHell, Enum.Material.WoodPlanks, m)
end

-- Lampions unter dem Dach vorne
local function lampions(m, basis, xs, y, z, mitLicht)
	for i, x in xs do
		Deko.lampion((basis * CFrame.new(x, y, z)).Position, m, mitLicht and i == 1)
	end
end

-- Kleinkram neben dem Eingang (Töpfe, Fässer, Bank), damit das Haus bewohnt aussieht
local function vorgarten(m, basis, breite)
	local seite = if zufall:NextNumber() < 0.5 then -1 else 1
	local wahl = zufall:NextInteger(1, 4)
	local x = seite * (breite / 2 - 2)
	-- Bambus an der anderen Hausecke und ein Krug (nicht bei jedem Haus)
	if zufall:NextNumber() < 0.6 then
		Deko.bambusEcke((basis * CFrame.new(-seite * (breite / 2 + 0.5), 0, 2)).Position, m)
	end
	if zufall:NextNumber() < 0.4 then
		Deko.krug((basis * CFrame.new(-seite * (breite / 2 - 1.5), 0, -1.6)).Position, m, 0.7)
	end
	if wahl == 1 then
		Deko.topf((basis * CFrame.new(x, 0, -1.2)).Position, m)
		Deko.topf((basis * CFrame.new(x - seite * 1.6, 0, -1.2)).Position, m)
	elseif wahl == 2 then
		Deko.fass((basis * CFrame.new(x, 0, -1.4)).Position, m)
	elseif wahl == 3 then
		Deko.kuebel((basis * CFrame.new(x, 0, -1.6)).Position, m, true)
	else
		Deko.bank(basis * CFrame.new(x - seite * 1, 0, -1.4) * CFrame.Angles(0, math.pi, 0), m)
	end
end

----------------------------------------------------------------------
-- Die Haustypen
----------------------------------------------------------------------

local Typen = {}

-- 1. Wohnhaus: ein Stockwerk mit Veranda
function Typen.Wohnhaus(m, basis, maxBreite, maxTiefe)
	local breite = zufall:NextInteger(16, math.min(24, maxBreite))
	local tiefe = zufall:NextInteger(15, math.min(22, maxTiefe))
	local wandFarbe = zufallsAuswahl(wandFarben)
	local saeulenFarbe = zufallsAuswahl(saeulenFarben)
	local s = sockel(m, basis, breite, tiefe, 1)
	local verandaTiefe = 3
	local hoehe = 10
	stockwerk(m, basis, breite - 1, tiefe - verandaTiefe - 0.5, verandaTiefe, s, hoehe, wandFarbe, saeulenFarbe, true)
	veranda(m, basis, breite, verandaTiefe, s, hoehe, saeulenFarbe)
	Deko.dach(m, basis * CFrame.new(0, s + hoehe, tiefe / 2), breite, tiefe, zufall:NextNumber(4.5, 6), zufallsAuswahl(dachFarben))
	lampions(m, basis, { -breite / 4, breite / 4 }, s + hoehe - 0.8, 0.6, true)
	vorgarten(m, basis, breite)
end

-- 2. Teehaus: zwei Stockwerke, Vordach zwischen den Etagen, Balkon oben
function Typen.Teehaus(m, basis, maxBreite, maxTiefe)
	local breite = zufall:NextInteger(18, math.min(26, maxBreite))
	local tiefe = zufall:NextInteger(16, math.min(24, maxTiefe))
	local wandFarbe = zufallsAuswahl(wandFarben)
	local saeulenFarbe = F.Rot
	local dachFarbe = zufallsAuswahl(dachFarben)
	local s = sockel(m, basis, breite, tiefe, 1.2)
	local verandaTiefe = 3

	-- Erdgeschoss mit Veranda
	stockwerk(m, basis, breite - 1, tiefe - verandaTiefe - 0.5, verandaTiefe, s, STOCKWERK, wandFarbe, saeulenFarbe, true)
	veranda(m, basis, breite, verandaTiefe, s, STOCKWERK, saeulenFarbe)

	-- Vordach zwischen den Stockwerken (nur der geschwungene Rand)
	local vordachY = s + STOCKWERK
	Deko.dach(m, basis * CFrame.new(0, vordachY, tiefe / 2), breite, tiefe, 1.2, dachFarbe, { ueberstand = 1.5 })

	-- Obergeschoss etwas kleiner, mit Balkon davor
	local oben = vordachY + 1.2
	local obenBreite, obenTiefe = breite - 4, tiefe - 6
	stockwerk(m, basis, obenBreite, obenTiefe, 4, oben, STOCKWERK - 1, wandFarbe, saeulenFarbe, false)
	teil("Balkonboden", Vector3.new(obenBreite + 1, 0.4, 3), basis * CFrame.new(0, oben + 0.2, 2.7), F.HolzHell, Enum.Material.WoodPlanks, m)
	teil("Gelaender", Vector3.new(obenBreite + 1, 0.3, 0.3), basis * CFrame.new(0, oben + 2.6, 1.35), saeulenFarbe, Enum.Material.Wood, m)
	for i = 0, math.floor(obenBreite) do
		local x = -obenBreite / 2 - 0.5 + i * (obenBreite + 1) / math.floor(obenBreite)
		if i % 2 == 0 then
			deko("Stab", Vector3.new(0.25, 2.3, 0.25), basis * CFrame.new(x, oben + 1.35, 1.35), saeulenFarbe, Enum.Material.Wood, m)
		end
	end

	Deko.dach(m, basis * CFrame.new(0, oben + STOCKWERK - 1, 4 + obenTiefe / 2), obenBreite, obenTiefe, zufall:NextNumber(4.5, 5.5), dachFarbe, { perle = true })

	-- Viele Lampions: unter beiden Dächern
	lampions(m, basis, { -breite / 2 + 1.5, -breite / 6, breite / 6, breite / 2 - 1.5 }, s + STOCKWERK - 0.8, 0.6, true)
	lampions(m, basis, { -obenBreite / 2 + 1, obenBreite / 2 - 1 }, oben + STOCKWERK - 1.8, 1.4, false)

	-- Senkrechtes Schild neben der Tür
	local schild = teil("Schild", Vector3.new(1.6, 5, 0.3), basis * CFrame.new(-4.3, s + 4, verandaTiefe - 0.6), Color3.fromRGB(35, 30, 30), Enum.Material.Wood, m)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = schild
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = "T\nE\nE"
	text.TextScaled = true
	text.Font = Enum.Font.Antique
	text.TextColor3 = F.Gold
	text.Parent = gui
	vorgarten(m, basis, breite)
end

-- 3. Kaufmannshaus: unten ein offener Laden mit Theke, Markise und Waren
function Typen.Kaufmannshaus(m, basis, maxBreite, maxTiefe)
	local breite = zufall:NextInteger(18, math.min(24, maxBreite))
	local tiefe = zufall:NextInteger(16, math.min(22, maxTiefe))
	local wandFarbe = zufallsAuswahl(wandFarben)
	local saeulenFarbe = zufallsAuswahl(saeulenFarben)
	local dachFarbe = zufallsAuswahl(dachFarben)
	local s = sockel(m, basis, breite, tiefe, 0.6)
	local h = STOCKWERK

	-- Erdgeschoss: Rück- und Seitenwände, vorne offen
	teil("Rueckwand", Vector3.new(breite, h, 1), basis * CFrame.new(0, s + h / 2, tiefe - 0.5), wandFarbe, Enum.Material.Plaster, m)
	for _, sx in { -1, 1 } do
		teil("Seitenwand", Vector3.new(1, h, tiefe), basis * CFrame.new(sx * (breite / 2 - 0.5), s + h / 2, tiefe / 2), wandFarbe, Enum.Material.Plaster, m)
		Deko.saeule("Saeule", 1, h, (basis * CFrame.new(sx * (breite / 2 - 0.5), s, 0.5)).Position, saeulenFarbe, Enum.Material.Wood, m)
	end
	teil("Decke", Vector3.new(breite, 1, tiefe), basis * CFrame.new(0, s + h - 0.5, tiefe / 2), F.HolzDunkel, Enum.Material.WoodPlanks, m)
	teil("Ladenboden", Vector3.new(breite - 2, 0.2, tiefe - 1), basis * CFrame.new(0, s + 0.1, tiefe / 2), F.HolzHell, Enum.Material.WoodPlanks, m)

	-- Theke und Regale mit Waren
	teil("Theke", Vector3.new(breite * 0.55, 3, 1.6), basis * CFrame.new(-breite * 0.12, s + 1.5, 3), F.Holz, Enum.Material.WoodPlanks, m)
	teil("Regal", Vector3.new(breite - 3, 6, 1.4), basis * CFrame.new(0, s + 3, tiefe - 1.8), F.HolzDunkel, Enum.Material.Wood, m)
	local farben = { Color3.fromRGB(210, 80, 60), Color3.fromRGB(230, 200, 90), Color3.fromRGB(90, 140, 190), Color3.fromRGB(120, 170, 90), Color3.fromRGB(240, 235, 220) }
	for reihe = 0, 2 do
		for i = 0, math.floor((breite - 4) / 1.6) - 1 do
			local x = -(breite - 4) / 2 + 0.8 + i * 1.6
			if zufall:NextNumber() < 0.8 then
				deko("Ware", Vector3.new(1.1, 1.2, 1), basis * CFrame.new(x, s + 1.2 + reihe * 1.9, tiefe - 2.6), zufallsAuswahl(farben), Enum.Material.SmoothPlastic, m)
			end
		end
	end
	for i = 0, 3 do
		Deko.kugel("Ware", 0.9, (basis * CFrame.new(-breite * 0.12 - 2.5 + i * 1.6, s + 3.5, 3)).Position, zufallsAuswahl(farben), Enum.Material.SmoothPlastic, m).CanCollide = false
	end
	Deko.stapel(basis * CFrame.new(breite / 2 - 3.5, s, 3.5), m)

	-- Markise vor dem Laden
	local stoff = zufallsAuswahl({ Color3.fromRGB(190, 50, 40), Color3.fromRGB(60, 110, 150), Color3.fromRGB(220, 170, 60), Color3.fromRGB(70, 130, 80) })
	local markise = teil("Markise", Vector3.new(breite - 1, 0.2, 4), basis * CFrame.new(0, s + h - 1.3, -1.6) * CFrame.Angles(math.rad(-15), 0, 0), stoff, Enum.Material.Fabric, m)
	markise.CanCollide = false
	for i = 0, math.floor(breite / 2) - 1 do
		local x = -breite / 2 + 1.5 + i * 2
		if x < breite / 2 - 1 then
			deko("Zacke", Vector3.new(1.4, 0.7, 0.1), basis * CFrame.new(x, s + h - 2.3, -3.55), if i % 2 == 0 then stoff else Color3.new(1, 1, 1), Enum.Material.Fabric, m)
		end
	end

	-- Obergeschoss mit Fenstern
	local oben = s + h
	stockwerk(m, basis, breite, tiefe, 0, oben, STOCKWERK - 1, wandFarbe, saeulenFarbe, false)

	-- Ladenschild zwischen den Stockwerken
	local schild = teil("Ladenschild", Vector3.new(math.min(12, breite - 4), 2, 0.3), basis * CFrame.new(0, oben + 0.2, -0.35), Color3.fromRGB(35, 30, 30), Enum.Material.Wood, m)
	deko("Schildrand", Vector3.new(math.min(12, breite - 4) + 0.4, 2.4, 0.15), basis * CFrame.new(0, oben + 0.2, -0.2), F.Gold, Enum.Material.SmoothPlastic, m)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = schild
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = zufallsAuswahl(ladenWoerter)
	text.TextScaled = true
	text.Font = Enum.Font.Antique
	text.TextColor3 = F.Gold
	text.Parent = gui

	Deko.dach(m, basis * CFrame.new(0, oben + STOCKWERK - 1, tiefe / 2), breite, tiefe, zufall:NextNumber(4.5, 6), dachFarbe)
	lampions(m, basis, { -breite / 2 + 1, breite / 2 - 1 }, s + h - 1.6, -0.6, true)
end

-- 4. Hofhaus: Mauer rundherum, Tor mit eigenem Dach, Hof mit Baum, Haupthalle hinten
function Typen.Hofhaus(m, basis, maxBreite, maxTiefe)
	local breite = math.min(28, maxBreite)
	local tiefe = math.min(28, maxTiefe)
	local mauerFarbe = Color3.fromRGB(150, 150, 150)
	local dachFarbe = zufallsAuswahl(dachFarben)
	local mauerH = 7

	-- Hofboden aus Steinplatten
	teil("Hof", Vector3.new(breite, 0.3, tiefe), basis * CFrame.new(0, 0.15, tiefe / 2), Color3.fromRGB(175, 170, 160), Enum.Material.Pavement, m)

	-- Mauern (vorne mit Lücke für das Tor) mit Ziegelkappe obendrauf
	local function mauer(von, bis)
		local laenge = (bis - von).Magnitude
		local cf = CFrame.lookAt(von, bis) * CFrame.new(0, 0, -laenge / 2)
		teil("Hofmauer", Vector3.new(1.2, mauerH, laenge), cf * CFrame.new(0, mauerH / 2, 0), mauerFarbe, Enum.Material.Brick, m)
		teil("Mauerkappe", Vector3.new(2, 0.6, laenge + 1), cf * CFrame.new(0, mauerH + 0.3, 0), dachFarbe, Enum.Material.ClayRoofTiles, m)
	end
	local function p(x, z)
		return (basis * CFrame.new(x, 0, z)).Position
	end
	local hb, torB = breite / 2, 3.5
	mauer(p(-hb, 0), p(-torB, 0))
	mauer(p(torB, 0), p(hb, 0))
	mauer(p(-hb, 0), p(-hb, tiefe))
	mauer(p(hb, 0), p(hb, tiefe))
	mauer(p(-hb, tiefe), p(hb, tiefe))

	-- Das Tor: rote Pfosten, Türflügel offen, eigenes kleines Dach, zwei Lampions
	for _, sx in { -1, 1 } do
		teil("Torpfosten", Vector3.new(1.2, 9, 1.2), basis * CFrame.new(sx * torB, 4.5, 0), F.Rot, Enum.Material.Wood, m)
		teil("Torfluegel", Vector3.new(0.3, 7, 3), basis * CFrame.new(sx * (torB - 0.6), 3.5, 1.6), F.Dunkelrot, Enum.Material.Wood, m)
	end
	teil("Torbalken", Vector3.new(torB * 2 + 1.2, 1, 1.2), basis * CFrame.new(0, 8.5, 0), F.Rot, Enum.Material.Wood, m)
	deko("Tafel", Vector3.new(3.4, 1, 0.2), basis * CFrame.new(0, 7.5, -0.7), Color3.fromRGB(35, 30, 30), Enum.Material.Wood, m)
	Deko.dach(m, basis * CFrame.new(0, 9, 0), torB * 2 + 1, 2.4, 2, dachFarbe, { ueberstand = 1.2 })
	lampions(m, basis, { -torB - 1.5, torB + 1.5 }, 8.4, -1.2, true)
	-- Steinlöwen links und rechts vor dem Tor
	for _, sx in { -1, 1 } do
		Deko.loewe(basis * CFrame.new(sx * (torB + 3), 0, -1.8), m, 0.6)
	end

	-- Haupthalle hinten im Hof
	local hallenB, hallenT = breite - 6, math.min(11, tiefe * 0.4)
	local hallenZ = tiefe - hallenT - 1.5
	local hallenBasis = basis * CFrame.new(0, 0, hallenZ)
	local s = sockel(m, hallenBasis, hallenB, hallenT, 1)
	stockwerk(m, hallenBasis, hallenB - 1, hallenT - 2.5, 2.5, s, 9, F.Putz, F.Rot, true)
	veranda(m, hallenBasis, hallenB, 2.5, s, 9, F.Rot)
	Deko.dach(m, hallenBasis * CFrame.new(0, s + 9, hallenT / 2), hallenB, hallenT, 4.5, dachFarbe)

	-- Hof: ein Baum, eine Steinlaterne, Töpfe
	if zufall:NextNumber() < 0.5 then
		Deko.kirschbaum(p(-breite / 4, tiefe * 0.32), m)
	else
		Deko.kiefer(p(-breite / 4, tiefe * 0.32), m)
	end
	Deko.steinLaterne(p(breite / 4, tiefe * 0.3), m)
	Deko.topf(p(breite / 4 + 2, tiefe * 0.3 + 2), m)
	Deko.topf(p(-hb + 2, hallenZ - 2), m)
end

-- 5. Pagode: ein Turm mit mehreren Stockwerken, jedes mit eigenem Dach
function Typen.Pagode(m, basis, maxBreite, maxTiefe)
	local groesse = math.min(16, maxBreite - 4, maxTiefe - 4)
	local stockwerke = zufall:NextInteger(3, 5)
	local dachFarbe = zufallsAuswahl({ F.DachGruen, F.DachGelb, F.DachGrau })
	local mitteZ = maxTiefe / 2
	local s = sockel(m, basis * CFrame.new(0, 0, mitteZ - groesse / 2 - 1), groesse + 2, groesse + 2, 1.5)
	local y = s
	local g = groesse
	for stock = 1, stockwerke do
		local h = if stock == 1 then 9 else 6.5
		local turmBasis = basis * CFrame.new(0, 0, mitteZ - g / 2)
		stockwerk(m, turmBasis, g, g, 0, y, h, F.Putz, F.Rot, stock == 1)
		y += h
		-- Jedes Stockwerk bekommt ein ausladendes Walmdach
		Deko.dach(m, basis * CFrame.new(0, y, mitteZ), g, g, if stock == stockwerke then 5 else 1.6, dachFarbe, { walm = true, ueberstand = 2.4, ohneDetails = stock ~= 1 })
		-- Lampions an den Ecken
		for _, sx in { -1, 1 } do
			Deko.lampion((basis * CFrame.new(sx * (g / 2 + 2.6), y + 0.2, mitteZ - g / 2 - 2.6)).Position, m, stock == 1 and sx == 1)
		end
		y += 1.6
		g -= 2.5
	end
	-- Spitze mit goldenen Kugeln
	local spitze = (basis * CFrame.new(0, y + 3.4, mitteZ)).Position
	teil("Spitze", Vector3.new(0.5, 6, 0.5), CFrame.new(spitze + Vector3.new(0, 1, 0)), F.Gold, Enum.Material.Metal, m)
	for i = 0, 2 do
		Deko.kugel("Kugel", 1.3 - i * 0.3, spitze + Vector3.new(0, i * 1.6, 0), F.Gold, Enum.Material.Metal, m)
	end
	-- kleiner Garten davor
	Deko.steinLaterne((basis * CFrame.new(-groesse / 2 - 0.5, 0, 0)).Position, m)
	Deko.steinLaterne((basis * CFrame.new(groesse / 2 + 0.5, 0, 0)).Position, m)
end

-- 6. Bauernhaus: Lehmwände, Holzpfosten, Strohdach, Bambuszaun, Brennholz und Chili-Ketten
function Typen.Bauernhaus(m, basis, maxBreite, maxTiefe)
	local breite = zufall:NextInteger(14, math.min(20, maxBreite))
	local tiefe = zufall:NextInteger(12, math.min(16, maxTiefe - 6))
	local hinten = math.min(maxTiefe - tiefe, 6) -- Vorgarten vor dem Haus
	local hausBasis = basis * CFrame.new(0, 0, hinten)
	local hoehe = 8
	teil("Sockel", Vector3.new(breite, 0.6, tiefe), hausBasis * CFrame.new(0, 0.3, tiefe / 2), F.SteinDunkel, Enum.Material.Cobblestone, m)
	stockwerk(m, hausBasis, breite - 0.6, tiefe - 0.6, 0.3, 0.6, hoehe, F.Lehm, F.Holz, true)
	-- Holzbalken quer über die Lehmwand vorne (Fachwerk-Look)
	for _, x in { -breite / 2 + 3, breite / 2 - 3 } do
		teil("Wandbalken", Vector3.new(0.5, hoehe, 0.3), hausBasis * CFrame.new(x, 0.6 + hoehe / 2, 0.1), F.Holz, Enum.Material.Wood, m)
	end
	Deko.dach(m, hausBasis * CFrame.new(0, 0.6 + hoehe, tiefe / 2), breite, tiefe, zufall:NextNumber(5, 6.5), F.Stroh, { stroh = true })

	-- Vorgarten mit Bambuszaun und Tor-Lücke in der Mitte
	local function p(x, z)
		return (basis * CFrame.new(x, 0, z)).Position
	end
	local hb = breite / 2 + 1
	Deko.bambusZaun(p(-hb, 0), p(-2.5, 0), m, 3.5)
	Deko.bambusZaun(p(2.5, 0), p(hb, 0), m, 3.5)
	Deko.bambusZaun(p(-hb, 0), p(-hb, hinten), m, 3.5)
	Deko.bambusZaun(p(hb, 0), p(hb, hinten), m, 3.5)
	-- Brennholz an der Seite, Krüge, Chili- und Maisketten unter dem Dach
	Deko.brennholz(hausBasis * CFrame.new(breite / 2 + 1.6, 0, tiefe / 2) * CFrame.Angles(0, math.rad(-90), 0), m)
	Deko.krug(p(-hb + 2, hinten - 2), m, 0.8)
	Deko.krug(p(-hb + 3.8, hinten - 1.5), m, 0.6)
	Deko.trockenKette((hausBasis * CFrame.new(-3.6, 0.6 + hoehe + 0.3, -1.2)).Position, m, false)
	Deko.trockenKette((hausBasis * CFrame.new(3.6, 0.6 + hoehe + 0.3, -1.2)).Position, m, true)
	-- Gemüsebeet im Vorgarten
	teil("Beet", Vector3.new(4, 0.3, hinten - 2.5), basis * CFrame.new(hb - 3.5, 0.15, hinten / 2), Color3.fromRGB(110, 80, 55), Enum.Material.Mud, m)
	for z = 1.6, hinten - 1.6, 1.2 do
		Deko.kugel("Kohl", 0.9, p(hb - 3.5, z) + Vector3.new(0, 0.5, 0), Color3.fromRGB(120, 175, 80), Enum.Material.LeafyGrass, m).CanCollide = false
	end
	if zufall:NextNumber() < 0.5 then
		Deko.bambusEcke(p(-hb - 1.5, hinten + tiefe - 2), m)
	end
end

----------------------------------------------------------------------
-- Zufälliges Haus
----------------------------------------------------------------------

-- Gewicht = wie oft der Typ vorkommt (höher = häufiger)
local TYPEN = {
	{ Name = "Wohnhaus", Gewicht = 26 },
	{ Name = "Bauernhaus", Gewicht = 14 },
	{ Name = "Teehaus", Gewicht = 18 },
	{ Name = "Kaufmannshaus", Gewicht = 24 },
	{ Name = "Hofhaus", Gewicht = 18 },
	{ Name = "Pagode", Gewicht = 6 },
}

function HausBau.zufallsTyp()
	local summe = 0
	for _, typ in TYPEN do
		summe += typ.Gewicht
	end
	local wurf = zufall:NextNumber(0, summe)
	for _, typ in TYPEN do
		wurf -= typ.Gewicht
		if wurf <= 0 then
			return typ.Name
		end
	end
	return TYPEN[1].Name
end

-- Baut ein Haus. typ ist freiwillig (sonst zufällig). Gibt das Modell zurück.
function HausBau.haus(eltern, basis, maxBreite, maxTiefe, typ)
	typ = typ or HausBau.zufallsTyp()
	local m = Deko.modell(typ, eltern)
	Typen[typ](m, basis, maxBreite, maxTiefe)
	return m
end

HausBau.Typen = Typen

return HausBau
