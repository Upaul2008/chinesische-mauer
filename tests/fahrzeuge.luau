--!nocheck
-- Test: Wagen (Fahrzeuge) und Postkutsche
--   Wagenhändler groß genug, Podeste überlappen nicht
--   Kaufen, Wagen-Upgrade nur beim Händler, Rufen
--   Kollisionsgruppen: Wagen und Spieler stoßen nicht zusammen
--   Geparkter Wagen ist festgemacht (rutscht beim Beladen nicht weg), Beladen geht schnell
--   Einsteigen: Wagen steht danach gerade, gleiche Richtung, Figur wiegt nichts
--   Büsche und Blumenkübel halten keine Wagen auf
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
-- Einsteigen: Wagen steht danach gerade (nicht schief, nicht im Boden), gleiche Richtung
----------------------------------------------------------------------
local fahrgestell = wagen.PrimaryPart
local gerade = fahrgestell.CFrame
server(function()
	-- schief und etwas in den Boden gesunken, wie im Fehlerbericht
	wagen:PivotTo(gerade * CFrame.new(0, -0.6, 0) * CFrame.Angles(math.rad(12), 0, math.rad(9)))
end)
local blickVorher = fahrgestell.CFrame.LookVector * Vector3.new(1, 0, 1)
local humanoid = spieler.Character:FindFirstChildOfClass("Humanoid")
local sitzTeil = wagen:FindFirstChild("Sitz")
hinstellen(spieler, sitzTeil.Position + Vector3.new(2, 0, 0))
M.laufen(0.3)
server(function()
	sitzTeil.Einsteigen.Triggered:Fire(spieler)
end)
M.laufen(0.05)
pruefe("Beim Hinsetzen bleibt der Wagen noch fest", fahrgestell.Anchored == true)
pruefe("Spielfigur wiegt im Sitz nichts", spieler.Character.HumanoidRootPart.Massless == true)
M.laufen(GameConfig.Fahren.EinsteigenPause + 0.3)
local schief = math.deg(math.acos(math.clamp(fahrgestell.CFrame.UpVector.Y, -1, 1)))
pruefe("Nach dem Einsteigen steht der Wagen gerade", schief < 1, string.format("%.1f°", schief))
local blickNachher = fahrgestell.CFrame.LookVector * Vector3.new(1, 0, 1)
pruefe("Blickrichtung bleibt beim Einsteigen gleich", blickVorher.Unit:Dot(blickNachher.Unit) > 0.999)
pruefe("Wagen steckt nicht im Boden", fahrgestell.Position.Y - 1 >= gerade.Position.Y - 1.1 - 0.05, string.format("Unterkante %.2f", fahrgestell.Position.Y - 1))
pruefe("Wagen ist zum Fahren gelöst", fahrgestell.Anchored == false)
server(function()
	humanoid.Sit = false
end)
M.laufen(0.5)
pruefe("Nach dem Aussteigen wiegt die Figur wieder normal", spieler.Character.HumanoidRootPart.Massless == false)

----------------------------------------------------------------------
-- Deko: Büsche und Blumenkübel halten keine Wagen auf
----------------------------------------------------------------------
local buescheFest, buesche = 0, 0
for _, t in game.Workspace:GetDescendants() do
	if t:IsA("Model") and t.Name == "Busch" then
		for _, k in t:GetDescendants() do
			if k:IsA("BasePart") then
				buesche += 1
				if k.CanCollide then
					buescheFest += 1
				end
			end
		end
	end
end
pruefe("Büsche auf der Wiese sind nicht fest", buesche > 0 and buescheFest == 0, buescheFest .. " von " .. buesche .. " fest")
local kuebel, kuebelFalsch = 0, 0
for _, t in game.Workspace:GetDescendants() do
	if t:IsA("Model") and (t.Name == "Kuebel" or t.Name == "Topf") then
		for _, k in t:GetDescendants() do
			if k:IsA("BasePart") then
				kuebel += 1
				if k.CollisionGroup ~= GameConfig.Kollision.Deko then
					kuebelFalsch += 1
				end
			end
		end
	end
end
pruefe("Blumenkübel und Töpfe: Wagen fahren hindurch", kuebel > 0 and kuebelFalsch == 0, kuebelFalsch .. " von " .. kuebel .. " falsch")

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

