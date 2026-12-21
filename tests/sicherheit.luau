--!nocheck
-- Test: Der Server lässt sich von falschen Eingaben nicht austricksen.
-- Aufruf im Projektordner:  lune run tests/sicherheit
local process = require("@lune/process")
local M = require("./mock")
local Welt = require("./welt")
local Vector3, CFrame = M.Vector3, M.CFrame

M.laut = table.find(process.args, "-v") ~= nil

local fehler = 0
local function pruefe(name, ok, info)
	if not ok then
		fehler += 1
	end
	print((if ok then "\27[32m OK \27[0m " else "\27[31mFAIL\27[0m ") .. name .. (if info ~= nil then "  (" .. tostring(info) .. ")" else ""))
end
local NAN = 0 / 0

local game, GameConfig = Welt.serverStarten(3)
local function kommt(name, userId) -- ohne Client-Skripte: hier zählt nur der Server
	local spieler = M.spielerHinzu(name, userId)
	M.figurBauen(spieler)
	M.laufen(6)
	return spieler
end
local s = kommt("Anna", 1)
local Server = game.ServerScriptService.Server
local Fortschritt = M.modul(Server.Fortschritt, "server")
local Automatik = M.modul(Server.Automatik, "server")
local gold = s.leaderstats.Gold
local remotes = game.ReplicatedStorage.Remotes
local function senden(name, ...)
	local args = table.pack(...)
	M.ausfuehren("client", function()
		remotes[name]:FireServer(table.unpack(args, 1, args.n))
	end)
	M.laufen(0.5)
end
local function hin(pos)
	s.Character.HumanoidRootPart.CFrame = CFrame.new(pos)
end
local function zumLaden(id)
	for _, teil in game:GetService("CollectionService"):GetTagged(GameConfig.Tags.Laden) do
		if teil:GetAttribute("LadenId") == id then
			hin(teil.Position + Vector3.new(0, 0, 2))
			return
		end
	end
end
local R = GameConfig.Remotes

print("\n1. Läden")
zumLaden("Werkzeuge")
gold.Value = 1000
for _, text in { "nan", "-nan", "inf", "-5", "0", "101", "abc" } do
	senden(R.LadenAktion, "DynamitKaufen", text)
	pruefe("Dynamit kaufen: \"" .. text .. "\" wird abgelehnt", gold.Value == 1000 and Fortschritt.holen(s).Werkzeuge.Dynamit == 0, gold.Value .. " Gold")
end
senden(R.LadenAktion, "DynamitKaufen", "5")
pruefe("Dynamit kaufen: \"5\" geht", Fortschritt.holen(s).Werkzeuge.Dynamit == 5 and gold.Value == 1000 - 5 * GameConfig.Dynamit.Preis, gold.Value .. " Gold")
zumLaden("Upgrades")
gold.Value = 1e6
senden(R.LadenAktion, "UpgradeKaufen", "Steinlager")
pruefe("Lager-Upgrade geht nicht im Upgrades-Laden", (Fortschritt.holen(s).Upgrades.Steinlager or 0) == 0)
senden(R.LadenAktion, "UpgradeKaufen", "Rucksack")
pruefe("Normales Upgrade geht dort", Fortschritt.holen(s).Upgrades.Rucksack == 1)

print("\n2. Fabrik")
local d = Automatik.holen(s)
local parzelle = s:GetAttribute("Parzelle")
M.ausfuehren("server", function()
	Fortschritt.holen(s).Skilltree.Gelernt[GameConfig.Fabrik.BrauchtFaehigkeit] = true
	Fortschritt.aktualisieren(s)
end)
hin(GameConfig.fabrikMitte(parzelle) + Vector3.new(0, 3, 0))
gold.Value = GameConfig.Fabrik.Preis
senden(R.AutomatikAktion, "FabrikKaufen")
pruefe("Fabrik gekauft", d.Fabrik.Gekauft == true and gold.Value == 0)
senden(R.AutomatikAktion, "MaschineKaufen", "Generator", NAN)
pruefe("Maschine mit NaN gibt nichts umsonst", (d.Fabrik.Besitz.Generator or 0) == 0, d.Fabrik.Besitz.Generator)
senden(R.AutomatikAktion, "ModulKaufen", "Sparer", NAN)
pruefe("Modul mit NaN gibt nichts umsonst", (d.Fabrik.Module.Sparer or 0) == 0, d.Fabrik.Module.Sparer)
for _, v in { { NAN, 1, 0 }, { 1, NAN, 0 }, { 1, 1, NAN }, { math.huge, 1, 0 }, { 1, 1, math.huge }, { -1, 1, 0 }, { "1", 1, 0 } } do
	senden(R.AutomatikAktion, "Platzieren", "Band", v[1], v[2], v[3])
