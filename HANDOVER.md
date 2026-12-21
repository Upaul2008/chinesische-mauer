# Handover: Chinesische Mauer (Roblox)

Written 2026-12-21 for a new Claude chat (Opus 5.6) that starts with no context.
State described: branch `claude/project-thread-y3o4wh`, commit `979b1a1`, which is live version 10.
Unless marked otherwise, code statements were checked against that commit. Statements marked *(notes)* come from
the working notes of earlier sessions, so check them before you rely on them.

> This repository is **public** on GitHub. Do not commit personal details, account data or private links.

## 1. Your mission

1. Improve the whole workflow and system so that the output is of better quality.
2. Find and fix every problem you can, in code, balance, performance, tests, docs and process.

Start with section 2 (rules), then work through section 9 (known problems) and section 10 (plan) in order.
Section 9 is a starting list from one quick scan, not a complete audit.

## 2. Rules

- **Language:** the game UI, code comments, identifiers and commit messages are German. Keep that.
- **The owner is not a programmer.** Explain results by what a player notices. Give exact clicks and paste-ready commands.
- **Work on your own.** The owner wants you to continue without waiting, and tests when there is time.
- **Ask first** before anything players feel at once and that is hard to undo: publishing, restarting live servers,
  resetting saves, removing a feature.
- **Never wipe or break saves without an explicit yes.** `GameConfig.DataStore.Version` is the wipe switch: raising it
  gives everybody an empty save and also empties the leaderboards.
- **Do not claim something works because the Lune tests pass.** They cannot see looks, physics, sound or feel.
  Say which parts were tested in Studio and which were not.
- **No Robux purchases.** Music without vocals; the cheerful "Happy Voxel" tracks are the liked style.
- Look: 14th-century (Ming-era) China for buildings, vehicles and landscape.

## 3. Where everything is

| What | Where |
|---|---|
| **Folder to add to the new chat** | `%USERPROFILE%\Documents\GitHub\chinesische-mauer` on the owner's Windows PC (the local clone) |
| GitHub repository | https://github.com/Upaul2008/chinesische-mauer |
| Working branch (everything, live) | `claude/project-thread-y3o4wh`, PR #24 |
| Live game | https://www.roblox.com/games/118968531506547 (place 118968531506547, universe 10787462818) |
| Server and version settings | https://create.roblox.com (Creator Dashboard) |

`main` is stale: it is 113 commits behind and only holds the first grey map. Do not start from it.

The Roblox place itself is **not in git**. `default.project.json` only maps the three `src` folders. Place settings such as
streaming, max players and API access exist only in Studio and the Creator Dashboard.

## 4. The game

The player builds the Great Wall of China brick by brick.

**Loop:** dig stone in a terrain pit → drive it to the workshop in town → melt (tap), press (hold), cool (wait),
optionally polish or enchant → place bricks on the wall → earn gold → buy tools, carts, upgrades and skills → rebirth → prestige.

- **Stones:** 12 types over 4 quarries (Alter Steinbruch, Roter Canyon, Mondberg, Feuerberg). Better stone is harder and needs a minimum tool.
- **Tools:** Faust, Schraubenzieher, Schaufel, Spitzhacke, Bohrer, Grabmaschine (a vehicle you sit in), plus rebirth tools. Dynamite is bought per stick. No tool wear.
- **Transport** is the main bottleneck by design: medieval carts, cart upgrades (only at the dealer), backpack upgrades, unloading spot, stagecoach every 2 minutes.
- **Progress:** levels come from placed bricks and give skill points (not for sale). Skill tree with 8 tabs, runes, 6 active powers.
- **Rebirth** needs finished wall sections, own placed bricks and a gold offering. It unlocks workers (1st) and the factory (2nd). **Prestige** sits above it.
- **Automation:** hired stonecutters and carriers, and a conveyor factory with power, splitters, machine tiers and modules. Up to 3 hours offline production.
- **World:** each player has a plot (max 6 per server) with own quarries, own wall lane and own factory hall. The town is shared.
- **Extras:** wall milestones, 5 biomes, day/night and weather, tutorial, quests, achievements, daily reward, leaderboards, casino (gold only).

**Agreed pacing:** first new quarry after 15-20 min, first rebirth after 1-2 h, each later rebirth slower but stronger, prestige much later.
An early tester finished an older version in 2.5 h, which was far too fast. Tuning since then targets a longer game.

## 5. Set up and run

