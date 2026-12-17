-- Landstrassen: eine eigene Brücke über den Fluss für jede Parzelle und eine Straße zur Stadt.
--
-- Vorher gab es nur die eine große Brücke an der Hauptstraße. Wer eine Parzelle ganz außen hatte,
-- musste erst die ganze Sammelstraße entlang bis zur Hauptstraße. Jetzt geht die Straße der
-- Steinbruch-Reihe geradeaus weiter über die eigene Brücke und dann schräg zur Stadt:
--   - Parzellen im Norden treffen sich vor der Nordstraße der Stadt (Z = -100),
--   - Parzellen im Süden vor der Südstraße (Z = +100).
-- Von dort geht es geradeaus in die Stadt hinein (zur Werkstatt, zu den Läden).
-- Eine Parzelle, deren Reihe direkt neben der Hauptstraße liegt, benutzt weiter die große Brücke.
--
-- Die Brücken sind Steinbrücken wie im alten China: helles Steingeländer mit Pfosten, Steinpfeiler
-- im Wasser, Steinlaternen an den Enden und eine Fahne in der Farbe der Parzelle.
-- Einstellungen: GameConfig.Landstrassen. Gebaut wird alles von MapSetup.server.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local BauHelfer = require(script.Parent.BauHelfer)
local Deko = require(script.Parent.Deko)

local Landstrassen = {}

