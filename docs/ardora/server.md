# The server: build, run, back up, update

One script does everything: `ardora/server.sh`. It needs Git, Docker with Compose, `rsync` and Python 3.10 or newer. Passwords, backups and the map live outside the repository, in `$ARDORA_HOME` (without it: a folder `ardora-server` beside the repository). The database is in a Docker volume of its own.

## First time

```bash
ardora/server.sh images     # three container images
ardora/server.sh init       # passwords (private.env, readable only by you) and an empty database
ardora/server.sh accounts   # test accounts
ardora/server.sh build      # long: 10 minutes to an hour with 2 cores, the first time compiles the libraries too
# put otservbr.otbm from Canary's release v3.6.1 into $ARDORA_HOME/map
ardora/server.sh deploy
ardora/server.sh start
```

| Port, on 127.0.0.1 only | For |
|---|---|
| 7571 | login |
| 7575 | game, 8.60 |
| 7572 | game, 15.25 |
| 7580 | the read-only [game API](api.md) for the dashboard |

## Every day

| Wish | Command |
|---|---|
| Is it running? | `ardora/server.sh status` |
| Stop, start | `ardora/server.sh stop`, `ardora/server.sh start` |
| Change how fast the game is | Edit `ardora/pace.lua`, then `deploy` and `restart`. No build |
| Change another setting | Edit `ardora/config.lua`, then `deploy` and `restart` |
| Back up now | `ardora/server.sh backup` |
| Go back to a backup | `ardora/server.sh restore <file>`, then `start`. The current data is saved first |

The server saves every 15 minutes. A backup is made after `start` and every 6 hours, and kept for 30 days in `$ARDORA_HOME/backup`; the ones you make yourself stay. `restart` makes none. It starts again by itself after a crash or a reboot (see below).

**Who is in the game?** `curl -s 'http://127.0.0.1:7580/v1/players?online=1'` shows the names. It can be some minutes behind: before a restart, look in the log too (`ardora/server.sh logs`, "has logged in" and "has logged out").

## Putting a change live

1. Test it on a copy, merge it into `ardora`, and pull `ardora` in the folder the server runs from.
2. Look that nobody is in the game, and ask the owner. Tell the web client, bots and dashboard sessions.
3. If C++ code changed: `build` first. `deploy` takes the last built program and does not notice that it is old.
4. In this order: `backup`, `stop`, `deploy`, `start`. (`stop` stops the database too, so a backup after it fails.)
5. Wait for `Ardora server online!` in the log, about 15 seconds, and tell the sessions again.
6. A package for the real server, also after a `build`: `ardora/live/release.sh <version> <folder>`, published as release `live-<version>` with its SHA256 in the text. Before that, compare it with the last package.

## The daily restart

Nothing outside the server does it: no timer, no cron job, no open chat. Canary itself warns the players from 06:00 UTC, saves and ends at about 06:05 (`globalServerSave...` in `config.lua.dist`). Docker starts the container again (`restart: unless-stopped`), and the game is back about a minute later. Seen on 25 December: the event log stops at 06:05:00 and goes on 66 seconds later. Players and bots online during it were not yet watched. After `ardora/server.sh stop` the server stays off, also at 06:05, until somebody runs `start`.

## A new player

```bash
ardora/server.sh new-account anna                          # asks for a password, 8 to 29 signs
ardora/server.sh new-character anna "Anna Bell" female     # or male
```

The character starts in Rookgaard at level 1 without a vocation, with a club, a jacket, a torch and apples. At level 8 it goes to the Oracle above the academy, chooses a town and a vocation, and lands in that town. With the set `fast` it takes newcomers of any level from 8 on and gives the starting set of the new vocation. With `classic` it is as in Tibia: it sends nobody away from level 10 on, and the first wand or rod is a gift of the magic shops.

Many bots at once: `ardora/server.sh new-bots <list> <output>`, explained in `ardora/scripts/people.py`. A line with `none`, `Rookgaard` and `1` at the end makes a beginner, the same as `new-character`.

## Safety

What was checked, and how the server for friends is protected: [security.md](security.md).

- **Default administrator.** Canary's `schema.sql` brings an account `god` with a known password. `init` deletes it together with the sample characters, `start` and `restore` refuse a database that still has it, and `ardora/tests/database_test.sh` proves both sides.
- The database and the server have no way to the internet. A small gateway publishes the ports.
- The containers were tested with rootless Docker, where "root" inside is an ordinary user outside. With ordinary Docker, give the server its own user first.
- Passwords are stored with Argon2. If the machine has no `python3-argon2`, the commands above calculate it in a container of the API image (`ardora-api:1`, or the one named in `ARDORA_API_IMAGE`). If they say that the container gave no answer, make the images again: `ardora/server.sh images`. The real server needs `python3-argon2`: `install.sh` installs it, and `ardora update` refuses without it. Accounts with the older form go on working.
- Use long random passwords, never one used elsewhere. The test accounts and their passwords never go to the real server: it starts with an empty database.

