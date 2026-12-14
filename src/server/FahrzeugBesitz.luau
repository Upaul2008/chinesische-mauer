-- FahrzeugBesitz: Welche Fahrzeuge gehören welchem Spieler?
--
-- Pro Spieler merkt sich dieses Modul:
--   Besitz       = { Handkarren = true, Lastwagen = true, ... }
--   Ausgewaehlt  = das Fahrzeug, das mit V gerufen wird (das zuletzt gekaufte oder gerufene)
--   Ladung       = { Lastwagen = { Rohstein = 30, Granit = 5 }, ... } Steine auf jeder Ladefläche
--                  (bleiben drauf, auch wenn das Fahrzeug weggeschickt wird oder man das Spiel verlässt)
--
-- Benutzt von: Fahrzeuge.server.luau (kaufen, rufen) und DataStore.server.luau (speichern, laden).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local Statistik = require(script.Parent.Statistik) -- zählt mit für Aufträge und Erfolge

local FahrzeugBesitz = {}

local daten = {} -- [spieler] = { Besitz = {}, Ausgewaehlt = nil }

-- Werden von Fahrzeuge.server.luau gesetzt: Daten an den Client schicken / Ladung neu zeigen
FahrzeugBesitz.beiAenderung = nil
FahrzeugBesitz.beiLaden = nil

function FahrzeugBesitz.holen(spieler)
	local d = daten[spieler]
	if not d then
		d = { Besitz = {}, Ausgewaehlt = nil, Ladung = {} }
		daten[spieler] = d
	end
	return d
end

function FahrzeugBesitz.besitzt(spieler, fahrzeugId)
	return FahrzeugBesitz.holen(spieler).Besitz[fahrzeugId] == true
end

-- Steine auf der Ladefläche dieses Fahrzeugs: { Rohstein = 30, ... } (immer eine Tabelle)
function FahrzeugBesitz.ladung(spieler, fahrzeugId)
	local d = FahrzeugBesitz.holen(spieler)
	local ladung = d.Ladung[fahrzeugId]
	if not ladung then
		ladung = {}
		d.Ladung[fahrzeugId] = ladung
	end
	return ladung
end

function FahrzeugBesitz.ladungAnzahl(spieler, fahrzeugId)
	local anzahl = 0
	for _, n in FahrzeugBesitz.ladung(spieler, fahrzeugId) do
		anzahl += n
	end
	return anzahl
end

local function aktualisieren(spieler)
	if FahrzeugBesitz.beiAenderung then
		FahrzeugBesitz.beiAenderung(spieler)
	end
end

local function zahlText(zahl)
	-- 12000 -> "12.000"
	local text = tostring(math.floor(zahl))
	while true do
		local neu, anzahl = text:gsub("^(%d+)(%d%d%d)", "%1.%2")
		text = neu
		if anzahl == 0 then
			break
		end
	end
	return text
end
FahrzeugBesitz.zahlText = zahlText

-- Gibt zurück: ok (true/false), Text für den Hinweis
function FahrzeugBesitz.kaufen(spieler, fahrzeugId)
	local info = GameConfig.fahrzeug(fahrzeugId)
	local gold = spieler:FindFirstChild("leaderstats") and spieler.leaderstats:FindFirstChild("Gold")
	if not info or not gold then
		return false, nil
	end
	local d = FahrzeugBesitz.holen(spieler)
	if d.Besitz[info.Id] then
		return false, "Den " .. info.Name .. " hast du schon."
	end
	if (info.AbLevel or 1) > (spieler:GetAttribute("Level") or 1) then
		return false, info.Name .. " gibt es erst ab Level " .. info.AbLevel .. ". Setz mehr Ziegel in die Mauer!"
	end
	if gold.Value < info.Preis then
		return false, "Zu wenig Gold: " .. info.Name .. " kostet " .. zahlText(info.Preis) .. " Gold."
	end
	gold.Value -= info.Preis
	d.Besitz[info.Id] = true
	d.Ausgewaehlt = info.Id
	aktualisieren(spieler)
	Statistik.zaehlen(spieler, "Fahrzeuge", 1)
	return true, info.Name .. " gekauft! Drück V, um ihn zu rufen."
