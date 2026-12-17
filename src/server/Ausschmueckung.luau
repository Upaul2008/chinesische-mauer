-- Ausschmueckung: macht die Karte voller und lebendiger.
-- Wird von MapSetup aufgerufen: Ausschmueckung.bauen(karte)
--
-- Was hier gebaut wird (alles nur Deko, ohne Spielfunktion):
--   1. Stadtplatz rund um die Werkstatt: Pflaster, Marktstände, Brunnen, Löwen,
--      Lampion-Ketten, Fahnen, Bäume in Kübeln und ein chinesisches Dach auf der Werkstatt
--   2. Lampion-Ketten über der Hauptstraße und Stadttore an beiden Stadteingängen
--   3. Fluss: Weiden, Schilf, Seerosen, Steg mit Boot und Fischerhütte
--   4. Steinbruch: Arbeiterlager mit Zelten, Lagerfeuer, Holzkran, Steinquader, Loren
--   5. Mauer-Baustelle: Ziegelstapel, Gerüst, Zelt, Kran und Fahnen an der Straße
--   6. Bauernhof mit Feldern, Heuhaufen und Vogelscheuche, dazu Reisfelder und
--      Reisterrassen überall rund um die Stadt
--   7. Garten mit Teich, Pavillon und Zickzack-Brücke
--   8. Natur: Kirschbäume, Kiefern, Bambus, Felsen, Gras und sanfte Hügel
--   9. Berge rund um die Karte, damit man nicht ins Leere schaut
--
-- Damit die zufälligen Bäume aus MapSetup nicht mitten in diese Plätze wachsen,
-- gibt Ausschmueckung.sperrBereiche() die belegten Flächen zurück.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local BauHelfer = require(script.Parent.BauHelfer)
local Deko = require(script.Parent.Deko)
local HausBau = require(script.Parent.HausBau)
local Landstrassen = require(script.Parent.Landstrassen)

local Ausschmueckung = {}

local F = Deko.Farben
local teil = Deko.teil
local deko = Deko.deko
local neuerOrdner = BauHelfer.neuerOrdner

-- Eigene Zufallszahlen, damit sich die restliche Karte nicht verschiebt,
-- wenn hier etwas dazukommt. Die Deko-Modelle selbst benutzen BauHelfer.zufall.
local zufall = Random.new(2024)

local STRASSE = GameConfig.StrassenBreite
local FLUSS_X = GameConfig.FlussX
local FLUSS_B = GameConfig.FlussBreite
local KARTEN_TIEFE = GameConfig.KartenTiefe -- wie in MapSetup (Nord-Süd), Platz für alle Parzellen
local WEST_RAND = GameConfig.Zonen.Steinbruch.Position.X - 100
local OST_RAND = GameConfig.Zonen.Mauer.Position.X + 100
-- Außenkanten der äußersten Stadtstraßen im Norden und Süden (dort beginnen Tempel- und Feldweg)
local STADT_NORD_RAND = GameConfig.StadtStrassenZ[1] - STRASSE / 2
local STADT_SUED_RAND = GameConfig.StadtStrassenZ[#GameConfig.StadtStrassenZ] + STRASSE / 2

-- Mittelpunkte der Deko-Bereiche (hier kann man sie verschieben)
local ORTE = {
	Bauernhof = Vector3.new(0, 0, 300), -- Felder südlich der Stadt (zwischen Fluss und Stadt laufen die Landstraßen)
	Garten = Vector3.new(372, 0, -222), -- Teich mit Pavillon zwischen Stadt und Mauer (zwischen zwei Fabrik-Zufahrten)
	Tempel = Vector3.new(0, 0, -300), -- Tempel auf einem Hügel nördlich der Stadt
	SteinbruchLager = Vector3.new(-860, 0, 6), -- Zelte zwischen den mittleren Steinbruch-Reihen
	Baustelle = Vector3.new(390, 0, 66), -- Baustellenlager vor dem Mauer-Anfang (westlich der Sammelstraße, südlich einer Fabrik-Zufahrt)
	Steg = Vector3.new(FLUSS_X, 0, -70), -- Bootssteg am Fluss
}

----------------------------------------------------------------------
-- Belegte Flächen (hier wird keine zufällige Natur hingestellt)
-- Jeder Bereich: { vonX, bisX, vonZ, bisZ }
----------------------------------------------------------------------

local function rechteck(mitte, breite, tiefe)
	return { mitte.X - breite / 2, mitte.X + breite / 2, mitte.Z - tiefe / 2, mitte.Z + tiefe / 2 }
end

local eigeneBereiche = {
	rechteck(ORTE.Bauernhof, 170, 150),
	rechteck(ORTE.Garten, 110, 110),
	rechteck(ORTE.Tempel, 90, 90),
	rechteck(ORTE.SteinbruchLager, 90, 44),
	rechteck(ORTE.Baustelle, 70, 50),
	{ ORTE.Bauernhof.X - 4, ORTE.Bauernhof.X + 4, STADT_SUED_RAND, ORTE.Bauernhof.Z }, -- Feldweg
	{ ORTE.Garten.X - 4, ORTE.Garten.X + 4, ORTE.Garten.Z, -8 }, -- Gartenweg
	{ ORTE.Tempel.X - 4, ORTE.Tempel.X + 4, ORTE.Tempel.Z, STADT_NORD_RAND }, -- Tempelweg
}
-- Brücken und Landstraßen der Parzellen (Landstrassen.luau)
for _, bereich in Landstrassen.sperrBereiche() do
	table.insert(eigeneBereiche, bereich)
end

function Ausschmueckung.sperrBereiche()
	return eigeneBereiche
end

-- Alles, wo die zusätzliche Natur aus diesem Skript nicht hin darf
local function alleSperrBereiche()
	local liste = table.clone(eigeneBereiche)
	local function dazu(b)
		table.insert(liste, b)
	end
	dazu({ WEST_RAND - 50, OST_RAND + 50, -STRASSE - 6, STRASSE + 6 }) -- Hauptstraße
	dazu({ FLUSS_X - FLUSS_B / 2 - 6, FLUSS_X + FLUSS_B / 2 + 6, -KARTEN_TIEFE, KARTEN_TIEFE }) -- Fluss
	local stadt = GameConfig.Zonen.Stadt
	dazu(rechteck(stadt.Position, stadt.Groesse.X + 40, stadt.Groesse.Z + 30)) -- Stadt
	-- Steinbrüche (neue Steinbrüche aus GameConfig.Steinbrueche, falls es die schon gibt)
	-- Alle Steinbruch-Reihen der Parzellen mit Arbeiterlagern und Sammelstraße
	local P = GameConfig.Parzellen
	dazu({ WEST_RAND - 50, P.SammelStrasseWestX + 14, GameConfig.parzelleZ(1) - 60, GameConfig.parzelleZ(P.Anzahl) + 70 })
	-- Alle Mauerspuren mit Sammelstraße
	dazu({ P.SammelStrasseOstX - 14, OST_RAND + 200, GameConfig.parzelleZ(1) - 40, GameConfig.parzelleZ(P.Anzahl) + 20 })
	for _, bereich in GameConfig.fabrikSperrBereiche() do -- Fabrikhallen mit Zufahrten
		dazu(bereich)
	end
	dazu({ -190, -80, 0, 110 }) -- Kasino mit Parkplatz
	dazu({ 440, OST_RAND + 60, -45, 25 }) -- Mauer mit Türmen
	local altar = GameConfig.Rebirth.AltarPosition
	dazu({ altar.X - 15, altar.X + 15, altar.Z - 15, altar.Z + 15 })
	local spawn = GameConfig.SpawnPosition
	dazu({ spawn.X - 12, spawn.X + 12, spawn.Z - 12, spawn.Z + 12 })
	return liste
end

local function istFrei(liste, x, z, rand)
	rand = rand or 0
	if x < WEST_RAND + 5 or x > OST_RAND - 5 or math.abs(z) > KARTEN_TIEFE / 2 - 5 then
		return false
	end
	for _, b in liste do
		if x > b[1] - rand and x < b[2] + rand and z > b[3] - rand and z < b[4] + rand then
			return false
		end
	end
	return true
end

local function freierPlatz(liste, rand)
	for _ = 1, 60 do
		local x = zufall:NextNumber(WEST_RAND + 5, OST_RAND - 5)
		local z = zufall:NextNumber(-KARTEN_TIEFE / 2 + 5, KARTEN_TIEFE / 2 - 5)
		if istFrei(liste, x, z, rand) then
			return Vector3.new(x, 0, z)
		end
	end
	return nil
end

-- CFrame auf dem Boden, der in eine Richtung schaut
local function blick(position, ziel)
	return CFrame.lookAt(position, Vector3.new(ziel.X, position.Y, ziel.Z))
end

-- Ein Weg aus festgetretener Erde (Teil liegt knapp über dem Gras)
local function weg(von, bis, breite, eltern, farbe)
	local laenge = (bis - von).Magnitude
	local w = teil("Weg", Vector3.new(breite, 0.1, laenge), blick(von:Lerp(bis, 0.5) + Vector3.new(0, 0.05, 0), bis), farbe or Color3.fromRGB(165, 140, 100), Enum.Material.Ground, eltern)
	w.CanCollide = false
	return w
end

----------------------------------------------------------------------
-- 1. Stadtplatz
----------------------------------------------------------------------

local function stadtplatz(eltern)
	local ordner = neuerOrdner("Stadtplatz", eltern)
	local mitte = GameConfig.Zonen.Verarbeitung.Position
	local x1, x2 = 0, 90 -- Straßen links und rechts (siehe GameConfig.StadtStrassenX)
	local z1, z2 = -100, 0
	for _, x in GameConfig.StadtStrassenX do
		if x < mitte.X and x > x1 then
			x1 = x
		end
		if x > mitte.X and x < x2 then
			x2 = x
		end
	end
	local innenX1, innenX2 = x1 + STRASSE / 2, x2 - STRASSE / 2
	local innenZ1, innenZ2 = z1 + STRASSE / 2, z2 - STRASSE / 2
	local platzMitte = Vector3.new((innenX1 + innenX2) / 2, 0, (innenZ1 + innenZ2) / 2)
	local breite, tiefe = innenX2 - innenX1, innenZ2 - innenZ1

	-- Pflaster über den ganzen Block mit dunklem Rand
	teil("Pflaster", Vector3.new(breite, 0.2, tiefe), CFrame.new(platzMitte + Vector3.new(0, 0.1, 0)), Color3.fromRGB(190, 180, 165), Enum.Material.Pavement, ordner)
	for i = 0, 3 do
		local quer = i % 2 == 0
		local laenge = if quer then breite else tiefe
		local abstand = if quer then tiefe / 2 - 1 else breite / 2 - 1
		local cf = CFrame.new(platzMitte) * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 0.35, -abstand)
		teil("Bordstein", Vector3.new(laenge, 0.5, 2), cf, Color3.fromRGB(130, 125, 118), Enum.Material.Granite, ordner)
	end

	-- Chinesisches Dach auf der Werkstatt (über dem flachen Dach)
	local g = GameConfig.Werkstatt.Groesse
	Deko.dach(ordner, CFrame.new(mitte + Vector3.new(0, 0.3 + GameConfig.Werkstatt.WandHoehe + 1.5, 0)), g + 2, g + 2, 8, F.DachGelb, { ueberstand = 2.5 })
	-- Rote Säulen an den Ecken der Werkstatt und Löwen am Eingang (Süden, zur Hauptstraße)
	local halb = g / 2
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Deko.saeule("Saeule", 1.8, GameConfig.Werkstatt.WandHoehe + 1.5, mitte + Vector3.new(sx * (halb + 1.2), 0.3, sz * (halb + 1.2)), F.Rot, Enum.Material.Wood, ordner)
		end
		Deko.loewe(blick(mitte + Vector3.new(sx * 7.5, 0.3, halb + 3), mitte + Vector3.new(sx * 7.5, 0, halb + 20)), ordner)
		Deko.lampion(mitte + Vector3.new(sx * 5.5, 13, halb + 2.6), ordner, sx == 1)
	end

	-- Marktstände links und rechts der Werkstatt, die Theke zeigt zur Straße
	local staende = neuerOrdner("Marktstaende", ordner)
	for _, seite in { -1, 1 } do
		local x = mitte.X + seite * (halb + 9)
		for _, z in { -22, -8, 6 } do
			local p = Vector3.new(x, 0.2, mitte.Z + z)
			Deko.marktstand(blick(p, p + Vector3.new(seite, 0, 0)), staende)
		end
		-- Kisten und Fässer zwischen den Ständen
		Deko.stapel(blick(Vector3.new(x + seite * 1, 0.2, mitte.Z - 15), mitte), staende)
		Deko.fass(Vector3.new(x - seite * 1.5, 0.2, mitte.Z + 13), staende)
	end

	-- Brunnen, Bänke und Fahnen hinter der Werkstatt (Norden)
	local nordZ = innenZ1 + (mitte.Z - halb - innenZ1) / 2
	Deko.brunnen(Vector3.new(mitte.X, 0.2, nordZ), ordner)
	for _, sx in { -1, 1 } do
		Deko.bank(blick(Vector3.new(mitte.X + sx * 9, 0.2, nordZ), Vector3.new(mitte.X, 0, nordZ)) * CFrame.Angles(0, math.pi, 0), ordner)
		Deko.fahne(Vector3.new(mitte.X + sx * 16, 0.2, nordZ), ordner, if sx == 1 then F.Stoff else F.DachGelb, 16)
	end

	-- Bänke und Blumenkübel vor der Werkstatt (Süden)
	local suedZ = mitte.Z + halb + 9
	for _, sx in { -1, 1 } do
		Deko.kuebel(Vector3.new(mitte.X + sx * 12, 0.2, suedZ), ordner, true)
		Deko.bank(blick(Vector3.new(mitte.X + sx * 18, 0.2, suedZ), Vector3.new(mitte.X + sx * 18, 0, suedZ + 10)) * CFrame.Angles(0, math.pi, 0), ordner)
	end

	-- Kirschbäume in den vier Ecken des Platzes
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local p = platzMitte + Vector3.new(sx * (breite / 2 - 5), 0.2, sz * (tiefe / 2 - 5))
			Deko.saeule("Baumring", 6, 0.8, p, F.SteinDunkel, Enum.Material.Granite, ordner)
			Deko.kirschbaum(p + Vector3.new(0, 0.6, 0), ordner)
		end
	end

	-- Hohe Masten an den Ecken mit Lampion-Ketten rundherum
	local ecken = {}
	for _, ecke in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		local p = platzMitte + Vector3.new(ecke[1] * (breite / 2 - 1.5), 0.2, ecke[2] * (tiefe / 2 - 1.5))
		teil("Mast", Vector3.new(0.8, 14, 0.8), CFrame.new(p + Vector3.new(0, 7, 0)), F.Rot, Enum.Material.Wood, ordner)
		deko("Spitze", Vector3.new(1.2, 1.2, 1.2), CFrame.new(p + Vector3.new(0, 14.4, 0)), F.Gold, Enum.Material.SmoothPlastic, ordner)
		table.insert(ecken, p + Vector3.new(0, 13.5, 0))
	end
	for i = 1, 4 do
		local von, bis = ecken[i], ecken[i % 4 + 1]
		Deko.lampionKette(von, bis, math.floor((bis - von).Magnitude / 9), ordner, true)
	end
