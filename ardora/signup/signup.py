#!/usr/bin/env python3
"""Lets a friend make an account and a first character in the browser. See docs/ardora/signup.md.

It listens only on this machine; the website passes /signup on to it, behind the site password. Its database user can make a new
account with a level 1 character and nothing else (ardora/sql/signup-user.sql). It never writes down what somebody typed.
"""
import argparse
import ipaddress
import json
import math
import os
import re
import socket
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts"))
from password import stored  # noqa: E402
from people import SEXES, good_account, good_name  # noqa: E402

PASSWORD_MIN, PASSWORD_MAX = 10, 29  # the 8.60 login window takes 29 characters
BODY_MAX = 2048
TRIES, TRIES_SECONDS = 20, 600  # for each address
ACCOUNTS, ACCOUNTS_SECONDS = 5, 86400  # for each address
FIELDS = ("account", "password", "character", "sex")
MESSAGES = {
    "bad_request": (400, None, "This request was not understood."),
    "closed": (403, None, "New accounts cannot be made at the moment."),
    "full": (403, None, "There is no room for more accounts. Please ask the owner of the server."),
    "too_many_tries": (429, None, "Too many tries. Please wait a while and try again."),
    "unavailable": (503, None, "The server cannot make accounts right now. Please try again later."),
    "account_invalid": (422, "account", "The account name needs 3 to 20 letters or digits, without spaces."),
    "account_taken": (409, "account", "This name is taken. If you just made it, try to log in."),
    "password_short": (422, "password", f"The password needs at least {PASSWORD_MIN} characters."),
    "password_long": (422, "password", f"The password can have at most {PASSWORD_MAX} characters."),
    "password_characters": (422, "password", "The password can have the letters A to Z, digits and signs, without spaces."),
    "password_common": (422, "password", "This password is too easy to guess. Please choose another one."),
    "character_invalid": (422, "character", "The character's name needs 3 to 25 letters, starts with a capital letter and has at most 4 words."),
    "character_taken": (409, "character", "Another character already has this name."),
    "sex_invalid": (422, "sex", "Please choose male or female."),
}
ROWS = ("1234567890", "qwertyuiop", "qwertzuiop", "asdfghjkl", "zxcvbnm", "abcdefghijklmnopqrstuvwxyz", "1q2w3e4r5t6y7u8i9o0p", "1qaz2wsx3edc4rfv5tgb")
ROWS += tuple(row[::-1] for row in ROWS)
WORDS = ("password", "passwort", "passord", "contrasena", "letmein", "iloveyou", "welcome", "changeme", "trustno", "secret", "admin", "login", "hello",
         "master", "dragon", "monkey", "shadow", "football", "baseball", "princess", "sunshine", "superman", "batman", "pokemon", "minecraft", "tibia",
         "ardora", "canary", "rookgaard", "thais")
LOOKALIKES = str.maketrans("@013$57", "aoiesst")


class Refused(Exception):
    def __init__(self, error, **more):
        super().__init__(error)
        self.error, self.more = error, more


def easy(password, account, character):
    """Is there too little left without common words, rows of keys and the player's own names?"""
    low = password.lower()
    names = [word for word in (account, *character.lower().split()) if len(word) >= 3]
    guessed = [False] * len(low)
    for text in (low, low.translate(LOOKALIKES)):
        for word in (*WORDS, *names):
            for found in re.finditer(re.escape(word), text):
                guessed[found.start():found.end()] = [True] * len(word)
    for at in range(len(low) - 3):
        if any(low[at:at + 4] in row for row in ROWS):
            guessed[at:at + 4] = [True] * 4
    return len({sign for sign, known in zip(low, guessed) if not known}) < 5


def check(form):
    """The first problem, in the order of the form."""
    account, password, character = form["account"].strip().lower(), form["password"], form["character"].strip()
    if not good_account(account):
        raise Refused("account_invalid")
    if len(password) < PASSWORD_MIN:
        raise Refused("password_short")
    if len(password) > PASSWORD_MAX:
        raise Refused("password_long")
    if not re.fullmatch(r"[\x21-\x7e]+", password):
        raise Refused("password_characters")
    if easy(password, account, character):
        raise Refused("password_common")
    if not good_name(character):
        raise Refused("character_invalid")
    if form["sex"] not in SEXES:
        raise Refused("sex_invalid")
    return account, password, character, SEXES[form["sex"]]


class Limit:
    """So many times in so many seconds, for each address. Only in memory."""

    def __init__(self, times, seconds):
        self.times, self.seconds, self.seen = times, seconds, {}

    def wait(self, who, now):
        self.seen = {key: recent for key, times in self.seen.items() if (recent := [t for t in times if now - t < self.seconds])}
        times = self.seen.get(who, [])
        return math.ceil(times[-self.times] + self.seconds - now) if len(times) >= self.times else 0

    def add(self, who, now):
        self.seen.setdefault(who, []).append(now)


class Maker:
    """The one thing its database user may do."""

    def __init__(self, host=None, password="", unix_socket=None):  # with a socket, the system user is the login and there is no password
        self.login = {"host": host, "password": password, "unix_socket": unix_socket}

    def make(self, account, password, character, sex, max_accounts):
        import pymysql
        digest = stored(password)
        try:
            connection = pymysql.connect(**self.login, user="ardora_signup", connect_timeout=5, read_timeout=10, write_timeout=10, charset="utf8mb4")
            try:
                with connection.cursor() as cursor:
                    cursor.execute("CALL ardora_signup.make(%s,%s,%s,%s,%s)", (account, digest, character, sex, max_accounts))
                    return cursor.fetchone()[0]
            finally:
                connection.close()
        except pymysql.MySQLError as e:  # only the kind and the number: the text could hold what somebody typed
            print(f"database: {type(e).__name__} {e.args[0] if e.args and isinstance(e.args[0], int) else ''}", file=sys.stderr, flush=True)
            raise Refused("unavailable") from None