**On the PC:** Rokit manages Rojo 7.7.1 (`rokit.toml`). GitHub Desktop is used for git. Studio runs in German.

1. In GitHub Desktop, select the working branch and click **Fetch origin**, then **Pull origin**. In a terminal: `git pull`.
2. Open a terminal in the project folder and run `rojo serve`.
3. In Studio: **Plugins → Rojo → Connect**, then press Play.

If `rojo` is not found, `%USERPROFILE%\.rokit\bin` is missing from PATH. Saving in Studio also needs a published place and
**Spieleinstellungen → Sicherheit → Studio-Zugriff auf API-Dienste**. Studio then uses the same DataStore as the live game,
so a test in Studio can change real saves.

Studio has a built-in MCP server (**KI-Assistent → "..." → MCP-Server verwalten**). It works only from a session on that PC.

**In a Linux cloud container** GitHub release downloads of other repositories may be blocked. This worked on 2026-12-21:
download the newest `lune`, `luau`, `selene` and `stylua` packages from `https://conda.anaconda.org/conda-forge/linux-64/`
(names are in `repodata.json.zst`), unzip the `.conda` file, unpack its `pkg-*.tar.zst`, and use the programs in `bin/`.
Versions used: lune 0.11.2, luau 0.751, selene 0.33.0, stylua 2.7.0.

## 6. Tests

Lune tests run all scripts from `src/` against a home-made Roblox mock with a virtual clock. Details: `tests/README.md`.

| Command | Result on 2026-12-21, commit 979b1a1 |
|---|---|
| `lune run tests/start 60` | pass, 0 errors, 38 s |
| `lune run tests/start 60 --handy` (touch) | pass, 0 errors, 55 s |
| `lune run tests/spielablauf` (main gameplay test) | 73 of 73, but takes 5 minutes; a 5-minute timeout kills it just before the end |
| `lune run tests/grabmaschine` | pass, 28 s |
| `lune run tests/fahrzeuge` | pass, 19 s |
| `lune run tests/bestenliste` | pass, 91 s |
| `lune run tests/testmodus` | pass, 11 s |
| `lune run tests/laeden` | pass, 7 s |
| `lune run tests/kasino 1` (one round per game) | 25 of 25, 20 s |
| `lune run tests/wirtschaft <hours>` (economy simulator) | not run; about 4 min per simulated hour *(notes)* |

All `.luau` files compile. `stylua --check src` is clean.

**The mock cannot check:** looks, driving physics, collisions, animations, sound, real terrain, network delay, performance on phones.
Tweens jump to the end, raycasts are simplified, and only one client is simulated.

## 7. Branches and publishing

Feature work used one branch per topic, merged into the all-in branch. Every remote branch is contained in the all-in branch,
except one commit on `claude/verarbeitung` (`fd45f28`, frees the mouse in the workbench window), whose fix exists there in newer form.
20 pull requests are still open: #2-#6, #9, #11-#24. Their content is already in the all-in branch, so only #24 matters.

**Publishing** happens by hand in Studio on the PC:

1. Get the owner's yes. Make sure all tests pass and the PC has the right commit.
2. Pull, `rojo serve`, connect, press Play once and check the output window for errors.
3. **Datei → Veröffentlichen** to the existing place 118968531506547, never to a new one.
4. Running servers keep the old version. With the owner's yes, restart them in the Creator Dashboard. Players are kicked briefly.
5. Max players must stay at **6**, because there are 6 plots. A seventh player is kicked.
6. Note version number and commit.

If a remote session does this, the PC must be on and unlocked, and overlays such as the Xbox Game Bar must be closed because they block clicks.

## 8. Code map

`src/shared` → ReplicatedStorage.Shared, `src/server` → ServerScriptService.Server, `src/client` → StarterPlayerScripts.Client.
A `.server.luau` file must not share its name with a module, which is why files like `ZieleStart.server.luau` exist.

