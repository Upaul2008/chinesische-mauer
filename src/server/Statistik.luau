-- Statistik: zählt für jeden Spieler mit, was er im Spiel schon alles gemacht hat
-- (abgebaute Steine, gesetzte Ziegel, verdientes Gold, ...). Tutorial, Aufträge und
-- Erfolge (siehe Ziele.luau) lesen diese Zahlen. Gespeichert wird alles im Spielstand.
--
-- Die Namen der Statistiken stehen oben in src/shared/ZieleConfig.luau.
--
-- Benutzen in einem anderen Server-Skript (eine Zeile reicht):
--   local Statistik = require(script.Parent.Statistik)
--   Statistik.zaehlen(spieler, "Gesetzt", 1)
--
-- Dieses Modul braucht selbst keine anderen Module. So kann es jedes Skript benutzen,
-- ohne dass sich Module gegenseitig brauchen.

local Players = game:GetService("Players")

local Statistik = {}

local werte = {} -- [spieler] = { [Name] = Zahl }

-- Feuert mit (spieler, name, neuerWert), wenn sich eine Zahl ändert
Statistik.Geaendert = Instance.new("BindableEvent")

local function tabelle(spieler)
	local t = werte[spieler]
	if not t then
		t = {}
		werte[spieler] = t
	end
	return t
end

-- menge dazuzählen (Standard 1). Negative oder ungültige Mengen werden ignoriert.
function Statistik.zaehlen(spieler, name, menge)
	menge = menge or 1
	if type(menge) ~= "number" or menge <= 0 or not spieler or not spieler.Parent then
		return
	end
	local t = tabelle(spieler)
	t[name] = (t[name] or 0) + menge
	Statistik.Geaendert:Fire(spieler, name, t[name])
end

function Statistik.wert(spieler, name)
	local t = werte[spieler]
	return t and t[name] or 0
end

-- Für den Spielstand: eine Kopie aller Zahlen
function Statistik.speichern(spieler)
	local kopie = {}
	for name, zahl in tabelle(spieler) do
		kopie[name] = zahl
	end
	return kopie
end

-- Aus dem Spielstand: dazuzählen (falls der Spieler beim Laden schon etwas gemacht hat)
function Statistik.laden(spieler, daten)
	if type(daten) ~= "table" then
		return
	end
	local t = tabelle(spieler)
	for name, zahl in daten do
		if type(name) == "string" and type(zahl) == "number" and zahl > 0 then
			t[name] = (t[name] or 0) + zahl
		end
	end
end

-- Erst etwas später aufräumen: Beim Verlassen muss DataStore die Zahlen noch einsammeln können
Players.PlayerRemoving:Connect(function(spieler)
	task.delay(10, function()
		werte[spieler] = nil
	end)
end)

return Statistik