end

----------------------------------------------------------------------
-- 2. Straßen: Lampion-Ketten und Stadttore
----------------------------------------------------------------------

-- Paifang: chinesisches Ehrentor über der Straße. cf = Mitte auf der Straße, schaut die Straße entlang.
local function stadttor(cf, text, eltern)
	local m = Deko.modell("Stadttor", eltern)
	local innen = 13.5 -- Abstand der Hauptpfeiler von der Straßenmitte (Platz für Autos und Karren)
	local aussen = 21
	local hoehe = 16
	for _, seite in { -1, 1 } do
		-- Hauptpfeiler
		teil("Pfeilerfuss", Vector3.new(2.6, 2, 2.6), cf * CFrame.new(seite * innen, 1, 0), F.SteinDunkel, Enum.Material.Granite, m)
		teil("Pfeiler", Vector3.new(1.8, hoehe, 1.8), cf * CFrame.new(seite * innen, hoehe / 2, 0), F.Rot, Enum.Material.Wood, m)
		-- Seitenpfeiler mit kleinem Dach
		teil("Pfeilerfuss", Vector3.new(2.2, 1.6, 2.2), cf * CFrame.new(seite * aussen, 0.8, 0), F.SteinDunkel, Enum.Material.Granite, m)
		teil("Pfeiler", Vector3.new(1.4, hoehe - 4, 1.4), cf * CFrame.new(seite * aussen, (hoehe - 4) / 2, 0), F.Rot, Enum.Material.Wood, m)
		teil("Seitenbalken", Vector3.new(aussen - innen + 1.4, 1.2, 1.4), cf * CFrame.new(seite * (innen + aussen) / 2, hoehe - 5, 0), F.Rot, Enum.Material.Wood, m)
		deko("Fries", Vector3.new(aussen - innen - 1, 1.6, 1.5), cf * CFrame.new(seite * (innen + aussen) / 2, hoehe - 6.4, 0), F.DachGruen, Enum.Material.Wood, m)
		Deko.dach(m, cf * CFrame.new(seite * (innen + aussen) / 2, hoehe - 4.4, 0) * CFrame.Angles(0, math.pi / 2, 0), 1.6, aussen - innen + 2, 1.4, F.DachBlau, { ueberstand = 1, ohneEcken = true, ohneDetails = true })
		-- Steinlöwe außen vor dem Seitenpfeiler
		Deko.loewe(cf * CFrame.new(seite * (aussen + 3.5), 0, -2.5), m, 0.8)
		Deko.lampion((cf * CFrame.new(seite * (innen - 3), hoehe - 0.8, -1)).Position, m, true)
	end
	-- Querbalken und Namenstafel in der Mitte
	teil("Querbalken", Vector3.new(innen * 2 + 1.8, 1.4, 1.8), cf * CFrame.new(0, hoehe - 0.7, 0), F.Rot, Enum.Material.Wood, m)
	teil("Querbalken", Vector3.new(innen * 2 + 1.8, 1, 1.6), cf * CFrame.new(0, hoehe - 4, 0), F.Rot, Enum.Material.Wood, m)
	deko("Fries", Vector3.new(innen * 2 - 2, 2.3, 1.7), cf * CFrame.new(0, hoehe - 2.35, 0), F.DachGruen, Enum.Material.Wood, m)
	local tafel = teil("Tafel", Vector3.new(10, 2.6, 0.4), cf * CFrame.new(0, hoehe - 2.3, -1), Color3.fromRGB(35, 30, 30), Enum.Material.Wood, m)
	deko("Tafelrand", Vector3.new(10.6, 3.2, 0.3), cf * CFrame.new(0, hoehe - 2.3, -0.85), F.Gold, Enum.Material.SmoothPlastic, m)
	for _, flaeche in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = flaeche
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.Parent = tafel
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = text
		label.TextScaled = true
		label.Font = Enum.Font.Antique
		label.TextColor3 = F.Gold
		label.Parent = gui
	end
	Deko.dach(m, cf * CFrame.new(0, hoehe, 0) * CFrame.Angles(0, math.pi / 2, 0), 2, innen * 2 + 2, 3.2, F.DachBlau, { ueberstand = 1.6 })
	return m
