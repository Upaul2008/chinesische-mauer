--!nocheck
-- Test: Wagen (Fahrzeuge) und Postkutsche
--   Wagenhändler groß genug, Podeste überlappen nicht
--   Kaufen, Wagen-Upgrade nur beim Händler, Rufen
--   Kollisionsgruppen: Wagen und Spieler stoßen nicht zusammen
--   Geparkter Wagen ist festgemacht (rutscht beim Beladen nicht weg), Beladen geht schnell
--   Postkutsche ist gebaut
-- Aufruf im Projektordner:  lune run tests/fahrzeuge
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
	print((if ok then "\27[32m OK \27[0m " else "\27[31mFAIL\27[0m ") .. name .. (if info then "  (" .. tostring(info) .. ")" else ""))
end
local aktionRemote
local function server(f, ...)
	return M.ausfuehren("server", f, ...)
end
local function client(f, ...)
	return M.ausfuehren("client", f, ...)
end
local function senden(...)
	local args = table.pack(...)
	client(function()
		aktionRemote():FireServer(table.unpack(args, 1, args.n))
	end)
end
local function hinstellen(spieler, pos)
	spieler.Character.HumanoidRootPart.CFrame = CFrame.new(pos)
end

local game, GameConfig = Welt.serverStarten(8)
local spieler = Welt.spielerKommt("Fahrer", 777, 15)
local Server = game.ServerScriptService.Server
local Fortschritt = M.modul(Server.Fortschritt, "server")
local FahrzeugBesitz = M.modul(Server.FahrzeugBesitz, "server")
local remotes = game.ReplicatedStorage:FindFirstChild("Remotes")
local aktion = remotes:FindFirstChild(GameConfig.Fahren.RemoteAktion)
aktionRemote = function()
	return aktion
end
local gold = spieler.leaderstats.Gold

----------------------------------------------------------------------
-- Wagenhändler
----------------------------------------------------------------------
local laeden = game.Workspace:FindFirstChild("Laeden", true)
local haendler = laeden and laeden:FindFirstChild("Fahrzeuge")
pruefe("Wagenhändler steht", haendler ~= nil)
local _, groesse = haendler:GetBoundingBox()
pruefe("Wagenhändler ist groß (ganzer Block)", math.min(groesse.X, groesse.Z) >= 60, string.format("%.0f x %.0f", groesse.X, groesse.Z))

local podeste = {}
for _, t in haendler:GetDescendants() do
	if t.Name == "Sockel" and t:IsA("BasePart") and t.Size.X > 4 then
		table.insert(podeste, t)
	end
