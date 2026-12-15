-- Landschaften: Boden und Pflanzen vor der Mauer, je nach Landschaft.
--
-- MauerSlots.luau baut die Landschaft vor dem Bauende in Stücken von 200 Studs. Für jedes Stück
-- ruft es Landschaften.stueck auf. Hier wird entschieden, wie das Stück aussieht:
--   Wiese  -> grünes Gras mit Laubbäumen
--   Steppe -> gelber Sand mit trockenen Büschen, Felsen und Dünen
--   Berge  -> Erdboden mit Kiefern, Felsen und großen Bergen im Hintergrund
--   Bambus -> sattes Gras mit dichtem Bambus
--   Schnee -> Schnee mit verschneiten Tannen
-- Welche Landschaft wo ist, steht in MeilensteinConfig (alle 12 Abschnitte eine neue).
--
-- Außerdem: Bei einem Fluss-Meilenstein fließt ein Fluss quer unter der Mauer durch.
-- Rund um Meilensteine wird nichts gepflanzt, damit Dorf, Tor und Co. Platz haben.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local MeilensteinConfig = require(ReplicatedStorage.Shared.MeilensteinConfig)
local BauHelfer = require(script.Parent.BauHelfer)

local S = GameConfig.MauerStrecke
local ABSCHNITT_LAENGE = S.LaengeInZiegeln * GameConfig.ZiegelGroesse.Z
local KARTEN_TIEFE = GameConfig.KartenTiefe -- wie in MapSetup (Nord-Süd), Platz für alle Mauerspuren
local FLUSS_BREITE = 20

local Landschaften = {}

----------------------------------------------------------------------
-- Wo ist was?
----------------------------------------------------------------------

-- Die Landschaft an einer X-Stelle
function Landschaften.bei(x)
	return MeilensteinConfig.landschaftFuerAbschnitt(MeilensteinConfig.abschnittBeiX(x))
end

-- Alle Flüsse zwischen von und bis: { {mitteX, breite}, ... }
-- Der Fluss liegt unter dem Abschnitt des Fluss-Meilensteins: Die Mauer wird über ihn gebaut.
function Landschaften.fluesse(von, bis)
	local liste = {}
	local erster = MeilensteinConfig.abschnittBeiX(von - FLUSS_BREITE)
	local letzter = MeilensteinConfig.abschnittBeiX(bis + FLUSS_BREITE)
	for nummer = math.max(erster, 1), letzter do
		local m = MeilensteinConfig.bei(nummer)
		if m and m.Art == "Fluss" then
			local mitte = MeilensteinConfig.abschnittStartX(nummer) + ABSCHNITT_LAENGE / 2
			if mitte + FLUSS_BREITE / 2 > von and mitte - FLUSS_BREITE / 2 < bis then
				table.insert(liste, { mitte, FLUSS_BREITE })
			end
		end
	end
	return liste
end

-- Bereiche, in denen keine Pflanzen stehen: rund um jeden Meilenstein
local function beiMeilenstein(x)
	local nummer = MeilensteinConfig.abschnittBeiX(x)
	for n = nummer - 2, nummer + 2 do
		local m = n >= 1 and MeilensteinConfig.bei(n)
		if m then
			local ort = MeilensteinConfig.ortX(m)
			if x > ort - 55 and x < ort + 65 then
				return true
			end
		end
	end
	return false
end

-- Jede Parzelle hat ihre eigene Mauerspur (Straße bei Z = parzelleZ). Wie weit ist z von
-- der nächsten Spur weg (negativ = nördlich, also auf der Mauerseite)?
local function zurSpur(z)
	local spur = GameConfig.parzelleZ(GameConfig.parzelleBeiZ(z))
	return z - spur
end
Landschaften.zurSpur = zurSpur

-- Liegt z weit draußen, hinter der äußersten Mauerspur? (Platz für große Berge)
local function ganzDraussen(z, abstand)
	local P = GameConfig.Parzellen
	return z < GameConfig.parzelleZ(1) - abstand or z > GameConfig.parzelleZ(P.Anzahl) + abstand