local L = GameConfig.Landstrassen
local P = GameConfig.Parzellen
local FLUSS_X = GameConfig.FlussX
local BRUECKEN_LAENGE = GameConfig.FlussBreite + 20 -- liegt auf beiden Seiten 10 Studs auf
local STADT_NORD_Z = GameConfig.StadtStrassenZ[1]
local STADT_SUED_Z = GameConfig.StadtStrassenZ[#GameConfig.StadtStrassenZ]
local STADT_WEST_X = GameConfig.StadtStrassenX[1] - GameConfig.StrassenBreite / 2 -- Westende der Stadtstraßen
local KNICK_ABSTAND = 16 -- so weit geht es hinter der Brücke noch geradeaus, dann beginnt die Schräge

----------------------------------------------------------------------
-- Wo liegt was? (nur Zahlen, damit auch die Natur-Verteilung es benutzen kann)
----------------------------------------------------------------------

-- Liste aller Parzellen mit eigener Brücke:
-- { Parzelle, Z, Seite (-1 Norden, 1 Süden), WestX, OstX (Brückenenden), Knick, Knoten (Vector3) }
local strecken = nil
function Landstrassen.strecken()
	if strecken then
		return strecken
	end
	strecken = {}
	for parzelle = 1, P.Anzahl do
		local z = GameConfig.parzelleZ(parzelle) + P.ReiheStrasseVersatz
		if math.abs(z) >= L.MinAbstandHauptstrasse then
			local seite = if z < 0 then -1 else 1
			local westX = FLUSS_X - BRUECKEN_LAENGE / 2
			local ostX = FLUSS_X + BRUECKEN_LAENGE / 2
			table.insert(strecken, {
				Parzelle = parzelle,
				Z = z,
				Seite = seite,
				WestX = westX,
				OstX = ostX,
				Knick = Vector3.new(ostX + KNICK_ABSTAND, 0, z),
				Knoten = Vector3.new(L.KnotenX, 0, if seite < 0 then STADT_NORD_Z else STADT_SUED_Z),
			})
		end
	end
	return strecken
end

-- Hat diese Parzelle eine eigene Brücke? Dann kommt ihre Strecke zurück, sonst nil.
function Landstrassen.vonParzelle(parzelle)
	for _, strecke in Landstrassen.strecken() do
		if strecke.Parzelle == parzelle then
			return strecke
		end
	end
	return nil
end

-- Flächen, auf die keine Bäume, Büsche und Felder gestellt werden: { vonX, bisX, vonZ, bisZ }
-- (die schrägen Straßen werden in viele kleine Quadrate zerlegt)
function Landstrassen.sperrBereiche()
	local liste = {}
	local rand = L.Breite / 2 + 5
	local function linie(von, bis)
		local schritte = math.max(1, math.ceil((bis - von).Magnitude / 8))
		for i = 0, schritte do
			local p = von:Lerp(bis, i / schritte)
			table.insert(liste, { p.X - rand, p.X + rand, p.Z - rand, p.Z + rand })
		end
	end
	local knoten = {}
	for _, s in Landstrassen.strecken() do
		table.insert(liste, { P.SammelStrasseWestX, s.Knick.X + 6, s.Z - rand - 3, s.Z + rand + 3 })
		linie(s.Knick, s.Knoten)
		knoten[s.Seite] = s.Knoten
	end
	for _, k in knoten do
		table.insert(liste, { k.X - 22, STADT_WEST_X + 4, k.Z - 22, k.Z + 22 })
	end
	return liste
end

-- An diesen Z-Werten steht eine Brücke (dort keine Weiden und kein Schilf ans Ufer stellen)
function Landstrassen.brueckenZ()
	local liste = { 0 } -- die große Brücke der Hauptstraße
	for _, s in Landstrassen.strecken() do
		table.insert(liste, s.Z)
	end
	return liste
end

----------------------------------------------------------------------
-- Bauen
----------------------------------------------------------------------

local F = Deko.Farben
local STEIN_HELL = Color3.fromRGB(205, 200, 188)
local STEIN_FAHRBAHN = Color3.fromRGB(170, 165, 152)

-- Steinbrücke quer über den Fluss bei z
local function bruecke(strecke, ordner)
	local m = Deko.modell("Bruecke_" .. strecke.Parzelle, ordner)
	local z = strecke.Z
	local breite = L.BrueckenBreite
	local laenge = BRUECKEN_LAENGE

	-- Fahrbahn: Oberkante bei 0.3 wie die große Brücke
	local fahrbahn = BauHelfer.neuesTeil("Fahrbahn", Vector3.new(laenge, 1, breite), Vector3.new(FLUSS_X, -0.2, z), STEIN_FAHRBAHN, Enum.Material.Granite, m)
	BauHelfer.alsStrasse(fahrbahn)

	for _, seite in { -1, 1 } do
		local gz = z + seite * (breite / 2 - 0.45)
		-- Geländer: unten eine Brüstung, oben ein Handlauf, dazwischen Pfosten mit Knauf
		BauHelfer.neuesTeil("Bruestung", Vector3.new(laenge, 0.9, 0.9), Vector3.new(FLUSS_X, 0.75, gz), STEIN_HELL, Enum.Material.Granite, m)
		BauHelfer.neuesTeil("Handlauf", Vector3.new(laenge, 0.45, 0.7), Vector3.new(FLUSS_X, 2.55, gz), STEIN_HELL, Enum.Material.Granite, m)
		for x = -laenge / 2 + 0.6, laenge / 2 - 0.5, 6 do
			BauHelfer.neuesTeil("Pfosten", Vector3.new(1, 2.4, 1), Vector3.new(FLUSS_X + x, 1.9, gz), STEIN_HELL, Enum.Material.Granite, m)
			local knauf = Deko.kugel("Knauf", 0.9, Vector3.new(FLUSS_X + x, 3.45, gz), STEIN_HELL, Enum.Material.Granite, m)
			knauf.CanCollide = false
		end
		-- Steinpfeiler im Fluss
		for _, px in { -10, 10 } do
			BauHelfer.neuesTeil("Pfeiler", Vector3.new(4, 9, 2.4), Vector3.new(FLUSS_X + px, -5, z + seite * (breite / 2 - 2)), F.SteinDunkel, Enum.Material.Granite, m)
		end
		-- Steinlaternen an beiden Enden (leuchten nachts, siehe Tag "Nachtlicht")
		for _, ende in { strecke.WestX - 1.5, strecke.OstX + 1.5 } do
			Deko.steinLaterne(Vector3.new(ende, 0, z + seite * (breite / 2 + 1.6)), m)
		end
	end
	-- Fahne in der Farbe der Parzelle am Westende: Das ist deine Brücke
	local farbe = P.Farben[strecke.Parzelle] or F.Stoff
	Deko.fahne(Vector3.new(strecke.WestX - 4, 0, z - strecke.Seite * (breite / 2 + 4)), m, farbe, 12)
	return m
end

function Landstrassen.bauen(karte)
	local ordner = BauHelfer.neuerOrdner("Landstrassen", karte)
	local knotenFertig = {}
	for nummer, s in Landstrassen.strecken() do
		local strassenOrdner = BauHelfer.neuerOrdner("Parzelle_" .. s.Parzelle, ordner)
		local z = s.Z
		-- 1. Von der Sammelstraße geradeaus bis zur Brücke
		local vonX = P.SammelStrasseWestX + GameConfig.StrassenBreite / 2
		BauHelfer.strasse(Vector3.new((vonX + s.WestX) / 2, 0, z), s.WestX - vonX, L.Breite, true, strassenOrdner)
		-- 2. Die Brücke
		bruecke(s, strassenOrdner)
		-- 3. Hinter der Brücke noch ein Stück geradeaus, dann schräg zur Stadt
		BauHelfer.strasse(Vector3.new((s.OstX + s.Knick.X) / 2, 0, z), s.Knick.X - s.OstX, L.Breite, true, strassenOrdner)
		local hoehe = 0.185 - nummer * 0.005 -- jede etwas anders hoch, damit sich überlappende Straßen nicht flimmern
		BauHelfer.rundePflasterflaeche(s.Knick, L.Breite, 0.19, strassenOrdner)
		BauHelfer.schraegeStrasse(s.Knick, s.Knoten, L.Breite, hoehe, strassenOrdner, 3, 16)

		-- 4. Am Treffpunkt: runder Platz, Straße in die Stadt und ein Wegweiser
		if not knotenFertig[s.Seite] then
			knotenFertig[s.Seite] = true
			local k = s.Knoten
			local knotenOrdner = BauHelfer.neuerOrdner(if s.Seite < 0 then "Knoten_Nord" else "Knoten_Sued", ordner)
			BauHelfer.rundePflasterflaeche(k, 30, 0.19, knotenOrdner)
			BauHelfer.strasse(Vector3.new((k.X + STADT_WEST_X) / 2, 0, k.Z), STADT_WEST_X - k.X, GameConfig.StrassenBreite, true, knotenOrdner)
			local schild = Vector3.new(k.X + 16, 0, k.Z - s.Seite * 13)
			Deko.wegweiser(CFrame.lookAt(schild, schild + Vector3.new(1, 0, 0)), { "Stadt", "Steinbrüche" }, knotenOrdner)
			Deko.steinLaterne(Vector3.new(k.X - 4, 0, k.Z - s.Seite * 17), knotenOrdner)
		end
	end
	return ordner
end

return Landstrassen