| Area | Files | Know before you change it |
|---|---|---|
| Config | `GameConfig`, `SkilltreeConfig`, `ZieleConfig`, `MeilensteinConfig`, `WetterConfig`, `SoundConfig` | Nearly all prices, positions and formulas live here |
| Saves | `DataStore.server` | See below |
| Player progress | `Fortschritt` | Owns tools, skills, upgrades, rebirths, prestige, and sets the player attributes other scripts read |
| Plots | `Parzellen`, `Privat`, `EigeneWelt.client` | Use `GameConfig.bruchMitte(bruch, parzelle)`, never `bruch.Position`. Plot number is not saved |
| Mining | `Abbau.server`, `Grube`, `Steinbrueche.server`, `Abbau.client` | Server removes terrain and measures volume. Terrain does not accept every material |
| Workshop | `Verarbeitung.server`, `Werkstatt`, `WerkstattEffekte.client` | Refined bricks are stored as `<Stein>_<Veredelung>` |
| Wall | `MauerSlots`, `Mauer.server`, `Landschaften`, `Meilensteine` | All `MauerSlots` functions take the player first. One section = 480 bricks |
| Vehicles | `Fahrzeuge.server`, `FahrzeugModelle`, `FahrzeugBesitz`, `Kollision`, `Untergrund`, `Bus.server` | Ids are kept for saves, e.g. `Lastwagen` is displayed as "Ochsengespann". New roads need the tag `GameConfig.Tags.Strasse` |
| Digging machine | `Grabmaschine`, `Grabmaschine.client`, `GrabmaschineConfig` | Its own models, not part of the cart system |
| Automation | `Automatik`, `Mitarbeiter.server`, `Fabrik.server`, `FabrikBauen.client`, `Automatik.client` | `Automatik.fabrikErlaubt` alone decides who may buy a factory |
| Rebirth | `Rebirth.server`, `Rebirth.client` | Both resets keep skills, vehicles, quarries, factory and machines |
| Shops, casino | `Laeden.server`, `Ladeneinrichtung`, `Kasino.server`, `KasinoBau` | Casino rolls on the server and pays after the animation. See 9.1 |
| Goals | `Ziele`, `Statistik` | New features should add a `Statistik.zaehlen` line |
| Leaderboards | `Bestenliste` | Three OrderedDataStores, values only go up |
| Map | `MapSetup.server`, `Stadt`, `HausBau`, `Deko`, `Ausschmueckung`, `Landstrassen` | The map is built by code when a server starts |
| Light, weather | `Wetter.server`, `TagNacht.client`, `Nachtlichter.server` | Tag lamps with `Nachtlicht` |
| Sound | `Sounds.client`, `SoundConfig` | Every Sound must be in SoundGroup `Musik` or `Effekte`, otherwise mute fails |
| Touch | `TouchSteuerung` | Register every new key here so phones get a button |
| Cheats | `TestModus.server`, `TestBefehleKern`, `TestBefehleExtras` | Key P. Studio, or the game owner in the live game. New features should add their cheats |

**Save system:** store `Spielstand_v2`, key `Spieler_<UserId>`, one table per player. Autosave every 120 s, on leaving, on shutdown and after a rebirth.
If loading fails, nothing is saved in that session. New fields must be optional, because old saves do not have them.
The old store `Spielstand_v1` still exists.

**Keys:** V cart, X put tool away, L ladder, T dynamite, M go to wall end, J goals, K factory window, C factory build mode (1-9, R, Q, Enter),
B load, 1-6 powers, P cheats. Studio only: H gold, U and O time and weather, G and F fast and fly.

## 9. Known problems

### 9.1 Urgent: needs the owner's decision