end
pruefe("Ein Podest pro Wagen", #podeste == #GameConfig.Fahrzeuge, #podeste .. " Podeste")
local ueberlapp = 0
for i = 1, #podeste do
	for j = i + 1, #podeste do
		local a, b = podeste[i], podeste[j]
		local d = a.Position - b.Position
		if math.abs(d.X) < (a.Size.X + b.Size.X) / 2 and math.abs(d.Z) < (a.Size.Z + b.Size.Z) / 2 then
			ueberlapp += 1
		end
	end
end
pruefe("Podeste überlappen sich nicht", ueberlapp == 0, ueberlapp .. " Überlappungen")

-- Liegen alle Wagen (mit Tieren) innerhalb der Halle?
local hallenMitte, hallenGroesse = haendler:GetBoundingBox()
local draussen = 0
for _, t in haendler:GetDescendants() do
	if t.Name == "Auslage" and t:IsA("Model") then
		local m, g = t:GetBoundingBox()
		local lokal = hallenMitte:PointToObjectSpace(m.Position)
		if math.abs(lokal.X) + g.X / 2 > hallenGroesse.X / 2 or math.abs(lokal.Z) + g.Z / 2 > hallenGroesse.Z / 2 then
			draussen += 1
		end
	end
end
pruefe("Alle Wagen passen in die Halle", draussen == 0, draussen .. " ragen hinaus")

----------------------------------------------------------------------
-- Kaufen und Upgrade beim Händler
----------------------------------------------------------------------
local Statistik = M.modul(Server.Statistik, "server")
server(function()
	gold.Value += 100000
	Statistik.zaehlen(spieler, "Gesetzt", 2000) -- ein paar Level, damit die Upgrades frei sind
	Fortschritt.aktualisieren(spieler)
end)
local theke
for _, t in haendler:GetDescendants() do
	if t.Name == "Eingang" then
		theke = t
	end
end
hinstellen(spieler, theke.Position)
M.laufen(0.5)
senden("Kaufen", "Handkarren")
M.laufen(1)
pruefe("Eselskarren gekauft", FahrzeugBesitz.besitzt(spieler, "Handkarren"))

senden("Upgrade", "Raeder")
M.laufen(1)
local stufen = Fortschritt.holen(spieler).Upgrades
pruefe("Upgrade 'Eisenbeschlagene Räder' beim Händler gekauft", (stufen.Raeder or 0) == 1, tostring(stufen.Raeder))
pruefe("FahrAnzugFaktor steigt", (spieler:GetAttribute("FahrAnzugFaktor") or 1) > 1, tostring(spieler:GetAttribute("FahrAnzugFaktor")))

hinstellen(spieler, Vector3.new(-300, 3, 30))
M.laufen(0.5)
senden("Upgrade", "Laderaum")
M.laufen(1)
pruefe("Upgrade weit weg vom Händler geht nicht", (stufen.Laderaum or 0) == 0, tostring(stufen.Laderaum))
local upgradesLaden = false
for _, upgrade in GameConfig.Upgrades do
	if (upgrade.Id == "Laderaum" or upgrade.Id == "Motor" or upgrade.Id == "Raeder") and upgrade.Station ~= "Wagenhaendler" then
		upgradesLaden = true
	end
end
pruefe("Wagen-Upgrades nicht im Upgrades-Laden", not upgradesLaden)

----------------------------------------------------------------------
-- Rufen, Kollision, Festmachen, Beladen
----------------------------------------------------------------------
hinstellen(spieler, Vector3.new(-300, 3, 0))
M.laufen(0.5)
senden("Rufen", "Handkarren")
M.laufen(3)
local ordner = game.Workspace:FindFirstChild("Fahrzeuge")
local wagen = ordner and ordner:GetChildren()[1]
pruefe("Wagen gerufen", wagen ~= nil)

local falscheGruppe = 0
for _, t in wagen:GetDescendants() do
	if t:IsA("BasePart") and t.CollisionGroup ~= GameConfig.Kollision.Fahrzeuge then
		falscheGruppe += 1
	end
end
pruefe("Alle Wagenteile in Kollisionsgruppe 'Fahrzeuge'", falscheGruppe == 0, falscheGruppe .. " Teile falsch")
local figurFalsch = 0
for _, t in spieler.Character:GetDescendants() do
	if t:IsA("BasePart") and t.CollisionGroup ~= GameConfig.Kollision.Spieler then
		figurFalsch += 1
	end
end
pruefe("Spielfigur in Kollisionsgruppe 'Spieler'", figurFalsch == 0, figurFalsch .. " Teile falsch")

local beine, raeder = 0, 0
for _, t in wagen:GetDescendants() do
	if t:IsA("Motor6D") then
		if t.Name == "Beingelenk" then
			beine += 1
		elseif t.Name == "Radgelenk" then
			raeder += 1
		end
	end
end
pruefe("Esel hat 4 Beine, Karren 2 Räder", beine == 4 and raeder == 2, beine .. " Beine, " .. raeder .. " Räder")

M.laufen(2)
pruefe("Geparkter Wagen ist festgemacht", wagen.PrimaryPart.Anchored == true)

local rohstein = spieler.Inventar:FindFirstChild(GameConfig.Steinarten[1].Id)
server(function()
	rohstein.Value = 15
end)
local kante = wagen:FindFirstChild("Ladekante")
hinstellen(spieler, kante.Position + Vector3.new(0, 0, 3))
M.laufen(0.6)
local start = os.clock()
local vorher = wagen.PrimaryPart.CFrame
server(function()
	kante.Laden.Triggered:Fire(spieler)
end)
M.laufen(GameConfig.Beladen.DauerMax + 1)
local geladen = FahrzeugBesitz.ladungAnzahl(spieler, "Handkarren")
pruefe("Beladen schnell fertig", geladen == 15, geladen .. " Steine geladen in " .. (GameConfig.Beladen.DauerMax + 1) .. " s")
pruefe("Wagen hat sich beim Beladen nicht bewegt", (wagen.PrimaryPart.Position - vorher.Position).Magnitude < 0.01)
local _ = start

----------------------------------------------------------------------
-- Postkutsche
----------------------------------------------------------------------
local linie = game.Workspace:FindFirstChild("Linienbus")
local kutsche = linie and linie:FindFirstChild("Postkutsche")
pruefe("Postkutsche fährt", kutsche ~= nil and kutsche:FindFirstChild("Boden") ~= nil)
local sitze = 0
for _, t in kutsche:GetChildren() do
	if t:IsA("Seat") then
		sitze += 1
	end
end
pruefe("Postkutsche hat Sitzplätze", sitze >= 6, sitze .. " Sitze")

print()
print(if fehler == 0 then "Alle Prüfungen OK" else fehler .. " Prüfungen fehlgeschlagen")
process.exit(if fehler == 0 then 0 else 1)
