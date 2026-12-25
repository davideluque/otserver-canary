# The server: build, run, back up, update

One script does everything: `ardora/server.sh`. It needs only Docker and `rsync`. Data, passwords, backups and the map live outside the repository, in `$ARDORA_HOME` (without it: a folder `ardora-server` beside the repository).

## First time

```bash
ardora/server.sh images     # two container images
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

The server saves every 15 minutes. A backup is made at every start and every 6 hours, and kept for 30 days in `$ARDORA_HOME/backup`. It starts again by itself after a crash or a reboot (see below).

## A new player

```bash
ardora/server.sh new-account anna                          # asks for a password, 8 to 29 signs
ardora/server.sh new-character anna "Anna Bell" female     # or male
```

The character starts in Rookgaard at level 1 without a vocation, with a club, a jacket, a torch and apples. At level 8 it goes to the Oracle above the academy, chooses a town and a vocation, and lands in that town. As in Tibia, the Oracle sends nobody away **from level 10 on**, and with our 5x experience that comes quickly: the game says so at level 8. The first wand or rod is a gift of the magic shops.

Many bots at once: `ardora/server.sh new-bots <list> <output>`, explained in `ardora/scripts/people.py`.

## Safety

- **Default administrator.** Canary's `schema.sql` brings an account `god` with a known password. `init` deletes it together with the sample characters, `start` and `restore` refuse a database that still has it, and `ardora/tests/database_test.sh` proves both sides.
- The database and the server have no way to the internet. A small gateway publishes the ports.
- The containers were tested with rootless Docker, where "root" inside is an ordinary user outside. With ordinary Docker, give the server its own user first.
- Passwords are stored by Canary as plain SHA-1, because its 8.60 login reads nothing else. Use long random passwords, never one used elsewhere. **The password of `owner` is short on purpose, to type it with a controller. It must change before the server goes online.**

## The game API

The server appends what happens to files in `$ARDORA_HOME/events` (one a day, a week is kept). The container `api` reads them, and the database through the user `ardora_api`, which can only SELECT the columns in `ardora/sql/api-user.sql`; `start` and `restart` set exactly these rights again. Its own memory is `$ARDORA_HOME/api/api.sqlite`; without that file it starts again from the last week of events.

The game never waits for the API: a line that cannot be written is dropped. To switch the events off, remove `ARDORA_EVENTS` from `ardora/docker/compose.yml` and restart. Stopping only the API: `docker stop ardora-api-1`.

## After a crash

The server runs under gdb. A crash writes a full report into `$ARDORA_HOME/crash` with the exact version. Put the crashed thread's lines into an issue. `ardora/tests/force-stop-order.gdb` shows how #2 was provoked. The server comes back by itself; in the test that took 35 seconds.

## Test accounts

| Account | Characters |
|---|---|
| `owner` | one per vocation at level 8, a level 1 beginner |
| `client1`, `client2` | level 60 of every vocation and a beginner; a partner for parties and trades |
| `bot1` to `bot20` | one each at level 8 |
| `gm` | a game master for tests |

The passwords are in `$ARDORA_HOME/private.env`.

## Seen on the running server (2026-12-24)

| Check | Result |
|---|---|
| Step time, level 1 and level 100 | 316 and 226 ms on the same ground |
| Attacks | every 2.0 seconds |
| One player attacks, the other fights back | The attacker gets a white skull and the block. The other gets neither |
| Experience at level 60 | 3x, and 1.5 times on top while well rested (Tibia's stamina rule, `staminaSystem`) |
| Deposit, withdraw, balance | work |
| Default account | refused at login, and the server does not start with it |
| Damaged database | restored from a backup, everything back |
| Stop with players among monsters, in the order of #2 | clean, 2 of 2 |

## 20 players for two hours (2026-12-24)

20 simulated players at level 60 walked, fought and talked for 125 minutes on a separate copy with 2 cores and 5 GB, at low priority on a machine shared with other work.

| Measured | Result |
|---|---|
| Kicks, failed logins, unreadable packets | 0, 0, 0 |
| Memory of the server | 1.50 GB at the start, 1.56 GB at the end, rising more and more slowly |
| Memory of the database | about 94 MB |
| Answer time | usually 31 ms. In 15 of 122 minutes the slowest answer took over 0.1 s, twice about 2 s |
| Saves, every 15 minutes | 0.20 to 0.52 s |
| Processor | about 3% of one core, at most 7% |

One 2-second answer came while another test server started on the same machine, the other in a minute with a save of 0.52 s. The cause of the second is not proven.

## After a reboot of the machine

Rootless Docker must start without a login: `systemctl --user is-enabled docker` says `enabled`, and `loginctl show-user "$USER" -p Linger` says `Linger=yes`. If not: `systemctl --user enable docker` and `sudo loginctl enable-linger "$USER"`. All containers have `restart: unless-stopped`, so they come back unless someone stopped them.

Checked without a reboot: these settings, and a server that starts before its database. It waits, and was online 26 seconds after the database started. A real reboot has not been tried.

## Taking an update from Canary

1. Bring `main` up to Canary's `main`. It must be a plain fast-forward.
2. Make a branch from `ardora` and merge the commit you want.
3. Read what changed in `protocolgame.cpp` and `schema.sql`. If Canary fixed one of our changes itself, drop ours.
4. `ardora/server.sh check`, `ardora/server.sh test`, then build, `ardora/tests/house_items_test.sh`, and log in with 8.60 and 15.25.
5. Back up. Then merge, deploy and restart. Canary updates the database itself, so going back needs the backup.

82 of Canary's 330 commits in the last 12 months touched only data files. A new Tibia version locks out the older 15.x client: then the web client goes first.
