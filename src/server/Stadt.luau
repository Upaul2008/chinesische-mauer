-- Stadt: baut die Mauerstadt mit Straßennetz, Häuserblöcken, Läden und Laternen.
-- Wird von MapSetup aufgerufen: Stadt.bauen(karte)
--
-- Aufbau der Stadt (von oben gesehen):
--   - Straßen von Nord nach Süd und von Ost nach West bilden ein Gitter.
--   - Zwischen den Straßen liegen Häuserblöcke. Jeder Block hat 4 Grundstücke.
--   - Auch an der Außenseite der äußeren Straßen stehen Häuser.
--   - Ein Block ist der Stadtplatz mit der Werkbank (wird in MapSetup gebaut).
--
-- Es gibt 5 Haustypen. Jeder bekommt zufällig Größe und Farbe:
--   1. Einfamilienhaus   (1 Stockwerk, Spitzdach, Schornstein)
--   2. Stadthaus         (2 Stockwerke, Flachdach)
--   3. Mehrfamilienhaus  (4 Stockwerke, Balkone)
--   4. Hochhaus          (6 bis 8 Stockwerke)
--   5. Fachwerkhaus      (2 Stockwerke, oberes Stockwerk steht vor, Spitzdach)

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local BauHelfer = require(script.Parent.BauHelfer)

local neuesTeil = BauHelfer.neuesTeil
local neuerOrdner = BauHelfer.neuerOrdner
local zufallsAuswahl = BauHelfer.zufallsAuswahl
local zufall = BauHelfer.zufall

local Stadt = {}

----------------------------------------------------------------------
-- Einstellungen der Stadt
----------------------------------------------------------------------

local STRASSEN_BREITE = GameConfig.StrassenBreite
local STRASSEN_X = GameConfig.StadtStrassenX -- Nord-Süd-Straßen
local STRASSEN_Z = GameConfig.StadtStrassenZ -- Ost-West-Straßen (die mittlere ist die Hauptstraße)
local GEHWEG = 3 -- Abstand zwischen Straße und Hauswand
local AUSSEN_TIEFE = 40 -- Tiefe der Häuserreihe außen an der Stadt
local STOCKWERK = 9 -- Höhe eines Stockwerks in Studs
local BODEN_HOEHE = 0.4 -- Gehwege sind etwas höher als die Straße (Bordstein)

local wandFarben = {
	Color3.fromRGB(235, 225, 200), -- creme
	Color3.fromRGB(210, 175, 140), -- sandbraun
	Color3.fromRGB(190, 200, 210), -- hellblau-grau
	Color3.fromRGB(220, 185, 175), -- altrosa
	Color3.fromRGB(200, 215, 180), -- hellgrün
	Color3.fromRGB(240, 210, 140), -- gelb
	Color3.fromRGB(170, 120, 100), -- rotbraun
	Color3.fromRGB(245, 245, 240), -- weiß
}
local hochhausFarben = {
	Color3.fromRGB(150, 155, 160),
	Color3.fromRGB(120, 135, 150),
	Color3.fromRGB(190, 180, 165),
	Color3.fromRGB(100, 105, 110),
}
local dachFarben = {
	Color3.fromRGB(150, 60, 45), -- ziegelrot
	Color3.fromRGB(90, 60, 45), -- braun
	Color3.fromRGB(70, 75, 85), -- schiefergrau
	Color3.fromRGB(120, 45, 40), -- dunkelrot
}
local glasFarbe = Color3.fromRGB(70, 100, 130)
local holzDunkel = Color3.fromRGB(60, 40, 25)

----------------------------------------------------------------------
-- Hilfsfunktionen für Häuser
-- Jedes Haus wird in seinem eigenen "lokalen" Koordinatensystem gebaut:
--   x = quer (links/rechts), y = hoch, z = von der Vorderseite (0) nach hinten (tiefe).
-- Die Vorderseite zeigt immer zur Straße. So funktioniert jedes Haus auf jeder Straßenseite.
----------------------------------------------------------------------

