# Status of Ardora on Canary

Every session starts here. This file is public: no passwords, private paths, player data or Tibia graphics.

**The goal:** Ardora runs on Canary with the real Tibia world. The owner agreed to the [plan](ardora/plan.md) on 2026-12-24.

| Stage | What | State |
|---|---|---|
| 1, server | 8.60 patch, walking speed, settings, lasting trial server | done |
| 1, web client | Canary profile for 8.60 | on its `main`; the quiver follows, in its own repository |
| 1, bots | Canary profile for 8.60 | they play here: 15 bots for three hours without a server fault. The full eight-hour run is still to come (#48) |
| Fast game | Fast attacks, steps and levels in short sessions | done, live since 2026-12-25 |
| Real server | Package and [guide](ardora/go-live.md) | ready. **Only the owner installs it**; nothing is installed yet |
| 2 | 15.25 in the web client | not started. **Do not begin without the owner** |
| 3 | Modern windows, one by one | later |

## Rules of this repository

- `main` is an exact copy of an older `main` of Canary. Nothing goes there, no updates either: a push would start Canary's workflows. [How to update](ardora/server.md#taking-an-update-from-canary).
- Our work is on **`ardora`**, through small pull requests into `ardora`. The person or session that opens one tests and merges it.
- Issues and pull requests go only to `davideluque/otserver-canary`, never to the original project. Name the repository in every `gh` command (`-R davideluque/otserver-canary --base ardora`), because `gh` may choose the original for a fork.
- When 8.60 and today's Tibia differ, follow today's Tibia. The exceptions are the owner's decisions in the [plan](ardora/plan.md): rates, walking speed, PvP, spells by level, and prey, wheel and forge off for now.
- Our changes stay few and small. Each one makes the next update harder. A new idea becomes an issue first.
- On `ardora` only our own workflows exist (`.github/workflows/ardora-*`): they may read, use no secrets and publish nothing.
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
| Attack speed for each kind of weapon and walking speed are settings | `player_speeds.hpp`, a few lines in `player.cpp` | The game must feel fast |
| Extra damage only against monsters; no tiredness | `scripts/ardora/pace.lua` | The same |
| More coins in a body, counted once; a boss reward gives more than one stack | `monstertype.lua`, `container.lua` | The same |
| The Oracle takes newcomers above level 9 too, and asks again before it changes anything | `the_oracle.lua`, `rookgaard_advance.lua` | Levels come fast, so nobody may be locked in |
| The Oracle gives the starting set of the new vocation | `the_oracle.lua`, `send_first_items.lua` | Nobody starts the mainland with a club |
| Captain Charles in Port Hope answers the first request, and his shortcut works | `charles.lua` | He ignored it after every start (#59) |
| Secure mode of 8.60 works as today's PvP modes | `cipsoft860.hpp`, `protocolgame.cpp` | Open PvP as in Tibia today |
| Connections from this machine are never blocked | `ban.cpp` | Web client, bots and dashboard share one address |
| A house's wall is just a wall, also for somebody who is not invited | `housetile.cpp` | A wall asked for an invitation; now it says "Sorry, not possible" (#62) |
| Monsters do not drop Canary's example loot | `custom_monster_loot.lua` | Every monster gave Christmas tokens (#63) |
| Monsters without a bestiary entry cause no error | `taskboard/rules.lua` | They filled the log (#68) |
| Too many wrong passwords for an account make it wait a few seconds | `login_attempts.hpp`, a few lines in `iologindata.cpp`, `protocollogin.cpp`, `protocolgame.cpp` | Nobody can guess passwords, and the right player still gets in (#67) |
| Lua's memory is cleaned in small slices | `lua_environment.cpp`, one line in `game.cpp` | The game stopped for 0.1 s every 10 minutes (#65) |
| A refused step does not cost the time of a whole step | `creature.cpp`, one line in `player.hpp` | In a crowd the character stood still for up to a second (#65) |
| Three unjustified kills within 24 hours bring the red skull, six the black one | one number in `player.cpp` | Canary counted only 4 hours, but told the player 24 (#88) |

Settings are not changes to Canary: they are in `ardora/config.lua`. **How fast the game is** (attacks, damage, walking, experience, skills, loot, gold) is all in one file, `ardora/pace.lua`, with the sets `fast` and `classic`.

## Where things are

| What | Where |
|---|---|
| Plan, decisions, steps | [ardora/plan.md](ardora/plan.md) |
| What a client or bot must do differently here | [ardora/canary-profile.md](ardora/canary-profile.md) |
| Recorded example messages | [ardora/messages](ardora/messages) |
| Build, start, backups, accounts, updates | [ardora/server.md](ardora/server.md) |
| Kit and guide for the real server (the owner installs it) | `ardora/live/`, [ardora/go-live.md](ardora/go-live.md) |
| Read-only game API for the dashboard | [ardora/api.md](ardora/api.md), `ardora/api/` |
| Friends make their own account in the browser, off until the owner switches it on | [ardora/signup.md](ardora/signup.md), `ardora/signup/` |
| Settings | `ardora/config.lua`; the pace of the game in `ardora/pace.lua` |

## Traps

- **Never switch the branch in the folder the running server was started from.** Its containers read `ardora/docker` from there. Keep it on `ardora` and work in a separate worktree.
- **`backup` comes before `stop`:** `stop` stops the database too, and a backup after it fails.
- Without `ARDORA_HOME`, `ardora/server.sh` means the folder `ardora-server` beside the repository. In a worktree next to the main one that is the **running** server. For a test copy set `ARDORA_HOME`, `ARDORA_PROJECT` and the four `PORT_...` variables of `ardora/docker/compose.yml`, and unset them afterwards.
- For the first minute after a start, the game API says `server_online: false`.
- Harmless in the log: "Player parameter for npc ... is missing" (somebody logged out before the answer), "executed as root user" (the root of a rootless container), and `io_uring` at the database's start.
- A connection that sends more than 25 packets a second is closed. Simulated players at the fast pace stayed at 12 or less.
- With today's graphics, coins are changed by using them **on themselves**; a plain use is refused.
- A character whose connection dies in a fight stays in the game until the idle timer removes it.
- A tool that raises skills must stop at the server's maximum: an endless loop there hangs the whole server.
- GitHub needs a moment after a push before a pull request can be merged, and about a minute before a new release file can be downloaded.

## What is next

Everything open is an issue. The pinned one, [Order of work](https://github.com/davideluque/otserver-canary/issues/44), lists them in order: take the first, close it with a short result, read the list again. New bugs and wishes become an issue first; ideas outside the current order go into [Later](https://github.com/davideluque/otserver-canary/issues/42).

Before a restart of the lasting server: tell the web client, bots and dashboard sessions, wait until nobody plays, make a backup. Tell them again when it is back.