end

-- Darf an dieser Stelle eine Pflanze stehen?
local function frei(x, z, fluesse)
	local d = zurSpur(z)
	if d > -34 and d < 16 then
		return false -- Mauer und Straße
	end
	for _, fluss in fluesse do
		if math.abs(x - fluss[1]) < fluss[2] / 2 + 5 then
			return false
		end
	end
	return not beiMeilenstein(x)
end

----------------------------------------------------------------------
-- Pflanzen und Felsen
----------------------------------------------------------------------

local function teil(name, groesse, position, farbe, material, eltern)
	local t = BauHelfer.neuesTeil(name, groesse, position, farbe, material, eltern)
	t.CanCollide = false -- Deko: man bleibt nicht hängen
	return t
end

local function zylinder(name, hoehe, dicke, unten, farbe, material, eltern)
	local t = teil(name, Vector3.new(hoehe, dicke, dicke), unten + Vector3.new(0, hoehe / 2, 0), farbe, material, eltern)
	t.Shape = Enum.PartType.Cylinder
	t.Orientation = Vector3.new(0, 0, 90) -- Zylinder liegen in Roblox sonst quer
	return t
end

local function modell(name, eltern)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = eltern
	return m
end

local STAMM = Color3.fromRGB(100, 70, 45)

local function laubbaum(ort, zufall, eltern)
	local m = modell("Baum", eltern)
	local hoehe = zufall:NextNumber(6, 11)
	zylinder("Stamm", hoehe, 1.4, ort, STAMM, Enum.Material.Wood, m).CanCollide = true
	local groesse = zufall:NextNumber(7, 11)
	local gruen = ({ Color3.fromRGB(60, 120, 50), Color3.fromRGB(80, 140, 60), Color3.fromRGB(45, 100, 45) })[zufall:NextInteger(1, 3)]
	local krone = teil("Krone", Vector3.new(groesse, groesse, groesse), ort + Vector3.new(0, hoehe + 1, 0), gruen, Enum.Material.Grass, m)
	krone.Shape = Enum.PartType.Ball
end

-- Tanne/Kiefer aus drei immer kleineren Stufen. schnee = weiße Spitzen
local function nadelbaum(ort, zufall, eltern, schnee)
	local m = modell("Nadelbaum", eltern)
	local hoehe = zufall:NextNumber(10, 16)
	zylinder("Stamm", hoehe * 0.4, 1.2, ort, STAMM, Enum.Material.Wood, m).CanCollide = true
	local gruen = Color3.fromRGB(40, 85, 50)
	for stufe = 0, 2 do
		local breite = (3 - stufe) * hoehe * 0.16
		local y = hoehe * 0.3 + stufe * hoehe * 0.22
		local ebene = teil("Zweige", Vector3.new(breite, hoehe * 0.26, breite), ort + Vector3.new(0, y + hoehe * 0.13, 0), gruen, Enum.Material.Grass, m)
		ebene.Orientation = Vector3.new(0, zufall:NextNumber(0, 90), 0)
		if schnee then
			local kappe = teil("Schnee", Vector3.new(breite * 0.8, 0.6, breite * 0.8), ebene.Position + Vector3.new(0, hoehe * 0.13 + 0.2, 0), Color3.fromRGB(245, 248, 255), Enum.Material.Snow, m)
			kappe.Orientation = ebene.Orientation
		end
	end
end

local function fels(ort, zufall, eltern, farbe)
	local groesse = Vector3.new(zufall:NextNumber(3, 8), zufall:NextNumber(2, 5), zufall:NextNumber(3, 7))
	local f = teil("Fels", groesse, ort + Vector3.new(0, groesse.Y / 2 - 0.5, 0), farbe, Enum.Material.Rock, eltern)
	f.Orientation = Vector3.new(zufall:NextNumber(-10, 10), zufall:NextNumber(0, 180), zufall:NextNumber(-10, 10))
	f.CanCollide = true