-- Baut ein Teil an einer Stelle relativ zum Haus
local function lokalesTeil(name, groesse, basis, lokal, farbe, material, eltern)
	local teil = neuesTeil(name, groesse, Vector3.zero, farbe, material, eltern)
	teil.CFrame = basis * lokal
	return teil
end

-- Wände als ein Block
local function waende(modell, basis, breite, tiefe, hoehe, farbe, unten)
	unten = unten or 0
	return lokalesTeil("Waende", Vector3.new(breite, hoehe, tiefe), basis, CFrame.new(0, unten + hoehe / 2, tiefe / 2), farbe, Enum.Material.Concrete, modell)
end

-- Tür in der Mitte der Vorderseite
local function tuer(modell, basis)
	lokalesTeil("Tuer", Vector3.new(5, 7, 0.4), basis, CFrame.new(0, 3.5, -0.1), holzDunkel, Enum.Material.Wood, modell)
end

-- Fenster auf allen vier Seiten, für jedes Stockwerk
local function fenster(modell, basis, breite, tiefe, stockwerke, unten)
	unten = unten or 0
	local spaltenVorne = math.max(1, math.floor((breite - 2) / 6))
	local spaltenSeite = math.max(1, math.floor((tiefe - 2) / 6))

	for stock = 1, stockwerke do
		local y = unten + (stock - 1) * STOCKWERK + STOCKWERK * 0.55
		-- vorne und hinten
		for spalte = 1, spaltenVorne do
			local x = (spalte - (spaltenVorne + 1) / 2) * 6
			local tuerFrei = not (stock == 1 and math.abs(x) < 4) -- unten in der Mitte ist die Tür
			if tuerFrei then
				lokalesTeil("Fenster", Vector3.new(3, 4, 0.3), basis, CFrame.new(x, y, -0.1), glasFarbe, Enum.Material.Glass, modell)
			end
			lokalesTeil("Fenster", Vector3.new(3, 4, 0.3), basis, CFrame.new(x, y, tiefe + 0.1), glasFarbe, Enum.Material.Glass, modell)
		end
		-- links und rechts
		for spalte = 1, spaltenSeite do
			local z = tiefe / 2 + (spalte - (spaltenSeite + 1) / 2) * 6
			for _, seite in { -1, 1 } do
				lokalesTeil("Fenster", Vector3.new(0.3, 4, 3), basis, CFrame.new(seite * (breite / 2 + 0.1), y, z), glasFarbe, Enum.Material.Glass, modell)
			end
		end
	end
end

-- Schmale Streifen zwischen den Stockwerken, damit man die Etagen erkennt
local function stockwerkStreifen(modell, basis, breite, tiefe, stockwerke, farbe)
	for stock = 2, stockwerke do
		lokalesTeil("Streifen", Vector3.new(breite + 0.4, 0.5, tiefe + 0.4), basis, CFrame.new(0, (stock - 1) * STOCKWERK, tiefe / 2), farbe, Enum.Material.Concrete, modell)
	end
end

-- Flachdach mit kleinem Aufbau (Treppenhaus)
local function flachdach(modell, basis, breite, tiefe, hoehe, mitAufbau)
	local dachFarbe = Color3.fromRGB(80, 80, 85)
	lokalesTeil("Dach", Vector3.new(breite + 1, 0.6, tiefe + 1), basis, CFrame.new(0, hoehe + 0.3, tiefe / 2), dachFarbe, Enum.Material.Slate, modell)
	if mitAufbau then
		lokalesTeil("Aufbau", Vector3.new(6, 4, 6), basis, CFrame.new(breite / 4, hoehe + 2.6, tiefe / 2), dachFarbe, Enum.Material.Concrete, modell)
	end
end

