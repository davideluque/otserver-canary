# Status of Ardora on Canary

Where things stand and what comes next. The rules and traps for working here are in [CLAUDE.md](../CLAUDE.md).

**The goal:** Ardora is the real Tibia world of today, only faster, for the owner and a few friends. They play in the browser.

| What | State |
|---|---|
| Game server | live for the owner and a few friends, on a machine of its own, since the end of December 2026. The trial server is stopped; its world is kept |
| Fast game: attacks, steps and levels for short sessions | live since 2026-12-25 |
| Web client and bots | play on it with the 8.60 messages, each from its own repository |
| Changes to the live server | **only the owner makes them**, with the [guide](ardora/go-live.md) and a package made and tried here. The next one: #173 |
| 15.25 in the web client, and its modern windows | later. **Do not begin without the owner** |

## What the owner decided

- **The game:** the same spells, monsters, dangers, items and rules as in Tibia today, only faster. How fast is all in one file, `ardora/pace.lua`, with the sets `fast` (used) and `classic`. Monsters stay as they are, and extra damage never counts against players.
- **PvP** is open, as in today's Tibia, chosen with secure mode. On the real server the protection level is 8 unless the owner changes it.
- **New players** start in Rookgaard without a vocation. Spells are known by level, without a teacher.
- **The old 8.60 server's database is kept.** Everybody started again here, and nothing of the old one is deleted.
- **Off until their windows exist:** prey, hunting tasks, wheel, forge, boosted boss, loyalty.
- **15.25:** the web client learns it one day; until then everything speaks 8.60. No additions of our own to the 8.60 messages without need: each one makes every update of Canary harder.

## What we changed in Canary

