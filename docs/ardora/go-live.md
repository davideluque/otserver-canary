# Put Ardora online

For the owner of the server: step by step, from an empty machine to a friend who plays from their own computer. You run these steps; nothing here starts by itself before you do.

You work as `ubuntu`, a user with `sudo`: `ssh ubuntu@SERVER_IP` on your own computer opens the new machine, `exit` leaves it. Commands are typed there, unless the text says another machine. Every step says what it does and what you should see. **If you see something else, stop there.** Nothing after it is needed to stay safe.

**The order keeps you safe:** the new machine is tried with an empty world first, and your characters move only when it works. Until then nothing can be lost: the old world still runs.

In every command, replace `VERSION`, `SHA256`, `game.example` / `dashboard.example` and `SERVER_IP` with yours. `SERVER_IP` is the machine's own address, from the page where you rented it: with Cloudflare in front, `ssh` and `scp` do not work with the name. The current version and its SHA256 are on the [releases page](https://github.com/davideluque/otserver-canary/releases), under the newest name that starts with `live-`; `VERSION` is what comes after `live-`, such as `2026.12.25-1`. There is one package for each kind of processor, each with its own SHA256. If your package is not on that page, because it was built for you on another machine, you get it as a file, together with its version and SHA256.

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

## The machine

Any provider will do. This is what it must have:

| What | At least | Check on the machine |
|---|---|---|
| System | Ubuntu 24.04, fresh, with nothing else on it | `grep PRETTY /etc/os-release` |
| Processor | 2, either x86 or ARM | `nproc`, and `uname -m` for the kind |
| Memory | 4 GB, for the game, the website and up to 5 bots | `free -m` |
| Disk | 20 GB, 10 of them free | `df -h /` |
| Address | its own public IPv4 address | on the provider's page |
| Place | near most of the players: the way there decides how fast the game feels | `ping` from your own computer |

**When memory runs out,** the services protect each other. The game may use 2.5 GB, the API and the accounts much less; one that wants more is ended and started again, alone. If Linux itself has to end something, it prefers this order: bots and dashboard, website and API, the game, and the database last. That is no promise: a program that has become very big can still go earlier. For the bots, the dashboard and the website, their own packages must say so (`OOMScoreAdjust` in their service files). `sudo ardora status` warns when less than 500 MB are left, or when the game comes near its limit. Build nothing on this machine: it takes more memory than all the rest together.

**The swap file:** the installation tries to make one of 2 GB for short peaks, unless the machine has swap already. The game never uses it. After step 1, `swapon --show` names it: `/ardora.swap`, `2G`. If it shows nothing, there is none: the installation said why, and the game runs without it.

**At night, all times UTC.** The game warns players, saves and restarts at 06:05. It takes about a minute. The backup runs at 06:30. Ubuntu checks for updates at 06:35 and starts installing them at 06:45. If the machine was off, Ubuntu skips the missed run. A database update restarts the game too (step 4), and so can an update of a part that the game uses. If an update needs a reboot, the machine reboots right away, even if you are logged in over SSH.

**If the game stays off:** after ten starts within ten minutes it is not started again by itself, and `sudo ardora status` says `ardora is not running`. Look at `sudo ardora logs`, then `sudo ardora start`.

**The only difference between the two kinds of processor** is the package you download: `uname -m` says `x86_64` (Intel and AMD) or `aarch64` (ARM). The commands below choose the right file by themselves; only its SHA256 you take from the matching line.

**Before you pay,** look for four things: the price for a single month after any first offer, tax, whether the IPv4 address and the traffic are included, and that you can cancel every month.

## Before you start

- Two names (domains) that point to the machine: one for the game, one for the dashboard. Check: `getent hosts game.example` shows the machine's address. With Cloudflare in front it shows Cloudflare's; then look into the settings of your domain there.
- **Is something else on this machine?** `ls /etc/nginx/sites-enabled /etc/nginx/conf.d` lists sites that go online as soon as nginx starts. "No such file or directory" is good: nothing is there. Otherwise remove the links of those that should stay offline: `sudo rm /etc/nginx/sites-enabled/NAME` (this removes only the link).

**One decision is yours: the protection level.** Below it, players can neither attack players nor be attacked by them.