end
pruefe("Platzieren mit kaputten Zahlen wird abgelehnt", #d.Fabrik.Platziert == 0, #d.Fabrik.Platziert)

-- Glücksmodul: Ofen verdoppelt, dann läuft die halbfertige Palette zurück ins Lager
M.ausfuehren("server", function()
	d.Fabrik.Besitz = { Ofen = 1, Band = 10, Generator = 1 }
	d.Fabrik.Module = { Glueck = 2 }
	d.Fabrik.Platziert = { { "Generator", 1, 1, 0 }, { "Ofen", 1, GameConfig.Fabrik.Reihe, 0, "Glueck,Glueck" } }
	for x = 2, GameConfig.Fabrik.Breite do
		table.insert(d.Fabrik.Platziert, { "Band", x, GameConfig.Fabrik.Reihe, 0 })
	end
	d.Fabriklager = { Rohstein = 100 }
	Automatik.NeuAufbauen:Fire(s)
end)
M.laufen(300)
local summe = Automatik.summe(d.Fabriklager) + Automatik.summe(Automatik.palettenAufBand(s))
pruefe("Glücksmodul: aus 100 Steinen werden nie mehr Steine", summe <= 100 and summe > 90, summe)

local gebaut = 0
local function alleFelder()
	d.Fabrik.Besitz.Band = 500
	d.Fabrik.Ausbau = #GameConfig.Fabrik.Ausbau.Preise
	d.Fabrik.Platziert = {}
	Automatik.NeuAufbauen:Fire(s)
	for x = 1, GameConfig.Fabrik.Breite do
		for z = 1, GameConfig.Fabrik.Tiefe do
			gebaut += 1
			remotes[R.AutomatikAktion].OnServerEvent:Fire(s, "Platzieren", "Band", x, z, 0)
		end
	end
end
M.laufen(10)
M.ausfuehren("server", alleFelder)
M.laufen(1)
pruefe("Baumodus: die ganze Halle auf einmal aufstellen geht noch", #d.Fabrik.Platziert == gebaut, #d.Fabrik.Platziert .. " von " .. gebaut)

print("\n3. Gruben")
local bruch = GameConfig.Steinbrueche[1]
local function leitern()
	local n = 0
	for _, t in game.Workspace:GetDescendants() do
		if t.Name == "Leiter_Anna" then
			n += 1
		end
	end
	return n
end
hin(GameConfig.bruchMitte(bruch, parzelle + 1) + Vector3.new(0, -20, 0))
senden(GameConfig.Leiter.Remote)
pruefe("Keine Leiter in einer fremden Grube", leitern() == 0)
hin(GameConfig.bruchMitte(bruch, parzelle) + Vector3.new(0, -20, 0))
senden(GameConfig.Leiter.Remote)
pruefe("Leiter in der eigenen Grube geht", leitern() == 1)

print("\n4. Rebirth mit offener Kasino-Runde")
local Kasse = M.modul(Server.KasinoKasse, "server")
Kasse.dazu(s, 5000)
gold.Value = 0
M.ausfuehren("server", function()
	Fortschritt.rebirth(s, 0)
end)
M.laufen(1)
Kasse.auszahlen(s, 5000)
pruefe("Kasino-Gold überlebt den Rebirth nicht", gold.Value == 0, gold.Value)

-- Kasino abgeschaltet: keine Knöpfe, kein Einsatz
local knoepfe, tisch = 0, nil
for _, platz in game:GetService("CollectionService"):GetTagged(GameConfig.Tags.Kasino) do
	knoepfe += if platz:FindFirstChild("Spielen") then 1 else 0
	tisch = if platz:GetAttribute("Spiel") == "Muenze" then platz else tisch
end
hin(tisch.Position + Vector3.new(0, 0, 2))
gold.Value = 5000
senden(R.KasinoSpielen, "Muenze", 1000, "Kopf")
senden(R.KasinoSpielen, "Blackjack", 1000, "Austeilen")
pruefe("Kasino ist aus: keine Knöpfe und kein Einsatz", GameConfig.Kasino.Spielbar == false and knoepfe == 0 and gold.Value == 5000, gold.Value)

print("\n5. Solange der Spielstand lädt, geht kein Kauf")
s:SetAttribute("SpielstandLaedt", true)
zumLaden("Upgrades")
gold.Value = 1e6
senden(R.LadenAktion, "UpgradeKaufen", "Schuhe")
pruefe("Kauf wird abgelehnt", (Fortschritt.holen(s).Upgrades.Schuhe or 0) == 0 and gold.Value == 1e6)
s:SetAttribute("SpielstandLaedt", nil)
senden(R.LadenAktion, "UpgradeKaufen", "Schuhe")
pruefe("Danach geht er", Fortschritt.holen(s).Upgrades.Schuhe == 1)

print()
print(if fehler == 0 then "Alle Prüfungen OK" else fehler .. " Prüfungen fehlgeschlagen")
local code = require("./bericht").ausgeben()
process.exit(if fehler > 0 then 1 else code)