end

local function busch(ort, zufall, eltern, farbe)
	local g = zufall:NextNumber(2, 4)
	local b = teil("Busch", Vector3.new(g, g * 0.7, g), ort + Vector3.new(0, g * 0.3, 0), farbe, Enum.Material.Grass, eltern)
	b.Shape = Enum.PartType.Ball
end

-- Eine Düne: eine flache, halb im Boden steckende Kugel
local function duene(ort, zufall, eltern, farbe)
	local breite = zufall:NextNumber(30, 60)
	local d = teil("Duene", Vector3.new(breite, breite * 0.35, breite * 0.7), ort, farbe, Enum.Material.Sand, eltern)
	d.Shape = Enum.PartType.Ball
	d.CanCollide = true
end

-- Ein großer Berg weit weg von der Mauer: ein gekippter Felsblock mit Schneespitze
local function berg(ort, zufall, eltern)
	local m = modell("Berg", eltern)
	local groesse = zufall:NextNumber(60, 110)
	local fels1 = BauHelfer.neuesTeil("Berg", Vector3.new(groesse, groesse, groesse), ort, Color3.fromRGB(115, 110, 100), Enum.Material.Rock, m)
	-- Auf die Spitze gestellt: Die Ecke zeigt nach oben, der Rest steckt im Boden
	fels1.CFrame = CFrame.new(ort) * CFrame.Angles(0, zufall:NextNumber(0, math.pi), 0) * CFrame.Angles(math.rad(45), 0, math.rad(35))
	local spitzeY = groesse * 0.86
	local kappe = teil("Gipfel", Vector3.new(groesse * 0.3, groesse * 0.3, groesse * 0.3), ort + Vector3.new(0, spitzeY - groesse * 0.2, 0), Color3.fromRGB(240, 244, 250), Enum.Material.Snow, m)
	kappe.CFrame = CFrame.new(kappe.Position) * fels1.CFrame.Rotation
end

local function bambus(ort, zufall, eltern)
	local m = modell("Bambus", eltern)
	for _ = 1, zufall:NextInteger(4, 8) do
		local p = ort + Vector3.new(zufall:NextNumber(-3, 3), 0, zufall:NextNumber(-3, 3))
		local hoehe = zufall:NextNumber(12, 22)
		local halm = zylinder("Halm", hoehe, 0.5, p, Color3.fromRGB(110, 160, 60), Enum.Material.SmoothPlastic, m)
		halm.Orientation = Vector3.new(zufall:NextNumber(-4, 4), 0, 90 + zufall:NextNumber(-4, 4))
		local blatt = teil("Blaetter", Vector3.new(4, 1.2, 4), p + Vector3.new(0, hoehe, 0), Color3.fromRGB(90, 150, 50), Enum.Material.Grass, m)
		blatt.Shape = Enum.PartType.Ball
	end
end

-- Eine Pflanze (oder einen Felsen) passend zur Landschaft setzen
local function pflanze(landschaft, ort, zufall, eltern)
	local art = landschaft.Pflanzen
	if art == "Steppe" then
		local wurf = zufall:NextNumber()
		if wurf < 0.5 then
			busch(ort, zufall, eltern, Color3.fromRGB(150, 140, 80))
		elseif wurf < 0.85 then
			fels(ort, zufall, eltern, Color3.fromRGB(180, 130, 90))
		elseif math.abs(zurSpur(ort.Z)) > 50 then
			duene(ort, zufall, eltern, Color3.fromRGB(215, 185, 120))
		end
	elseif art == "Berge" then
		if ganzDraussen(ort.Z, 110) and zufall:NextNumber() < 0.6 then
			berg(ort, zufall, eltern)
		elseif zufall:NextNumber() < 0.7 then
			nadelbaum(ort, zufall, eltern, false)
		else
			fels(ort, zufall, eltern, Color3.fromRGB(120, 115, 105))
		end
	elseif art == "Bambus" then
		if zufall:NextNumber() < 0.8 then
			bambus(ort, zufall, eltern)
		else
			laubbaum(ort, zufall, eltern)
		end
	elseif art == "Schnee" then
		if zufall:NextNumber() < 0.75 then
			nadelbaum(ort, zufall, eltern, true)
		else
			busch(ort, zufall, eltern, Color3.fromRGB(240, 244, 250))
		end
	else
		laubbaum(ort, zufall, eltern)
	end
