# Chinesische Mauer

Ein Roblox-Spiel: Stein abbauen, zu Ziegeln verarbeiten und Stein für Stein die Chinesische Mauer bauen.

## Aufbau

| Ordner | Landet in Roblox Studio unter |
|---|---|
| `src/server` | ServerScriptService → Server |
| `src/shared` | ReplicatedStorage → Shared |
| `src/client` | StarterPlayer → StarterPlayerScripts → Client |

Der Code wird mit [Rojo](https://rojo.space) nach Roblox Studio synchronisiert.
Karte, Modelle und Teile baut der Code beim Serverstart selbst (`src/server/MapSetup.server.luau` und andere).

Tests ohne Studio: siehe `tests/README.md`. Studio hat eigene Spielstände (`GameConfig.DataStore.StudioEigenerSpeicher`),
Tests dort verändern also keine echten.

## Starten

1. Im Projektordner ein Terminal öffnen und `rojo serve` ausführen.
2. In Roblox Studio das Rojo-Plugin öffnen und auf **Connect** klicken.
