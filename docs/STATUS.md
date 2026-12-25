# Status of Ardora on Canary

Every session starts here. This file is public: no passwords, private paths, player data or Tibia graphics.

**The goal:** Ardora runs on Canary with the real Tibia world. The owner agreed to the [plan](ardora/plan.md) on 2026-12-24.

| Stage | What | State |
|---|---|---|
| 1, server | 8.60 patch, walking speed, settings, lasting trial server | done |
| 1, web client | Canary profile for 8.60 | in work, in its own repository |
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
| Level 1 walks like a level 100 | `data/XML/vocations.xml` | The owner's wish, as on the 8.60 server |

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

## Next

1. The web client's Canary profile, then the bots' (each in its own repository).
2. The open issues, in this order: bugs, then the tests labelled `later`.
3. When the web client has its profile: the owner's local copy of the trial client can go.
