# Tests ohne Roblox Studio

Diese Tests laufen mit [Lune](https://lune-org.github.io/docs) (eine Luau-Laufzeit für die Kommandozeile)
und einer selbst gebauten Roblox-Attrappe (`mock.luau`). Sie starten alle Skripte aus `src/` so,
wie Roblox Studio es beim Drücken auf "Spielen" tut, nur viel schneller: Die Uhr läuft virtuell.

Für das Spielen in Roblox Studio braucht man diesen Ordner nicht (Rojo lädt nur `src/`).

## Aufrufen (im Projektordner)

```
lune run tests/start            # Server + Spieler starten, 2 Minuten laufen lassen, alle Tasten drücken
lune run tests/start 60 --handy # dasselbe als Handy/Tablet (Touch statt Tastatur), 60 Sekunden
lune run tests/spielablauf      # Abbau -> Werkstatt -> Mauer -> Gold, Mitarbeiter + Fabrik,
                                # Speichern/Laden, Fabrik (Kapazität, Ausbau, Module), Rebirth (73 Prüfungen, ~5 Minuten)
lune run tests/speichern        # Spielstände: alte laden vollständig, Störungen, zwei Server gleichzeitig,
                                # Kasino-Gold beim Verlassen und Herunterfahren (~25 Sekunden)
lune run tests/sicherheit       # falsche Eingaben vom Client (NaN, fremde Grube, ...) richten nichts an
lune run tests/verwandlung      # Rebirth und Prestige: Sicherheitsabfrage, große Szene, Abbruch
lune run tests/grabmaschine     # Grabmaschine als Fahrzeug: holen (X), einsteigen, graben,
                                # aussteigen, wegpacken (19 Prüfungen)
lune run tests/fahrzeuge        # Wagen: Händler, Upgrades, Kollision, Festmachen, Beladen, Postkutsche,
                                # Brücken + Landstraßen jeder Parzelle, Straße schneller als Gelände
lune run tests/kartendump /tmp/karte/teile.json  # alle Teile der Karte als JSON (für eine Draufsicht)
lune run tests/bestenliste      # Bestenlisten: Tafeln stehen frei, Zahlen landen im Speicher und auf den Tafeln
lune run tests/testmodus        # Test-Modus: Gold an andere Spieler geben/wegnehmen, normale Spieler werden abgewiesen
lune run tests/laeden           # Läden: kein Preisschild steckt in der Decke, im Sockel oder im Ausstellungsstück
lune run tests/wirtschaft 12    # Wirtschaft: ein gedachter Spieler spielt 12 Stunden (dauert ~1 Minute)

lune run tests/kasino           # Kasino: Rückzahlquote jedes Spiels (0,97-0,99), jede Auszahlung
                                # vom Server nachgerechnet, freier Einsatz (~3 Minuten; Zahl = Runden)
```

`tests/wirtschaft` liest alle Preise und Belohnungen aus `src/shared/GameConfig.luau` und zeigt,
wann ein perfekter Spieler ohne Pausen was kauft (Steinbrüche, Fahrzeuge, Mitarbeiter, Fabrik)
und wann Rebirth und Prestige kommen. Echte Kinder brauchen etwa 1,3- bis 2-mal so lange.
Nach einer Änderung in GameConfig einfach neu laufen lassen. `-v` zeigt jeden einzelnen Kauf.

`-v` zeigt alle Ausgaben der Skripte und jeden Fehler sofort.

## Was die Attrappe prüft

- Laufzeitfehler in jedem Server- und Client-Skript (mit Zeilennummer)
- falsche Eigenschaftsnamen und falsche Typen (z. B. `part.Positon`, `Size = 5`), wie Roblox
- `WaitForChild` ohne Ergebnis ("Infinite yield possible")
- Attribute mit Typen, die Roblox nicht erlaubt (Tabellen, Instanzen)
- Daten im DataStore, die Roblox nicht speichern kann (Vector3, gemischte Tabellen, Listen mit Lücken)
- Remotes: Server-Funktionen auf dem Client und umgekehrt, Funktionen in Remote-Daten

## Was nur in Studio geprüft werden kann

Aussehen, Physik (Fahren, Springen, Kollisionen), Animationen, Sounds, Licht, echtes Terrain,
wie sich die Steuerung anfühlt und wie schnell das Spiel auf Handys läuft.
Die Attrappe setzt zum Beispiel Tweens sofort auf den Endwert, Raycasts sind vereinfacht und
Terrain kennt nur ganze 4er-Würfel.

## Dateien

- `mock.luau` – die Roblox-Attrappe (Instanzen, Dienste, Terrain, Raycast, Uhr)
- `welt.luau` – lädt `src/` wie Rojo und startet Server und Spieler
- `start.luau`, `spielablauf.luau`, `speichern.luau`, `sicherheit.luau` ... – die Tests
  (`M.speicherStoerung` in der Attrappe lässt den Speicher für einen Test ausfallen)
- `wirtschaft.luau` – der Wirtschafts-Simulator
- `bericht.luau` – fasst Fehler und Warnungen zusammen
- `roblox_api.json` – Klassen und Eigenschaften von Roblox, erzeugt mit
  `python3 tests/gen_api.py globalTypes.d.luau tests/roblox_api.json`
  (`globalTypes.d.luau` aus dem luau-lsp-Projekt)

Lune gibt es z. B. über Rokit (`rokit add lune-org/lune`) oder als conda-forge-Paket `lune`.
