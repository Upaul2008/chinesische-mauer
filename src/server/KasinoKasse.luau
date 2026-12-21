-- KasinoKasse: Gold, das der Spieler im Kasino schon gewonnen hat, aber erst nach der Animation bekommt.
--
-- Kasino.server.luau legt Gewinne hier hinein. DataStore.server.luau fragt hier nach, bevor es
-- speichert. So geht kein Gewinn verloren, egal in welcher Reihenfolge Roblox die Skripte beim
-- Verlassen aufruft und auch, wenn der Server herunterfährt.
--
--   KasinoKasse.dazu(spieler, gold)       Gewinn vormerken
--   KasinoKasse.nehmen(spieler, gold)     vorgemerktes Gold herausnehmen (gibt zurück, wie viel es war)
--   KasinoKasse.offen(spieler)            so viel ist gerade vorgemerkt
--   KasinoKasse.verwerfen(spieler)        vorgemerktes Gold streichen (Rebirth)
--   KasinoKasse.abschliessen(spieler)     Spieler geht: laufende Runde beenden und alles auszahlen

local Statistik = require(script.Parent.Statistik)

local KasinoKasse = {}

local offeneGewinne = {} -- [spieler] = Gold, das nach der Animation noch kommt

-- Beendet eine laufende Blackjack-Runde (setzt Kasino.server.luau)
KasinoKasse.rundeBeenden = function(_spieler) end

function KasinoKasse.dazu(spieler, gold)
	offeneGewinne[spieler] = (offeneGewinne[spieler] or 0) + gold
end

function KasinoKasse.offen(spieler)
	return offeneGewinne[spieler] or 0
end

function KasinoKasse.nehmen(spieler, gold)
	local offen = offeneGewinne[spieler] or 0
	local genommen = math.min(offen, gold)
	offeneGewinne[spieler] = if offen - genommen > 0 then offen - genommen else nil
	return genommen
end

-- Vorgemerktes Gold wirklich auszahlen
function KasinoKasse.auszahlen(spieler, gold)
	local leaderstats = spieler:FindFirstChild("leaderstats")
	local konto = leaderstats and leaderstats:FindFirstChild("Gold")
	if not konto then
		return
	end
	local betrag = KasinoKasse.nehmen(spieler, gold)
	if betrag > 0 then
		konto.Value += betrag
		Statistik.zaehlen(spieler, "KasinoGewinn", betrag)
	end
end

function KasinoKasse.abschliessen(spieler)
	local ok, fehler = pcall(KasinoKasse.rundeBeenden, spieler)
	if not ok then
		warn("[Kasino] Runde beenden ging nicht: " .. tostring(fehler))
	end
	KasinoKasse.auszahlen(spieler, math.huge)
end

-- Rebirth: Alles Gold ist weg, also auch das, was noch aussteht
function KasinoKasse.verwerfen(spieler)
	offeneGewinne[spieler] = nil
end

return KasinoKasse
