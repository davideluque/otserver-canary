# Status of Ardora on Canary

Every session starts here. This file is public: no passwords, private paths, player data or Tibia graphics.

**The goal:** Ardora is the real Tibia world of today, only faster, for the owner and a few friends. They play in the browser.

| What | State |
|---|---|
| Game server | runs as a lasting trial server, since 2026-12-24 |
| Fast game: attacks, steps and levels for short sessions | live since 2026-12-25 |
| Web client and bots | play on it with the 8.60 messages, each from its own repository |
| Going online | the [guide](ardora/go-live.md) and the package are being tried out (#76 to #82). **Only the owner puts it online**; nothing is installed yet |
| 15.25 in the web client, and its modern windows | later. **Do not begin without the owner** |

## What the owner decided

- **The game:** the same spells, monsters, dangers, items and rules as in Tibia today, only faster. How fast is all in one file, `ardora/pace.lua`, with the sets `fast` (used) and `classic`. Monsters stay as they are, and extra damage never counts against players.
- **PvP** is open, as in today's Tibia, chosen with secure mode. On the real server the protection level is 8 unless the owner changes it.
- **New players** start in Rookgaard without a vocation. Spells are known by level, without a teacher.
- **The old 8.60 server's database is kept.** Everybody started again here, and nothing of the old one is deleted.
- **Off until their windows exist:** prey, hunting tasks, wheel, forge, boosted boss, loyalty.
- **15.25:** the web client learns it one day; until then everything speaks 8.60. No additions of our own to the 8.60 messages without need: each one makes every update of Canary harder.

## Rules of this repository

- `main` is an exact copy of an older `main` of Canary. Nothing goes there, no updates either: a push would start Canary's workflows. [How to update](ardora/server.md#taking-an-update-from-canary).
- Our work is on **`ardora`**, through small pull requests into `ardora`. The person or session that opens one tests and merges it.
- Issues and pull requests go only to `davideluque/otserver-canary`, never to the original project. Name the repository in every `gh` command (`-R davideluque/otserver-canary --base ardora`), because `gh` may choose the original for a fork.
- When 8.60 and today's Tibia differ, follow today's Tibia. The exceptions are the owner's decisions above.
- Our changes stay few and small. Each one makes the next update harder. A new idea becomes an issue first.
- On `ardora` only our own workflows exist (`.github/workflows/ardora-*`): they may read, use no secrets and publish nothing.
- On this trial machine Canary runs only in containers, with ports on 127.0.0.1 only. No login of a person ever goes into a container.
- GitHub runs no checks by itself here. Run `ardora/server.sh check` and `ardora/server.sh test` yourself and say so in the pull request.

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
| Connections from 127.0.0.1 are never blocked | `ban.cpp` | Web client, bots and dashboard share one address |
| A house's wall is just a wall, also for somebody who is not invited | `housetile.cpp` | A wall asked for an invitation; now it says "Sorry, not possible" (#62) |
| Monsters do not drop Canary's example loot | `custom_monster_loot.lua` | Every monster gave Christmas tokens (#63) |
| The banker checks amounts fully and understands "guild deposit" with an amount | `bank_system.lua` | Some amounts were not checked, and the command failed |
| Monsters without a bestiary entry cause no error | `taskboard/rules.lua` | They filled the log (#68) |
| Too many wrong passwords for an account make it wait a few seconds | `login_attempts.hpp`, a few lines in `iologindata.cpp`, `protocollogin.cpp`, `protocolgame.cpp` | Guessing passwords becomes very slow, and the right player still gets in (#67) |
| Lua's memory is cleaned in small slices | `lua_environment.cpp`, one line in `game.cpp` | The game stopped for 0.1 s every 10 minutes (#65) |
| A refused step does not cost the time of a whole step | `creature.cpp`, one line in `player.hpp` | In a crowd the character stood still for up to a second (#65) |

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

## Traps

- **Licences.** Canary is GPL-2.0: do not copy its code into the web client, which is MIT. OTClient is MIT too, but its module `game_wheel` has a closed licence and the origin of its pictures is unclear: use neither.
- **For a 15.25 client one day:** set `packetCompressionLevel = 0`, because the TV's old browser cannot unpack it, and check every packet against recordings to its last byte. Git keeps the old plan for it: `git show e8d10016d:docs/ardora/plan.md`.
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
