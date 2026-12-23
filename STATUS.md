# Status

"Implemented" means code is written and passes offline checks. **No feature has been runtime tested.**

## Implemented
- Session-locked saving, autosave, shutdown save; server-side validation and rate limits
- Levels, stat points, rebirth, sword and power mastery, 4 weapons, 5 original powers, Resolve Ward/Sense
- 5 seas; 25 major, 50 small, 20 hidden islands; 5 fortresses; 10 underwater sites; 30 wrecks (all blockouts)
- Discovery, treasure, chart clues, journal, pillar puzzles, weather, 6 quests
- Camp enemies and bosses; 5 ship classes, upgrades, crew seats, cannons, sinking
- Crews (also used as Marine units), territory, duels, secret alliances and exposure, betrayal, trading
- Marine contract, officer recruitment, defection
- Shops, rotating black market, bounties
- Weekend invasion, four rotating month-end events, rewards claimed once, event log, admin overrides
- Global annual rankings, title history, crew legacy titles
- Admin: give, gift-all, start/stop events, announcements, streamer notices
- HUD, menus, map, touch buttons, low graphics setting

## Incomplete or missing
- Islands are generic blockouts: no distinct Wano/Egghead-scale architecture or cultures
- No art, animations, sound or music; NPCs are two-part figures that do not animate
- No NPC dialogue, story or lore
- No training areas
- No crew achievements or formal crew wars
- Fleet: many ships can be owned but only one sails at a time; no escorts or formations
- Marines share the quest list with pirates; no Marine-only missions or ranks beyond reputation titles
- Final period: pirate positions, treasure chart, double pirate chest berries and one finale quest only; no special recruitment or faction-exclusive missions
- Pirates have no dedicated bounty-hunting rewards against players
- Settings offers only low graphics; inventory and menus are list-style, not a polished art-directed UI
- No monetisation

## Known limitations and risks
- **No speed/teleport/fly anti-cheat.** Exploiters could cheat exploration, territory and positioning
- Ships are moved by script: characters can ride only while seated; steering with anchored VehicleSeats needs Studio verification
- Ship collision is a simple island-radius check; no ship-to-ship collision
- Each server runs its own battle; schedules, scores, overrides, territory, gifts, announcements and rankings are shared
- Cross-server updates can lag; a missed message is picked up by polling (territory only on server start)
- Trades are not atomic across the two saves
- Rankings can be gamed by colluding (berry transfers, staged fights, recruiting alt accounts); daily limits only slow this
- A title is finalised by the first server running after 1 Jan 01:00 UTC
- Vitality changes apply on next respawn
- Performance on low-end phones is unmeasured

## Test status
Done: Lua syntax check of all files; calendar rules for 2026-2030; title tie/vacancy rules; module reference and client-to-server action checks.
Not done: anything in Roblox (physics, UI layout, DataStores, MessagingService, multiplayer, mobile, performance).

## Studio test checklist
1. Server starts with no errors; you spawn at Port Sunrise
2. Earn berries, rejoin, confirm they persist
3. Launch a ship, steer, fire; test on phone
4. Two players: duel, ally, trade, crew, territory
5. As admin: start and stop each event; confirm one reward only, including after rejoining
6. Confirm a non-admin gets no Admin tab
7. Two live servers: announcements, gifts, rankings
8. Title finalisation only happens after a year ends; to test earlier, seed a past year’s ordered stores under a test DataPrefix, lower the minimums and set FirstSeasonYear to that year