-- Spitzdach (Satteldach): zwei schräge Dachflächen, der First läuft quer zur Straße.
-- Innen wird der Dachboden mit drei Stufen gefüllt, damit von der Seite kein Loch zu sehen ist.
local function spitzdach(modell, basis, breite, tiefe, wandHoehe, dachHoehe, farbe)
	local halb = tiefe / 2
	local winkel = math.atan2(dachHoehe, halb)
	local schraege = math.sqrt(halb * halb + dachHoehe * dachHoehe) + 1

	-- vordere Dachfläche (vorne tief, in der Mitte hoch) und hintere Dachfläche
	lokalesTeil("Dach", Vector3.new(breite + 2, 0.8, schraege), basis, CFrame.new(0, wandHoehe + dachHoehe / 2, tiefe / 4) * CFrame.Angles(-winkel, 0, 0), farbe, Enum.Material.Slate, modell)
	lokalesTeil("Dach", Vector3.new(breite + 2, 0.8, schraege), basis, CFrame.new(0, wandHoehe + dachHoehe / 2, tiefe * 3 / 4) * CFrame.Angles(winkel, 0, 0), farbe, Enum.Material.Slate, modell)

	-- Dachboden-Stufen
	for stufe = 1, 3 do
		local anteil = (stufe - 0.5) / 3
		lokalesTeil(
			"Dachboden",
			Vector3.new(breite, dachHoehe / 3, math.max(1, tiefe * (1 - anteil) - 0.6)),
			basis,
			CFrame.new(0, wandHoehe + (stufe - 0.5) * dachHoehe / 3, tiefe / 2),
			farbe:Lerp(Color3.new(0, 0, 0), 0.25),
			Enum.Material.Wood,
			modell
		)
	end
end

----------------------------------------------------------------------
-- Die 5 Haustypen
-- Jeder Typ bekommt: modell, basis (Position und Richtung), maxBreite, maxTiefe
----------------------------------------------------------------------

local HausTypen = {}

-- 1. Einfamilienhaus: 1 Stockwerk, Spitzdach, Schornstein
function HausTypen.Einfamilienhaus(modell, basis, maxBreite, maxTiefe)
	local breite = zufall:NextInteger(16, math.min(22, maxBreite))
	local tiefe = zufall:NextInteger(14, math.min(20, maxTiefe))
	local hoehe = 10
	local dachFarbe = zufallsAuswahl(dachFarben)
	waende(modell, basis, breite, tiefe, hoehe, zufallsAuswahl(wandFarben))
	tuer(modell, basis)
	fenster(modell, basis, breite, tiefe, 1)
	spitzdach(modell, basis, breite, tiefe, hoehe, 6, dachFarbe)
	lokalesTeil("Schornstein", Vector3.new(2, 6, 2), basis, CFrame.new(breite / 3, hoehe + 4, tiefe * 0.7), Color3.fromRGB(130, 70, 55), Enum.Material.Brick, modell)
end

-- 2. Stadthaus: 2 Stockwerke, Flachdach
function HausTypen.Stadthaus(modell, basis, maxBreite, maxTiefe)
	local breite = zufall:NextInteger(18, math.min(26, maxBreite))
	local tiefe = zufall:NextInteger(16, math.min(24, maxTiefe))
	local stockwerke = 2
	local farbe = zufallsAuswahl(wandFarben)
	waende(modell, basis, breite, tiefe, stockwerke * STOCKWERK, farbe)
	tuer(modell, basis)
	fenster(modell, basis, breite, tiefe, stockwerke)
	stockwerkStreifen(modell, basis, breite, tiefe, stockwerke, farbe:Lerp(Color3.new(0, 0, 0), 0.2))
	flachdach(modell, basis, breite, tiefe, stockwerke * STOCKWERK, false)
end

