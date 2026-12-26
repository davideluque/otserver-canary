# Put Ardora online

For the owner of the server: step by step, from an empty Ubuntu 24.04 (x86 or ARM) to a friend who plays from their own computer. You run these steps; nothing here starts by itself before you do.

You work as `ubuntu`, a user with `sudo`. Every step says what it does and what you should see. **If you see something else, stop there.** Nothing after it is needed to stay safe.

In every command, replace `VERSION`, `SHA256` and `game.example` / `dashboard.example` with yours. The current version and its SHA256 are on the [releases page](https://github.com/davideluque/otserver-canary/releases), under the newest name that starts with `live-`. There is one package for each processor type, `x86_64` and `aarch64` (ARM), each with its own SHA256; `uname -m` shows which one your machine has.

| Part | What runs | Its own user | Reachable from outside |
|---|---|---|---|
| Game server | `ardora` | `tibia` | no |
| Game API, read-only | `ardora-api` | `ardora_api` | no |
| Accounts in the browser, off at first ([more](signup.md)) | `ardora-signup` | `ardora_signup` | only through nginx |
| Database | `mariadb` | `mysql` | no, not even through a port |
| Web client's proxy | `otclient-proxy` | `otweb` | only through nginx |
| Bots | `otbots` | `otbots` | no |
| Dashboard | `otdash` | `otdash` | only through nginx |
| nginx | `nginx` | `www-data` | **yes, ports 80 and 443** |

None of these users can log in, and none has rights beyond its own folder. No password or file of an older trial is used.

## Before you start

- Two names (domains) that point to the machine: one for the game, one for the dashboard. Check: `getent hosts game.example` shows the machine's address.
- 10 GB free disk and 6 GB free memory: `df -h /` and `free -g`.
- **Is something else on this machine?** `ls /etc/nginx/sites-enabled /etc/nginx/conf.d` lists sites that go online as soon as nginx starts. Remove the links of those that should stay offline: `sudo rm /etc/nginx/sites-enabled/NAME` (this removes only the link).

**One decision is yours: the protection level.** Below it, players can neither attack players nor be attacked by them.

| Level | What it means |
|---|---|
| **8 (advice, and the default)** | Newcomers are safe on Rookgaard and until they have a vocation. With the fast pace that is a few minutes |
| 1 | Danger from the first minute, as on the trial server |
| 20 to 50 | Better if strangers will play |

You can change it at any time (step 3).

## 1. The game server

**What it does:** downloads the package, checks that it is the right file, and installs the database, the game and the API. The database is empty and new. It takes some minutes.

```sh
cd ~ && curl -fLO https://github.com/davideluque/otserver-canary/releases/download/live-VERSION/ardora-VERSION-$(uname -m).tar.gz
echo "SHA256  ardora-VERSION-$(uname -m).tar.gz" | sha256sum -c && tar -xzf ardora-VERSION-$(uname -m).tar.gz && sudo bash ardora-VERSION/ardora/live/install.sh
```

**You should see** the package's name with `OK`, then six parts that start with `==`, and at the end `online` and a table where `mariadb`, `ardora`, `ardora-api`, `ardora-signup` and `ardora-backup.timer` are `active`.

**If it stops,** it says why, and running it again continues. It never touches a database that is already there.

## 2. Your account

**What it does:** makes an account and a level 1 character in Rookgaard. It asks twice for a password and shows nothing while you type.

```sh
sudo ardora new-account anna
sudo ardora new-character anna "Anna Bell" female
```

**You should see** `Account 'anna' is ready` and `'Anna Bell' starts in Rookgaard at level 1`. The account's name is written in small letters; the last word is `male` or `female`.

Take a **long password that you use nowhere else**, above all for your own account.

**Never ban an IP address in the game.** All players come through the website, so the game sees them all as 127.0.0.1, and such a ban would lock out everybody. Ban the account instead.

## 3. Your settings

| File | What is in it |
|---|---|
| `/etc/ardora/server.lua` | protection level and ports |
| `/etc/ardora/pace.lua` | how fast the game is: attacks, walking, experience, loot, gold. Sets `fast` and `classic` |

```sh
sudo nano /etc/ardora/server.lua
sudo ardora restart
```

**You should see** `online` again after about a minute. Updates keep both files.

## 4. The web client

**First, Node 24**, which the web client's proxy runs on. This takes the newest version 24 from nodejs.org and checks it:

```sh
cd /var/tmp && base=https://nodejs.org/dist/latest-v24.x
file=$(curl -fsS $base/SHASUMS256.txt | grep -o "node-v24[0-9.]*-linux-$(dpkg --print-architecture | sed s/amd64/x64/).tar.gz")
curl -fO "$base/$file" && curl -fsS $base/SHASUMS256.txt | grep " $file\$" | sha256sum -c && sudo mkdir -p /opt/node-24 && sudo tar -xzf "$file" -C /opt/node-24 --strip-components=1 && /opt/node-24/bin/node --version
```

**You should see** `OK` and a version that starts with `v24`.

**Then follow [its guide](https://github.com/davideluque/otclient-web/blob/main/docs/hosting.md)**, in its order: graphics, certificate, the site's password, then `install`. It needs the ports 80 and 443 open to the internet; 80 is for the certificate. The game's ports are already the ones it expects: login `7171` and the 8.60 world `7172`.

**You should see** at `https://game.example/` first a question for name and password, then the login of the game.

## 5. The bots (you can do this later)

Follow [their guide](https://github.com/davideluque/ot-player-ai/blob/main/docs/DEPLOY.md). When it comes to the accounts:

```sh
sudo bots accounts
sudo ardora new-bots /opt/otbots/new-accounts/list.tsv /opt/otbots/new-accounts/made.json
sudo bots accounts
sudo bots start
```

The first `accounts` writes the list of names, the second takes over the accounts that were made. In the bots' settings, the server's data is `/srv/ardora/current` and its health address `http://127.0.0.1:7180/v1/health`.

## 6. The dashboard (you can do this later)

Follow [its guide](https://github.com/davideluque/ot-player-dashboard/blob/main/docs/DEPLOY.md). In its settings: the game's API is `http://127.0.0.1:7180`, the bots' is `http://127.0.0.1:7393`. The certificate is made as for the web client, with the dashboard's name.

**You should see** its own login page at `https://dashboard.example`.

## 7. Check that only the website is open

```sh
sudo ss -ltnp | grep -v -e 127.0.0. -e '\[::1\]'
```

**You should see** only ports 22, 80 and 443. If any of 7171 to 7175, 7180, 7393, 8091, 8621 or 3306 is in this list, stop: `sudo ardora stop`.

Then from another computer, not on this machine:

```sh
nc -vz -w 5 game.example 7171; nc -vz -w 5 game.example 7172; nc -vz -w 5 game.example 3306
```

**You should see** three times a failure or a timeout.

## 8. A copy of the backup on another computer

The server makes a backup every day at 06:30 UTC and keeps 14 days, in `/var/backups/ardora`. A copy must live somewhere else too, because a broken disk takes both. On your own computer (a Mac or Linux):

```sh
ssh ubuntu@game.example cat /srv/ardora/current/ardora/live/copy-backup.sh > ~/copy-backup.sh
sh ~/copy-backup.sh ubuntu@game.example
```

**You should see** `good:` and the file's name. To do it every day, run `crontab -e` on that computer and add one line:

```
0 20 * * * sh ~/copy-backup.sh ubuntu@game.example
```

**If a backup fails, you see it in two places.** The server says so when you log in, and in `sudo ardora status`. And if no fresh and complete backup could be fetched, the file `ARDORA-BACKUP-FAILED.txt` lies on your desktop until it works again. The computer must be on at that time; if it was off, nothing is fetched and nothing is said, so look at the newest date in `~/ArdoraBackups` now and then.

The file holds the players' (hashed) passwords: keep it private.

## 9. The characters from the trial server

Only if you want to keep them. It works between ARM and x86. On the old machine, with nobody in the game:

```sh
ardora/server.sh stop && docker start ardora-db-1 && sleep 10
ardora/server.sh backup ~/move.sql.gz
ardora/server.sh contents > ~/move.txt
```

Copy both files to the new machine, into the home folder. There:

```sh
sudo ardora restore ~/move.sql.gz stopped
sudo ardora contents | diff ~/move.txt - && echo the same
```

**You should see** `the same`. This compares every table, line by line: characters, items, depots, banks, houses, quests and friends. If not, stop: `sudo ardora backups` shows the state from before, and `sudo ardora restore` brings it back.

**Now the passwords, before the game starts.** No simple or old password may come along. The first command closes the test accounts and the game master for good: they get passwords that nobody knows, and their characters stay. Then give your own account a new, long password:

```sh
sudo ardora lock gm owner client1 client2 $(seq -f 'bot%.0f' 20)
sudo ardora new-password anna
sudo ardora start
```

`sudo mariadb ardora -e "SELECT name FROM accounts"` shows which names there are. Leave out the names you still use, and give each of them a `new-password`.

## 10. Does everything come back after a reboot?

```sh
sudo reboot
```

Two minutes later, log in again and run `sudo ardora status`. **You should see** everything `active` and the login port `open`. Open the website once more. The dashboard starts only when you say so.

## 11. The real test: a friend

Do this last, with a **new** account, on a computer that has never been used for the game, best not in your own network.

1. `sudo ardora new-account ben` and `sudo ardora new-character ben "Ben Friend" male`
2. Your friend opens `https://game.example/`, gives the site's password, then the account.
3. They leave the temple, kill a rat, take its loot, and reach level 8.
4. They go to the Oracle above the academy and say `hi`, `yes`, a town, a vocation, `yes`.
5. They close the browser in the middle of a walk, open it again, and are where they were.

If all five work, Ardora is online.

## Later

| You want to | Do |
|---|---|
| See if all is well | `sudo ardora status` |
| Stop, start, restart | `sudo ardora stop`, `start`, `restart` |
| Update | `sudo bots stop`, then `sudo ardora update VERSION SHA256`, then `sudo bots start`. It makes a backup first and goes back by itself if the new version does not start |
| Undo an update | `sudo ardora go-back` |
| Make a backup now | `sudo ardora backup` |
| Put a backup back | `sudo ardora backups`, then `sudo ardora restore FILE`. It saves the current state first |
| See what went wrong | `sudo ardora logs` |

The game restarts itself every day at 06:05 UTC, about a minute, and says so in the game before.

## What was tested, and what was not

Rehearsed on 2026-12-25 in an empty Ubuntu container, with the same scripts and nothing else from the machine they were made on:

- The installation from nothing, about a minute after the downloads: database, users, map, first backup, start.
- A new account and character. All game ports and the API only on 127.0.0.1; the database has no network port. Another user of the machine cannot open it, and the API's user cannot read accounts.
- A backup, a restore after a deleted account, and a cut-off backup file, which is refused.
- The bots, installed by their own guide next to it: 20 accounts, 3 bots in the game, a restart and an update under them, backup, restore and removal.
- An update, going back, a package with a wrong checksum (refused), and a version that does not start (it went back by itself).

**Not tested**, because a container cannot show it:

- The real systemd: a small stand-in started the services there. The service files were only checked with `systemd-analyze verify`. So do step 10's reboot.
- Autostart after a reboot, the timers over several days, and the daily restart on the real server.
- Your domain, the certificate, nginx, the firewall and the copy of the backups to another machine.
- The web client and the dashboard together with this installation. Each has its own guide and its own tests.
- A friend on a new computer. That is step 11.