| Level | What it means |
|---|---|
| **8 (advice, and the default)** | Newcomers are safe on Rookgaard and until they have a vocation. With the fast pace that is a few minutes |
| 1 | Danger from the first minute, as on the trial server |
| 20 to 50 | Better if strangers will play |

You can change it at any time (step 6).

## 1. The game server

**What it does:** downloads the package, checks that it is the right file, and installs the database, the game and the API. The database is empty and new. It takes some minutes.

**Get the package.** From the releases page, on the new machine:

```sh
cd ~ && curl -fLO https://github.com/davideluque/otserver-canary/releases/download/live-VERSION/ardora-VERSION-$(uname -m).tar.gz
```

**Or, if you got it as a file,** on your own computer, which can log in to both machines (`USER@OLD_MACHINE` is your login on the one that has the file, `FOLDER` its folder there). For an ARM machine the name ends in `aarch64`:

```sh
scp -3 "USER@OLD_MACHINE:FOLDER/ardora-VERSION-x86_64.tar.gz" ubuntu@SERVER_IP:
```

**Then check and install it,** on the new machine:

```sh
cd ~ && echo "SHA256  ardora-VERSION-$(uname -m).tar.gz" | sha256sum -c && tar -xzf ardora-VERSION-$(uname -m).tar.gz && sudo bash ardora-VERSION/ardora/live/install.sh
```

**You should see** the package's name with `OK`, then six parts that start with `==`, and at the end `online` and a table where `mariadb`, `ardora`, `ardora-api`, `ardora-signup`, `ardora-backup.timer` and `ardora-report.timer` are `active`.

**If it stops,** it says why, and running it again continues. It never touches a database that is already there. If it cannot be made to work, keep its last lines and the output of `sudo ardora status` and `sudo ardora logs`, and have them looked at; look for passwords in them before you send them to anybody. The old world still runs.

## 2. The website

**First, Node 24**, which the web client's proxy runs on. This takes the newest version 24 from nodejs.org and checks it:

```sh
cd /var/tmp && base=https://nodejs.org/dist/latest-v24.x
file=$(curl -fsS $base/SHASUMS256.txt | grep -o "node-v24[0-9.]*-linux-$(dpkg --print-architecture | sed s/amd64/x64/).tar.gz")
curl -fO "$base/$file" && curl -fsS $base/SHASUMS256.txt | grep " $file\$" | sha256sum -c && sudo mkdir -p /opt/node-24 && sudo tar -xzf "$file" -C /opt/node-24 --strip-components=1 && /opt/node-24/bin/node --version
```

**You should see** `OK` and a version that starts with `v24`.