-- 3. Mehrfamilienhaus: 4 Stockwerke mit Balkonen an der Vorderseite
function HausTypen.Mehrfamilienhaus(modell, basis, maxBreite, maxTiefe)
	local breite = zufall:NextInteger(22, math.min(28, maxBreite))
	local tiefe = zufall:NextInteger(20, math.min(26, maxTiefe))
	local stockwerke = 4
	local farbe = zufallsAuswahl(wandFarben)
	waende(modell, basis, breite, tiefe, stockwerke * STOCKWERK, farbe)
	tuer(modell, basis)
	fenster(modell, basis, breite, tiefe, stockwerke)
	stockwerkStreifen(modell, basis, breite, tiefe, stockwerke, farbe:Lerp(Color3.new(0, 0, 0), 0.2))
	flachdach(modell, basis, breite, tiefe, stockwerke * STOCKWERK, true)

	-- Balkone: ab dem 2. Stockwerk, links und rechts von der Mitte
	local balkonFarbe = Color3.fromRGB(90, 90, 95)
	for stock = 2, stockwerke do
		local y = (stock - 1) * STOCKWERK + 0.2
		for _, x in { -breite / 4, breite / 4 } do
			lokalesTeil("Balkon", Vector3.new(6, 0.4, 2.5), basis, CFrame.new(x, y, -1.25), balkonFarbe, Enum.Material.Concrete, modell)
			lokalesTeil("Gelaender", Vector3.new(6, 1.5, 0.2), basis, CFrame.new(x, y + 0.95, -2.4), balkonFarbe, Enum.Material.Metal, modell)
		end
	end
end

-- 4. Hochhaus: 6 bis 8 Stockwerke, mit Antenne auf dem Dach
function HausTypen.Hochhaus(modell, basis, maxBreite, maxTiefe)
	local breite = zufall:NextInteger(18, math.min(24, maxBreite))
	local tiefe = zufall:NextInteger(18, math.min(24, maxTiefe))
	local stockwerke = zufall:NextInteger(6, 8)
	local hoehe = stockwerke * STOCKWERK
	local farbe = zufallsAuswahl(hochhausFarben)
	waende(modell, basis, breite, tiefe, hoehe, farbe)
	tuer(modell, basis)
	fenster(modell, basis, breite, tiefe, stockwerke)
	stockwerkStreifen(modell, basis, breite, tiefe, stockwerke, farbe:Lerp(Color3.new(1, 1, 1), 0.3))
	flachdach(modell, basis, breite, tiefe, hoehe, true)
	lokalesTeil("Antenne", Vector3.new(0.4, 10, 0.4), basis, CFrame.new(-breite / 4, hoehe + 5.6, tiefe / 2), Color3.fromRGB(60, 60, 60), Enum.Material.Metal, modell)
end

-- 5. Fachwerkhaus: unten Stein, oben ein vorstehendes Stockwerk mit dunklen Holzbalken, Spitzdach
function HausTypen.Fachwerkhaus(modell, basis, maxBreite, maxTiefe)
	local breite = zufall:NextInteger(14, math.min(20, maxBreite - 2))
	local tiefe = zufall:NextInteger(14, math.min(20, maxTiefe - 2))
	local farbe = zufallsAuswahl(wandFarben)

	-- Erdgeschoss
	waende(modell, basis, breite, tiefe, STOCKWERK, farbe:Lerp(Color3.fromRGB(150, 140, 130), 0.5))
	tuer(modell, basis)
	fenster(modell, basis, breite, tiefe, 1)

	-- Obergeschoss steht 1 Stud nach allen Seiten über
	local obenBreite = breite + 2
	local obenTiefe = tiefe + 2
	local obenBasis = basis * CFrame.new(0, 0, -1) -- Vorderseite 1 Stud weiter vorne
	waende(modell, obenBasis, obenBreite, obenTiefe, STOCKWERK, farbe, STOCKWERK)
	fenster(modell, obenBasis, obenBreite, obenTiefe, 1, STOCKWERK)

	-- Holzbalken auf der Vorderseite des Obergeschosses
	for x = -obenBreite / 2 + 0.25, obenBreite / 2, 4 do
		lokalesTeil("Balken", Vector3.new(0.5, STOCKWERK, 0.3), obenBasis, CFrame.new(x, STOCKWERK * 1.5, -0.2), holzDunkel, Enum.Material.Wood, modell)
	end
	for _, y in { STOCKWERK + 0.25, STOCKWERK * 2 - 0.25 } do
		lokalesTeil("Balken", Vector3.new(obenBreite, 0.5, 0.3), obenBasis, CFrame.new(0, y, -0.2), holzDunkel, Enum.Material.Wood, modell)
	end

	spitzdach(modell, obenBasis, obenBreite, obenTiefe, STOCKWERK * 2, 7, zufallsAuswahl(dachFarben))
