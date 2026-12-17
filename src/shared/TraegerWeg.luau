-- TraegerWeg: der Weg der Träger vom Steinlager am Steinbruch bis vor die Tür der eigenen Fabrik.
-- Jede Parzelle hat ihr eigenes Arbeiterlager, also auch ihren eigenen Weg.
--
-- Server (Mitarbeiter.server.luau) und Client (MitarbeiterAnimation.client.luau) rechnen
-- denselben Weg aus: Der Server weiß so, wie lange eine Fahrt dauert, und der Client lässt
-- die Träger darauf flüssig laufen.
--
-- Der Weg wird in kleine Stücke geteilt, und für jedes Stück wird die Bodenhöhe gesucht
-- (Straße, Brücke). Dafür muss die Karte (workspace.Karte) schon gebaut sein.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.GameConfig)

local TraegerWeg = {}

-- Hier steht die Steinlager-Kiste (Mitte), relativ zur Mitte des Arbeiterlagers
TraegerWeg.LagerVersatz = Vector3.new(8, 0, 4)
TraegerWeg.SpurZ = 5 -- auf der rechten Fahrspur der Hauptstraße (die Träger sind nicht anfassbar)

-- Hier biegen die Träger von der Hauptstraße ab (zwischen Stadt und Fabrikhallen, Nord-Süd)
TraegerWeg.HallenWegX = 222

-- Der Weg einer Parzelle: vom eigenen Steinlager zur Straße der Steinbruch-Reihe, an der
-- Sammelstraße entlang zur Hauptstraße, darauf durch die Stadt, dann nach Norden oder Süden zur
-- Zufahrt der eigenen Fabrikhalle und bis vor ihr Tor.
local function ecken(parzelle)
	local P = GameConfig.Parzellen
	local lager = GameConfig.arbeiterlagerMitte(parzelle) + TraegerWeg.LagerVersatz
	local reiheZ = GameConfig.parzelleZ(parzelle) + P.ReiheStrasseVersatz + 3
	local sammelX = P.SammelStrasseWestX + 4
	local halle = GameConfig.fabrikMitte(parzelle)
	local zufahrtZ = GameConfig.fabrikZufahrtZ(parzelle)
	local _, tiefe = GameConfig.fabrikHallenGroesse()
	local tuerZ = halle.Z - tiefe / 2 - 3 -- vor der Nordwand der eigenen Fabrik
	return {
		Vector3.new(lager.X, 0, lager.Z + 6),
		Vector3.new(lager.X, 0, reiheZ),
		Vector3.new(sammelX, 0, reiheZ),
		Vector3.new(sammelX, 0, TraegerWeg.SpurZ),
		Vector3.new(TraegerWeg.HallenWegX, 0, TraegerWeg.SpurZ),
		Vector3.new(TraegerWeg.HallenWegX, 0, zufahrtZ),
		Vector3.new(halle.X, 0, zufahrtZ),
		Vector3.new(halle.X, 0, tuerZ),
	}
end

-- Gibt { Punkte = { Vector3 }, Strecke = { bis hierher gelaufene Studs }, Laenge } zurück
-- parzelle: wessen Arbeiterlager (GameConfig.Parzellen), ohne Angabe 1
function TraegerWeg.berechnen(parzelle)
	local karte = workspace:FindFirstChild("Karte")
	local parameter = RaycastParams.new()
	parameter.FilterType = Enum.RaycastFilterType.Include
	parameter.FilterDescendantsInstances = if karte then { karte } else {}
	local punkte, strecke = {}, {}
	local gelaufen = 0
	local function hinzu(p)
		local treffer = workspace:Raycast(Vector3.new(p.X, 4, p.Z), Vector3.new(0, -12, 0), parameter)
		local y = if treffer then math.clamp(treffer.Position.Y, -1, 3) else 0
		local punkt = Vector3.new(p.X, y, p.Z)
		if #punkte > 0 then
			gelaufen += (punkt - punkte[#punkte]).Magnitude
		end
		table.insert(punkte, punkt)
		table.insert(strecke, gelaufen)
	end
	local e = ecken(parzelle or 1)
	hinzu(e[1])
	for i = 2, #e do
		local von, bis = e[i - 1], e[i]
		local schritte = math.max(1, math.ceil((bis - von).Magnitude / 6))
		for s = 1, schritte do
			hinzu(von:Lerp(bis, s / schritte))
		end
	end
	return { Punkte = punkte, Strecke = strecke, Laenge = gelaufen }
end

-- Wo ist man nach "s" Studs auf dem Weg? Gibt Position und Blickrichtung zurück.
function TraegerWeg.punkt(pfad, s)
	s = math.clamp(s, 0, pfad.Laenge)
	local lo, hi = 1, #pfad.Strecke
	while hi - lo > 1 do
		local m = (lo + hi) // 2
		if pfad.Strecke[m] <= s then
			lo = m
		else
			hi = m
		end
	end
	local a, b = pfad.Punkte[lo], pfad.Punkte[hi]
	local stueck = pfad.Strecke[hi] - pfad.Strecke[lo]
	local t = if stueck > 0 then (s - pfad.Strecke[lo]) / stueck else 0
	return a:Lerp(b, t), (b - a)
end

return TraegerWeg