end

function FahrzeugBesitz.auswaehlen(spieler, fahrzeugId)
	local d = FahrzeugBesitz.holen(spieler)
	if d.Besitz[fahrzeugId] then
		d.Ausgewaehlt = fahrzeugId
	end
end

-- Welches Fahrzeug kommt, wenn man V drückt? Das ausgewählte, sonst das schnellste.
function FahrzeugBesitz.ausgewaehlt(spieler)
	local d = FahrzeugBesitz.holen(spieler)
	if d.Ausgewaehlt and d.Besitz[d.Ausgewaehlt] then
		return d.Ausgewaehlt
	end
	local beste = nil
	for _, info in GameConfig.Fahrzeuge do
		if d.Besitz[info.Id] and (not beste or info.Tempo > beste.Tempo) then
			beste = info
		end
	end
	return beste and beste.Id
end

-- Für den Client: { Besitz = {Id = true}, Ausgewaehlt = Id }
function FahrzeugBesitz.datenFuerClient(spieler)
	local d = FahrzeugBesitz.holen(spieler)
	local besitz = {}
	for id in d.Besitz do
		besitz[id] = true
	end
	local ladung = {}
	for id in d.Besitz do
		ladung[id] = FahrzeugBesitz.ladungAnzahl(spieler, id)
	end
	return { Besitz = besitz, Ausgewaehlt = FahrzeugBesitz.ausgewaehlt(spieler), Ladung = ladung }
end

----------------------------------------------------------------------
-- Speichern und Laden (aufgerufen von DataStore.server.luau)
----------------------------------------------------------------------

-- Ergebnis: { Besitz = {"Handkarren", "Lastwagen"}, Ausgewaehlt = "Lastwagen", Ladung = { Lastwagen = { Rohstein = 30 } } }
function FahrzeugBesitz.speichern(spieler)
	local d = FahrzeugBesitz.holen(spieler)
	local liste = {}
	local ladung = {}
	for _, info in GameConfig.Fahrzeuge do
		if d.Besitz[info.Id] then
			table.insert(liste, info.Id)
			if FahrzeugBesitz.ladungAnzahl(spieler, info.Id) > 0 then
				ladung[info.Id] = table.clone(FahrzeugBesitz.ladung(spieler, info.Id))
			end
		end
	end
	return { Besitz = liste, Ausgewaehlt = d.Ausgewaehlt, Ladung = ladung }
end

function FahrzeugBesitz.laden(spieler, gespeichert)
	if type(gespeichert) ~= "table" then
		aktualisieren(spieler)
		return
	end
	local d = FahrzeugBesitz.holen(spieler)
	if type(gespeichert.Besitz) == "table" then
		for _, id in gespeichert.Besitz do
			if type(id) == "string" and GameConfig.fahrzeug(id) then
				d.Besitz[id] = true
			end
		end
	end
	if type(gespeichert.Ausgewaehlt) == "string" and d.Besitz[gespeichert.Ausgewaehlt] then
		d.Ausgewaehlt = gespeichert.Ausgewaehlt
	end
	if type(gespeichert.Ladung) == "table" then
		for id, steine in gespeichert.Ladung do
			if d.Besitz[id] and type(steine) == "table" then
				local ladung = FahrzeugBesitz.ladung(spieler, id)
				for art, anzahl in steine do
					if type(anzahl) == "number" and anzahl > 0 then
						ladung[art] = (ladung[art] or 0) + math.floor(anzahl)
					end
				end
			end
		end
	end
	if FahrzeugBesitz.beiLaden then
		FahrzeugBesitz.beiLaden(spieler) -- Steine auf ein schon gerufenes Fahrzeug legen
	end
	aktualisieren(spieler)
end

Players.PlayerRemoving:Connect(function(spieler)
	-- Erst nach dem Speichern vergessen (DataStore liest beim Verlassen noch einmal)
	task.delay(5, function()
		daten[spieler] = nil
	end)
end)

return FahrzeugBesitz