end

----------------------------------------------------------------------
-- Fluss
----------------------------------------------------------------------

local function flussBauen(mitte, breite, eltern)
	local ordner = BauHelfer.neuerOrdner("Fluss", eltern)
	BauHelfer.neuesTeil("Flussbett", Vector3.new(breite, 2, KARTEN_TIEFE), Vector3.new(mitte, -9, 0), Color3.fromRGB(150, 135, 100), Enum.Material.Sand, ordner)
	workspace.Terrain:FillBlock(CFrame.new(mitte, -4.5, 0), Vector3.new(breite, 7, KARTEN_TIEFE), Enum.Material.Water)
end

----------------------------------------------------------------------
-- Ein Stück Landschaft von X = von bis X = bis
----------------------------------------------------------------------

function Landschaften.stueck(von, bis, eltern, nummer)
	local fluesse = Landschaften.fluesse(von, bis)

	-- Schnittstellen: Grenzen zwischen Landschaften und Flussufer
	local schnitte = { von, bis }
	local erster = MeilensteinConfig.abschnittBeiX(von)
	local letzter = MeilensteinConfig.abschnittBeiX(bis)
	for n = erster + 1, letzter do
		local x = MeilensteinConfig.abschnittStartX(n)
		if x > von and x < bis and (n - 1) % MeilensteinConfig.LandschaftLaenge == 0 then
			table.insert(schnitte, x)
		end
	end
	for _, fluss in fluesse do
		for _, x in { fluss[1] - fluss[2] / 2, fluss[1] + fluss[2] / 2 } do
			if x > von and x < bis then
				table.insert(schnitte, x)
			end
		end
		if fluss[1] >= von and fluss[1] < bis then
			flussBauen(fluss[1], fluss[2], eltern)
		end
	end
	table.sort(schnitte)

	-- Boden: ein Teil pro Stück zwischen zwei Schnitten (nicht dort, wo der Fluss ist)
	for i = 1, #schnitte - 1 do
		local a, b = schnitte[i], schnitte[i + 1]
		local mitte = (a + b) / 2
		local imFluss = false
		for _, fluss in fluesse do
			if math.abs(mitte - fluss[1]) < fluss[2] / 2 then
				imFluss = true
			end
		end
		if b - a > 0.01 and not imFluss then
			local land = Landschaften.bei(mitte)
			BauHelfer.neuesTeil("Boden", Vector3.new(b - a, 10, KARTEN_TIEFE), Vector3.new(mitte, -5, 0), land.Boden, land.BodenMaterial, eltern)
		end
	end

	-- Pflanzen: links und rechts, aber nicht auf Straße, Mauer, Fluss oder bei Meilensteinen
	local zufall = Random.new(1000 + nummer)
	local land = Landschaften.bei((von + bis) / 2)
	-- Die Karte ist für die Parzellen breiter geworden: entsprechend mehr Pflanzen
	local rand = KARTEN_TIEFE / 2 - 10
	for _ = 1, math.floor(land.PflanzenProStueck * KARTEN_TIEFE / 600) do
		local x = zufall:NextNumber(von + 4, bis - 4)
		local z = zufall:NextNumber(-rand, rand)
		if frei(x, z, fluesse) then
			pflanze(Landschaften.bei(x), Vector3.new(x, 0, z), zufall, eltern)
		end
	end
end

return Landschaften