end

local typNamen = { "Einfamilienhaus", "Stadthaus", "Mehrfamilienhaus", "Hochhaus", "Fachwerkhaus" }

----------------------------------------------------------------------
-- Läden
----------------------------------------------------------------------

-- Schild mit Text auf der Vorderseite (zeigt zur Straße)
local function ladenSchild(modell, basis, text, breite, y)
	local tafel = lokalesTeil("Ladenschild", Vector3.new(breite, 3, 0.5), basis, CFrame.new(0, y, -0.4), Color3.fromRGB(240, 230, 200), Enum.Material.SmoothPlastic, modell)
	local oberflaeche = Instance.new("SurfaceGui")
	oberflaeche.Face = Enum.NormalId.Front -- Front zeigt bei allen Häusern zur Straße
	oberflaeche.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	oberflaeche.PixelsPerStud = 40
	oberflaeche.Parent = tafel

	local beschriftung = Instance.new("TextLabel")
	beschriftung.Size = UDim2.fromScale(1, 1)
	beschriftung.BackgroundTransparency = 1
	beschriftung.Text = text
	beschriftung.TextScaled = true
	beschriftung.Font = Enum.Font.GothamBold
	beschriftung.TextColor3 = Color3.fromRGB(40, 30, 20)
	beschriftung.Parent = oberflaeche
end

-- Unsichtbarer Bereich vor der Tür: Hier wird später der Laden geöffnet
local function ladenEingang(modell, basis, ladenId)
	local eingang = lokalesTeil("Eingang", Vector3.new(6, 6, 4), basis, CFrame.new(0, 3, -2.5), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, modell)
	eingang.Transparency = 1
	eingang.CanCollide = false
	eingang:SetAttribute("LadenId", ladenId)
	CollectionService:AddTag(eingang, GameConfig.Tags.Laden)
end

-- Normaler Laden: 2 Stockwerke in Ladenfarbe, große Schaufenster und Schild
local function laden(modell, basis, info, maxBreite, maxTiefe)
	local breite = math.min(26, maxBreite)
	local tiefe = math.min(24, maxTiefe)
	waende(modell, basis, breite, tiefe, 2 * STOCKWERK, info.Farbe)
	tuer(modell, basis)
	stockwerkStreifen(modell, basis, breite, tiefe, 2, info.Farbe:Lerp(Color3.new(0, 0, 0), 0.25))
	flachdach(modell, basis, breite, tiefe, 2 * STOCKWERK, false)
	-- Schaufenster links und rechts der Tür
	for _, seite in { -1, 1 } do
		lokalesTeil("Schaufenster", Vector3.new(breite / 2 - 5, 5, 0.3), basis, CFrame.new(seite * (breite / 4 + 1.25), 3.5, -0.1), glasFarbe, Enum.Material.Glass, modell)
	end
	ladenSchild(modell, basis, info.Name, math.min(breite - 2, 18), STOCKWERK + 1.5)
	ladenEingang(modell, basis, info.Id)
end

-- Fahrzeughändler: große, flache Halle mit Glasfront über die ganze Breite
local function halle(modell, basis, info, maxBreite, maxTiefe)
	local breite = math.min(64, maxBreite)
	local tiefe = math.min(30, maxTiefe)
	local hoehe = 12
	waende(modell, basis, breite, tiefe, hoehe, info.Farbe)
	lokalesTeil("Glasfront", Vector3.new(breite - 8, 8, 0.3), basis, CFrame.new(0, 4.5, -0.1), glasFarbe, Enum.Material.Glass, modell)
	tuer(modell, basis)
	flachdach(modell, basis, breite, tiefe, hoehe, false)
	ladenSchild(modell, basis, info.Name, 24, hoehe - 1.5)
	ladenEingang(modell, basis, info.Id)
