# Put Ardora online

From an empty machine to a friend who plays. Do the steps one by one. Each says what to do and what you should see. **If you see something else, stop there** and read what the last lines say.

You work as `ubuntu`, a user with `sudo`. `ssh ubuntu@SERVER_IP` on your own computer opens the new machine, `exit` leaves it. Type commands on the new machine, unless the text says something else.

Replace these words in every command:

| Word | What it is |
|---|---|
| `SERVER_IP` | the machine's address, from the page where you rented it |
| `game.example` | the web address of your game |
| `VERSION`, `SHA256` | the package's version, such as `2026.12.25-1`, and its checksum |

**Do you have an old world** that must come along? Do steps 1 to 4, then [An old world](#only-if-you-have-an-old-world) instead of steps 5 and 6.

## Before you start

**The machine:** Ubuntu 24.04, fresh, with nothing else on it. At least 2 processors (x86 or ARM), 4 GB of memory and 20 GB of disk. That is enough for the game, the website and up to 5 bots. It needs its own public IPv4 address and should be near most of the players.

- **Before you pay,** look for the price after any first offer, tax, whether the address and the traffic are included, and that you can cancel every month.
- **In the provider's firewall,** open only 22, 80 and 443.
- **Leave the provider's extras off:** a monitoring program can open ports of its own, and a login service can ignore your key.
- **The web address** must point to the machine. If you use Cloudflare, leave its proxy off (grey cloud) until the website works in step 2; the website's guide then says how to switch it on.

**Check,** on your own computer:

```sh
ssh ubuntu@SERVER_IP 'grep PRETTY /etc/os-release; uname -m; nproc; free -m; df -h /; sudo -n true && echo sudo works'
getent hosts game.example || nslookup game.example
```

**You should see** Ubuntu 24.04, `x86_64` or `aarch64` (ARM), the size of the machine, `sudo works`, and then the machine's address.

## 1. The game server

**Get the package.** The [releases page](https://github.com/davideluque/otserver-canary/releases) shows versions and checksums. `VERSION` is what comes after `live-`:

```sh
cd ~ && curl -fLO https://github.com/davideluque/otserver-canary/releases/download/live-VERSION/ardora-VERSION-$(uname -m).tar.gz
```

If it says `404`, there is no package for your kind of processor there. Somebody must [build it](server.md#putting-a-change-live) and give you the file, its version and its checksum. Copy the file from your own computer: `scp ardora-VERSION-x86_64.tar.gz ubuntu@SERVER_IP:` (ARM: `aarch64`).

**Check and install it.** This takes some minutes:

```sh
cd ~ && echo "SHA256  ardora-VERSION-$(uname -m).tar.gz" | sha256sum -c && tar -xzf ardora-VERSION-$(uname -m).tar.gz && sudo bash ardora-VERSION/ardora/live/install.sh
```

**You should see** `OK`, six parts that start with `==`, then `online`, and a table where the first six lines say `active`.

**If it stops,** it says why. Running it again continues, and it never touches a world that is already there.

**Check the limits for the memory:**

```sh
swapon --show
systemctl show ardora -p MemoryMax -p MemorySwapMax -p OOMScoreAdjust
```

**You should see** `/ardora.swap` with `2G`, then `2621440000`, `0` and `-500`. If the machine had swap already, you see that instead. If there is none, the installation said why, and the game runs without it.

## 2. The website

**First, Node 24:**

```sh
cd /var/tmp && base=https://nodejs.org/dist/latest-v24.x
file=$(curl -fsS $base/SHASUMS256.txt | grep -o "node-v24[0-9.]*-linux-$(dpkg --print-architecture | sed s/amd64/x64/).tar.gz")
curl -fO "$base/$file" && curl -fsS $base/SHASUMS256.txt | grep " $file\$" | sha256sum -c && sudo mkdir -p /opt/node-24 && sudo tar -xzf "$file" -C /opt/node-24 --strip-components=1 && /opt/node-24/bin/node --version
```

**You should see** `OK` and a version that starts with `v24`.

**Then follow [the website's guide](https://github.com/davideluque/otclient-web/blob/main/docs/hosting.md)**, in its order: programs, graphics, certificate, the site's password, `install`. The first `install` stops because it does not know your web address yet. That is right: write it into the settings as the guide says, and run the same line again.

**You should see** `Live:` with `(behind the password)`, and `Good` from the check of the graphics. At `https://game.example/` the browser asks for a name and password, then shows the login of the game. The name is `family`.

## 3. Check that only the website is open

On the new machine:

```sh
sudo ss -ltnp | grep -v -e 127.0.0. -e '\[::1\]'
```

**You should see** only the ports 22, 80 and 443. The end of each line names the program.

Then on your own computer. The last line asks for the site's password:

```sh
for port in 7171 7172 7173 7174 7175 7180 7190 7393 8091 8621 3306; do nc -vz -w 5 SERVER_IP $port; done
curl -s -o /dev/null -w '%{http_code}\n' https://game.example/game
curl -s -o /dev/null -w '%{http_code}\n' https://game.example/enter/wrong
curl -s -o /dev/null -w '%{http_code}\n' https://game.example/v1/players
curl -s -o /dev/null -w '%{http_code}\n' -u family https://game.example/v1/players
```

**You should see** eleven failures or timeouts, then `401`, `404`, `401`, `404`.

**If anything differs,** switch it off on the new machine and find out why before you go on. A reboot would start it again:

```sh
sudo systemctl stop nginx otclient-proxy ardora ardora-api ardora-signup mariadb
```

## 4. Try the empty world

Nothing here matters yet, so break it now. Make an account only for this. It asks twice for a password and shows nothing while you type:

```sh
sudo ardora new-account trytest
sudo ardora new-character trytest "Try Test" male
```

1. **Play:** log in at `https://game.example/`, walk around, log out.
2. **Go back in time.** `FILE` is the newest name in the list that starts with `manual-`:

   ```sh
   sudo ardora backup
   sudo ardora new-account secondtry
   sudo ardora backups
   sudo ardora restore FILE
   sudo ardora lock secondtry
   ```

   **You should see** `online`, and at the end `there is no account 'secondtry'`: the restore worked.
3. **Reboot:** `sudo reboot`. Two minutes later, log in again and run `sudo ardora status`. **You should see** everything `active` and both ports `open`. "Try Test" stands where you left it.
4. **Stop and start the database,** as Ubuntu's own updates do at night:

   ```sh
   sudo systemctl stop mariadb
   sudo systemctl start mariadb
   sudo ardora wait
   sudo ardora status
   ```

   **You should see** `online` after about a minute, and everything `active`.

**Go on only if all four are good.** If not, keep the output of `sudo ardora status` and `sudo ardora logs`, and have it looked at. Look for passwords in it before you send it to anybody.

## 5. Make the world clean again

This puts back the very first backup, from before anybody was in the world. **Every account made since then is gone,** so do it before anybody plays for real. `FILE` is the name that starts with `first-`:

```sh
sudo ardora backups
sudo ardora restore FILE stopped
```

**You should see** `saved the current state`, and at the end `the backup is back, the game is still stopped`. If not, stop here.

Then delete what the dashboard would remember of the trying, and start:

```sh
sudo systemctl stop ardora-api
sudo sh -c 'rm -f /var/lib/ardora-api/api.sqlite* /var/lib/ardora/events/events-*.jsonl'
sudo ardora start
sudo mariadb -N ardora -e "SELECT COUNT(*) FROM accounts; SELECT COUNT(*) FROM players"
```

**You should see** `online`, then `0` and `0`: no account, no character.

## 6. Your character and your settings

The account's name has small letters and digits. The last word is `male` or `female`. Take a **long password that you use nowhere else** (8 to 29 signs):

```sh
sudo ardora new-account anna
sudo ardora new-character anna "Anna Bell" female
```

**You should see** `Account 'anna' is ready` and `'Anna Bell' starts in Rookgaard at level 1`. Log in and walk a little, then `sudo ardora backup`.

**Settings,** if you want to change them. Updates keep both files:

| File | What is in it |
|---|---|
| `/etc/ardora/server.lua` | the protection level: below it, players cannot attack players or be attacked by them. `8` keeps newcomers safe on Rookgaard, `1` means danger from the first minute, `20` to `50` is better if strangers play |
| `/etc/ardora/pace.lua` | how fast the game is: `fast` or `classic` |

```sh
sudo nano /etc/ardora/server.lua
sudo ardora restart
```

**You should see** `online` after about a minute.

## 7. Your friends

**They make their own account** on the login page. Switch that on:

```sh
sudo install -m 644 /srv/otclient/current/server/nginx-signup.conf.example /etc/nginx/otclient/local-signup.conf
sudo nginx -t && sudo systemctl reload nginx
sudo ardora signup on
```

**You should see** `test is successful` and `accounts on website  ON`. Check on your own computer that it is behind the site's password:

```sh
curl -s -o /dev/null -w '%{http_code}\n' https://game.example/signup
```

**You should see** `401`. If not, `sudo ardora signup off`.

**Send each friend** the web address, the name `family` and the site's password. There is room for 30 accounts, bots included ([more](signup.md)). When all have one: `sudo ardora signup off`.

**Or make the account yourself,** as in step 6. A forgotten password: `sudo ardora new-password anna`.

**The real test:** a friend, on a computer that was never used for the game, best not in your own network.

1. They open the web address, give the site's password, and make an account.
2. They leave the temple, kill a rat, take its loot, and reach level 8.
3. They go to the Oracle above the academy and say `hi`, `yes`, a town, a vocation, `yes`.
4. They close the browser in the middle of a walk, open it again, and are where they were.

If all this works, Ardora is online.

**Never ban an IP address in the game.** All players come through the website, so they share one address, and the ban would lock out everybody. Lock the account instead: `sudo ardora lock anna`.

## 8. A copy of the backup on another computer

Do this in the first days. The server makes a backup every hour, but a broken disk takes them all. Another computer that is always on (Linux; a Mac is not tested) fetches the newest one every day.

**On the other computer,** make a key only for this:

```sh
ssh-keygen -q -t ed25519 -N '' -C ardora_copy -f ~/.ssh/ardora_copy && cat ~/.ssh/ardora_copy.pub
```

**On the new server,** let it in, with the whole line you just saw between the quotes:

```sh
sudo ardora backup-login 'ssh-ed25519 AAAA... ardora_copy'
```

**You should see** `the computer with this key can fetch the newest backup as ardora_copy, and do nothing else`.

**On the other computer again.** Answer `yes` when it asks whether you know the server:

```sh
mkdir -p -m 700 ~/ArdoraBackups && curl -fLo ~/ArdoraBackups/copy-backup.sh https://raw.githubusercontent.com/davideluque/otserver-canary/ardora/ardora/live/copy-backup.sh
ssh -i ~/.ssh/ardora_copy ardora_copy@SERVER_IP > /dev/null
sh ~/ArdoraBackups/copy-backup.sh ardora_copy@SERVER_IP ~/ArdoraBackups -i ~/.ssh/ardora_copy
```

**You should see** `good:` and a file name. Then do it every day at 20:00, and run once exactly what stands in the list:

```sh
(crontab -l; echo '0 20 * * * sh ~/ArdoraBackups/copy-backup.sh ardora_copy@SERVER_IP ~/ArdoraBackups -i ~/.ssh/ardora_copy') | crontab -
crontab -l | grep copy-backup | cut -d' ' -f6- | sh
```

**You should see** `good:` again. If not, correct the address with `crontab -e`.

- **All copies stay,** one small file for each day. They hold the players' hashed passwords: keep them private.
- **If it fails,** the file `ARDORA-BACKUP-FAILED.txt` on that computer says why. After two days without a copy, the server warns you when you log in and in `sudo ardora status`.
- **To use a copy,** copy it to the server and run `sudo ardora restore ~/ardora-DATE.sql.gz`. It holds the world and the accounts, not the settings of step 6.
- **To take the login away:** `sudo ardora backup-login off`.

## 9. The server writes to you when something is wrong

1. Make an account at [healthchecks.io](https://healthchecks.io) and one check: **period 1 hour, grace 2 hours**. Copy its ping address. Keep it secret, like a password.
2. Run `sudo ardora report-to`, paste the address (nothing shows) and press Enter. **You should see** `the test report arrived`.
3. On their page, send a test notification to your e-mail. Look in the spam folder too. Only when it arrives is this step done.

It writes when something in `sudo ardora problems` lasts longer than two minutes, checked once an hour, or when the server says nothing for three hours. To switch it off: `sudo ardora report-to off`, and pause the check on their page.

## 10. Bots, if you want them

Install them by [their guide](https://github.com/davideluque/ot-player-ai/blob/main/docs/DEPLOY.md). In their settings:

- the server's data is `/srv/ardora/current`, the world's port `7172`, and the health address `http://127.0.0.1:7180/v1/health`
- give every bot `level = 1`. Then it starts in Rookgaard without a vocation, like everybody else

Then make their accounts. The passwords go straight into the bots' private file and are never shown:

```sh
sudo bots accounts
sudo ardora new-bots /opt/otbots/new-accounts/list.tsv /opt/otbots/new-accounts/made.json
sudo bots accounts
sudo bots start
```

The first line writes the list. Each beginner's line ends with `none`, `Rookgaard`, `1`. If the second line refuses that and asks for a level from 8 to 200, the server is too old: update it first.

**You should see** `characters are in`, `bots are ready`, `accounts are in`, and a line that starts with `ok:`. Two minutes later `sudo bots status` shows them `[online]`.

**Before you stop or update the game,** run `sudo bots stop`. They walk somewhere safe and log out, which takes some minutes. Afterwards `sudo bots start`.

## 11. The dashboard, if you want it

It needs a web address of its own. Follow [its guide](https://github.com/davideluque/ot-player-dashboard/blob/main/docs/DEPLOY.md), with these differences:

- Tell its installer where Node is: `sudo NODE=/opt/node-24/bin/node sh install.sh ...`
- In its settings, the game's API is `http://127.0.0.1:7180` and the bots' is `http://127.0.0.1:7393`.
- Make its certificate as for the website, with its own name.
- `sudo systemctl enable otdash` starts it after every reboot. Without this it stays off.

**You should see** its own login page at its address.

**After step 10 or 11,** reboot once, look at `sudo ardora status`, and do step 3 again. The list of open ports must be the same as before.

## Later

| You want to | Do |
|---|---|
| See if all is well | `sudo ardora status` |
| Stop, start, restart | `sudo ardora stop`, `sudo ardora start`, `sudo ardora restart` |
| See what went wrong | `sudo ardora logs` |
| Update | `sudo ardora update VERSION SHA256`. It makes a backup first, and goes back by itself if the new version does not start |
| Update with a new Discover list | `sudo ardora update VERSION SHA256 FILE SHA256_OF_THE_FILE`. Without a file, the list you have comes along. A server older than 2026.12.31-3 does not know this yet: unpack the new package there and run the same with `sudo bash ardora-VERSION/ardora/live/ardora update ...` |
| Undo an update | `sudo ardora go-back`. The Discover list from before comes back too. If it says that the update also changed the database, going back would lose what was played since |
| Put a backup back | `sudo ardora backups`, then `sudo ardora restore FILE`. It saves the current state first |
| Update the website | [its guide](https://github.com/davideluque/otclient-web/blob/main/docs/hosting.md#update) |

**An update from a file:** copy it to the machine as in step 1, then:

```sh
mkdir -p ~/packages/live-VERSION && mv ~/ardora-VERSION-$(uname -m).tar.gz ~/packages/live-VERSION/
sudo ARDORA_PACKAGES=file://$HOME/packages ardora update VERSION SHA256
```

**You should see** `online` and `version VERSION is running`. If it complains about the file, nothing has changed: copy it again. If `sudo ardora status` then shows `ardora-report.timer` as `inactive`, the server was installed by an older version: run `sudo ardora timers` once.

If you go back to a version without that timer, pause the check of step 9: that version sends no reports.

**Every night, in UTC:** the game warns the players, saves and restarts at 06:05. Ubuntu installs its updates at 06:45 and reboots at once if it must, even if you are logged in.

**Every hour, at half past:** a backup. It is put back as a test, in a database of its own, and what comes out must be the same, line by line. Of these backups, `auto-...`, the newest 6 stay and the last one of each of 14 days. The server never deletes any other backup: neither the ones you make yourself, nor those from before an update or a restore, nor the older `daily-...` ones. A backup that fails, or none for 3 hours, is reported when you log in and in `sudo ardora status`.

**Memory:** the game may use 2.5 GB. At that limit it is ended and starts again, and up to 15 minutes of play can be lost. In the first weeks, look at `sudo ardora status` now and then shortly before 06:00 UTC: it warns before the limit. Never build anything on this machine.

**If the game stays off:** after ten starts within ten minutes it gives up. Look at `sudo ardora logs`, then `sudo ardora start`.

## Only if you have an old world

This brings a world from a server that was run with `ardora/server.sh`, also from ARM to x86. Do it after step 4, instead of steps 5 and 6. **It replaces all accounts on the new machine.**

1. **If bots play there,** stop them and wait until they are logged out.
2. **On the old machine,** in the server's folder and with nobody in the game. This stops the game there:

   ```sh
   ardora/server.sh move-out ~/move
   ```

   **You should see** `ready:` and the folder.
3. **On your own computer,** which can log in to both. `USER@OLD_MACHINE` is your login on the old one, and `/FULL/PATH` is where `move` lies there. It also works if the server belongs to another user than you. The folder holds all accounts, so send it only this way:

   ```sh
   (set -o pipefail; ssh USER@OLD_MACHINE 'sudo tar -C /FULL/PATH -cz move' | ssh ubuntu@SERVER_IP 'tar -xz') && echo OK
   ```

   **You should see** `OK`. If the connection broke off, run the same line again. `sudo` can't ask for a password here: if it needs one on the old machine, log in there as the user the folder belongs to, and leave `sudo` out.

4. **On the new machine.** It names the accounts that it replaces. That should be only `trytest`, so type `yes`:

   ```sh
   sudo ardora move-in ~/move
   ```

   **You should see** `the same: all ... tables, line by line`. If it says `NOT the same`, nothing was changed, and it says what to do.
5. **New passwords.** No old password works any more. Give each person a new one, yourself first: `sudo ardora new-password ACCOUNT`. All other accounts stay closed.
6. **When you can play,** delete the folder on the new machine: `rm -r ~/move`. Then make the settings of step 6 and go on with step 7.

From now on the new world counts. The old game stays stopped, also after a reboot. Do not start it again unless you go back.

**Going back** gives up what was played on the new machine. Switch the new one off for good first, or there are two worlds:

```sh
sudo systemctl disable --now ardora ardora-signup
sudo ardora backup
```

Then `ardora/server.sh start` on the old machine. The world and the passwords there are as they were at `move-out`.

**Bots that came along** remember where they were, but need new passwords. Instead of the commands in step 10:

1. Install them by their guide. In `/srv/otbots/config.toml`, keep only the bots that play on, and the same name for `world` as before, or they remember nobody.
2. Copy `memory.sqlite` and `wardrobe.txt` from the old machine to `/srv/otbots/var`. The bots must be stopped there. Then:

   ```sh
   sudo chown otbots: /srv/otbots/var/memory.sqlite /srv/otbots/var/wardrobe.txt
   sudo chmod 600 /srv/otbots/var/memory.sqlite /srv/otbots/var/wardrobe.txt
   ```

3. Name **every** bot's account, here three:

   ```sh
   sudo bots accounts
   sudo ardora bot-passwords /opt/otbots/new-accounts/made.json bot1 bot2 bot3
   sudo bots accounts
   sudo bots start
   ```

## What is not proven yet

The installation went through on a real x86 machine (2 processors, 8 GB), and the game was played there in a browser. The scripts were also rehearsed in an empty Ubuntu: install, backup, restore, update and going back.

Not yet confirmed on a real server, so look closely:

- the reboot and the restart of the database (step 4), the first copy of a backup (step 8), a friend on a new computer (step 7)
- the daily restart and the other nightly times over several days
- the dashboard together with this installation
- what Linux ends first when the memory is full. It should be the bots, then the website, and the game and the database last
