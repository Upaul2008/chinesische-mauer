--!nocheck
-- Test: Die Grabmaschine ist ein Fahrzeug (src/server/Grabmaschine.luau).
--   X holt sie und setzt dich hinein, Aussteigen macht sie fest, ein Klick in die Grube steigt
--   automatisch ein, gegraben wird aus der Kabine, ein anderes Werkzeug lässt sie verschwinden.
-- Aufruf im Projektordner:  lune run tests/grabmaschine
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

local function server(f, ...)
	return M.ausfuehren("server", f, ...)
end
local function client(f, ...)
	return M.ausfuehren("client", f, ...)
end

local game, GameConfig = Welt.serverStarten(8)
local spieler = Welt.spielerKommt("Bohrer", 777, 15)
local Server = game.ServerScriptService.Server
local Fortschritt = M.modul(Server.Fortschritt, "server")
local Grabmaschine = M.modul(Server.Grabmaschine, "server")
local abbauen = game.ReplicatedStorage.Remotes:FindFirstChild(GameConfig.Remotes.SteinAbbauen)

local maschine = Grabmaschine.werkzeug()
pruefe("Grabmaschine steht in GameConfig.Werkzeuge", maschine ~= nil)

local bruch = GameConfig.Steinbrueche[1]
-- Die Gruben des Spielers liegen auf seiner Parzelle (GameConfig.Parzellen)
local bruchMitte = GameConfig.bruchMitte(bruch, GameConfig.parzelleVon(spieler))
local rand = bruchMitte + Vector3.new(bruch.Breite / 2 + 6, 3, 0)
spieler.Character.HumanoidRootPart.CFrame = CFrame.new(rand)

-- Freischalten und ausrüsten
server(function()
	local w = Fortschritt.holen(spieler).Werkzeuge
	w.Freigeschaltet[maschine.Id] = true
	w.Haltbarkeit[maschine.Id] = Fortschritt.maxHaltbarkeit(spieler, maschine)
	Fortschritt.werkzeugAusruesten(spieler, maschine.Id)
end)
M.laufen(1)
pruefe("Ausrüsten allein holt noch keine Maschine", Grabmaschine.modell(spieler) == nil)

-- X: holen und einsteigen
server(function()
	Fortschritt.wegpacken(spieler)
end)
M.laufen(1)
local modell = Grabmaschine.modell(spieler)
pruefe("X holt die Maschine", modell ~= nil and modell.Parent == game.Workspace:FindFirstChild("Grabmaschinen"))
pruefe("Man sitzt drin", Grabmaschine.sitztDrin(spieler))
pruefe("Fahrend ist sie nicht festgemacht", modell and not modell.PrimaryPart.Anchored)
local gruppenOk = true
for _, t in modell:GetDescendants() do
	if t:IsA("BasePart") and t.CollisionGroup ~= "Fahrzeuge" then
		gruppenOk = false
	end
end
pruefe("Alle Teile in Collision Group Fahrzeuge", gruppenOk)
pruefe("Spielfigur in Collision Group Spieler", spieler.Character.HumanoidRootPart.CollisionGroup == "Spieler")

-- Aus der Kabine graben
local function steine()
	local n = 0
	for _, v in spieler.Inventar:GetChildren() do
		if v:IsA("IntValue") then
			n += v.Value
		end
	end
	return n
end
local vorher = steine()
for i = 0, 5 do
	client(function()
		abbauen:FireServer(bruchMitte + Vector3.new(bruch.Breite / 2 - 4, -2 - i, (i - 3) * 3))
	end)
	M.laufen(1)
end
pruefe("Graben aus der Kabine gibt Steine", steine() > vorher, (steine() - vorher) .. " Steine")

-- Aussteigen
server(function()
	spieler.Character:FindFirstChildOfClass("Humanoid").Sit = false
end)
M.laufen(1)
pruefe("Nach dem Aussteigen sitzt man nicht mehr", not Grabmaschine.sitztDrin(spieler))
pruefe("Ausgestiegen: Maschine ist festgemacht", modell.Parent and modell.PrimaryPart.Anchored)
pruefe("Ausgestiegen: Einsteigen-Knopf da", modell.Sitz.Einsteigen.Enabled and modell.Sitz.Disabled)

-- Klick in die Grube steigt automatisch wieder ein (dieselbe Maschine, sie steht ja nah)
vorher = steine()
client(function()
	abbauen:FireServer(bruchMitte + Vector3.new(bruch.Breite / 2 - 4, -8, 0))
end)
M.laufen(1)
pruefe("Klick in die Grube: wieder drin", Grabmaschine.sitztDrin(spieler))
pruefe("Dieselbe Maschine (nicht neu gebaut)", Grabmaschine.modell(spieler) == modell)
pruefe("Dieser Klick hat noch nicht gegraben", steine() == vorher)

-- X in der Maschine: wegpacken
server(function()
	Fortschritt.wegpacken(spieler)
end)
M.laufen(1)
pruefe("X in der Maschine packt sie weg", Grabmaschine.modell(spieler) == nil and spieler:GetAttribute("WerkzeugWeg") == true)
server(function()
	Fortschritt.wegpacken(spieler)
end)
M.laufen(1)
pruefe("X noch mal holt sie wieder", Grabmaschine.sitztDrin(spieler))

-- Anderes Werkzeug: Maschine weg
server(function()
	Fortschritt.werkzeugAusruesten(spieler, GameConfig.Werkzeuge[1].Id)
end)
M.laufen(1)
pruefe("Anderes Werkzeug: Maschine verschwindet", Grabmaschine.modell(spieler) == nil)

-- Sterben: Maschine weg
server(function()
	Fortschritt.werkzeugAusruesten(spieler, maschine.Id)
	Fortschritt.wegpacken(spieler)
end)
M.laufen(1)
pruefe("Wieder drin", Grabmaschine.sitztDrin(spieler))
server(function()
	spieler:LoadCharacter()
end)
M.laufen(3)
pruefe("Nach neuem Spawn ist die alte Maschine weg", Grabmaschine.modell(spieler) == nil)

print(if fehler == 0 then "Alle Prüfungen OK" else fehler .. " Prüfungen fehlgeschlagen")
local code = require("./bericht").ausgeben()
process.exit(if fehler > 0 then 1 else code)