end

-- Parkplatz mit weißen Linien (gehört zum Fahrzeughändler)
local function parkplatz(mitte, groesse, eltern)
	local ordner = neuerOrdner("Parkplatz", eltern)
	neuesTeil("Asphalt", Vector3.new(groesse.X, 0.1, groesse.Z), mitte + Vector3.new(0, BODEN_HOEHE + 0.05, 0), Color3.fromRGB(60, 60, 65), Enum.Material.Asphalt, ordner)
	for x = -groesse.X / 2 + 4, groesse.X / 2 - 4, 8 do
		local linie = neuesTeil("Linie", Vector3.new(0.4, 0.05, groesse.Z * 0.4), mitte + Vector3.new(x, BODEN_HOEHE + 0.12, -groesse.Z * 0.25), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, ordner)
		linie.CanCollide = false
	end
end

----------------------------------------------------------------------
-- Straßen, Laternen und Gehwege
----------------------------------------------------------------------

local function nahAnKreuzung(wert, liste)
	for _, kreuzung in liste do
		if math.abs(wert - kreuzung) < STRASSEN_BREITE then
			return true
		end
	end
	return false
end

local function laterne(position, eltern)
	neuesTeil("Mast", Vector3.new(0.6, 10, 0.6), position + Vector3.new(0, 5, 0), Color3.fromRGB(40, 40, 40), Enum.Material.Metal, eltern)
	local lampe = neuesTeil("Lampe", Vector3.new(1.5, 1.5, 1.5), position + Vector3.new(0, 10.5, 0), Color3.fromRGB(255, 235, 170), Enum.Material.Neon, eltern)
	local licht = Instance.new("PointLight")
	licht.Range = 20
	licht.Brightness = 1
	licht.Parent = lampe
end

local function gehweg(mitte, groesse, eltern)
	neuesTeil("Gehweg", Vector3.new(groesse.X, BODEN_HOEHE, groesse.Z), Vector3.new(mitte.X, BODEN_HOEHE / 2, mitte.Z), Color3.fromRGB(185, 185, 180), Enum.Material.Concrete, eltern)
end

----------------------------------------------------------------------
-- Ein Grundstück bebauen
----------------------------------------------------------------------

-- Erstellt die Position und Richtung eines Hauses.
-- vorderZ = wo die Vorderseite steht, richtung = +1 (Haus geht nach Süden) oder -1 (nach Norden)
local function hausBasis(x, vorderZ, richtung)
	local vorne = Vector3.new(x, BODEN_HOEHE, vorderZ)
	-- Die Blickrichtung des Hauses zeigt zur Straße
	return CFrame.lookAt(vorne, vorne + Vector3.new(0, 0, -richtung))
end

local function zufallsHaus(x, vorderZ, richtung, maxBreite, maxTiefe, eltern)
	local typ = zufallsAuswahl(typNamen)
	local modell = Instance.new("Model")
	modell.Name = typ
	modell.Parent = eltern
	HausTypen[typ](modell, hausBasis(x, vorderZ, richtung), maxBreite, maxTiefe)
end

-- Sucht in der GameConfig einen Laden, der an dieser Stelle der Hauptstraße steht
local function ladenAn(x, seite, toleranz)
	for _, info in GameConfig.Laeden do
		if info.Seite == seite and math.abs(info.X - x) < toleranz then
			return info
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Die ganze Stadt bauen
----------------------------------------------------------------------