-- Fahrplan: öfter als früher (alle 3 Minuten), aber nicht ununterbrochen
pruefe("Postkutsche fährt höchstens alle 2 Minuten los", GameConfig.Bus.Takt <= 120, GameConfig.Bus.Takt .. " s")

----------------------------------------------------------------------
-- Brücken und Landstraßen: jede Parzelle kommt über eine eigene Brücke in die Stadt
----------------------------------------------------------------------
local Landstrassen = M.modul(Server.Landstrassen, "server")
local Untergrund = M.modul(game.ReplicatedStorage.Shared.Untergrund, "client")
local P = GameConfig.Parzellen
local ordner = game.Workspace.Karte:FindFirstChild("Landstrassen")
pruefe("Landstraßen sind gebaut", ordner ~= nil)
local ohneBruecke = {}
for parzelle = 1, P.Anzahl do
	local strecke = Landstrassen.vonParzelle(parzelle)
	if strecke then
		pruefe("Parzelle " .. parzelle .. " hat eine eigene Brücke", ordner:FindFirstChild("Bruecke_" .. parzelle, true) ~= nil)
	else
		table.insert(ohneBruecke, parzelle)
		local z = GameConfig.parzelleZ(parzelle) + P.ReiheStrasseVersatz
		pruefe("Parzelle " .. parzelle .. " liegt direkt an der großen Brücke", math.abs(z) < GameConfig.Landstrassen.MinAbstandHauptstrasse, string.format("Z = %d", z))
	end
end
pruefe("Höchstens eine Parzelle ohne eigene Brücke", #ohneBruecke <= 1, #ohneBruecke)

-- Ist die ganze Strecke durchgehend Straße? (alle 3 Studs nach unten schauen)
local function untergrundBei(x, z)
	local art = Untergrund.pruefen({ Position = Vector3.new(x, 1.5, z) }, {})
	return art
end
local stadtWestX = GameConfig.StadtStrassenX[1] - GameConfig.StrassenBreite / 2
local laengste, kuerzeste = 0, math.huge
for _, s in Landstrassen.strecken() do
	local punkte = {
		Vector3.new(P.SammelStrasseWestX, 0, s.Z),
		Vector3.new(s.Knick.X, 0, s.Z),
		s.Knoten,
		Vector3.new(stadtWestX + 6, 0, s.Knoten.Z),
	}
	local luecken, laenge = 0, 0
	for i = 1, #punkte - 1 do
		local a, b = punkte[i], punkte[i + 1]
		local d = (b - a).Magnitude
		laenge += d
		for t = 0, d, 3 do
			local p = a:Lerp(b, t / d)
			if untergrundBei(p.X, p.Z) ~= "Strasse" then
				luecken += 1
			end
		end
	end
	laengste = math.max(laengste, laenge)
	kuerzeste = math.min(kuerzeste, laenge)
	pruefe("Parzelle " .. s.Parzelle .. ": Weg zur Stadt ist durchgehend Straße", luecken == 0, string.format("%d Lücken, %.0f Studs", luecken, laenge))
end
-- Früher: Sammelstraße bis zur Hauptstraße, dann geradeaus. Jetzt höchstens 60 % davon.
local frueher = math.abs(GameConfig.parzelleZ(P.Anzahl) + P.ReiheStrasseVersatz) + (stadtWestX - P.SammelStrasseWestX)
pruefe("Äußerste Parzelle hat deutlich kürzeren Weg als früher", laengste < frueher * 0.8, string.format("%.0f statt %.0f Studs", laengste, frueher))

-- Straße schneller, Wiese langsamer
pruefe("Hauptstraße zählt als Straße", untergrundBei(-300, 0) == "Strasse")
pruefe("Große Brücke zählt als Straße", untergrundBei(GameConfig.FlussX, 0) == "Strasse")
pruefe("Wiese zählt als Gelände", untergrundBei(-300, 60) == "Gelaende", untergrundBei(-300, 60))
pruefe("Auf der Straße schneller als im Gelände", GameConfig.Fahren.StrassenFaktor > 1 and GameConfig.Fahren.GelaendeFaktor < 1)

print()
print(if fehler == 0 then "Alle Prüfungen OK" else fehler .. " Prüfungen fehlgeschlagen")
process.exit(if fehler == 0 then 0 else 1)
