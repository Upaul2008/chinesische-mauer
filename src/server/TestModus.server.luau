-- TestModus (Server): das Cheat-Fenster zum schnellen Ausprobieren aller Spielfunktionen.
--
-- Was hier passiert:
--   1. Der Server prüft für jeden Spieler, ob er cheaten darf (siehe TestModusConfig):
--      in Studio immer, im echten Spiel nur der Besitzer des Spiels.
--      Wer darf, bekommt das Attribut "TestModus" = true. Nur dann zeigt der Client
--      den Knopf und das Fenster (src/client/TestModus.client.luau).
--   2. Die Befehle melden sich in TestBefehle.luau an:
--        TestBefehleKern.luau     Gold, Werkzeuge, Skilltree, Mauer, Teleport, Spielstand, ...
--        TestBefehleExtras.luau   Befehle für Funktionen aus anderen Zweigen (Steinbrüche,
--                                 Prestige, Wetter, Aufträge, Fabrik). Die erscheinen nur,
--                                 wenn es die Funktion im Spiel schon gibt.
--   3. Der Client fragt nach der Liste und schickt "Ausfuehren" mit Befehl, Zahl und Option.
--      Der Server prüft bei JEDEM Befehl noch einmal, ob der Spieler darf.
--
-- Schalter (An/Aus) sind Spieler-Attribute, z. B. "TestTurbo". Damit sie wirken, rechnet
-- dieses Skript nach Fortschritt.aktualisieren ein paar Werte um (siehe testWerteSetzen).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(ReplicatedStorage.Shared.GameConfig)
local TestModusConfig = require(ReplicatedStorage.Shared.TestModusConfig)
local Fortschritt = require(script.Parent.Fortschritt)
local TestBefehle = require(script.Parent.TestBefehle)

----------------------------------------------------------------------
-- Wer darf cheaten?
----------------------------------------------------------------------

local function darfCheaten(spieler)
	if RunService:IsStudio() then
		return TestModusConfig.InStudio == true
	end
	if table.find(TestModusConfig.ExtraSpieler, spieler.UserId) then
		return true
	end
	if not TestModusConfig.ImEchtenSpiel then
		return false
	end
	if game.CreatorType == Enum.CreatorType.User then
		return spieler.UserId == game.CreatorId
	elseif game.CreatorType == Enum.CreatorType.Group then
		local ok, rang = pcall(function()
			return spieler:GetRankInGroup(game.CreatorId)
		end)
		return ok and rang == 255 -- 255 = Besitzer der Gruppe
	end
	return false
end

local darf = {} -- [spieler] = true

local function spielerKommt(spieler)
	if darfCheaten(spieler) then
		darf[spieler] = true
		spieler:SetAttribute("TestModus", true)
		print("[TestModus] " .. spieler.Name .. " darf den Test-Modus benutzen (Taste P)")
	end
end

Players.PlayerAdded:Connect(spielerKommt)
for _, spieler in Players:GetPlayers() do
	task.spawn(spielerKommt, spieler)
end
Players.PlayerRemoving:Connect(function(spieler)
	darf[spieler] = nil
end)

----------------------------------------------------------------------
-- Schalter wirken lassen: nach jedem Neuberechnen ein paar Werte überschreiben
----------------------------------------------------------------------

local function testWerteSetzen(spieler)
	if not darf[spieler] then
		return
	end
	-- Turbo-Werkstatt: alle Schritte in der Werkstatt fast sofort, Ziegel setzen sofort
	if spieler:GetAttribute("TestTurbo") then
		spieler:SetAttribute("ZeitProStein", 0.1)
		spieler:SetAttribute("ZeitProZiegel", 0.02)
		spieler:SetAttribute("TempoSchmelzen", 0.01)
		spieler:SetAttribute("TempoFormen", 0.01)
		spieler:SetAttribute("TempoAbkuehlen", 0.01)
		spieler:SetAttribute("TempoVeredeln", 0.01)
		spieler:SetAttribute("Blasebalg", 50)
	end
	-- Super-Graben: viel größere Krater, fast keine Wartezeit, weiter weg klicken
	if spieler:GetAttribute("TestSuperGraben") then
		local radius = (spieler:GetAttribute("Radius") or GameConfig.Abbau.Radius) * 2.5
		spieler:SetAttribute("Radius", radius)
		spieler:SetAttribute("Kraft", (radius / GameConfig.Abbau.Radius) ^ 3)
		spieler:SetAttribute("Abklingzeit", 0.08)
		spieler:SetAttribute("Reichweite", (spieler:GetAttribute("Reichweite") or 30) * 3)
	end
	if spieler:GetAttribute("TestUnendlichTragen") then
		spieler:SetAttribute("Tragkraft", 999999)
	end
	if spieler:GetAttribute("TestKeineAbnutzung") then
		spieler:SetAttribute("Abnutzung", 0)
	end
	if spieler:GetAttribute("TestGoldMal10") then
		spieler:SetAttribute("GoldFaktor", (spieler:GetAttribute("GoldFaktor") or 1) * 10)
	end
end