function Stadt.bauen(karte)
	local stadtOrdner = neuerOrdner("Stadt", karte)
	local strassenOrdner = neuerOrdner("Strassen", stadtOrdner)
	local haeuserOrdner = neuerOrdner("Haeuser", stadtOrdner)
	local laedenOrdner = neuerOrdner("Laeden", stadtOrdner)
	local laternenOrdner = neuerOrdner("Laternen", stadtOrdner)

	local westX, ostX = STRASSEN_X[1], STRASSEN_X[#STRASSEN_X]
	local nordZ, suedZ = STRASSEN_Z[1], STRASSEN_Z[#STRASSEN_Z]
	local hauptstrasseZ = 0 -- die Hauptstraße baut MapSetup

	-- Straßen von Nord nach Süd
	for _, x in STRASSEN_X do
		BauHelfer.strasse(Vector3.new(x, 0, (nordZ + suedZ) / 2), suedZ - nordZ + STRASSEN_BREITE, STRASSEN_BREITE, false, strassenOrdner)
	end
	-- Straßen von Ost nach West (außer der Hauptstraße)
	for _, z in STRASSEN_Z do
		if z ~= hauptstrasseZ then
			BauHelfer.strasse(Vector3.new((westX + ostX) / 2, 0, z), ostX - westX + STRASSEN_BREITE, STRASSEN_BREITE, true, strassenOrdner)
		end
	end

	-- Laternen an allen Straßen, aber nicht mitten auf Kreuzungen
	local laternenAbstand = STRASSEN_BREITE / 2 + 1.5
	for _, x in STRASSEN_X do
		for z = nordZ, suedZ, 30 do
			if not nahAnKreuzung(z, STRASSEN_Z) then
				laterne(Vector3.new(x - laternenAbstand, 0, z), laternenOrdner)
				laterne(Vector3.new(x + laternenAbstand, 0, z), laternenOrdner)
			end
		end
	end
	for _, z in STRASSEN_Z do
		for x = westX, ostX, 30 do
			if not nahAnKreuzung(x, STRASSEN_X) then
				laterne(Vector3.new(x, 0, z - laternenAbstand), laternenOrdner)
				laterne(Vector3.new(x, 0, z + laternenAbstand), laternenOrdner)
			end
		end
	end

	-- Wo steht die Werkbank? Dieser Block wird zum Stadtplatz und bleibt frei.
	local platz = GameConfig.Zonen.Verarbeitung.Position

	-- Eine Häuserreihe bebauen: 2 Grundstücke nebeneinander.
	-- Ist hier ein Laden eingetragen, kommt der Laden statt eines Wohnhauses hin.
	-- Liegt eine Reihe an der Hauptstraße? Dann darf hier ein Laden stehen.
	-- Ergebnis: -1 = nördlich der Hauptstraße, 1 = südlich, nil = nicht an der Hauptstraße
	local function seiteDerHauptstrasse(vorderZ, richtung)
		if math.abs(vorderZ - hauptstrasseZ) < STRASSEN_BREITE then
			return richtung
		end
		return nil
	end

	local function hatGrossenLaden(mitteX, vorderZ, richtung)
		local seite = seiteDerHauptstrasse(vorderZ, richtung)
		return seite ~= nil and ladenAn(mitteX, seite, 1) ~= nil
	end

	local function reiheBebauen(mitteX, reihenBreite, vorderZ, richtung, reihenTiefe, ausBlock)
		local seite = seiteDerHauptstrasse(vorderZ, richtung)

		local maxTiefe = math.min(30, reihenTiefe - 4)

		-- Großer Laden über die ganze Reihe (Fahrzeughändler)?
		local grosserLaden = seite and ladenAn(mitteX, seite, 1)
		if grosserLaden then
			local modell = Instance.new("Model")
			modell.Name = grosserLaden.Id
			modell.Parent = laedenOrdner
			halle(modell, hausBasis(mitteX, vorderZ, richtung), grosserLaden, reihenBreite - 6, maxTiefe)
			-- Auf der anderen Hälfte des Blocks: Parkplatz für die Autos
			if ausBlock then
				local parkZ = vorderZ + richtung * (reihenTiefe * 1.5 - GEHWEG)
				parkplatz(Vector3.new(mitteX, 0, parkZ), Vector3.new(reihenBreite - 6, 0, reihenTiefe - 6), stadtOrdner)
			end
			return true -- die andere Reihe des Blocks ist jetzt belegt
		end

		for _, versatz in { -reihenBreite / 4, reihenBreite / 4 } do
			local x = mitteX + versatz
			local maxBreite = math.floor(reihenBreite / 2 - 6)
			local info = seite and ladenAn(x, seite, 1)
			if info then
				local modell = Instance.new("Model")
				modell.Name = info.Id
				modell.Parent = laedenOrdner
				laden(modell, hausBasis(x, vorderZ, richtung), info, maxBreite, maxTiefe)
			else
				zufallsHaus(x, vorderZ, richtung, maxBreite, maxTiefe, haeuserOrdner)
			end
		end
		return false
	end

	-- Häuserblöcke zwischen den Straßen
	for i = 1, #STRASSEN_X - 1 do
		for j = 1, #STRASSEN_Z - 1 do
			local x1, x2 = STRASSEN_X[i], STRASSEN_X[i + 1]
			local z1, z2 = STRASSEN_Z[j], STRASSEN_Z[j + 1]
			local mitte = Vector3.new((x1 + x2) / 2, 0, (z1 + z2) / 2)
			local innen = Vector3.new(x2 - x1 - STRASSEN_BREITE, 0, z2 - z1 - STRASSEN_BREITE)

			local istPlatz = platz.X > x1 and platz.X < x2 and platz.Z > z1 and platz.Z < z2
			if not istPlatz then
				gehweg(mitte, innen, stadtOrdner)
				local reihenTiefe = innen.Z / 2
				local nordVorne = z1 + STRASSEN_BREITE / 2 + GEHWEG -- Reihe zeigt zur nördlichen Straße
				local suedVorne = z2 - STRASSEN_BREITE / 2 - GEHWEG -- Reihe zeigt zur südlichen Straße
				-- Steht in einer Reihe ein großer Laden (Fahrzeughändler), bekommt die andere Reihe
				-- einen Parkplatz statt Häusern. Deshalb wird die Reihe mit dem großen Laden zuerst gebaut.
				if hatGrossenLaden(mitte.X, nordVorne, 1) then
					reiheBebauen(mitte.X, innen.X, nordVorne, 1, reihenTiefe, true)
				elseif not reiheBebauen(mitte.X, innen.X, suedVorne, -1, reihenTiefe, true) then
					reiheBebauen(mitte.X, innen.X, nordVorne, 1, reihenTiefe, true)
				end
			end
		end
	end

	-- Häuserreihen außen: nördlich der nördlichsten und südlich der südlichsten Straße
	for i = 1, #STRASSEN_X - 1 do
		local x1, x2 = STRASSEN_X[i], STRASSEN_X[i + 1]
		local mitteX = (x1 + x2) / 2
		local breite = x2 - x1 - STRASSEN_BREITE

		local nordVorne = nordZ - STRASSEN_BREITE / 2
		gehweg(Vector3.new(mitteX, 0, nordVorne - AUSSEN_TIEFE / 2), Vector3.new(breite, 0, AUSSEN_TIEFE), stadtOrdner)
		reiheBebauen(mitteX, breite, nordVorne - GEHWEG, -1, AUSSEN_TIEFE, false)

		local suedVorne = suedZ + STRASSEN_BREITE / 2
		gehweg(Vector3.new(mitteX, 0, suedVorne + AUSSEN_TIEFE / 2), Vector3.new(breite, 0, AUSSEN_TIEFE), stadtOrdner)
		reiheBebauen(mitteX, breite, suedVorne + GEHWEG, 1, AUSSEN_TIEFE, false)
	end

	-- Ortsschilder an beiden Stadteingängen der Hauptstraße
	local name = GameConfig.Zonen.Stadt.Name
	BauHelfer.neuesSchild(name, Vector3.new(westX - 20, 14, -STRASSEN_BREITE), stadtOrdner)
	BauHelfer.neuesSchild(name, Vector3.new(ostX + 20, 14, -STRASSEN_BREITE), stadtOrdner)
end

return Stadt
