# Accounts in the browser

A friend who has the link and the site password makes an account and a first character on the login page, and can play at once. A small service does it (`ardora/signup/signup.py`). It listens only on the server itself, on `127.0.0.1:7190`, and the website passes `/signup` on to it.

It is **off** after the installation. On the server:

```bash
sudo ardora signup on
sudo ardora signup off
```

Both work at once, without a restart. The highest number of accounts, bots included, is in `/etc/ardora/signup.conf`.

## What it can and cannot do

- It makes one account together with one level 1 character in Rookgaard, the same as `sudo ardora new-account` and `new-character`. Either both are made or nothing.
- Its database user has one right: to call that one step. It cannot read, change or delete anything, and it cannot make a game master.
- It asks for no e-mail address, and it never writes down what somebody typed. A forgotten password cannot be looked up.
- It says when a name is taken, as Tibia does. That is a decision: a friend must know why to choose another one, and the site password and the limit on tries keep strangers from collecting names.
- It allows 20 tries in 10 minutes and 5 new accounts a day from one address. The counting starts again when the service restarts; the highest number of accounts always holds.

## For the website

`GET /signup` answers `{"open": true, "password_min": 10, "password_max": 29}` or `{"open": false}`.

`POST /signup` takes `application/json` with exactly these fields:

```json
{"account": "ben", "password": "...", "character": "Ben Friend", "sex": "male"}
```

`sex` is `male` or `female`. Capitals in the account name do not matter. The answer is `201 {"ok": true, "account": "ben", "character": "Ben Friend"}`, or a refusal with the first problem in the order of the form:

```json
{"ok": false, "error": "account_taken", "field": "account", "message": "This name is taken. If you just made it, try to log in."}
```

| Status | `error` | `field` |
|---|---|---|
| 400 | `bad_request` | |
| 403 | `closed`, `full` | |
| 409 | `account_taken` | `account` |
| 409 | `character_taken` | `character` |
| 422 | `account_invalid` | `account` |
| 422 | `password_short`, `password_long`, `password_characters`, `password_common` | `password` |
| 422 | `character_invalid` | `character` |
| 422 | `sex_invalid` | `sex` |
| 429 | `too_many_tries`, with `retry_after` in seconds | |
| 503 | `unavailable` | |

The web server in front must do three things:

```nginx
location = /signup {
    # behind the same site password as the rest
    client_max_body_size 2k;
    proxy_set_header Host $http_host;          # a request from another website is refused by comparing it with this
    proxy_set_header X-Real-IP $remote_addr;   # the player's own address; behind Cloudflare, set real_ip_header first
    proxy_pass http://127.0.0.1:7190;
}
```

## Test it

`bash ardora/tests/signup_test.sh` tries the service against a real database that is thrown away afterwards. The [rehearsal](server.md#rehearsal-on-githubs-machines) tries the whole way on a real Ubuntu: nginx in front with the lines above, the switch, an invented address, and a new friend who logs in at once.
