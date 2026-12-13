-- TestModusConfig: Einstellungen für den Test-Modus (das Cheat-Fenster zum Ausprobieren).
--
-- Das Fenster geht mit der Taste P oder dem Knopf "Test" oben links auf.
-- Wer es benutzen darf, entscheidet NUR der Server (src/server/TestModus.server.luau):
--   - in Roblox Studio: immer (wenn InStudio = true)
--   - im veröffentlichten Spiel: nur der Besitzer des Spiels (dein Roblox-Konto,
--     bei einer Gruppe der Gruppen-Besitzer) und die Konten in ExtraSpieler
--     (wenn ImEchtenSpiel = true)
-- Alle anderen Spieler sehen weder den Knopf noch das Fenster, und der Server führt
-- für sie keinen einzigen Befehl aus.

local TestModusConfig = {
	InStudio = true, -- true = in Roblox Studio darfst du immer cheaten
	ImEchtenSpiel = true, -- true = im veröffentlichten Spiel darf der Besitzer des Spiels cheaten
	ExtraSpieler = {}, -- weitere Roblox-Konten (UserId als Zahl), z. B. { 123456789 }

	Taste = Enum.KeyCode.P, -- öffnet und schließt das Fenster

	-- Namen der Nachrichten zwischen Client und Server
	Remote = "TestModusBefehl", -- RemoteFunction: Client fragt nach der Liste und führt Befehle aus
}

return TestModusConfig
