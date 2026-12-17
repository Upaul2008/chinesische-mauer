-- Parzellen: Jeder Spieler auf dem Server bekommt seine eigene Parzelle.
--
-- Eine Parzelle ist ein Streifen quer über die Karte (siehe GameConfig.Parzellen):
--   Westen: eigene Reihe Steinbrüche (Alter Steinbruch, Roter Canyon, Mondberg, Feuerberg)
--           mit eigenem Arbeiterlager
--   Osten:  eigene Mauerspur mit eigener Straße, eigenen Wachtürmen und Meilensteinen
-- Die Stadt in der Mitte mit Werkstatt und Läden teilen sich alle. Jede Parzelle hat zwischen Stadt
-- und Mauer ihre eigene Fabrikhalle (GameConfig.fabrikMitte, Fabrik.server.luau).
--
-- Wer neu auf den Server kommt, bekommt die freie Parzelle mit der kleinsten Nummer.
-- Am Spieler steht sie als Attribut "Parzelle" (1 bis Anzahl), das lesen auch die Clients.
-- Gespeichert wird die Nummer nicht: Mauer, Gruben-Freischaltungen und Mitarbeiter gehören
-- dem Spieler und werden beim nächsten Mal auf der Parzelle aufgebaut, die er dann bekommt.
--
--   local Parzellen = require(script.Parent.Parzellen)
--   Parzellen.von(spieler)       -> Nummer (teilt sofort eine zu, falls noch keine da ist)
--   Parzellen.besitzer(nummer)   -> Spieler oder nil
--   Parzellen.Zugewiesen.Event   (spieler, nummer)
--   Parzellen.Freigegeben.Event  (nummer, spieler)  -- nachdem der Spieler gegangen ist

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local P = GameConfig.Parzellen

local Parzellen = {}
Parzellen.Zugewiesen = Instance.new("BindableEvent")
Parzellen.Freigegeben = Instance.new("BindableEvent")

local besitzer = {} -- [nummer] = spieler
local nummerVon = {} -- [spieler] = nummer

function Parzellen.besitzer(nummer)
	return besitzer[nummer]
end

-- Alle belegten Parzellen: { [nummer] = spieler }
function Parzellen.alle()
	return besitzer
end

function Parzellen.von(spieler)
	local nummer = nummerVon[spieler]
	if nummer then
		return nummer
	end
	if not spieler.Parent then
		return nil
	end
	for i = 1, P.Anzahl do
		if not besitzer[i] then
			besitzer[i] = spieler
			nummerVon[spieler] = i
			spieler:SetAttribute("Parzelle", i)
			Parzellen.Zugewiesen:Fire(spieler, i)
			return i
		end
	end
	-- Alles voll (die Servergröße ist größer als die Zahl der Parzellen)
	warn("[Parzellen] Keine freie Parzelle für " .. spieler.Name)
	task.defer(function()
		spieler:Kick("Dieser Server ist voll (" .. P.Anzahl .. " Baustellen). Bitte probier einen anderen Server.")
	end)
	return nil
end

-- Startpunkt der Parzelle: auf der Straße vor der eigenen Steinbruch-Reihe
function Parzellen.startPunkt(nummer)
	local z = GameConfig.parzelleZ(nummer) + P.ReiheStrasseVersatz
	return Vector3.new(P.SammelStrasseWestX - 24, 0, z)
end

local function freigeben(spieler)
	local nummer = nummerVon[spieler]
	if not nummer then
		return
	end
	nummerVon[spieler] = nil
	besitzer[nummer] = nil
	Parzellen.Freigegeben:Fire(nummer, spieler)
end

local function spielerKommt(spieler)
	Parzellen.von(spieler)
end

Players.PlayerAdded:Connect(spielerKommt)
for _, spieler in Players:GetPlayers() do
	task.spawn(spielerKommt, spieler)
end
Players.PlayerRemoving:Connect(function(spieler)
	-- Erst nach allen anderen PlayerRemoving-Skripten freigeben: Der DataStore sammelt den
	-- Spielstand (auch die Mauer) noch ein, bevor die Mauerspur abgerissen wird.
	task.defer(freigeben, spieler)
end)

return Parzellen
