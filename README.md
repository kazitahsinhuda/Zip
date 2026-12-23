# MR. OTAKU (Roblox / Rojo)

**Status: first integrated build. NEVER run in Roblox Studio. Not ready to publish.**

## Setup
1. Install Roblox Studio, then Rojo 7 (https://rojo.space) and its Studio plugin.
2. Either `rojo build -o MrOtaku.rbxlx` and open that file, or open a new Baseplate, run `rojo serve`, and Connect in the plugin. **Delete the Baseplate and its SpawnLocation.**
3. Put the numeric UserIds of Otaku and KTHgamerz in `src/shared/Config.lua` -> `C.AdminUserIds` (the number in each profile URL). Until then there are no admins.
4. Publish to a **private test place**, then Game Settings > Security > enable *Studio Access to API Services* (DataStores and MessagingService need it).
5. Use a test `C.DataPrefix` while testing. Press Play and watch Output for errors.
6. Test with Test > Start Server + 2-4 players, then on a real phone in a private live server.

First world generation fills a lot of terrain water. For quicker test starts set `C.FillTerrainWater = false`.

## Layout
    default.project.json
    src/shared   Config, Calendar (events, weather), Titles (annual rules)
    src/server   Main.server.lua + Services/ (Data, Core, World, NPCs, Combat,
                 Ships, Social, Activities, Events, Competition, Admin)
    src/client   Main.client.lua (HUD, menus, touch and PC controls)
    tests/run.py offline checks
    docs/        STATUS.md (features, gaps, test checklist)

## Rules I had to choose (please confirm)
- Times are UTC. Marine Invasion runs all Saturday and Sunday. The grand event is the last Monday-Sunday week fully inside the month.
- Pirate King: must be first in all six categories and above each minimum; otherwise vacant.
- Marine King: must pass every minimum, then highest average share of the leader. Marine Hero: same method over captures, combat, recruits.
- First crowned season is 2027 (`C.FirstSeasonYear`), so a late-2026 launch does not crown anyone after a few days.
- The 1% contract is rolled once per player per invasion, after 50 contribution points.
- During an invasion, players pick either side for that battle.

## Assets
There are no external models, sounds, animations or images. Everything is built from parts and terrain.
To replace a blockout, edit `World.lua` (islands), `Ships.lua` `build()` or `NPCs.lua` `spawn()`; keep part names, seats and prompts.

## Changes in the repair pass
- New `Services/Guard.lua`: server movement checks (revert, log, kick after 12 strikes in 5 min; never bans). Tune the limits at the top.
- NPCs use real R15 rigs built at startup (blockout fallback). Default Roblox animation ids: verify they play.
  Extend with `NPCs.register(name, fn)` and `behaviour = name` in a spawn spec (for dialogue, trainers, bosses).
- Ships: momentum, hull/island/map-edge collision, stranger seat ejection, Dock button, persistent hull damage.

## Tests
`python3 tests/run.py` (needs a Lua 5.3/5.4 shared library): syntax, calendar and title rules, references, and a simulation
(`tests/sim.lua`, a rough fake of Roblox) that runs server and client. Passing it does not prove it works in Roblox.

Rojo build: `rojo build -o MrOtaku.rbxlx` (not yet run; Rojo was unavailable).
