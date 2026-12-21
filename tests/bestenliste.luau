--!nocheck
-- Test: Bestenlisten (src/server/Bestenliste.luau).
--   Drei Ehrentafeln stehen (Stadtplatz Gold + Mauer, Kasino), stoßen nirgends an,
--   Zahlen der Spieler landen im OrderedDataStore und auf den Tafeln, Werte werden nie kleiner.
-- Aufruf im Projektordner:  lune run tests/bestenliste
local process = require("@lune/process")
local M = require("./mock")
local Welt = require("./welt")
Welt.konfigAendern = function(G)
	G.Kasino.Spielbar = true -- im echten Spiel aus, hier wird die Spiellogik geprüft
end
local Vector3 = M.Vector3

M.laut = table.find(process.args, "-v") ~= nil

local fehler = 0
local function pruefe(name, ok, info)
	if not ok then
		fehler += 1
	end
	print((if ok then "\27[32m OK \27[0m " else "\27[31mFAIL\27[0m ") .. name .. (if info then "  (" .. tostring(info) .. ")" else ""))
end

local function server(f, ...)
	return M.ausfuehren("server", f, ...)
end

local game, GameConfig = Welt.serverStarten(8)
local anna = Welt.spielerKommt("Anna", 1001, 10)
local Server = game.ServerScriptService.Server
local Bestenliste = M.modul(Server.Bestenliste, "server")
local Statistik = M.modul(Server.Statistik, "server")
M.laufen(3)

-- Tafeln
local ordner = game.Workspace:FindFirstChild("Bestenlisten")
pruefe("Ordner Bestenlisten da", ordner ~= nil)
local tafeln = {}
for _, m in ordner and ordner:GetChildren() or {} do
	tafeln[m:GetAttribute("Liste")] = m
end
pruefe("Tafel Gold steht", tafeln.Gold ~= nil)
pruefe("Tafel Mauer steht", tafeln.Mauer ~= nil)
pruefe("Tafel Kasino steht", tafeln.Kasino ~= nil)

-- Stößt eine Tafel an etwas anderes in der Welt? (Boden und flache Teile zählen nicht)
local function ecken(t)
	local h = t.Size / 2
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local p = t.CFrame:PointToWorldSpace(Vector3.new(sx * h.X, sy * h.Y, sz * h.Z))
				lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
				hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
			end
		end
	end
	return lo, hi
end
local alle = {}
for _, t in game.Workspace:GetDescendants() do
	if t:IsA("BasePart") and not t:IsDescendantOf(ordner) and t.Transparency < 1 then
		local lo, hi = ecken(t)
		if hi.Y > 0.7 then
			table.insert(alle, { t, lo, hi })
		end
	end
