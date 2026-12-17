-- Stadt: baut die Mauerstadt mit Straßennetz, Häuserblöcken, Läden und Laternen.
-- Wird von MapSetup aufgerufen: Stadt.bauen(karte)
--
-- Aufbau der Stadt (von oben gesehen):
--   - Straßen von Nord nach Süd und von Ost nach West bilden ein Gitter.
--   - Zwischen den Straßen liegen Häuserblöcke. Jeder Block hat 4 Grundstücke.
--   - Auch an der Außenseite der äußeren Straßen stehen Häuser.
--   - Ein Block ist der Stadtplatz mit der Werkbank (wird in MapSetup gebaut).
--
-- Die Wohnhäuser sind im chinesischen Stil und werden in HausBau.luau gebaut
-- (Wohnhaus, Teehaus, Kaufmannshaus, Hofhaus, Pagode).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local BauHelfer = require(script.Parent.BauHelfer)
local Deko = require(script.Parent.Deko)
local HausBau = require(script.Parent.HausBau)
local Ladeneinrichtung = require(script.Parent.Ladeneinrichtung)
local KasinoBau = require(script.Parent.KasinoBau)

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
-- Läden
----------------------------------------------------------------------

-- Ladenschild wie im alten China: dunkle Holztafel mit goldenem Rahmen und goldener Schrift.
-- z = wie weit vor der Hauswand (minus = Richtung Straße)
local function ladenSchild(modell, basis, text, breite, y, z)
	z = z or -0.4
	lokalesTeil("Schildrahmen", Vector3.new(breite + 0.6, 3.6, 0.3), basis, CFrame.new(0, y, z + 0.2), Deko.Farben.Gold, Enum.Material.Metal, modell)
	local tafel = lokalesTeil("Ladenschild", Vector3.new(breite, 3, 0.5), basis, CFrame.new(0, y, z), Deko.Farben.HolzDunkel, Enum.Material.Wood, modell)
	Ladeneinrichtung.schrift(tafel, text, Deko.Farben.Gold, Enum.NormalId.Front)
end

-- Normaler Laden: 2 Stockwerke in Ladenfarbe. Unten ein begehbarer Verkaufsraum mit großen
-- Schaufenstern, Theke und Ausstellungsstücken (siehe Ladeneinrichtung.luau), oben Fenster und Schild.
local function laden(modell, basis, info, maxBreite, maxTiefe)
	local breite = math.min(26, maxBreite)
	local tiefe = math.min(24, maxTiefe)
	Ladeneinrichtung.huelle(modell, basis, breite, tiefe, STOCKWERK, info.Farbe)
	-- Obergeschoss als fester Block (da kommt man nicht hin), mit Balkon und Gitterfenstern
	Ladeneinrichtung.obergeschoss(modell, basis, breite, tiefe, STOCKWERK, STOCKWERK, info.Farbe)
	Deko.dach(modell, basis * CFrame.new(0, 2 * STOCKWERK, tiefe / 2), breite, tiefe, 5, Deko.Farben.DachGruen, { perle = true })
	-- Das Schild hängt vorne am Balkongeländer
	ladenSchild(modell, basis, info.Name, math.min(breite - 6, 14), STOCKWERK + 1.4, -1.85)
	Ladeneinrichtung.einrichten(modell, basis, info, breite, tiefe, STOCKWERK)
end

-- Fahrzeughändler (Wagenhändler): große Halle über den ganzen Häuserblock.
-- Drinnen stehen alle Wagen mit ihren Zugtieren in zwei Reihen zum Anschauen.
local function halle(modell, basis, info, maxBreite, maxTiefe)
	local breite = math.min(72, maxBreite)
	local tiefe = math.min(80, maxTiefe)
	local hoehe = 14
	Ladeneinrichtung.huelle(modell, basis, breite, tiefe, hoehe, info.Farbe)
	Deko.dach(modell, basis * CFrame.new(0, hoehe, tiefe / 2), breite, tiefe, 6, Deko.Farben.DachBlau, { perle = true })
	ladenSchild(modell, basis, info.Name, 24, hoehe - 1.6)
	-- Steinlöwen links und rechts vom Eingang
	for _, seite in { -1, 1 } do
		Deko.loewe(basis * CFrame.new(seite * 7, 0, -1.8), modell, 0.55)
	end
	Ladeneinrichtung.einrichten(modell, basis, info, breite, tiefe, hoehe)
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

-- Straßenlaterne im chinesischen Stil (siehe Deko.luau)
local function laterne(position, eltern)
	Deko.strassenLaterne(position, eltern)
end

local function gehweg(mitte, groesse, eltern)
	-- Steinplatten wie auf einem alten chinesischen Stadtplatz
	neuesTeil("Gehweg", Vector3.new(groesse.X, BODEN_HOEHE, groesse.Z), Vector3.new(mitte.X, BODEN_HOEHE / 2, mitte.Z), Color3.fromRGB(178, 170, 155), Enum.Material.Pavement, eltern)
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

-- Wohnhäuser im chinesischen Stil (siehe HausBau.luau).
-- Die alten Haustypen oben (HausTypen) gibt es noch, sie werden aber nicht mehr benutzt.
local function zufallsHaus(x, vorderZ, richtung, maxBreite, maxTiefe, eltern)
	HausBau.haus(eltern, hausBasis(x, vorderZ, richtung), maxBreite, maxTiefe)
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
				-- nicht direkt vor einer Ladentür: dort bleibt man sonst hängen
				for _, seite in { -1, 1 } do
					if z ~= hauptstrasseZ or not ladenAn(x, seite, 6) then
						laterne(Vector3.new(x, 0, z + seite * laternenAbstand), laternenOrdner)
					end
				end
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
			if grosserLaden.Id == "Kasino" then
				KasinoBau.bauen(modell, hausBasis(mitteX, vorderZ, richtung), grosserLaden, reihenBreite - 6, maxTiefe)
			elseif ausBlock then
				-- Der Wagenhändler nimmt den ganzen Block (beide Reihen), sonst passen die Wagen nicht hinein
				halle(modell, hausBasis(mitteX, vorderZ, richtung), grosserLaden, reihenBreite - 6, reihenTiefe * 2 - 2 * GEHWEG - 2)
				return true
			else
				halle(modell, hausBasis(mitteX, vorderZ, richtung), grosserLaden, reihenBreite - 6, maxTiefe)
			end
			-- Auf der anderen Hälfte des Blocks: Parkplatz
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
