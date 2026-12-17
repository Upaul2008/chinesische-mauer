-- Startet die Bestenlisten (Ehrentafeln auf dem Stadtplatz und im Kasino).
-- Die eigentliche Arbeit macht das Modul Bestenliste.luau. Ein .server-Skript darf nicht
-- genauso heißen wie ein Modul, darum heißt dieses hier BestenlisteStart.

local Bestenliste = require(script.Parent.Bestenliste)

Bestenliste.starten()