class Service:
    def __init__(self, maker, settings, now=time.monotonic):
        self.maker, self.settings, self.now, self.lock = maker, settings, now, threading.Lock()
        self.tries, self.made = Limit(TRIES, TRIES_SECONDS), Limit(ACCOUNTS, ACCOUNTS_SECONDS)

    def max_accounts(self):
        """Read every time, so the switch needs no restart. 0 means closed; so does a file that is missing or unclear."""
        try:
            with open(self.settings, encoding="utf-8") as file:
                found = dict(re.findall(r"^\s*(\w+)\s*=\s*(\S+)\s*$", file.read(), re.M))
        except (OSError, ValueError):
            return 0
        return int(found["max_accounts"]) if found.get("open") == "yes" and re.fullmatch(r"[0-9]{1,6}", found.get("max_accounts", "")) else 0

    def state(self):
        return {"open": True, "password_min": PASSWORD_MIN, "password_max": PASSWORD_MAX} if self.max_accounts() else {"open": False}

    def sign_up(self, who, read_form):
        with self.lock:
            most = self.max_accounts()
            if not most:
                raise Refused("closed")
            if wait := self.tries.wait(who, self.now()):
                raise Refused("too_many_tries", retry_after=wait)
            self.tries.add(who, self.now())
        account, password, character, sex = check(read_form())
        with self.lock:  # one after the other, so nobody slips past a limit
            if wait := self.made.wait(who, self.now()):
                raise Refused("too_many_tries", retry_after=wait)
            result = self.maker.make(account, password, character, sex, most)
            if result != "made":
                raise Refused(result)
            self.made.add(who, self.now())
        return {"ok": True, "account": account, "character": character}


def handler(service):
    class Handler(BaseHTTPRequestHandler):
        server_version, sys_version, timeout = "ardora-signup", "", 10

        def who(self):
            """The player's address, from our own website. A home with IPv6 has very many addresses, but one network (/64)."""
            try:
                address = ipaddress.ip_address(self.headers.get("X-Real-IP", "").strip())
            except ValueError:
                return "unknown"
            address = getattr(address, "ipv4_mapped", None) or address
            return str(address) if address.version == 4 else str(ipaddress.ip_network((int(address), 64), strict=False))

        def form(self):
            length = self.headers.get("Content-Length", "")
            origin = self.headers.get("Origin")
            try:
                foreign = origin is not None and urlsplit(origin).netloc != self.headers.get("Host")  # another website, through a friend's browser
            except ValueError:
                foreign = True
            if (self.headers.get_content_type() != "application/json" or "Content-Type" not in self.headers or "Transfer-Encoding" in self.headers
                    or not re.fullmatch(r"[0-9]{1,6}", length) or int(length) > BODY_MAX or foreign):
                raise Refused("bad_request")
            try:
                form = json.loads(self.rfile.read(int(length)))
            except (ValueError, RecursionError):
                raise Refused("bad_request") from None
            if not isinstance(form, dict) or sorted(form) != sorted(FIELDS) or not all(isinstance(value, str) for value in form.values()):
                raise Refused("bad_request")
            return form

        def do_GET(self):
            if self.path != "/signup":
                return self.send_error(404)
            self.answer(200, service.state())

        def do_POST(self):
            if self.path != "/signup":
                return self.send_error(404)
            try:
                self.answer(201, service.sign_up(self.who(), self.form))
            except Refused as refused:
                self.refuse(refused.error, **refused.more)
            except OSError:
                raise
            except Exception as e:  # never the text: it could hold what somebody typed
                print(f"unexpected: {type(e).__name__}", file=sys.stderr, flush=True)
                self.refuse("unavailable")

        def refuse(self, error, status=None, **more):
            usual, field, message = MESSAGES[error]
            self.answer(status or usual, {"ok": False, "error": error, **({"field": field} if field else {}), "message": message, **more})

        def send_error(self, code, *_):
            self.refuse("bad_request", 404 if code == 501 else code)

        def answer(self, status, body):
            data = json.dumps(body).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(data)
            self.close_connection = True

        def finish(self):  # reads what was not wanted, or the other side may lose our answer
            super().finish()
            try:
                self.connection.shutdown(socket.SHUT_WR)
                self.connection.settimeout(0.5)
                for _ in range(16):
                    if not self.connection.recv(4096):
                        break
            except OSError:
                pass

        def log_message(self, *args):
            pass

    return Handler


def server(service, port):
    made = ThreadingHTTPServer(("127.0.0.1", port), handler(service))
    made.daemon_threads = True
    return made


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--port", type=int, default=7190)
    ap.add_argument("--settings", default="/etc/ardora/signup.conf")
    args = ap.parse_args()
    stored("a try")  # without argon2 it stops here, not at the first visitor
    maker = Maker(os.environ.get("ARDORA_SIGNUP_DB_HOST"), os.environ.get("ARDORA_SIGNUP_DB_PASSWORD", ""), os.environ.get("ARDORA_SIGNUP_DB_SOCKET"))
    print(f"Ardora accounts on http://127.0.0.1:{args.port}/signup", flush=True)
    server(Service(maker, args.settings), args.port).serve_forever()


if __name__ == "__main__":
    main()