| Change | Where | Why |
|---|---|---|
| 8.60 clients get packets they can read | `cipsoft860.hpp`, a few lines in `protocolgame.cpp` | Canary's 8.60 support was young and lost data |
| Friend list, own private channel, effect removal for 8.60 | `protocolgame.cpp` | Friends online were shown offline, and more |
| The game thread finishes before the thread pool closes | `thread_pool.cpp` | Crash while stopping (#2, fixed) |
| A bed can be used | `bed.cpp` | Canary asked for movable beds, and there are none (#15) |
| A new connection keeps its target; a client that loses it is told | `player.cpp`, `protocolgame.cpp` | The first attack after a reconnect stopped (#14) |
| Things in houses survive a restart, and a start that failed saves nothing | `iomapserialize.cpp`, `game.cpp` | Everything in all houses could be lost (#19) |
| After a reconnect the client hears again which containers are open | `player.cpp` | The first press on an open backpack or quiver did nothing (#22) |
| New paladins start with a bow and a filled quiver | `send_first_items.lua` | Arrows come from a quiver, as in Tibia today |
| An event log for the game API | `event_log.hpp`, `event_log.cpp`, one line each in `metrics.hpp`, `npc.cpp`, `npc_functions.cpp`, three in `game.cpp`, `scripts/ardora/game_events.lua` | The dashboard shows what happens in the game |
| The login text names the boosted boss only when there is one | `login.lua` | They are off here (#12) |
| Attack speed for each kind of weapon and walking speed are settings | `player_speeds.hpp`, a few lines in `player.cpp` | The game must feel fast |
| Extra damage only against monsters; no tiredness | `scripts/ardora/pace.lua` | The same |
| More coins in a body, counted once; a boss reward gives more than one stack | `monstertype.lua`, `container.lua` | The same |
| Vascalir takes newcomers at any level, mission 6 of The Rookie Guard can be finished, and a first letter names places worth finding | `vascalir.lua`, `mission06_run_like_wolf.lua`, `send_first_items.lua` | Levels come fast, and the island is worth exploring |
| The Oracle takes newcomers above level 9 too, and asks again before it changes anything | `the_oracle.lua`, `rookgaard_advance.lua` | Levels come fast, so nobody may be locked in |
| The Oracle gives the starting set of the new vocation | `the_oracle.lua`, `send_first_items.lua` | Nobody starts the mainland with a club |
| Captain Charles in Port Hope answers the first request, and his shortcut works | `charles.lua` | He ignored it after every start (#59) |
| Secure mode of 8.60 works as today's PvP modes | `cipsoft860.hpp`, `protocolgame.cpp` | Open PvP as in Tibia today |
| Connections from 127.0.0.1 are never blocked | `ban.cpp` | Web client, bots and dashboard share one address |
| A house's wall is just a wall, also for somebody who is not invited | `housetile.cpp` | A wall asked for an invitation; now it says "Sorry, not possible" (#62) |
| Monsters do not drop Canary's example loot | `custom_monster_loot.lua` | Every monster gave Christmas tokens (#63) |
| The banker checks amounts fully and understands "guild deposit" with an amount | `bank_system.lua` | Some amounts were not checked, and the command failed |
| Monsters without a bestiary entry cause no error | `taskboard/rules.lua` | They filled the log (#68) |
| Too many wrong passwords for an account make it wait a few seconds | `login_attempts.hpp`, a few lines in `iologindata.cpp`, `protocollogin.cpp`, `protocolgame.cpp` | Guessing passwords becomes very slow, and the right player still gets in (#67) |
| Lua's memory is cleaned in small slices | `lua_environment.cpp`, one line in `game.cpp` | The game stopped for 0.1 s every 10 minutes (#65) |
| A refused step does not cost the time of a whole step | `creature.cpp`, one line in `player.hpp` | In a crowd the character stood still for up to a second (#65) |
| Three unjustified kills within 24 hours bring the red skull, six the black one | one number in `player.cpp` | Canary counted only 4 hours (#88) |
| A refused attack names secure mode when that is the reason | `expert_pvp.cpp`, used in `combat.cpp` and `spells.cpp` | "You may not attack this player." looked as if fights were off (#92) |
| A normal save shows players nothing and leaves the floor alone | `save_interval.lua`, one setting | A red warning every 15 minutes for a sixth of a second, and dropped loot was gone (#96) |
| Hotkeys and other choices are kept for each character, and the client hears how long the food lasts | `player_choices.lua` | The same on every device, and a hungry icon (#69, #70) |
| The daily restart is announced twice, in plain words | `global_server_save.lua` | A red countdown every minute. The bots listen for the words "Ardora restarts in" (#96) |
| What is sent to a full backpack goes into the bags inside it | one function in `player.cpp` | With a full backpack loot was refused although a bag in it had room (#104) |
| 8.60 clients can loot all bodies nearby with one press | one function in `game.cpp`, a few lines in `protocolgame.cpp`, one in `player_choices.lua` | As in Tibia today, and the client can't choose containers for loot (#105) |
| A fire, poison or energy field hurts whoever stands where it is thrown | a few lines in `combat.cpp` | It did nothing until they walked (#110) |
| One setting divides the chance of every raid of the old list | `raids.hpp`, one line in `raids.cpp`, the setting `raidsRarer` | 18 raids a day, the orcs at Thais every three days (#113) |
| A clicked way starts at once, and a new click forgets the thing clicked before | one line each in `game.cpp`, `creature.cpp` and `protocolgame.cpp` | A click waited a whole step before it began, and the character went back to the old thing (#111) |
| Things left in a house reach the owner's inbox, also out of chests and racks | a few lines in `house.cpp` | They stayed on the floor for the next owner, and what was in furniture vanished (#134) |
| The event log is written in a thread of its own | `event_log.hpp` | The whole game waited while the disk was busy (#139) |
| Raids choose their places without looking at every square | `zones.lua`, `encounters.lua` | A big raid stopped the game for over a second (#143) |
| No messages about the daily reward for 8.60 clients | `daily_reward.lua` | They have none to collect (#144) |
| Old quests can be finished, and none pays twice | many small places in `data-otservbr-global`; `tests/lua/test_ardora_quest_steps.lua` and its neighbours check them | One mistake, a lost item or another player ended them for good (#146, #151, #152, #155, #164, #165, #171, #172) |
| Scripts no longer ask for storages or monsters that don't exist, but for a few known ones | `storages.lua` and many scripts, checked by `test_ardora_missing_names.lua` | They did nothing, or stopped with an error (#169) |
| The save every 15 minutes goes one character at a time while the game goes on, and no character is saved only half | `save_interval.lua`, `save_manager.cpp`, `database.cpp`, `iomapserialize.cpp`, `iologindata_save_player.cpp` | It stopped the game for everybody at once (#154), and a broken connection to the database lost things (#168) |
| The waiting list lets the right player in | `waitlist.cpp` | Premium players were taken off the wrong list (#168) |
| A dead character leaves the party when nobody comes back | `player.cpp`, `protocolgame.cpp` | It stayed in the party and stopped the shared experience (#148) |
| An NPC answers when it is greeted a second time | `data/npclib/npc_system` | After a reload of the page nobody answered (#149) |
| The client hears how many of each thing a character carries | `item_counts.hpp`, a few lines in `player.cpp` and `protocolgame.cpp` | For the numbers on the hotkeys (#150) |
| The loot button follows a list that each character keeps | `game.cpp`, `player_choices.lua` | What to take, and what never (#153) |
| A player sees their unjustified kills, with `!frags` or as a list in the client | `frags.lua`, `player_choices.lua` | As in Tibia today (#166) |
| The game tells its players that the server closes | `scripts/ardora/closing.lua` | For work on the machine (#147) |

Settings are not changes to Canary: they are in `ardora/config.lua` and `ardora/pace.lua`.

## Where things are

| What | Where |
|---|---|
| What a client or bot must do differently here | [ardora/canary-profile.md](ardora/canary-profile.md) |
| Recorded example messages | [ardora/messages](ardora/messages) |
| Build, start, backups, accounts, updates | [ardora/server.md](ardora/server.md) |
| Kit and guide for the real server (the owner installs it) | `ardora/live/`, [ardora/go-live.md](ardora/go-live.md) |
| Read-only game API for the dashboard | [ardora/api.md](ardora/api.md), `ardora/api/` |
| Friends make their own account in the browser, off until the owner switches it on | [ardora/signup.md](ardora/signup.md), `ardora/signup/` |
| Settings | `ardora/config.lua`; the pace of the game in `ardora/pace.lua` |

## What is next

Development rests since 31 December 2026, until the owner says go. Everything open is [an issue](https://github.com/davideluque/otserver-canary/issues); #173, the next version for the live server, comes first. New bugs and wishes become an issue first; small ideas go into [Later](https://github.com/davideluque/otserver-canary/issues/42).