## The game API

The server appends what happens to files in `$ARDORA_HOME/events` (one a day, a week is kept). The container `api` reads them, and the database through the user `ardora_api`, which can only SELECT the columns in `ardora/sql/api-user.sql`; `start` and `restart` set exactly these rights again. Its own memory is `$ARDORA_HOME/api/api.sqlite`; without that file it starts again from the last week of events.

**Tell the players that the server closes:** write the minutes, a number from 1 to 99, into a file `closing` in the events folder, as the user the game runs as. Within five seconds everybody in the game reads "Ardora closes in 5 minutes. Please go to a safe place and log out.", and the file is gone. It only says it; stopping the server is your next step.

The game never waits for the API: a line that cannot be written is dropped. To switch the events off, remove `ARDORA_EVENTS` from `ardora/docker/compose.yml` and restart. Stopping only the API: `docker stop ardora-api-1`.

## After a crash

The server runs under gdb, started by `ardora/docker/run-server.sh` inside the container. This is wanted and permanent: gdb only watches, belongs to no chat or terminal, and comes back with every start. A crash writes a full report into `$ARDORA_HOME/crash` with the exact version. Put the crashed thread's function names and line numbers into an issue, never the values: they can contain names, passwords and private paths. `ardora/tests/force-stop-order.gdb` shows how #2 was provoked. The server comes back by itself; in the test that took 35 seconds.

## Test accounts

`ardora/server.sh accounts` makes them and lists them with their characters: one for the owner, two for the web client's tests, twenty for bots and a game master. The passwords are in `$ARDORA_HOME/private.env`, readable only by the user who runs the server.

## Numbers to compare with

If the server ever feels slow, these are what it did when all was well (December 2026, 2 cores).

| Measured | Result |
|---|---|
| Memory with 20 players, for two hours | game server 1.50 to 1.56 GB, database about 0.1 GB |
| Processor with 20 players | about 3% of one core, at most 7% |
| One step on the same ground, set `classic` | level 1: 316 ms, level 100: 226 ms |
| 30 connections at once to the server itself | from 127.0.0.1, as from the proxy on the real server, all 30 stay open; from another address, also through Docker's gateway, 5 stay open and 25 are closed |

## Rehearsal on GitHub's machines

`gh workflow run ardora-rehearsal.yml -R davideluque/otserver-canary` (it works only while `ardora` is the default branch on GitHub) builds the server on fresh x86 and ARM machines, runs the quick tests and the C++ unit tests, installs the package as in the [guide](go-live.md), and then plays, crashes, restores, updates and goes back (`ardora/tests/live_test.sh`). It also starts the package on an emulated old processor, because a package must run on any cheap machine. It publishes nothing. The map comes from Canary's public release, with a fixed checksum, and is gone with the machine.

## After a reboot of the machine

Rootless Docker must start without a login: `systemctl --user is-enabled docker` says `enabled`, and `loginctl show-user "$USER" -p Linger` says `Linger=yes`. If not: `systemctl --user enable docker` and `sudo loginctl enable-linger "$USER"`. All containers have `restart: unless-stopped`, so they come back unless someone stopped them.

Checked without a reboot: these settings, and a server that starts before its database. It waits, and was online 26 seconds after the database started. A real reboot has not been tried.

## Taking an update from Canary

1. `git fetch https://github.com/opentibiabr/canary.git main`. Push nothing to our `main`, open no pull request into it, and push no version tags: each of these would start Canary's own workflows, which build for hours and publish packages.
2. Make a branch from `ardora` and merge the commit you want with `git merge --no-commit FETCH_HEAD`. Canary's workflows can come back with it, so take them out before you commit: `git ls-files .github/workflows | sed '/\/ardora-/d' | xargs -r git rm -qf`, then `git commit`. `ardora/server.sh check` complains if one is left. Push only after that.
3. Read what changed in `protocolgame.cpp` and `schema.sql`. If Canary fixed one of our changes itself, drop ours.
4. `ardora/server.sh check`, `ardora/server.sh test`, then build, `ARDORA_HOME=... bash ardora/tests/house_items_test.sh`, and log in with 8.60 and 15.25.
5. Back up. Then merge, deploy and restart. Canary updates the database itself, so going back needs the backup.

82 of Canary's 330 commits in the last 12 months touched only data files. A new Tibia version locks out the older 15.x client: then the web client goes first.