end
for id, m in tafeln do
	local stoesst = {}
	for _, t in m:GetDescendants() do
		if t:IsA("BasePart") then
			local lo, hi = ecken(t)
			for _, a in alle do
				if lo.X < a[3].X - 0.05 and hi.X > a[2].X + 0.05 and lo.Y < a[3].Y - 0.05 and hi.Y > a[2].Y + 0.05 and lo.Z < a[3].Z - 0.05 and hi.Z > a[2].Z + 0.05 then
					stoesst[t.Name .. " -> " .. a[1]:GetFullName() .. string.format(" [%.1f..%.1f, %.1f..%.1f, %.1f..%.1f]", a[2].X, a[3].X, a[2].Y, a[3].Y, a[2].Z, a[3].Z)] = true
				end
			end
		end
	end
	local namen = {}
	for n in stoesst do
		table.insert(namen, n)
	end
	pruefe("Tafel " .. id .. " stößt nirgends an", #namen == 0, table.concat(namen, "\n    "):sub(1, 3000))
end

-- Werte
server(function()
	Statistik.zaehlen(anna, "GoldVerdient", 12345)
	Statistik.zaehlen(anna, "Gesetzt", 480) -- ein ganzer Abschnitt
	Bestenliste.kasinoGewinn(anna, 700)
	Bestenliste.kasinoGewinn(anna, -50) -- verloren: zählt nicht
	Bestenliste.kasinoGewinn(anna, 300) -- kleiner: Rekord bleibt
end)
pruefe("Gold-Wert", Bestenliste.wert(anna, "Gold") == 12345, Bestenliste.wert(anna, "Gold"))
local meterAbschnitt = GameConfig.MauerStrecke.LaengeInZiegeln * GameConfig.ZiegelGroesse.Z * GameConfig.MauerStrecke.MeterProStud
pruefe("Mauer-Wert = ein Abschnitt in Metern", Bestenliste.wert(anna, "Mauer") == meterAbschnitt, Bestenliste.wert(anna, "Mauer"))
pruefe("Kasino-Rekord 700", Bestenliste.wert(anna, "Kasino") == 700)

-- Tafel zeigt Anna gleich (ohne auf den Speicher zu warten)
M.laufen(GameConfig.Bestenliste.TafelSekunden + 1)
local function tafelTexte(m)
	local t = {}
	for _, l in m:GetDescendants() do
		if l:IsA("TextLabel") then
			table.insert(t, l.Text)
		end
	end
	return table.concat(t, " | ")
end
pruefe("Gold-Tafel zeigt Anna", tafelTexte(tafeln.Gold):find("Anna") ~= nil)
pruefe("Gold-Tafel zeigt 12.345 Gold", tafelTexte(tafeln.Gold):find("12.345 Gold", 1, true) ~= nil)
pruefe("Kasino-Tafel zeigt 700 Gold", tafelTexte(tafeln.Kasino):find("700 Gold", 1, true) ~= nil)

-- Kasino-Spiel über das echte Remote: ein Gewinn landet in der Liste
local kasinoTisch
for _, t in game:GetService("CollectionService"):GetTagged(GameConfig.Tags.Kasino) do
	if t:GetAttribute("Spiel") == "Muenze" then
		kasinoTisch = t
	end
end
pruefe("Münzwurf-Tisch gefunden", kasinoTisch ~= nil)
local spielen = game.ReplicatedStorage.Remotes:FindFirstChild(GameConfig.Remotes.KasinoSpielen or "KasinoSpielen")
pruefe("Kasino-Remote gefunden", spielen ~= nil)
if kasinoTisch and spielen then
	anna.Character.HumanoidRootPart.CFrame = M.CFrame.new(kasinoTisch.Position + Vector3.new(0, 2, -3))
	anna.leaderstats.Gold.Value = 1e7
	local einsatz = 1000 -- Einsatz ist frei wählbar (ab GameConfig.Kasino.MinEinsatz)
	local vorher = Bestenliste.wert(anna, "Kasino")
	local gewonnen = false
	for _ = 1, 40 do
		local gold = anna.leaderstats.Gold.Value
		M.ausfuehren("client", function()
			spielen:FireServer("Muenze", einsatz, "Kopf")
		end)
		M.laufen(GameConfig.Kasino.Muenze.Dauer + 0.5)
		if anna.leaderstats.Gold.Value > gold then
			gewonnen = true
			break
		end
	end
	local erwartet = math.floor(einsatz * GameConfig.Kasino.Muenze.Gewinn + 0.5) - einsatz
	pruefe("Münzwurf gewonnen", gewonnen)
	pruefe("Gewinn steht als Kasino-Rekord", Bestenliste.wert(anna, "Kasino") == math.max(vorher, erwartet), Bestenliste.wert(anna, "Kasino") .. " / " .. erwartet)
end

-- Zweiter Spieler, dann Speicher abwarten (Schreiben alle 120 s, Lesen alle 60 s)
local bernd = Welt.spielerKommt("Bernd", 1002, 10)
server(function()
	Statistik.zaehlen(bernd, "GoldVerdient", 99999)
end)
M.laufen(GameConfig.Bestenliste.SchreibenSekunden + GameConfig.Bestenliste.LesenSekunden + 10)
local goldSpeicher = M.datenspeicher["ordered_" .. GameConfig.speicherName("Bestenliste_Gold")] or {}
pruefe("Gold von Anna im Speicher", goldSpeicher["1001"] == "12345", goldSpeicher["1001"])
pruefe("Gold von Bernd im Speicher", goldSpeicher["1002"] == "99999", goldSpeicher["1002"])
local text = tafelTexte(tafeln.Gold)
local a, b = text:find("Bernd"), text:find("Anna")
pruefe("Bernd steht vor Anna", a and b and a < b)
pruefe("Fußzeile: alle Server", text:find("Alle Server", 1, true) ~= nil, text:sub(-80))

-- Wert wird nie kleiner: kleinerer Wert überschreibt nichts
M.datenspeicher["ordered_" .. GameConfig.speicherName("Bestenliste_Gold")]["1001"] = "50000000"
server(function()
	Statistik.zaehlen(anna, "GoldVerdient", 1)
	Bestenliste.jetztAktualisieren()
end)
M.laufen(2)
pruefe("Höherer gespeicherter Wert bleibt", goldSpeicher["1001"] == "50000000", goldSpeicher["1001"])
pruefe("Tafel zeigt 50 Mio.", tafelTexte(tafeln.Gold):find("50 Mio. Gold", 1, true) ~= nil)
pruefe("Zahlen: 1.234.567 -> 1,2 Mio.", Bestenliste.zahlText(1234567) == "1,2 Mio.", Bestenliste.zahlText(1234567))
pruefe("Zahlen: 98765 -> 98.765", Bestenliste.zahlText(98765) == "98.765")

-- Beim Verlassen wird geschrieben
server(function()
	Statistik.zaehlen(bernd, "Gesetzt", 48)
end)
M.spielerWeg(bernd)
M.laufen(3)
local mauerSpeicher = M.datenspeicher["ordered_" .. GameConfig.speicherName("Bestenliste_Mauer")] or {}
pruefe("Mauer von Bernd beim Verlassen gespeichert", tonumber(mauerSpeicher["1002"] or "0") > 0, mauerSpeicher["1002"])

print(if fehler == 0 then "Alle Prüfungen OK" else fehler .. " Prüfungen fehlgeschlagen")
local code = require("./bericht").ausgeben()
process.exit(if fehler > 0 then 1 else code)
