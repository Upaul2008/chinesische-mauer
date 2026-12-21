-- Bremse: begrenzt, wie oft ein Spieler etwas pro Sekunde auslösen darf.
--
-- Jeder Spieler hat einen Vorrat, der sich mit der Zeit wieder füllt. So gehen kurze, echte
-- Schübe (z. B. 30 Fließbänder auf einmal aufstellen), Dauerfeuer von Schummel-Programmen aber nicht.
--
-- Benutzen in einem anderen Server-Skript:
--   local Bremse = require(script.Parent.Bremse)
--   local darf = Bremse.neu(10, 30)     -- 10 pro Sekunde, höchstens 30 auf einmal
--   if not darf(spieler) then return end

local Bremse = {}

function Bremse.neu(proSekunde, vorrat)
	-- Schwache Schlüssel: Ist der Spieler weg, verschwindet sein Eintrag von selbst
	local stand = setmetatable({}, { __mode = "k" }) -- [spieler] = { Rest, Zeit }
	return function(spieler)
		local jetzt = os.clock()
		local s = stand[spieler]
		if not s then
			s = { Rest = vorrat, Zeit = jetzt }
			stand[spieler] = s
		end
		s.Rest = math.min(vorrat, s.Rest + (jetzt - s.Zeit) * proSekunde)
		s.Zeit = jetzt
		if s.Rest < 1 then
			return false
		end
		s.Rest -= 1
		return true
	end
end

return Bremse
