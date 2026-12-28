# Security: what was checked, and how the server is protected

On 28 December 2026, Ardora's own changes and its tools for the real server were read for weak spots, by two readers, each a part. Fixes come with the normal updates.

**Found something?** Please don't write it into a public issue, tell the owner directly. Something in Canary itself belongs to [Canary's makers](https://github.com/opentibiabr/canary/security).

## From the internet

- **Three ports are open:** SSH, and the website with and without encryption. Game, login, API, account service and database listen only on the machine itself. The [guide](go-live.md) shows how to check that.
- **Players come through the website's gateway.** It can ask for a password of its own.
- **Passwords** are stored with Argon2 and need at least 10 characters on the website. Guessing is slowed down.
- **Canary's test accounts** are removed, and the game doesn't start if one of them comes back.

## A player with an account

- **New accounts** come from a small service of its own. Its database user can only make new accounts, each with one level 1 character. It is off until the owner switches it on.
- **The API only reads.** It sees chosen columns, no passwords, e-mails or addresses.
- **Commands** in the game: ordinary players have only the ones made for players.
- **Things and gold:** Ardora's changes to bank, bags, looting and gifts were read for ways to double something. None was found.

## On the machine

- **The game, the API and the account service** each have a user of their own, without a login and with few rights. Programs and settings belong to the administrator.
- **The database** can't be reached over the network.
- **Updates** are copied to a protected place, compared with their SHA256 and only then unpacked. A version that doesn't start is taken back by itself.
- **Backups** can only be read by the administrator. Another computer can get a key that fetches the newest one and can do nothing else.
- **Ubuntu's security updates** are installed every night.
- **The hourly report** holds fixed sentences and numbers, nothing about players.

## On GitHub

- No passwords, private keys, server addresses or private paths were found in Ardora's branches and their history.
- In Ardora's branches no workflow runs by itself, and the repository stores no secrets for workflows.

## Not checked

- The parts of Canary that Ardora didn't change.
- The website, the bots and the dashboard: they have their own repositories.
- Real attacks. This was reading, together with the tests in `ardora/tests`.
