-- Startet die Meilensteine an der Mauer (Tore, Dörfer, Landschaften ...).
-- Die eigentliche Arbeit macht das Modul Meilensteine.luau. Ein .server-Skript darf nicht
-- genauso heißen wie ein Modul, darum heißt dieses hier MeilensteinStart.

local Meilensteine = require(script.Parent.Meilensteine)

Meilensteine.starten()