- **The casino appears to break Roblox rules.** Roblox's guidance says its Community Standards prohibit *playable* gambling, including simulated gambling
  ([content maturity](https://create.roblox.com/docs/production/promotion/content-maturity), [Community Standards](https://about.roblox.com/en-au/community-standards), read 2026-12-21).
  The live game has playable slots, wheel, coin flip, roulette and blackjack with earned gold. Even gold-only betting looks covered.
  Risk: moderation of the game or the owner's account. Recommendation: switch the games off in the live version, keep the building as scenery
  or replace it with skill games without stakes, and check that the maturity questionnaire answers match. The casino leaderboard needs a replacement too.
- **The repository is public,** although earlier notes call it private. Anyone can read or copy the code. Ask whether that is intended.

### 9.2 Save safety (found by reading the code, not reproduced)

- **A crash while loading can overwrite a good save.** In `DataStore.server.luau`, `laden()` sets `geladen[spieler] = true` before it applies the data.
  If a later step throws an error, the next autosave writes the half-loaded state. Set the flag only after everything was applied, and add a test.
- **No protection against two servers.** Saves use `SetAsync` without a session lock. Leaving and quickly joining another server can load an old state,
  and the later save wins. Consider `UpdateAsync` with a lock, or a maintained library such as ProfileStore.
- **No retry** when a load or save fails. After a failed load the player gets one short message and then plays without saving.
- **Late casino winnings may be lost.** `Kasino.server` pays out in its own `PlayerRemoving` handler, but nothing guarantees it runs before the save.
  On server shutdown the pending winnings are not added at all. An open blackjack round is lost as well.
- **Studio tests touch live saves,** because Studio uses the same store. A separate store name for Studio would be safer.

### 9.3 Server input checks (from a partial read)

- `Platzieren` in `Fabrik.server.luau` does not reject NaN for x and z. NaN passes the range check and can enter the save table.
  Check every number from a client the way `kasinoEinsatzGueltig` does.
- The workshop, factory and workers remotes have no general rate limit; shops, vehicles, powers and casino do.
- Not every remote was audited. Do a full pass over all `OnServerEvent` handlers.

### 9.4 Not tested in reality

- Real multiplayer: plot assignment, hiding of other players' private objects, factories and workers with 2-6 players. A two-client run in Studio failed because
  the second client was disconnected. The owner planned to test with a friend; no result is recorded.
- Version 9 and 10 were published without a play test. That covers casino changes, leaderboards, bridges and roads, factory halls, mounting carts and shop signs.
- Phones and tablets: touch was built and simulated, but no full real-device test is recorded.
- Performance: the map had about 13,500 visible parts before plots were added *(notes)*. There are now 6 plots, 6 factory halls and many per-frame client loops. Measure it.
- Most of the game past the first cart has not been played without cheats.

### 9.5 Balance and open offers

- Gold still reaches tens of millions per minute after about 3 hours *(notes)*. This was accepted because prices also rise, but it needs a review.
- Simulated first rebirth is 59 minutes for a perfect player, prestige after more than 6 hours *(notes)*. Quests, casino and offline income are not simulated.
- Walking dominates: about one minute from the pit to the workshop at the start.
- The wall side is still unfair for the outer plots, because their way from town is longer. The quarry side was already evened out.
- Volume settings are not saved. Coin, fire and steam sounds are improvised from other sounds.

### 9.6 Code health

- No CI: GitHub Actions has never run. No linter configuration and no type checking (no file uses `--!strict`).
- Tests are slow, and `spielablauf` is one long script, so a late failure costs minutes.
- Very large files: `GameConfig` (1,742 lines), `Fabrik.server` (1,657), `Laeden.client` (1,403), `Fortschritt` (1,238), `Kasino.client` (1,164).
  `Kasino.client` and `Laeden.client` have over 100 top-level locals; Luau allows 200 per function.
- Dead code: unused house helpers in `Stadt.luau`, `steinFarbe` in `Fahrzeuge.server`, `mauerBereit` in `Rebirth.server`, tool-wear leftovers (`abnutzen`), `Config.luau`.
- `README.md` still says the map is built in Studio. It is built by code. `tests/README.md` lists 49 checks for `spielablauf`; there are 73 now.

## 10. Recommended order of work

**Phase 1: make it safe**
1. Get the owner's decision on the casino and on the public repository.
2. Fix the loading flag, then casino payout order, retries, session lock and a separate Studio store. Test migration with an existing v2 save. Do not raise the version.
3. Finish the audit of all remotes.

**Phase 2: make the workflow reliable**
4. Move everything to `main`: open one pull request from the all-in branch to `main`, merge it after the owner's yes, then close the old pull requests and,
   after checking each is contained in `main`, delete the old branches. From then on use short branches from `main`, one topic each.
5. Add GitHub Actions: compile, StyLua, selene and the Lune tests in parallel on every pull request.
6. Pin lune, stylua and selene in `rokit.toml` so the PC and CI use the same versions.
7. Add a `CLAUDE.md` with the rules from section 2, the commands and the code map. New sessions read it automatically.
8. Split `spielablauf` into independent tests. Add tests for every bug you fix.
9. Add a changelog with live version, commit and what was really tested. Tag each published commit.

**Phase 3: test for real**
10. Play from zero without cheats through the first rebirth in Studio, then with two real players, then on a phone. Turn findings into issues.
11. Measure server start time, memory, frame rate and network traffic with 1 and 6 players. Fix the worst first.

**Phase 4: improve the game**
12. Rebalance with real play data and the simulator.
13. Split the largest files step by step, never together with gameplay changes.
14. Polish: first ten minutes, window consistency, readable text on phones, sound.

**Done means:** all tests pass, a new test covers the change, the diff was reviewed, the result was seen in Studio if it is visible or physical,
old saves still load, and the owner got a short summary that says what was not tested.
