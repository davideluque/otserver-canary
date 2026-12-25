# Status of Ardora on Canary

Every session starts here. This file is public: no passwords, private paths, player data or Tibia graphics.

**The goal:** Ardora runs on Canary with the real Tibia world. The owner agreed to the [plan](ardora/plan.md) on 2026-12-24.

| Stage | What | State |
|---|---|---|
| 1, server | 8.60 patch, walking speed, settings, lasting trial server | done |
| 1, web client | Canary profile for 8.60 | on its `main`; the quiver follows, in its own repository |
| 1, bots | Canary profile for 8.60 | in work, in its own repository |
| 2 | 15.25 in the web client | not started. **Do not begin without the owner** |
| 3 | Modern windows, one by one | later |

## Rules of this repository

- `main` is an exact copy of Canary's `main`. Nothing of ours goes there.
- Our work is on **`ardora`**, through small pull requests into `ardora`. The person or session that opens one tests and merges it.
- Issues and pull requests go only to `davideluque/otserver-canary`, never to the original project. Name the repository in every `gh` command (`-R davideluque/otserver-canary --base ardora`), because `gh` may choose the original for a fork.
- When 8.60 and today's Tibia differ, follow today's Tibia. The exceptions are the owner's decisions in the [plan](ardora/plan.md): rates, walking speed, PvP, spells by level, and prey, wheel and forge off for now.
- Our changes stay few and small. Each one makes the next update harder. A new idea becomes an issue first.
- Canary runs only in containers, with ports on 127.0.0.1 only. No login of a person ever goes into a container.
- No GitHub checks run here. Run `ardora/server.sh check` and `ardora/server.sh test` yourself and say so in the pull request.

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
| Attack speed (wands, bows, melee) and walking speed are settings; level 1 walks like a level 100 | `ardora/config.lua`, `player_speeds.hpp` | The owner's wish, as on the 8.60 server |

Settings are not changes to Canary: they are in `ardora/config.lua` and `ardora/stages.lua`.

## Where things are

| What | Where |
|---|---|
| Plan, decisions, steps | [ardora/plan.md](ardora/plan.md) |
| What a client or bot must do differently here | [ardora/canary-profile.md](ardora/canary-profile.md) |
| Recorded example messages | [ardora/messages](ardora/messages) |
| Build, start, backups, accounts, updates | [ardora/server.md](ardora/server.md) |
| Read-only game API for the dashboard | [ardora/api.md](ardora/api.md), `ardora/api/` |
| Rates and settings | `ardora/config.lua`, `ardora/stages.lua` |

## Where we stopped (2026-12-25, 01:30 UTC)

The lasting server runs, and nothing is half done. It runs the version of pull request #27: quivers, the house fix, open containers after a reconnect, and the game API on port 7580. The bots and the dashboard use it.

Merged but not live yet: #28 (the API's `longest_pause_ms` counted the server's start). It needs only `deploy` and `restart`; do it together with the next change. Before a restart: tell the web client and bot sessions, wait until their characters are out, make a backup.

## Next

1. **#29**: two beds on the same tiles lose half of each at a restart. First find out how two beds got onto one place. Small.
2. A new level 1 character cannot carry all its first items; one is dropped with an error in the log. Seen with Owner Beginner. Small.
3. **#3**, shop and fighting with the controller, together with the web client session and the owner. Medium.
4. **#5**, the bots on the big map, together with the bots session. First results: five bots for three hours, no deaths, no lost connection. Open: shooting from the quiver. Medium.
5. Not tested: blue and red quivers.
6. **Before the server ever goes online:** new long passwords for all accounts. The one of `owner` is short on purpose while the server is private.
7. When nobody needs the trial copy of the web client any more, it can go.