**Then follow [its guide](https://github.com/davideluque/otclient-web/blob/main/docs/hosting.md)**, in its order: graphics, certificate, the site's password, then `install`. It needs the ports 80 and 443 open to the internet; 80 is for the certificate. The game's ports are already the ones it expects: login `7171` and the 8.60 world `7172`.

**You should see** at `https://game.example/` first a question for name and password, then the login of the game.

## 3. Check that only the website is open

```sh
sudo ss -ltnp | grep -v -e 127.0.0. -e '\[::1\]'
```

**You should see** only ports 22, 80 and 443. The dashboard and the bots add nothing to it later. If any of 7171 to 7175, 7180, 7190, 7393, 8091, 8621 or 3306 is in this list, switch all of it off: `sudo systemctl stop nginx ardora ardora-api ardora-signup mariadb`. A reboot would start it again.

Then from another computer, not on this machine. In the last line, `NAME` is the site's user, and it asks for the site's password:

```sh
for port in 7171 7172 7173 7174 7175 7180 7190 7393 8091 8621 3306; do nc -vz -w 5 SERVER_IP $port; done
curl -s -o /dev/null -w '%{http_code}\n' https://game.example/game
curl -s -o /dev/null -w '%{http_code}\n' https://game.example/enter/wrong
curl -s -o /dev/null -w '%{http_code}\n' https://game.example/v1/players
curl -s -o /dev/null -w '%{http_code}\n' -u NAME https://game.example/v1/players
```

**You should see** eleven times a failure or a timeout, then `401`, `404`, `401`, and after the password `404`. The first `401` is the way to the game: nobody gets there without the site's password. The `404` after it is the TV's own way in: without its secret address it opens nothing. Keep that address to yourself, and take it out of any log you pass on. Take the machine's address in the first line, not the name: with Cloudflare in front, the name would only test Cloudflare. `/v1/players` is the game's read-only API on port 7180: it knows where everybody is, so it must answer nobody outside. If an answer differs, stop, on the new machine: `sudo systemctl stop nginx`.

## 4. Try it with the empty world

**What it does:** plays a few minutes in the empty world, and breaks it on purpose. Nothing here matters yet, so this is the time to find out.

Make an account that is only for this. It asks twice for a password and shows nothing while you type:

```sh
sudo ardora new-account trytest
sudo ardora new-character trytest "Try Test" male
```

1. **Play:** log in at `https://game.example/`, walk around, open the backpack, log out.
2. **Go back in time:** make a backup, then a second account, then put the backup back. `FILE` is the newest name in the list that starts with `manual-`.

   ```sh
   sudo ardora backup
   sudo ardora new-account secondtry
   sudo ardora backups
   sudo ardora restore FILE
   ```

   **You should see** `online`. Then `sudo ardora lock secondtry` says `there is no account 'secondtry'`: the restore worked.
3. **Reboot:** `sudo reboot`. Two minutes later, log in again and run `sudo ardora status`. **You should see** everything `active` and the login port `open`, without having started anything. Log in at the website: "Try Test" stands where you left it.

4. **The database stops and starts,** as in an update that Ubuntu installs by itself at night:

   ```sh
   sudo systemctl stop mariadb
   sudo systemctl start mariadb
   sudo ardora wait
   sudo ardora status
   ```

   **You should see** `online` after about a minute, and everything `active`. If `ardora` stays `inactive`, `sudo ardora start` brings the game back, but an update at night would leave it off. Get that repaired before friends play.

**If one of the four fails,** do not go on to step 5. Your characters are still on the old machine, and it still runs.

## 5. The characters from the trial server

Only if you want to keep them, and only when step 4 went well. Otherwise go to "A new account" below. It works between ARM and x86.

**It replaces all accounts on the new machine.** It names them and asks first. At this point that is only `trytest`, so type `yes`.

**First, see if the old machine can reach the new one,** before anything is stopped. On the old machine:

```sh
ssh ubuntu@SERVER_IP echo it works
```

Answer `yes` if it asks whether you know this machine. **You should see** `it works`. If you see `Permission denied (publickey)`, the old machine has no key for the new one. That is no problem: you then copy the folder through your own computer, as below.

If bots play on the old machine, stop them first and wait until they are logged out, so that their memory and their characters fit together.

On the old machine, in the server's folder and with nobody in the game. It stops the game there and writes three files: the database, a list of what is in it, and the dashboard's history.

```sh
ardora/server.sh move-out ~/move
```

Copy that folder to the new machine. It holds all accounts, so send it only over `ssh`. If the login above worked, on the old machine:

```sh
scp -r ~/move ubuntu@SERVER_IP:
```

If it did not, on your own computer, which can log in to both. `-3` sends the files through it and keeps no copy there. `USER@OLD_MACHINE` is your login on the old machine:

```sh
scp -3 -r USER@OLD_MACHINE:move ubuntu@SERVER_IP:
```

Then on the new machine:

```sh
sudo ardora move-in ~/move
```

**You should see** `the same: all ... tables, line by line`. It compares everything: characters, items, depots, banks, houses, quests and friends. If it says `NOT the same`, it names what differs and what to do next. Nothing was changed on the new machine then, and the old one still has everything.

**Which of the two worlds counts?** From the moment it says `the same`, the new one. `move-out` changes no character and no password on the old machine. The game there is stopped, and it stays stopped, also after a reboot; its database and its API go on running. Do not start it again unless you want to go back.

**Going back** is always possible, but only if you give up the new machine's world; otherwise skip this. On the new machine, switch the game off for good, or it comes back with the next reboot and there are two worlds. It saves while it stops, so make the backup after that:

```sh
sudo systemctl disable --now ardora ardora-signup
sudo ardora backup
```

Then `ardora/server.sh start` on the old machine. (`sudo systemctl enable --now ardora ardora-signup` switches the new one on again.) The old world is then exactly as it was at `move-out`, with the old passwords. **What was played on the new machine since then is not in it.** Those hours stay in that last backup on the new machine, but the two worlds cannot be joined.

**Now the passwords.** No simple or old password may come along, so `move-in` has just replaced every one with a random password that nobody knows. The characters are not touched. The game already runs. Give your own account a new one:

```sh
sudo ardora new-password owner
```

`owner` is your account from the trial server. A friend's account gets a new password in the same way; tell it to your friend. The bots get theirs in step 7. All others, such as the game master `gm`, stay closed until you do that for them.

When you can play, delete the folder on the new machine, because the old passwords are in it: `rm -r ~/move`. The old machine still has it.

### The flat of the test character

On the trial server the test character Client Friend owns a flat in Thais, "Alai Flats, Flat 01". Nobody lives there, so make it free before your friends come. It is only this one house; the character stays. On the new machine, after `the same`, with nobody in the game:

```sh
sudo ardora stop
sudo ardora backup
```

**You should see** `the game is stopped` and the name of the backup. Go on only if you see both. If not, `sudo ardora start`, and leave the flat for later: it harms nobody.

```sh
sudo mariadb ardora -e "UPDATE houses SET owner=0, paid=0, state=0 WHERE id=2881 AND bidder=0 AND new_owner=-1 AND owner=(SELECT id FROM players WHERE name='Client Friend'); SELECT ROW_COUNT() AS houses_made_free"
sudo ardora start
```

**You should see** `houses_made_free` with `1` under it, then `online`. A `0` means that nothing was changed, because the flat doesn't belong to Client Friend any more.

If something looks wrong, `sudo ardora restore` with the name of that backup puts everything back as it was then, also passwords. So do it at once or not at all.

### A new account

If nothing moves, or somebody new plays: this makes an account and a level 1 character in Rookgaard. It asks twice for a password and shows nothing while you type.

```sh
sudo ardora new-account anna
sudo ardora new-character anna "Anna Bell" female
```

**You should see** `Account 'anna' is ready` and `'Anna Bell' starts in Rookgaard at level 1`. The account's name is written in small letters; the last word is `male` or `female`.

Take a **long password that you use nowhere else**, above all for your own account.

**Never ban an IP address in the game.** All players come through the website, so the game sees them all as 127.0.0.1, and such a ban would lock out everybody. Ban the account instead.

If nothing moved, close the account from step 4: `sudo ardora lock trytest`.

## 6. Your settings

| File | What is in it |
|---|---|
| `/etc/ardora/server.lua` | protection level and ports |
| `/etc/ardora/pace.lua` | how fast the game is: attacks, walking, experience, loot, gold. Sets `fast` and `classic` |

```sh
sudo nano /etc/ardora/server.lua
sudo ardora restart
```

**You should see** `online` again after about a minute. Updates keep both files.

## 7. The bots (you can do this later)

Follow [their guide](https://github.com/davideluque/ot-player-ai/blob/main/docs/DEPLOY.md). When it comes to the accounts, there are two ways.

**New bots,** if none came along in step 5:

```sh
sudo bots accounts
sudo ardora new-bots /opt/otbots/new-accounts/list.tsv /opt/otbots/new-accounts/made.json
sudo bots accounts
sudo bots start
```

The first `accounts` writes the list of names, the second takes over the accounts that were made. In the bots' settings, the server's data is `/srv/ardora/current` and its health address `http://127.0.0.1:7180/v1/health`.

**Bots that came along in step 5** remember where they were, but they have no working password. For them, do only this, in this order:

1. Install the bots by their guide, but do not run `sudo bots accounts` yet.
2. In `/srv/otbots/config.toml`, keep only the bots that shall play on. `world` must be the same name as on the old machine, or they remember nobody.
3. Copy their two memory files, `memory.sqlite` and `wardrobe.txt`, from the old machine into `/srv/otbots/var`. The bots must be stopped there, or the newest part is missing. Then give them to the bots:

   ```sh
   sudo chown otbots: /srv/otbots/var/memory.sqlite /srv/otbots/var/wardrobe.txt
   sudo chmod 600 /srv/otbots/var/memory.sqlite /srv/otbots/var/wardrobe.txt
   ```

4. Give them new passwords. Name **every** bot from the settings, here three. The passwords are written only into that file, never on the screen, and the last command deletes it after taking them over:

   ```sh
   sudo bots accounts
   sudo ardora bot-passwords /opt/otbots/new-accounts/made.json bot1 bot2 bot3
   sudo bots accounts
   sudo bots start
   ```

## 8. The dashboard (you can do this later)

Follow [its guide](https://github.com/davideluque/ot-player-dashboard/blob/main/docs/DEPLOY.md). Its installer looks for Node in the usual places, and step 2 put it somewhere else, so tell it: `sudo NODE=/opt/node-24/bin/node sh install.sh ...`. In its settings: the game's API is `http://127.0.0.1:7180`, the bots' is `http://127.0.0.1:7393`. The certificate is made as for the web client, with the dashboard's name.

**You should see** its own login page at `https://dashboard.example`.

## 9. A copy of the backup on another computer

The server makes a backup every day at 06:30 UTC and keeps 14 days, in `/var/backups/ardora`. A copy must live somewhere else too, because a broken disk takes both. **The old machine, where the trial server was, fetches it once a day.** It is always on and stands somewhere else. The new server never logs in there.

**On the old machine,** make a key that is only for this, and show its public half:

```sh
ssh-keygen -q -t ed25519 -N '' -f ~/.ssh/ardora_copy && cat ~/.ssh/ardora_copy.pub
```

**On the new server,** let that key in, with the line you just saw between the quotes. It gets a login that can fetch the newest backup and do nothing else. `sudo ardora backup-login off` takes it away again.

```sh
sudo ardora backup-login "ssh-ed25519 AAAA... name"
```

**On the old machine again,** say once that you know this server: answer `yes`. The backup it sends is thrown away this time.

```sh
ssh -i ~/.ssh/ardora_copy ardora_copy@SERVER_IP > /dev/null
```

Then, in the server's folder there, put the script next to its copies and try it:

```sh
mkdir -p -m 700 ~/ArdoraBackups && cp ardora/live/copy-backup.sh ~/ArdoraBackups/
sh ~/ArdoraBackups/copy-backup.sh ardora_copy@SERVER_IP ~/ArdoraBackups -i ~/.ssh/ardora_copy
```

**You should see** `good:` and the file's name. To do it every day, run `crontab -e` there and add one line:

```
0 20 * * * sh ~/ArdoraBackups/copy-backup.sh ardora_copy@SERVER_IP ~/ArdoraBackups -i ~/.ssh/ardora_copy
```

**How many copies stay?** All of them, one file for each day. On the trial server a backup had 65 KB; a year of those is about 24 MB. A damaged or cut-off download never replaces a good copy.

**If something fails, you see it on the new server,** every time you log in there and in `sudo ardora status`: no fresh backup, a damaged one, or nobody fetched one for two days. That also covers a full disk on the old machine: with less than 500 MB free it does not even ask for the backup, so the new server notices. The new server only knows that a backup was fetched, not that it was kept: look into the folder once in a while. On the old machine, the file `ARDORA-BACKUP-FAILED.txt` says why, on the desktop or in your home folder, until it works again.

**A second copy on your Mac,** if you want one: the same steps there, with the script [from this repository](../../ardora/live/copy-backup.sh). This is written for a Mac but was **not tested on one**, and a closed laptop fetches nothing. The server's warning does not tell the two apart: one of them is enough to keep it quiet.

The file holds the players' (hashed) passwords: keep it private.

### Hear about trouble even if the server goes quiet

Make an account at [healthchecks.io](https://healthchecks.io) and one check with **period 1 hour** and **grace 2 hours**. Copy its ping address. On the new server run `sudo ardora report-to` and paste it when asked. It stays out of the shell history. Keep it secret.

**You should see** `the test report arrived`. At 20 past each hour the server checks again. If a problem lasts through a second check two minutes later, it sends the lines from `sudo ardora problems`. Healthchecks also warns you after three hours without a report. To switch it off, run `sudo ardora report-to off` and pause the check there.

## 10. The real test: a friend

On the new machine, reboot once more with everything installed (`sudo reboot`, then `sudo ardora status`), and repeat both checks of step 3. Once you have started the bots and the dashboard, they come back after a reboot too; `sudo bots stop` keeps the bots out of this test. Then, last of all, with a **new** account, on a computer that has never been used for the game, best not in your own network.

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
| Stop, start, restart | `sudo ardora stop`, `sudo ardora start`, `sudo ardora restart` |
| Update | `sudo ardora update VERSION SHA256`. If you have bots: `sudo bots stop` before it, `sudo bots start` after it. It makes a backup first and goes back by itself if the new version does not start |
| Undo an update | `sudo ardora go-back` |
| Make a backup now | `sudo ardora backup` |
| Put a backup back | `sudo ardora backups`, then `sudo ardora restore FILE`. It saves the current state first |
| See what went wrong | `sudo ardora logs` |

**An update from a file** instead of the releases page: copy it to the new machine as in step 1, put it into a folder with the version's name, and say where that folder is. The bots stop and start as above:

```sh
mkdir -p ~/packages/live-VERSION && mv ~/ardora-VERSION-$(uname -m).tar.gz ~/packages/live-VERSION/
sudo ARDORA_PACKAGES=file://$HOME/packages ardora update VERSION SHA256
```

A server installed before 2026.12.28-3 runs `sudo ardora timers` once after its first update. Later updates do it by themselves. If you go back to such a version, pause the check at healthchecks.io: it sends no reports.

## What was tested, and what was not

Rehearsed on 2026-12-25 in an empty Ubuntu container, with the same scripts and nothing else from the machine they were made on:

- The installation from nothing, about a minute after the downloads: database, users, map, first backup, start.
- A new account and character. All game ports and the API only on 127.0.0.1; the database has no network port. Another user of the machine cannot open it, and the API's user cannot read accounts.
- A backup, a restore after a deleted account, and a cut-off backup file, which is refused.
- The bots, installed by their own guide next to it: 20 accounts, 3 bots in the game, a restart and an update under them, backup, restore and removal.
- An update, going back, a package with a wrong checksum (refused), and a version that does not start (it went back by itself).

Measured on 2026-12-27 on the trial machine (ARM, 4 cores), with 15 bots on a copy of the server for 8 hours, on average 11 of them in the game:

- No crash. The game used at most 1.7 GB of memory, and that was still growing by about 20 MB an hour at the end. The daily restart starts it over. The database used 143 MB.
- The game keeps every square of the map in memory that somebody came near, about 1.3 KB each, until the next restart. The whole map does not fit into 4 GB. Between the start and the limit of 2.5 GB there is room for about 850,000 new squares. The bots saw about 120,000 in the first hour and fewer in each hour after it. At the limit the game is ended and starts again, and what happened since the last save, usually up to 15 minutes, can be lost. So look at `sudo ardora status` now and then in the first weeks, shortly before the daily restart: it warns when the game comes near its limit.
- 4 to 8 % of one processor core on average, 12 % at most.
- A save every 15 minutes stops the game for about 160 ms, 270 ms at most.
- A restart takes 21 seconds.

Seen on a real machine (x86, 2 processors, 8 GB, Ubuntu 24.04 with its real systemd):

- The installation went through, all services were `active`, and the game was played in a browser.
- Right after the start the game used 1,428 MB of memory. So 4 GB are enough for the start, and 8 GB leave plenty for the website, the bots and the peaks.

**Only the launch day proves these,** because no machine here can show them. Each has its check in the step named here:

- **Cloudflare, your domain, the certificate, nginx and the firewall:** is only the website open? Step 3.
- **The reboot:** does everything come back by itself? Step 4.
- **An update of the database:** does the game start again with it? Step 4.
- **The limits for the memory and the swap file:** `swapon --show` and `systemctl show ardora -p MemoryMax -p MemorySwapMax -p OOMScoreAdjust` after step 1. The second one must say `2621440000`, `0` and `-500`.
- **What Linux ends first when the memory is full:** it should prefer the bots, the dashboard and the website to the game. Only a stand-in for the bots was tested, and it did go first.
- **The old machine that fetches the backups:** its first real copy. Step 9.
- **A friend on a new computer.** Step 10.

**Not tested either:**

- The timers over several days, and the daily restart on the real server.
- Copying the backups to a Mac.
- The web client and the dashboard together with this installation. Each has its own guide and its own tests.
