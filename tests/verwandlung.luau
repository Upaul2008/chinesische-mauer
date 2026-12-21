--!nocheck
-- Test: Rebirth und Prestige mit Sicherheitsabfrage und großer Szene.
-- Aufruf im Projektordner:  lune run tests/verwandlung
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

local game, GameConfig = Welt.serverStarten(3)
local s = Welt.spielerKommt("Anna", 1, 8)
local Fortschritt = M.modul(game.ServerScriptService.Server.Fortschritt, "server")
local remotes = game.ReplicatedStorage.Remotes
local gold = s.leaderstats.Gold
local altar = GameConfig.Rebirth.AltarPosition + Vector3.new(0, 3, 6)
local function hin()
	s.Character.HumanoidRootPart.CFrame = CFrame.new(altar)
end
local function knopf(text)
	for _, d in s.PlayerGui:GetDescendants() do
		if d:IsA("TextButton") and d.Text:sub(1, #text) == text then
			return d
		end
	end
end
local function druecken(text)
	local k = knopf(text)
	M.ausfuehren("client", function()
		k.Activated:Fire()
	end)
end
local function altarOeffnen()
	hin()
	M.laufen(0.5)
	M.ausfuehren("server", function()
		game.Workspace.RebirthAltar.Saeule.Rebirth.Triggered:Fire(s)
	end)
	M.laufen(0.5)
end
local function frage()
	return s.PlayerGui.RebirthFrage.Enabled
end
local function rebirths()
	return s:GetAttribute("Rebirths") or 0
end

print("\n1. Sicherheitsabfrage")
gold.Value = 1000
altarOeffnen()
druecken("Neu anfangen")
M.laufen(0.3)
pruefe("Klick auf \"Neu anfangen\" fragt erst nach", frage() and rebirths() == 0 and gold.Value == 1000)
druecken("Ja, Rebirth!")
M.laufen(0.3)
pruefe("Sofort noch einmal klicken (Doppelklick) startet nichts", frage() and not s.Character.HumanoidRootPart.Anchored)
druecken("Nein, zurück")
M.laufen(12)
pruefe("\"Nein\" macht nichts", not frage() and rebirths() == 0 and gold.Value == 1000)

print("\n2. Rebirth")
altarOeffnen()
druecken("Neu anfangen")
M.laufen(2)
druecken("Ja, Rebirth!")
M.laufen(GameConfig.Rebirth.Verwandlung.Blitz - 1)
pruefe("Szene läuft, vor dem Blitz ist noch alles da", s.Character.HumanoidRootPart.Anchored and rebirths() == 0 and gold.Value == 1000 and game.Workspace:FindFirstChild("Verwandlung") ~= nil)
pruefe("Anzeigen sind ausgeblendet", s.PlayerGui.GoldAnzeige.Enabled == false)
M.laufen(1.6)
pruefe("Im Blitz wird zurückgesetzt", rebirths() == 1 and gold.Value < 1000, gold.Value)
M.laufen(GameConfig.Rebirth.Verwandlung.Dauer)
local function wiederNormal()
	return not s.Character.HumanoidRootPart.Anchored
		and game.Workspace:FindFirstChild("Verwandlung") == nil
		and game.Workspace.CurrentCamera.CameraType ~= M.Enum.CameraType.Scriptable
		and s.PlayerGui.GoldAnzeige.Enabled
		and s.PlayerGui:FindFirstChild("VerwandlungsSzene") == nil
end
pruefe("Danach ist alles wieder normal und die Figur am Start", wiederNormal() and (s.Character.HumanoidRootPart.Position - GameConfig.SpawnPosition).Magnitude < 20)

print("\n3. Prestige")
altarOeffnen()
druecken("Prestige machen")
M.laufen(2)
pruefe("Prestige fragt auch nach", frage() and (s:GetAttribute("Prestige") or 0) == 0)
druecken("Ja, Prestige!")
M.laufen(GameConfig.Prestige.Verwandlung.Dauer + 3)
pruefe("Prestige gemacht, alles wieder normal", s:GetAttribute("Prestige") == 1 and rebirths() == 0 and wiederNormal())

print("\n4. Zwischendurch fehlt etwas oder der Spieler geht")
GameConfig.Test.RebirthOhneMauer = true
hin()
M.laufen(0.5)
M.ausfuehren("client", function()
	remotes[GameConfig.Remotes.RebirthBestaetigen]:FireServer()
end)
M.laufen(2)
GameConfig.Test.RebirthOhneMauer = false -- jetzt sind die Bedingungen nicht mehr erfüllt
M.laufen(GameConfig.Rebirth.Verwandlung.Blitz + 1)
pruefe("Bedingung fällt weg: Szene bricht ab, nichts wird zurückgesetzt", rebirths() == 0 and wiederNormal())
GameConfig.Test.RebirthOhneMauer = true
gold.Value = 777
hin()
M.laufen(0.5)
M.ausfuehren("client", function()
	remotes[GameConfig.Remotes.RebirthBestaetigen]:FireServer()
end)
M.laufen(2)
M.spielerWeg(s)
M.laufen(12)
local stand = require("@lune/serde").decode("json", M.datenspeicher[GameConfig.speicherName(GameConfig.DataStore.Name)].Spieler_1)
pruefe("Wer vor dem Blitz geht, behält alles", stand.Rebirths == 0 and stand.Gold == 777, stand.Gold)

print()
print(if fehler == 0 then "Alle Prüfungen OK" else fehler .. " Prüfungen fehlgeschlagen")
local code = require("./bericht").ausgeben()
process.exit(if fehler > 0 then 1 else code)