local originalAktualisieren = Fortschritt.aktualisieren
Fortschritt.aktualisieren = function(spieler, ...)
	originalAktualisieren(spieler, ...)
	if spieler.Parent then
		testWerteSetzen(spieler)
	end
end

----------------------------------------------------------------------
-- Befehle anmelden
----------------------------------------------------------------------

require(script.Parent.TestBefehleKern)
require(script.Parent.TestBefehleExtras)

-- "ALLES freischalten": führt alle Befehle mit "Alles = Zahl" nacheinander aus
TestBefehle.neu({
	Id = "AllesFreischalten",
	Kategorie = "Schnell",
	Name = "ALLES freischalten",
	Text = "Viel Gold, alle Werkzeuge ganz verbessert, alle Upgrades, alle Fähigkeiten, alle Fahrzeuge, Steinbrüche, Fabrik, ...",
	Ausfuehren = function(spieler)
		local reihe = {}
		for _, befehl in TestBefehle.alle() do
			if befehl.Alles then
				table.insert(reihe, befehl)
			end
		end
		table.sort(reihe, function(a, b)
			return a.Alles < b.Alles
		end)
		local fehler = 0
		for _, befehl in reihe do
			local ok, grund = pcall(befehl.Ausfuehren, spieler, befehl.Zahl, nil)
			if not ok then
				fehler += 1
				warn("[TestModus] " .. befehl.Id .. " ging schief: " .. tostring(grund))
			end
		end
		Fortschritt.aktualisieren(spieler)
		if fehler > 0 then
			return "Fast alles freigeschaltet (" .. fehler .. " Befehle gingen schief, siehe Ausgabe-Fenster)."
		end
		return "Alles freigeschaltet! (" .. #reihe .. " Befehle)"
	end,
})

----------------------------------------------------------------------
-- Nachrichten vom Client
----------------------------------------------------------------------

local remotesOrdner = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesOrdner then
	remotesOrdner = Instance.new("Folder")
	remotesOrdner.Name = "Remotes"
	remotesOrdner.Parent = ReplicatedStorage
end

local remote = Instance.new("RemoteFunction")
remote.Name = TestModusConfig.Remote
remote.Parent = remotesOrdner

-- Was der Client über einen Befehl wissen muss (ohne die Funktion)
local function fuerClient(spieler, befehl)
	local optionen = befehl.Optionen
	if type(optionen) == "function" then
		local ok, ergebnis = pcall(optionen, spieler)
		optionen = if ok then ergebnis else nil
	end
	return {
		Id = befehl.Id,
		Kategorie = befehl.Kategorie,
		Name = befehl.Name or befehl.Id,
		Text = befehl.Text,
		Zahl = befehl.Zahl,
		Optionen = optionen,
		Schalter = befehl.Schalter,
		Gefaehrlich = befehl.Gefaehrlich,
	}
end

local function zahlPruefen(zahl)
	zahl = tonumber(zahl)
	if not zahl or zahl ~= zahl or zahl == math.huge or zahl == -math.huge then
		return nil
	end
	return math.clamp(math.floor(zahl), -1e12, 1e12)
end

local letzterBefehl = {} -- [spieler] = os.clock(): nicht mehr als 20 Befehle pro Sekunde

remote.OnServerInvoke = function(spieler, was, id, zahl, optionId)
	if not darf[spieler] then
		return false, "Der Test-Modus ist für dich nicht freigeschaltet."
	end

	if was == "Liste" then
		local befehle = {}
		for _, befehl in TestBefehle.alle() do
			table.insert(befehle, fuerClient(spieler, befehl))
		end
		return true, befehle, TestBefehle.KATEGORIEN
	end

	if was ~= "Ausfuehren" or type(id) ~= "string" then
		return false, "Unbekannte Anfrage."
	end
	local befehl = TestBefehle.holen(id)
	if not befehl then
		return false, "Diesen Befehl gibt es nicht."
	end
	local jetzt = os.clock()
	if letzterBefehl[spieler] and jetzt - letzterBefehl[spieler] < 0.05 then
		return false, "Langsam!"
	end
	letzterBefehl[spieler] = jetzt

	zahl = zahlPruefen(zahl) or befehl.Zahl
	if type(optionId) ~= "string" then
		optionId = nil
	end

	local ok, text
	if befehl.Schalter then
		local an = not spieler:GetAttribute(befehl.Schalter)
		spieler:SetAttribute(befehl.Schalter, if an then true else nil)
		if befehl.Ausfuehren then
			ok, text = pcall(befehl.Ausfuehren, spieler, an, optionId)
		else
			ok = true
		end
		Fortschritt.aktualisieren(spieler)
		if ok and not text then
			text = (befehl.Name or befehl.Id) .. ": " .. (if an then "AN" else "aus")
		end
	else
		ok, text = pcall(befehl.Ausfuehren, spieler, zahl, optionId)
	end

	if not ok then
		warn("[TestModus] Fehler bei " .. id .. ": " .. tostring(text))
		return false, "Das ging schief: " .. tostring(text)
	end
	print("[TestModus] " .. spieler.Name .. ": " .. id .. " -> " .. tostring(text))
	return true, text or "Erledigt."
end

print("[TestModus] bereit (" .. #TestBefehle.alle() .. " Befehle)")
