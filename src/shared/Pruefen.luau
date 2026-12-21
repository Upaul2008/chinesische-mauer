-- Pruefen: kleine Helfer, um Zahlen zu prüfen, die von außen kommen (vom Client oder aus dem Spielstand).
--
-- Wichtig: "NaN" (keine echte Zahl) rutscht durch jeden Vergleich, denn NaN < 1 und NaN > 100 sind
-- beide falsch. Und tonumber("nan") ergibt NaN. Darum jede Zahl vom Client hier durchschicken.
--
-- Benutzen in einem anderen Skript:
--   local Pruefen = require(ReplicatedStorage.Shared.Pruefen)
--   local anzahl = Pruefen.ganzeZahl(wert, 1, 100)
--   if not anzahl then return end

local Pruefen = {}

-- Ist das eine echte, endliche Zahl? (kein Text, kein NaN, nicht unendlich)
function Pruefen.istZahl(wert)
	return type(wert) == "number" and wert == wert and wert ~= math.huge and wert ~= -math.huge
end

-- Gibt die abgerundete Zahl zurück, wenn sie zwischen min und max liegt, sonst nil
function Pruefen.ganzeZahl(wert, min, max)
	if not Pruefen.istZahl(wert) then
		return nil
	end
	wert = math.floor(wert)
	if wert < min or wert > max then
		return nil
	end
	return wert
end

-- Ist das ein Punkt mit drei echten Zahlen?
function Pruefen.istPunkt(wert)
	return typeof(wert) == "Vector3" and Pruefen.istZahl(wert.X) and Pruefen.istZahl(wert.Y) and Pruefen.istZahl(wert.Z)
end

-- Ist der Spielstand fertig geladen (oder endgültig nicht ladbar)? Vorher darf man nichts kaufen, lernen
-- oder abholen, weil der geladene Spielstand das gleich wieder überschreiben würde.
-- Das Attribut "SpielstandLaedt" setzt src/server/DataStore.server.luau.
function Pruefen.spielstandBereit(spieler)
	return spieler:GetAttribute("SpielstandLaedt") ~= true
end
Pruefen.LAEDT_TEXT = "Dein Spielstand lädt noch. Einen Moment ..."

-- Ersetzt in einer Tabelle (auch in allen Tabellen darin) kaputte Zahlen durch 0.
-- Roblox lehnt sonst den ganzen Spielstand ab. Gibt zurück, wie viele es waren.
function Pruefen.zahlenReparieren(tabelle)
	local repariert = 0
	for schluessel, wert in tabelle do
		if type(wert) == "table" then
			repariert += Pruefen.zahlenReparieren(wert)
		elseif type(wert) == "number" and not Pruefen.istZahl(wert) then
			tabelle[schluessel] = 0
			repariert += 1
		end
	end
	return repariert
end

return Pruefen