end

local function strassenSchmuck(eltern)
	local ordner = neuerOrdner("Strassenschmuck", eltern)
	local xs, zs = GameConfig.StadtStrassenX, GameConfig.StadtStrassenZ
	local westX, ostX = xs[1], xs[#xs]
	local laternenAbstand = STRASSE / 2 + 1.5 -- wie in Stadt.luau

	local function nahAnKreuzung(wert, liste)
		for _, k in liste do
			if math.abs(wert - k) < STRASSE then
				return true
			end
		end
		return false
	end

	-- Lampion-Ketten quer über die Straßen, von Laterne zu Laterne (hoch genug für Autos)
	for _, z in zs do
		local n = 0
		for x = westX, ostX, 30 do
			if not nahAnKreuzung(x, xs) then
				n += 1
				if z == 0 or n % 2 == 0 then
					Deko.lampionKette(Vector3.new(x, 12.6, z - laternenAbstand), Vector3.new(x, 12.6, z + laternenAbstand), 4, ordner, z == 0 and n % 2 == 1)
				end
			end
		end
	end

	-- Stadttore an beiden Enden der Hauptstraße
	local name = GameConfig.Zonen.Stadt.Name
	stadttor(CFrame.lookAt(Vector3.new(westX - 30, 0, 0), Vector3.new(westX - 31, 0, 0)), name, ordner)
	stadttor(CFrame.lookAt(Vector3.new(ostX + 30, 0, 0), Vector3.new(ostX + 31, 0, 0)), name, ordner)

	-- Wegweiser an den Stadteingängen
	Deko.wegweiser(CFrame.new(westX - 40, 0, -STRASSE / 2 - 4), { "Steinbruch", "Werkstatt" }, ordner)
	Deko.wegweiser(CFrame.new(ostX + 40, 0, -STRASSE / 2 - 4), { "Werkstatt", "Große Mauer" }, ordner)
	Deko.wegweiser(CFrame.new(GameConfig.SpawnPosition.X + 20, 0, -STRASSE / 2 - 4), { "Steinbruch", "Stadt" }, ordner)
end

----------------------------------------------------------------------
-- 3. Fluss
----------------------------------------------------------------------

local function nahAnBruecke(z)
	for _, bz in Landstrassen.brueckenZ() do
		if math.abs(z - bz) < 24 then
			return true
		end
	end
	return false
end

local function fluss(eltern)
	local ordner = neuerOrdner("Flussufer", eltern)
	local westUfer, ostUfer = FLUSS_X - FLUSS_B / 2, FLUSS_X + FLUSS_B / 2

	-- Weiden und Schilf an beiden Ufern (nicht an der Brücke und nicht am Steg)
	for z = -KARTEN_TIEFE / 2 + 15, KARTEN_TIEFE / 2 - 15, 22 do
		if not nahAnBruecke(z) and math.abs(z - ORTE.Steg.Z) > 18 then
			for _, ufer in { { westUfer, -1 }, { ostUfer, 1 } } do
				local zz = z + zufall:NextNumber(-6, 6)
				if zufall:NextNumber() < 0.45 then
					Deko.weide(Vector3.new(ufer[1] + ufer[2] * zufall:NextNumber(5, 9), 0, zz), ordner)
				end
				Deko.schilf(Vector3.new(ufer[1] + ufer[2] * 1.2, 0, zz + zufall:NextNumber(-8, 8)), ordner)
				if zufall:NextNumber() < 0.4 then
					Deko.felsen(Vector3.new(ufer[1] + ufer[2] * 2.5, 0, zz + 6), 2.5, ordner)
				end
			end
		end
	end

	-- Seerosen auf dem Wasser (dünne, grüne Scheiben mit ein paar Blüten)
	for _ = 1, 40 do
		local z = zufall:NextNumber(-KARTEN_TIEFE / 2 + 10, KARTEN_TIEFE / 2 - 10)
		if not nahAnBruecke(z) then
			local p = Vector3.new(FLUSS_X + zufall:NextNumber(-FLUSS_B / 2 + 3, FLUSS_B / 2 - 3), -1.05, z)
			local blatt = deko("Seerose", Vector3.new(0.1, zufall:NextNumber(1.8, 3), zufall:NextNumber(1.8, 3)), CFrame.new(p) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(80, 140, 60), Enum.Material.SmoothPlastic, ordner)
			blatt.Shape = Enum.PartType.Cylinder
			if zufall:NextNumber() < 0.35 then
				Deko.kugel("Bluete", 0.8, p + Vector3.new(0, 0.3, 0), Color3.fromRGB(250, 190, 210), Enum.Material.SmoothPlastic, ordner).CanCollide = false
			end
		end
	end

	-- Steg mit Boot am Westufer
	local steg = Deko.modell("Steg", ordner)
	local sz = ORTE.Steg.Z
	teil("Planken", Vector3.new(14, 0.4, 5), CFrame.new(westUfer + 5, 0.2, sz), F.HolzHell, Enum.Material.WoodPlanks, steg)
	for _, x in { westUfer + 3, westUfer + 7.5, westUfer + 11.5 } do
		for _, dz in { -2.2, 2.2 } do
			teil("Pfahl", Vector3.new(0.6, 9, 0.6), CFrame.new(x, -3.6, sz + dz), F.HolzDunkel, Enum.Material.Wood, steg)
		end
	end
	-- Boot (Sampan) mit gewölbtem Dach
	local boot = Deko.modell("Boot", ordner)
	local bootCf = CFrame.new(westUfer + 10, -1, sz + 6.5) * CFrame.Angles(0, math.rad(90), 0)
	teil("Rumpf", Vector3.new(4, 1.4, 9), bootCf * CFrame.new(0, 0.2, 0), F.Holz, Enum.Material.WoodPlanks, boot)
	for _, ende in { -1, 1 } do
		Deko.keil("Bug", Vector3.new(4, 1.4, 2.4), bootCf * CFrame.new(0, 0.2, ende * 5.7) * CFrame.Angles(0, if ende == 1 then 0 else math.pi, 0) * CFrame.Angles(math.pi, 0, 0), F.Holz, Enum.Material.WoodPlanks, boot)
	end
	teil("Dach", Vector3.new(4.4, 0.3, 4), bootCf * CFrame.new(0, 3.2, 0), Color3.fromRGB(140, 110, 60), Enum.Material.Fabric, boot)
	for _, dx in { -2, 2 } do
		teil("Bogen", Vector3.new(0.3, 2.3, 4), bootCf * CFrame.new(dx, 2, 0), Color3.fromRGB(140, 110, 60), Enum.Material.Fabric, boot)
	end
	teil("Ruder", Vector3.new(0.3, 0.3, 6), bootCf * CFrame.new(0.8, 1.2, 5.5) * CFrame.Angles(math.rad(-20), 0, 0), F.HolzDunkel, Enum.Material.Wood, boot)

	-- Fischerhütte am Ufer, Netz zum Trocknen
	local huette = HausBau.haus(ordner, blick(Vector3.new(westUfer - 22, 0, sz), Vector3.new(westUfer, 0, sz)), 18, 22, "Bauernhaus")
	huette.Name = "Fischerhuette"
	for _, dz in { -4, 4 } do
		teil("Netzpfahl", Vector3.new(0.4, 5, 0.4), CFrame.new(westUfer - 8, 2.5, sz + 12 + dz), F.Holz, Enum.Material.Wood, ordner)
	end
	local netz = deko("Netz", Vector3.new(0.1, 3.5, 8), CFrame.new(westUfer - 8, 3, sz + 12), Color3.fromRGB(120, 110, 90), Enum.Material.Fabric, ordner)
	netz.Transparency = 0.4
	Deko.fass(Vector3.new(westUfer - 4, 0, sz - 5), ordner)
	Deko.kiste(CFrame.new(westUfer - 5, 0, sz - 8), 2, ordner)
end

----------------------------------------------------------------------
-- 4. Steinbruch-Lager
----------------------------------------------------------------------

-- Zelt aus zwei schrägen Stoffbahnen. cf schaut zum Eingang.
local function zelt(cf, eltern, farbe)
	local m = Deko.modell("Zelt", eltern)
	farbe = farbe or Color3.fromRGB(205, 190, 150)
	local b, l, h = 7, 8, 5
	local neigung = math.atan2(h, b / 2)
	local schraege = math.sqrt(h * h + (b / 2) ^ 2)
	for _, seite in { -1, 1 } do
		teil("Plane", Vector3.new(0.2, schraege, l), cf * CFrame.new(seite * b / 4, h / 2, 0) * CFrame.Angles(0, 0, seite * (math.pi / 2 - neigung)), farbe, Enum.Material.Fabric, m)
	end
	teil("Stange", Vector3.new(0.3, 0.3, l + 1), cf * CFrame.new(0, h, 0), F.HolzDunkel, Enum.Material.Wood, m)
	for _, z in { -l / 2 - 0.3, l / 2 + 0.3 } do
		teil("Pfosten", Vector3.new(0.3, h, 0.3), cf * CFrame.new(0, h / 2, z), F.HolzDunkel, Enum.Material.Wood, m)
	end
	deko("Decke", Vector3.new(2.5, 0.3, 4), cf * CFrame.new(-1.2, 0.15, 1), Color3.fromRGB(150, 60, 50), Enum.Material.Fabric, m)
	return m
end

-- Lagerfeuer mit Steinkreis und Flamme
local function lagerfeuer(boden, eltern)
	local m = Deko.modell("Lagerfeuer", eltern)
	for i = 1, 8 do
		local w = i / 8 * math.pi * 2
		teil("Stein", Vector3.new(1, 0.7, 1), CFrame.new(boden + Vector3.new(math.cos(w) * 2, 0.35, math.sin(w) * 2)) * CFrame.Angles(0, w, 0), F.SteinDunkel, Enum.Material.Slate, m)
	end
	for i = 1, 3 do
		teil("Holz", Vector3.new(0.5, 0.5, 3), CFrame.new(boden + Vector3.new(0, 0.4, 0)) * CFrame.Angles(math.rad(15), i * 1.05, 0), F.HolzDunkel, Enum.Material.Wood, m)
	end
	local flamme = deko("Flamme", Vector3.new(1.2, 1.8, 1.2), CFrame.new(boden + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(255, 140, 40), Enum.Material.Neon, m)
	local feuer = Instance.new("Fire")
	feuer.Size = 4
	feuer.Heat = 6
	feuer.Parent = flamme
	Deko.nachtlicht(flamme, true, 24, Color3.fromRGB(255, 150, 60))
	-- Baumstämme zum Sitzen
	for _, w in { 0.5, 2.6, 4.6 } do
		local s = teil("Sitzstamm", Vector3.new(3.5, 1.1, 1.1), CFrame.new(boden + Vector3.new(math.cos(w) * 5, 0.55, math.sin(w) * 5)) * CFrame.Angles(0, -w + math.pi / 2, 0), F.Holz, Enum.Material.Wood, m)
		s.Shape = Enum.PartType.Cylinder
	end
	return m
end

-- Holzkran: Mast mit schrägem Ausleger, Seil und hängendem Steinblock. cf schaut in Richtung Ausleger.
local function holzkran(cf, eltern, laenge, last)
	local m = Deko.modell("Kran", eltern)
	laenge = laenge or 18
	local h = 16
	teil("Fuss", Vector3.new(5, 1, 5), cf * CFrame.new(0, 0.5, 0), F.HolzDunkel, Enum.Material.WoodPlanks, m)
	teil("Mast", Vector3.new(1.2, h, 1.2), cf * CFrame.new(0, h / 2 + 1, 0), F.Holz, Enum.Material.Wood, m)
	for _, sx in { -1, 1 } do
		teil("Stuetze", Vector3.new(0.6, 8, 0.6), cf * CFrame.new(sx * 1.8, 4.2, 1.6) * CFrame.Angles(math.rad(20), 0, sx * math.rad(-15)), F.Holz, Enum.Material.Wood, m)
	end
	local winkel = math.rad(25)
	local ausleger = cf * CFrame.new(0, h, 0) * CFrame.Angles(winkel, 0, 0) * CFrame.new(0, 0, -laenge / 2)
	teil("Ausleger", Vector3.new(0.9, 0.9, laenge), ausleger, F.Holz, Enum.Material.Wood, m)
	local spitze = (ausleger * CFrame.new(0, 0, -laenge / 2)).Position
	local seilLaenge = math.max(3, spitze.Y - 6)
	deko("Seil", Vector3.new(0.15, seilLaenge, 0.15), CFrame.new(spitze - Vector3.new(0, seilLaenge / 2, 0)), Color3.fromRGB(190, 170, 120), Enum.Material.Fabric, m)
	if last ~= false then
		teil("Steinblock", Vector3.new(3, 2.2, 3), CFrame.new(spitze - Vector3.new(0, seilLaenge + 1.1, 0)), F.Stein, Enum.Material.Slate, m)
	end
	-- Seilwinde am Mast
	local winde = teil("Winde", Vector3.new(2.4, 1.2, 1.2), cf * CFrame.new(0, 3, 1.2), F.HolzDunkel, Enum.Material.Wood, m)
	winde.Shape = Enum.PartType.Cylinder
	return m
end

-- Stapel aus behauenen Steinquadern
local function steinquader(cf, eltern, farbe)
	local m = Deko.modell("Steinquader", eltern)
	farbe = farbe or F.Stein
	for reihe = 0, 2 do
		for i = 0, 2 - reihe do
			local x = (i - (2 - reihe) / 2) * 2.6
			teil("Quader", Vector3.new(2.4, 1.6, 3.6), cf * CFrame.new(x, 0.8 + reihe * 1.6, 0) * CFrame.Angles(0, math.rad(zufall:NextNumber(-4, 4)), 0), farbe:Lerp(Color3.new(1, 1, 1), zufall:NextNumber(-0.08, 0.08)), Enum.Material.Slate, m)
		end
	end
	return m
end

-- Gleis mit Lore
local function gleis(von, bis, eltern, loren)
	local m = Deko.modell("Gleis", eltern)
	local laenge = (bis - von).Magnitude
	local cf = blick(von, bis)
	for _, x in { -1.2, 1.2 } do
		teil("Schiene", Vector3.new(0.3, 0.3, laenge), cf * CFrame.new(x, 0.45, -laenge / 2), Color3.fromRGB(90, 85, 80), Enum.Material.Metal, m)
	end
	for d = 1, laenge - 1, 2.5 do
		teil("Schwelle", Vector3.new(3.6, 0.3, 0.8), cf * CFrame.new(0, 0.15, -d), F.HolzDunkel, Enum.Material.Wood, m)
	end
	for i = 1, loren or 1 do
		local lcf = cf * CFrame.new(0, 0, -laenge * i / ((loren or 1) + 1))
		teil("Lore", Vector3.new(3, 2, 4), lcf * CFrame.new(0, 1.9, 0), Color3.fromRGB(95, 85, 75), Enum.Material.DiamondPlate, m)
		for _, x in { -1.3, 1.3 } do
			for _, z in { -1.3, 1.3 } do
				local rad = teil("Rad", Vector3.new(0.3, 1, 1), lcf * CFrame.new(x, 0.9, z), Color3.fromRGB(50, 50, 50), Enum.Material.Metal, m)
				rad.Shape = Enum.PartType.Cylinder
			end
		end
		for k = 1, 3 do
			teil("Stein", Vector3.new(1.2, 1, 1.2), lcf * CFrame.new(zufall:NextNumber(-0.7, 0.7), 3, zufall:NextNumber(-1.2, 1.2)) * CFrame.Angles(k, k * 2, 0), F.Stein, Enum.Material.Slate, m)
		end
	end
	return m
end

local function steinbruchLager(eltern)
	local ordner = neuerOrdner("SteinbruchLager", eltern)
	local mitte = ORTE.SteinbruchLager

	-- Holzkran neben dem Lager, Ausleger zeigt zur Steinbruch-Reihe im Süden
	holzkran(blick(mitte + Vector3.new(-48, 0, 18), mitte + Vector3.new(-48, 0, 40)), ordner, 22)

	-- Zelte und Lagerfeuer
	zelt(blick(mitte + Vector3.new(-30, 0, 10), mitte + Vector3.new(-30, 0, 0)), ordner)
	zelt(blick(mitte + Vector3.new(-18, 0, 12), mitte + Vector3.new(-18, 0, 0)), ordner, Color3.fromRGB(170, 150, 120))
	lagerfeuer(mitte + Vector3.new(-24, 0, 0), ordner)

	-- Steinquader, Kisten, Fässer, Werkzeug
	steinquader(CFrame.new(mitte + Vector3.new(4, 0, 2)), ordner)
	steinquader(CFrame.new(mitte + Vector3.new(12, 0, 4)) * CFrame.Angles(0, math.rad(20), 0), ordner, Color3.fromRGB(190, 160, 120))
	Deko.stapel(CFrame.new(mitte + Vector3.new(-6, 0, 10)), ordner)
	Deko.fass(mitte + Vector3.new(-9, 0, 4), ordner)
	Deko.fass(mitte + Vector3.new(-10.5, 0, 6), ordner)
	Deko.karren(blick(mitte + Vector3.new(22, 0, 6), mitte + Vector3.new(40, 0, 0)), ordner, true)

	-- Werkzeugständer mit Spitzhacken
	local staender = Deko.modell("Werkzeugstaender", ordner)
	local sp = mitte + Vector3.new(-2, 0, 14)
	for _, dx in { -2, 2 } do
		teil("Pfosten", Vector3.new(0.4, 4, 0.4), CFrame.new(sp + Vector3.new(dx, 2, 0)), F.Holz, Enum.Material.Wood, staender)
	end
	teil("Stange", Vector3.new(4.4, 0.4, 0.4), CFrame.new(sp + Vector3.new(0, 3.6, 0)), F.Holz, Enum.Material.Wood, staender)
	for i = -1, 1 do
		teil("Stiel", Vector3.new(0.25, 3.4, 0.25), CFrame.new(sp + Vector3.new(i * 1.2, 2, -0.3)) * CFrame.Angles(math.rad(-10), 0, 0), F.HolzHell, Enum.Material.Wood, staender)
		teil("Hacke", Vector3.new(1.8, 0.3, 0.3), CFrame.new(sp + Vector3.new(i * 1.2, 3.7, -0.4)), Color3.fromRGB(90, 90, 95), Enum.Material.Metal, staender)
	end

	-- Gleis mit Loren vom Lager Richtung Straße
	gleis(mitte + Vector3.new(26, 0, -6), mitte + Vector3.new(48, 0, -40), ordner, 2)

	-- Zaun um das Lager und Warnschild
	Deko.zaun(mitte + Vector3.new(-40, 0, 20), mitte + Vector3.new(30, 0, 20), ordner)
	Deko.zaun(mitte + Vector3.new(-40, 0, -8), mitte + Vector3.new(-40, 0, 20), ordner)
	Deko.fahne(mitte + Vector3.new(30, 0, 18), ordner, F.DachGelb, 12)

	-- Felsen und Geröll neben dem Lager
	for _ = 1, 8 do
		local p = mitte + Vector3.new(zufall:NextNumber(-70, 70), 0, zufall:NextNumber(-6, 18))
		if math.abs(p.X - mitte.X) > 45 then
			Deko.felsen(p, zufall:NextNumber(3, 6), ordner)
		end
	end
end

----------------------------------------------------------------------
-- 5. Mauer-Baustelle
----------------------------------------------------------------------

local function ziegelstapel(cf, eltern, farbe)
	local m = Deko.modell("Ziegelstapel", eltern)
	teil("Palette", Vector3.new(4.4, 0.5, 4.4), cf * CFrame.new(0, 0.25, 0), F.HolzHell, Enum.Material.WoodPlanks, m)
	local hoehe = zufall:NextInteger(2, 4)
	teil("Ziegel", Vector3.new(4, hoehe, 4), cf * CFrame.new(0, 0.5 + hoehe / 2, 0), farbe or Color3.fromRGB(160, 150, 135), Enum.Material.Brick, m)
	return m
end

-- Gerüst aus Holzstangen mit Brettern auf zwei Ebenen. cf = Mitte vorne, Gerüst geht nach +Z.
local function geruest(cf, breite, hoehe, eltern)
	local m = Deko.modell("Geruest", eltern)
	for x = -breite / 2, breite / 2, breite / 2 do
		for _, z in { 0, 3 } do
			teil("Stange", Vector3.new(0.4, hoehe, 0.4), cf * CFrame.new(x, hoehe / 2, z), F.HolzHell, Enum.Material.Wood, m)
		end
	end
	for _, y in { hoehe * 0.45, hoehe - 0.3 } do
		teil("Brett", Vector3.new(breite + 0.6, 0.3, 3.4), cf * CFrame.new(0, y, 1.5), F.HolzHell, Enum.Material.WoodPlanks, m)
		teil("Gelaender", Vector3.new(breite, 0.25, 0.25), cf * CFrame.new(0, y + 2, 0), F.HolzHell, Enum.Material.Wood, m)
	end
	-- Schräge Verstrebung
	local diag = math.sqrt(breite * breite + hoehe * hoehe) * 0.5
	deko("Strebe", Vector3.new(0.3, diag, 0.3), cf * CFrame.new(0, hoehe / 2, -0.1) * CFrame.Angles(0, 0, math.atan2(breite, hoehe)), F.HolzHell, Enum.Material.Wood, m)
	return m
end

local function mauerBaustelle(eltern)
	local ordner = neuerOrdner("MauerBaustelle", eltern)
	local S = GameConfig.MauerStrecke
	local mitte = ORTE.Baustelle

	-- Großes Zelt der Bauleitung mit Tisch und Bauplan
	local zeltCf = blick(mitte + Vector3.new(-18, 0, 8), mitte + Vector3.new(-18, 0, -10))
	local m = Deko.modell("Bauleitung", ordner)
	for _, x in { -5, 5 } do
		for _, z in { -4, 4 } do
			teil("Pfosten", Vector3.new(0.5, 7, 0.5), zeltCf * CFrame.new(x, 3.5, z), F.Rot, Enum.Material.Wood, m)
		end
	end
	Deko.dach(m, zeltCf * CFrame.new(0, 7, 0), 10, 8, 3, F.Stoff, { material = Enum.Material.Fabric, ueberstand = 1, ohneDetails = true })
	teil("Tisch", Vector3.new(6, 0.4, 3), zeltCf * CFrame.new(0, 3, 0), F.HolzHell, Enum.Material.WoodPlanks, m)
	for _, x in { -2.6, 2.6 } do
		teil("Tischbein", Vector3.new(0.4, 2.8, 2.4), zeltCf * CFrame.new(x, 1.4, 0), F.Holz, Enum.Material.Wood, m)
	end
	deko("Bauplan", Vector3.new(4, 0.05, 2.4), zeltCf * CFrame.new(0, 3.25, 0) * CFrame.Angles(0, math.rad(8), 0), Color3.fromRGB(235, 220, 180), Enum.Material.SmoothPlastic, m)
	Deko.lampion((zeltCf * CFrame.new(0, 6.6, -4)).Position, m, true)

	-- Ziegelstapel in verschiedenen Steinfarben
	local farben = {}
	for _, art in GameConfig.Steinarten do
		table.insert(farben, art.Farbe)
	end
	for i = 0, 5 do
		local x = mitte.X - 2 + (i % 3) * 6
		local z = mitte.Z - 6 + math.floor(i / 3) * 6
		ziegelstapel(CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(zufall:NextNumber(-8, 8)), 0), ordner, farben[(i % #farben) + 1])
	end
	Deko.karren(blick(mitte + Vector3.new(18, 0, -4), mitte + Vector3.new(30, 0, -10)), ordner, false)
	holzkran(blick(mitte + Vector3.new(24, 0, 10), mitte + Vector3.new(24, 0, -20)), ordner, 16)
	Deko.stapel(CFrame.new(mitte + Vector3.new(-6, 0, 16)), ordner)

	-- Gerüst an der Nordseite des Start-Turms der Mauer
	local turmX = S.StartX - S.TurmBreite / 2
	-- Turm ist so tief wie die Mauer + 6, dazu der Sockel (+2). Etwas Abstand lassen.
	local nordSeite = S.MitteZ - (S.DickeInZiegeln * math.max(GameConfig.ZiegelGroesse.X, GameConfig.ZiegelGroesse.Z) + 8) / 2 - 0.8
	geruest(blick(Vector3.new(turmX, 0, nordSeite - 3.4), Vector3.new(turmX, 0, nordSeite - 20)), 10, 12, ordner) -- +Z des Gerüsts zeigt zum Turm

	-- Fahnen entlang der Straße bis zur Mauer (abwechselnd rot und gelb)
	local i = 0
	for x = mitte.X - 30, S.StartX - 6, 16 do
		i += 1
		Deko.fahne(Vector3.new(x, 0, STRASSE / 2 + 5), ordner, if i % 2 == 0 then F.Stoff else F.DachGelb, 12)
	end
end

----------------------------------------------------------------------
-- Reisfelder (überall rund um die Stadt)
----------------------------------------------------------------------

local REIS_GRUEN = Color3.fromRGB(110, 175, 70)
local REIS_WASSER = Color3.fromRGB(105, 145, 135)

-- Ein rechteckiges Reisfeld: Schlamm, flaches Wasser, Reihen aus Reispflanzen, Erdwall rundherum
local function reisfeld(mitte, breite, tiefe, eltern, drehung)
	local feld = Deko.modell("Reisfeld", eltern)
	local cf = CFrame.new(mitte) * CFrame.Angles(0, drehung or 0, 0)
	teil("Schlamm", Vector3.new(breite, 0.3, tiefe), cf * CFrame.new(0, 0.15, 0), Color3.fromRGB(100, 75, 50), Enum.Material.Mud, feld)
	local wasser = deko("Wasser", Vector3.new(breite - 1.6, 0.1, tiefe - 1.6), cf * CFrame.new(0, 0.35, 0), REIS_WASSER, Enum.Material.Glass, feld)
	wasser.Transparency = 0.2
	for i = 0, 3 do
		local quer = i % 2 == 0
		local laenge = if quer then breite else tiefe
		local abstand = if quer then tiefe / 2 - 0.5 else breite / 2 - 0.5
		teil("Erdwall", Vector3.new(laenge, 0.8, 1.2), cf * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 0.5, -abstand), Color3.fromRGB(120, 95, 60), Enum.Material.Ground, feld)
	end
	for x = -breite / 2 + 2.4, breite / 2 - 2.4, 2.4 do
		deko("Reis", Vector3.new(0.6, zufall:NextNumber(0.7, 1.1), tiefe - 3), cf * CFrame.new(x, 0.75, 0), REIS_GRUEN:Lerp(Color3.fromRGB(150, 190, 80), zufall:NextNumber(0, 0.4)), Enum.Material.LeafyGrass, feld)
	end
	return feld
end

-- Reisterrassen: runde Stufen am Hang, jede Stufe ist ein kleines Reisfeld mit Wasser
local function reisterrassen(mitte, radius, eltern)
	local m = Deko.modell("Reisterrassen", eltern)
	local stufen = 4
	for stufe = 1, stufen do
		local r = radius * (1 - (stufe - 1) * 0.22)
		local y = (stufe - 1) * 1.3
		Deko.saeule("Terrasse", r * 2, 1.3, mitte + Vector3.new(0, y - 0.1, 0), Color3.fromRGB(120, 95, 60), Enum.Material.Ground, m)
		local wasser = Deko.saeule("Wasser", r * 2 - 2.4, 0.1, mitte + Vector3.new(0, y + 1.2, 0), REIS_WASSER, Enum.Material.Glass, m)
		wasser.Transparency = 0.2
		wasser.CanCollide = false
		-- Reispflanzen in geraden Reihen, die in den Kreis passen
		local innen = r - 1.6
		local naechste = radius * (1 - stufe * 0.22) + 0.5 -- hier fängt die nächste Stufe an
		for x = -innen + 1.2, innen - 1.2, 2.6 do
			local halb = math.sqrt(math.max(0, innen * innen - x * x)) - 0.6
			if stufe == stufen then
				deko("Reis", Vector3.new(0.6, 0.9, halb * 2), CFrame.new(mitte + Vector3.new(x, y + 1.6, 0)), REIS_GRUEN, Enum.Material.LeafyGrass, m)
			elseif math.abs(x) < naechste then
				-- Mitte ist von der nächsten Stufe belegt: nur die zwei Enden
				local innenHalb = math.sqrt(math.max(0, naechste * naechste - x * x))
				local laenge = halb - innenHalb
				if laenge > 1 then
					for _, sz in { -1, 1 } do
						deko("Reis", Vector3.new(0.6, 0.9, laenge), CFrame.new(mitte + Vector3.new(x, y + 1.6, sz * (innenHalb + laenge / 2))), REIS_GRUEN, Enum.Material.LeafyGrass, m)
					end
				end
			elseif halb > 0.5 then
				deko("Reis", Vector3.new(0.6, 0.9, halb * 2), CFrame.new(mitte + Vector3.new(x, y + 1.6, 0)), REIS_GRUEN, Enum.Material.LeafyGrass, m)
			end
		end
	end
	return m
end

-- Gruppe aus 2x2 oder 3x2 Reisfeldern mit Weg dazwischen und einer Strohhütte
local function reisGruppe(mitte, eltern, mitHuette)
	local ordner = Deko.modell("Reisfelder", eltern)
	local spalten = zufall:NextInteger(2, 3)
	local drehung = if zufall:NextNumber() < 0.5 then 0 else math.pi / 2
	local cf = CFrame.new(mitte) * CFrame.Angles(0, drehung, 0)
	for sx = 1, spalten do
		for sz = 1, 2 do
			local p = cf * CFrame.new((sx - (spalten + 1) / 2) * 23, 0, (sz - 1.5) * 23)
			reisfeld(p.Position, 22, 22, ordner, drehung)
		end
	end
	if mitHuette then
		local huettenOrt = (cf * CFrame.new(spalten * 11.5 + 8, 0, 0)).Position
		HausBau.haus(ordner, blick(huettenOrt, mitte), 16, 20, "Bauernhaus")
	end
	return ordner
end

----------------------------------------------------------------------
-- 6. Bauernhof
----------------------------------------------------------------------

local function bauernhof(eltern)
	local ordner = neuerOrdner("Bauernhof", eltern)
	local mitte = ORTE.Bauernhof
	weg(Vector3.new(mitte.X, 0, STADT_SUED_RAND), Vector3.new(mitte.X, 0, mitte.Z - 20), 6, ordner)

	-- Bauernhaus mit Blick zur Straße
	HausBau.haus(ordner, blick(Vector3.new(mitte.X + 26, 0, mitte.Z - 60), Vector3.new(mitte.X + 26, 0, 0)), 24, 22, "Bauernhaus")

	-- Felder: Erde mit Reihen aus grünen oder gelben Pflanzen
	local feldFarben = { Color3.fromRGB(90, 150, 60), Color3.fromRGB(210, 185, 80), Color3.fromRGB(70, 130, 70), Color3.fromRGB(120, 170, 70) }
	local nummer = 0
	for _, fx in { -50, -14 } do
		for _, fz in { -30, 6, 42 } do
			nummer += 1
			local p = mitte + Vector3.new(fx, 0, fz)
			local feld = Deko.modell("Feld", ordner)
			teil("Erde", Vector3.new(30, 0.3, 30), CFrame.new(p + Vector3.new(0, 0.15, 0)), Color3.fromRGB(110, 80, 55), Enum.Material.Mud, feld)
			if nummer % 2 == 0 then
				feld:Destroy()
				feld = reisfeld(p, 30, 30, ordner)
			else
				local farbe = feldFarben[(nummer % #feldFarben) + 1]
				for r = -13, 13, 3.25 do
					local reihe = deko("Pflanzen", Vector3.new(1.4, zufall:NextNumber(0.9, 1.6), 28), CFrame.new(p + Vector3.new(r, 0.8, 0)), farbe, Enum.Material.LeafyGrass, feld)
					reihe.CastShadow = true
				end
			end
			Deko.zaun(p + Vector3.new(-16, 0, -16), p + Vector3.new(16, 0, -16), feld)
			Deko.zaun(p + Vector3.new(-16, 0, -16), p + Vector3.new(-16, 0, 16), feld)
		end
	end

	-- Heuhaufen, Vogelscheuche, Karren, Brunnen
	for _, d in { Vector3.new(30, 0, -8), Vector3.new(36, 0, -2), Vector3.new(30, 0, 4) } do
		local heu = Deko.saeule("Heu", 5, 3.6, mitte + d, Color3.fromRGB(220, 190, 100), Enum.Material.Fabric, ordner)
		heu.Name = "Heuhaufen"
		Deko.kugel("HeuDach", 5, mitte + d + Vector3.new(0, 3.4, 0), Color3.fromRGB(210, 180, 90), Enum.Material.Fabric, ordner)
	end
	local vs = Deko.modell("Vogelscheuche", ordner)
	local vp = mitte + Vector3.new(-32, 0, 6)
	teil("Pfahl", Vector3.new(0.4, 6, 0.4), CFrame.new(vp + Vector3.new(0, 3, 0)), F.Holz, Enum.Material.Wood, vs)
	teil("Arme", Vector3.new(5, 0.4, 0.4), CFrame.new(vp + Vector3.new(0, 4.6, 0)), F.Holz, Enum.Material.Wood, vs)
	teil("Hemd", Vector3.new(2, 2.4, 1), CFrame.new(vp + Vector3.new(0, 4, 0)), Color3.fromRGB(70, 90, 140), Enum.Material.Fabric, vs)
	Deko.kugel("Kopf", 1.3, vp + Vector3.new(0, 6, 0), Color3.fromRGB(220, 200, 150), Enum.Material.Fabric, vs)
	teil("Hut", Vector3.new(3, 0.3, 3), CFrame.new(vp + Vector3.new(0, 6.7, 0)), Color3.fromRGB(200, 170, 90), Enum.Material.Fabric, vs)
	teil("Hutspitze", Vector3.new(1.2, 0.8, 1.2), CFrame.new(vp + Vector3.new(0, 7.1, 0)) * CFrame.Angles(0, math.rad(45), 0), Color3.fromRGB(200, 170, 90), Enum.Material.Fabric, vs)
	Deko.karren(blick(mitte + Vector3.new(10, 0, -54), mitte + Vector3.new(10, 0, -80)), ordner, false)
	Deko.brunnen(mitte + Vector3.new(12, 0, -40), ordner)
	Deko.bambus(mitte + Vector3.new(46, 0, -66), ordner)
	Deko.bambus(mitte + Vector3.new(5, 0, -66), ordner)
end

----------------------------------------------------------------------
-- 7. Garten mit Teich und Pavillon
----------------------------------------------------------------------

-- Pavillon (Ting): sechs rote Säulen, Bänke und ein Walmdach mit Spitze
local function pavillon(boden, eltern)
	local m = Deko.modell("Pavillon", eltern)
	teil("Plattform", Vector3.new(12, 1, 12), CFrame.new(boden + Vector3.new(0, 0.5, 0)), F.Stein, Enum.Material.Cobblestone, m)
	for i = 0, 3 do
		local w = i * math.pi / 2 + math.pi / 4
		local p = boden + Vector3.new(math.cos(w) * 6.4, 1, math.sin(w) * 6.4)
		Deko.saeule("Saeule", 0.9, 8, p, F.Rot, Enum.Material.Wood, m)
	end
	for i = 0, 3 do
		local seite = CFrame.new(boden) * CFrame.Angles(0, i * math.pi / 2, 0)
		if i ~= 0 then
			teil("Sitzbank", Vector3.new(7, 0.4, 1.2), seite * CFrame.new(0, 2.6, -4.2), F.HolzHell, Enum.Material.WoodPlanks, m)
			teil("Bruestung", Vector3.new(7, 1.6, 0.3), seite * CFrame.new(0, 1.8, -4.8), F.Rot, Enum.Material.Wood, m)
		end
		teil("Balken", Vector3.new(9.4, 0.8, 0.6), seite * CFrame.new(0, 8.6, -4.5), F.Rot, Enum.Material.Wood, m)
	end
	Deko.dach(m, CFrame.new(boden + Vector3.new(0, 9, 0)), 9, 9, 4, F.DachGruen, { walm = true, ueberstand = 2.5 })
	Deko.kugel("Spitze", 1.2, boden + Vector3.new(0, 14, 0), F.Gold, Enum.Material.Metal, m)
	Deko.lampion(boden + Vector3.new(0, 8.6, 0), m, true)
	return m
end

local function garten(eltern)
	local ordner = neuerOrdner("Garten", eltern)
	local mitte = ORTE.Garten
	weg(Vector3.new(mitte.X, 0, -STRASSE / 2), Vector3.new(mitte.X, 0, mitte.Z + 34), 6, ordner, Color3.fromRGB(175, 165, 150))

	-- Teich: Steinrand und Wasserfläche
	local radius = 24
	local wasser = Deko.saeule("Teich", radius * 2, 0.3, mitte + Vector3.new(0, -0.05, 0), Color3.fromRGB(70, 130, 150), Enum.Material.Glass, ordner)
	wasser.Transparency = 0.15
	wasser.CanCollide = false
	for i = 1, 24 do
		local w = i / 24 * math.pi * 2
		teil("Uferstein", Vector3.new(3.2, 1, 6.5), CFrame.new(mitte + Vector3.new(math.cos(w) * (radius + 0.6), 0.3, math.sin(w) * (radius + 0.6))) * CFrame.Angles(0, -w, 0), F.Stein:Lerp(Color3.new(1, 1, 1), zufall:NextNumber(-0.1, 0.1)), Enum.Material.Slate, ordner)
	end
	-- Seerosen und Koi (orangefarbene Fische knapp unter dem Wasser)
	for _ = 1, 12 do
		local w, r = zufall:NextNumber(0, 6.3), zufall:NextNumber(8, radius - 3)
		local blatt = deko("Seerose", Vector3.new(0.1, 2.4, 2.4), CFrame.new(mitte + Vector3.new(math.cos(w) * r, 0.15, math.sin(w) * r)) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(80, 140, 60), Enum.Material.SmoothPlastic, ordner)
		blatt.Shape = Enum.PartType.Cylinder
	end
	for _ = 1, 8 do
		local w, r = zufall:NextNumber(0, 6.3), zufall:NextNumber(6, radius - 4)
		deko("Koi", Vector3.new(0.6, 0.3, 1.6), CFrame.new(mitte + Vector3.new(math.cos(w) * r, -0.1, math.sin(w) * r)) * CFrame.Angles(0, w, 0), Color3.fromRGB(240, 120, 40), Enum.Material.SmoothPlastic, ordner)
	end

	-- Insel mit Pavillon und Zickzack-Brücke vom Weg aus
	local insel = mitte + Vector3.new(0, 0, -4)
	Deko.saeule("Insel", 16, 0.6, insel + Vector3.new(0, -0.1, 0), Color3.fromRGB(106, 140, 72), Enum.Material.Grass, ordner)
	pavillon(insel, ordner)
	local punkte = { mitte + Vector3.new(0, 0, radius + 3), mitte + Vector3.new(5, 0, 17), mitte + Vector3.new(-4, 0, 11), insel + Vector3.new(0, 0, 6) }
	for i = 1, #punkte - 1 do
		local a, b = punkte[i], punkte[i + 1]
		local laenge = (b - a).Magnitude + 2.5
		local cf = blick(a:Lerp(b, 0.5) + Vector3.new(0, 0.5, 0), b)
		teil("Bruecke", Vector3.new(3.4, 0.4, laenge), cf, F.HolzHell, Enum.Material.WoodPlanks, ordner)
		for _, sx in { -1, 1 } do
			teil("Gelaender", Vector3.new(0.3, 0.3, laenge - 1), cf * CFrame.new(sx * 1.6, 1.6, 0), F.Rot, Enum.Material.Wood, ordner)
			for _, dz in { -laenge / 2 + 0.6, laenge / 2 - 0.6 } do
				teil("Pfosten", Vector3.new(0.4, 1.8, 0.4), cf * CFrame.new(sx * 1.6, 0.8, dz), F.Rot, Enum.Material.Wood, ordner)
			end
		end
	end

	-- Kirschbäume, Felsen und Steinlaternen rund um den Teich
	for i = 1, 10 do
		local w = i / 10 * math.pi * 2 + 0.3
		local p = mitte + Vector3.new(math.cos(w) * (radius + 10), 0, math.sin(w) * (radius + 10))
		if math.abs(p.X - mitte.X) > 6 or p.Z < mitte.Z then
			if i % 3 == 0 then
				Deko.kiefer(p, ordner)
			else
				Deko.kirschbaum(p, ordner)
			end
		end
	end
	for i = 1, 6 do
		local w = i / 6 * math.pi * 2
		local p = mitte + Vector3.new(math.cos(w) * (radius + 4), 0, math.sin(w) * (radius + 4))
		if math.abs(p.X - mitte.X) > 6 or p.Z < mitte.Z then
			if i % 2 == 0 then
				Deko.steinLaterne(p, ordner)
			else
				Deko.felsen(p, 3, ordner)
			end
		end
	end
	Deko.bambus(mitte + Vector3.new(-radius - 18, 0, -10), ordner, 12)
	Deko.bambus(mitte + Vector3.new(radius + 18, 0, 8), ordner, 12)
	for _, dx in { -10, 10 } do
		Deko.bank(blick(mitte + Vector3.new(dx, 0, radius + 8), mitte), ordner)
	end
end

----------------------------------------------------------------------
-- Tempel auf einem Hügel
----------------------------------------------------------------------

local function tempel(eltern)
	local ordner = neuerOrdner("Tempel", eltern)
	local mitte = ORTE.Tempel
	weg(Vector3.new(mitte.X, 0, STADT_NORD_RAND), Vector3.new(mitte.X, 0, mitte.Z + 40), 6, ordner, Color3.fromRGB(175, 165, 150))

	-- Breite Steinterrasse in drei Stufen, vor jeder Stufe eine kleine Treppe (zur Straße, +Z)
	local STUFE = 1.6
	for stufe = 1, 3 do
		local g = 60 - stufe * 10
		teil("Terrasse", Vector3.new(g, STUFE, g), CFrame.new(mitte + Vector3.new(0, (stufe - 0.5) * STUFE, 0)), F.Stein:Lerp(Color3.new(1, 1, 1), stufe * 0.05), Enum.Material.Cobblestone, ordner)
		for i = 1, 3 do
			local h = (stufe - 1) * STUFE + i * STUFE / 3
			teil("Stufe", Vector3.new(8, STUFE / 3, 0.8), CFrame.new(mitte + Vector3.new(0, h - STUFE / 6, g / 2 + (3 - i + 0.5) * 0.8)), F.SteinDunkel, Enum.Material.Granite, ordner)
		end
	end
	local hoehe = 3 * STUFE

	-- Haupthalle: Teehaus-Bauweise mit doppeltem Dach
	local hallenBasis = blick(mitte + Vector3.new(0, hoehe, 6), mitte + Vector3.new(0, hoehe, 30))
	HausBau.haus(ordner, hallenBasis, 28, 20, "Teehaus").Name = "Tempelhalle"

	-- Großes Räuchergefäß, Löwen, Fahnen, Steinlaternen, Kiefern
	local platz = mitte + Vector3.new(0, hoehe, 11.5)
	Deko.saeule("Raeuchergefaess", 3.2, 2.4, platz, Color3.fromRGB(120, 95, 50), Enum.Material.Metal, ordner)
	local glut = deko("Glut", Vector3.new(2.4, 0.2, 2.4), CFrame.new(platz + Vector3.new(0, 2.45, 0)), Color3.fromRGB(255, 120, 40), Enum.Material.Neon, ordner)
	local qualm = Instance.new("Smoke")
	qualm.Size = 1
	qualm.Opacity = 0.15
	qualm.RiseVelocity = 3
	qualm.Parent = glut
	for _, sx in { -1, 1 } do
		Deko.loewe(blick(mitte + Vector3.new(sx * 6, hoehe, 13), mitte + Vector3.new(sx * 6, 0, 60)), ordner)
		Deko.steinLaterne(mitte + Vector3.new(sx * 11, hoehe, 12), ordner)
		Deko.fahne(mitte + Vector3.new(sx * 14, hoehe, 13), ordner, F.DachGelb, 16)
		Deko.kiefer(mitte + Vector3.new(sx * 34, 0, 0), ordner)
		Deko.kiefer(mitte + Vector3.new(sx * 30, 0, -24), ordner)
	end

	-- Tor am Anfang des Weges
	-- (hinter den Häusern am Nordrand der Stadt, die stehen bis etwa Z = -150)
	stadttor(CFrame.lookAt(Vector3.new(mitte.X, 0, -172), Vector3.new(mitte.X, 0, -173)), "Tempel", ordner)
end

----------------------------------------------------------------------
-- 8. Natur
----------------------------------------------------------------------

local function natur(eltern)
	local ordner = neuerOrdner("NaturDeko", eltern)
	local liste = alleSperrBereiche()

	-- Sanfte Hügel: drei flache Grasscheiben übereinander (jede Stufe ist niedrig genug zum Hochlaufen)
	for _ = 1, 16 do
		local radius = zufall:NextNumber(30, 55)
		local ort = freierPlatz(liste, radius + 4) -- ganzer Hügel bleibt neben Straßen und Plätzen
		if ort then
			local farbe = Color3.fromRGB(106, 140, 72):Lerp(Color3.fromRGB(125, 155, 78), zufall:NextNumber(0, 0.7))
			for stufe = 1, 3 do
				local r = radius * (1 - (stufe - 1) * 0.3)
				Deko.saeule("Huegel", r * 2, 1.3, ort + Vector3.new(zufall:NextNumber(-2, 2), (stufe - 1) * 1.3 - 0.1, zufall:NextNumber(-2, 2)), farbe, Enum.Material.Grass, ordner)
			end
			table.insert(liste, rechteck(ort, radius * 2.2, radius * 2.2))
			table.insert(eigeneBereiche, rechteck(ort, radius * 2.2, radius * 2.2))
		end
	end

	-- Reisfelder überall rund um die Stadt, manche mit Bauernhütte
	local reisOrdner = neuerOrdner("Reisfelder", ordner)
	for i = 1, 12 do
		local ort = freierPlatz(liste, 42)
		if ort then
			reisGruppe(ort, reisOrdner, i % 2 == 1)
			table.insert(liste, rechteck(ort, 110, 110))
			table.insert(eigeneBereiche, rechteck(ort, 110, 110))
		end
	end
	-- Reisterrassen an runden Hügeln
	for _ = 1, 6 do
		local radius = zufall:NextNumber(22, 34)
		local ort = freierPlatz(liste, radius + 4)
		if ort then
			reisterrassen(ort, radius, reisOrdner)
			table.insert(liste, rechteck(ort, radius * 2.4, radius * 2.4))
			table.insert(eigeneBereiche, rechteck(ort, radius * 2.4, radius * 2.4))
		end
	end

	local function verteilen(anzahl, rand, bauen)
		for _ = 1, anzahl do
			local ort = freierPlatz(liste, rand)
			if ort then
				bauen(ort)
			end
		end
	end
	verteilen(55, 4, function(ort)
		Deko.kirschbaum(ort, ordner, if zufall:NextNumber() < 0.3 then Color3.fromRGB(250, 235, 240) else nil)
	end)
	verteilen(35, 4, function(ort)
		Deko.kiefer(ort, ordner)
	end)
	verteilen(22, 4, function(ort)
		Deko.bambus(ort, ordner, zufall:NextInteger(8, 14))
	end)
	verteilen(45, 3, function(ort)
		Deko.felsen(ort, zufall:NextNumber(2, 6), ordner)
	end)
	verteilen(160, 1, function(ort)
		Deko.gras(ort, ordner)
	end)
	-- Kleine Wegschreine (Steinlaterne mit Blumen) an der Hauptstraße
	for _, x in { -780, -620, -380, 230, 370 } do
		Deko.steinLaterne(Vector3.new(x, 0, -STRASSE / 2 - 7), ordner)
		Deko.topf(Vector3.new(x + 1.8, 0, -STRASSE / 2 - 6), ordner)
	end
end

----------------------------------------------------------------------
-- 9. Berge rund um die Karte
----------------------------------------------------------------------

local function berge(eltern)
	local ordner = neuerOrdner("Berge", eltern)
	local felsFarben = { Color3.fromRGB(120, 125, 115), Color3.fromRGB(105, 110, 100), Color3.fromRGB(135, 130, 120), Color3.fromRGB(95, 115, 85) }
	local schnee = Color3.fromRGB(240, 245, 250)

	local function berg(ort, groesse)
		local m = Deko.modell("Berg", ordner)
		local farbe = felsFarben[zufall:NextInteger(1, #felsFarben)]
		-- Der Berg: eine große, halb versunkene Felskugel mit schrägen Felsplatten darauf
		local kugel = Deko.kugel("Fels", groesse, ort - Vector3.new(0, groesse * 0.22, 0), farbe, Enum.Material.Rock, m)
		kugel.CastShadow = false
		for i = 1, 3 do
			local w = zufall:NextNumber(0, math.pi * 2)
			local g = groesse * zufall:NextNumber(0.35, 0.55)
			local p = ort + Vector3.new(math.cos(w) * groesse * 0.25, groesse * zufall:NextNumber(0.1, 0.22), math.sin(w) * groesse * 0.25)
			local platte = teil("Felsplatte", Vector3.new(g, g * 0.8, g), CFrame.new(p) * CFrame.Angles(math.rad(zufall:NextNumber(-25, 25)), w, math.rad(zufall:NextNumber(-25, 25))), farbe:Lerp(Color3.new(0, 0, 0), 0.1 * i), Enum.Material.Slate, m)
			platte.CastShadow = false
		end
		-- Große Berge haben Schnee auf der Spitze
		if groesse > 110 then
			local kappe = Deko.kugel("Schnee", groesse * 0.42, ort + Vector3.new(0, groesse * 0.16, 0), schnee, Enum.Material.Snow, m)
			kappe.CastShadow = false
		end
	end

	local rand = KARTEN_TIEFE / 2
	-- Norden und Süden
	for x = WEST_RAND - 80, OST_RAND + 80, 70 do
		for _, seite in { -1, 1 } do
			local groesse = zufall:NextNumber(80, 160)
			berg(Vector3.new(x + zufall:NextNumber(-20, 20), 0, seite * (rand + groesse * 0.3 + zufall:NextNumber(0, 30))), groesse)
		end
	end
	-- Westen (hinter dem Steinbruch)
	for z = -rand, rand, 70 do
		local groesse = zufall:NextNumber(100, 170)
		berg(Vector3.new(WEST_RAND - groesse * 0.3 - zufall:NextNumber(0, 20), 0, z + zufall:NextNumber(-15, 15)), groesse)
	end
end

----------------------------------------------------------------------
-- Alles bauen
----------------------------------------------------------------------

function Ausschmueckung.bauen(karte)
	local ordner = neuerOrdner("Ausschmueckung", karte)
	stadtplatz(ordner)
	strassenSchmuck(ordner)
	fluss(ordner)
	steinbruchLager(ordner)
	mauerBaustelle(ordner)
	bauernhof(ordner)
	garten(ordner)
	tempel(ordner)
	natur(ordner)
	berge(ordner)
end

return Ausschmueckung
