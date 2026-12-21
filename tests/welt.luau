--!nocheck
-- Baut die Spielwelt aus src/ auf (wie Rojo + Roblox beim Drücken auf "Spielen")
local M = require("./mock")

local Welt = {}

-- function(GameConfig): ändert vor dem Serverstart Einstellungen, nur für diesen Test
Welt.konfigAendern = nil

local function alleSkripte(inst, klasse, liste)
	if inst.ClassName == klasse then
		table.insert(liste, inst)
	end
	for _, k in inst:GetChildren() do
		alleSkripte(k, klasse, liste)
	end
	return liste
end

-- Server starten. Datenspeicher (M.datenspeicher) bleibt erhalten, alles andere ist neu.
function Welt.serverStarten(sek)
	local game = M.weltNeu()
	M.modulCacheLeeren()
	local shared = M.ordnerLaden("src/shared", "Shared")
	M.einhaengen(shared, game.ReplicatedStorage)
	local server = M.ordnerLaden("src/server", "Server")
	M.einhaengen(server, game.ServerScriptService)
	local client = M.ordnerLaden("src/client", "Client")
	M.einhaengen(client, game.StarterPlayer.StarterPlayerScripts)
	local GameConfig = M.modul(shared.GameConfig, "server")
	if not GameConfig then
		error("GameConfig lädt nicht: " .. tostring(M.fehler[1] and M.fehler[1].text))
	end
	if Welt.konfigAendern then
		Welt.konfigAendern(GameConfig) -- z. B. Kasino für seine Tests anschalten
	end
	M.spawnOrt = (GameConfig.SpawnPosition or M.Vector3.new(0, 0, 0)) + M.Vector3.new(0, 4, 0)
	for _, s in alleSkripte(server, "Script", {}) do
		M.skriptStarten(s, "server")
	end
	M.laufen(sek or 5)
	return game, GameConfig
end

-- Spieler kommt ins Spiel: Spieler-Objekt, Client-Skripte, Spielfigur
function Welt.spielerKommt(name, userId, sek)
	local game = M.spiel()
	local spieler = M.spielerHinzu(name or "Tester", userId or 1)
	for _, s in alleSkripte(game.StarterPlayer.StarterPlayerScripts, "LocalScript", {}) do
		M.skriptStarten(s, "client")
	end
	M.laufen(0.3)
	M.figurBauen(spieler)
	M.laufen(sek or 10)
	return spieler
end

return Welt
