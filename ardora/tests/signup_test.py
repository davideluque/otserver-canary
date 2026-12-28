#!/usr/bin/env python3
"""Run by signup_test.sh, next to a throwaway database."""
import base64
import contextlib
import http.client
import io
import json
import os
import subprocess
import sys
import tempfile
import threading
import unittest

import pymysql
from argon2.low_level import Type, verify_secret

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "signup"))
import signup  # noqa: E402
from password import stored  # noqa: E402

GOOD = {"account": "ben", "password": "Lamp-river-42", "character": "Ben Friend", "sex": "male"}
SITE = "play.example"


def database(user="root", password=""):
    return pymysql.connect(host="127.0.0.1", user=user, password=password, database=None, autocommit=True)


def ask(sql, *values, user="root", password=""):
    with contextlib.closing(database(user, password)) as connection, connection.cursor() as cursor:
        cursor.execute(sql, values)
        return cursor.fetchall()


def salt_of(password):
    salt = password.split("$")[1]
    return base64.b64decode(salt + "=" * (-len(salt) % 4))


def everything():
    """Every account and character, all columns."""
    return ask("SELECT * FROM ardora.accounts ORDER BY id"), ask("SELECT * FROM ardora.players ORDER BY id")


class SignupTest(unittest.TestCase):
    def setUp(self):
        ask("DELETE FROM ardora.accounts WHERE name<>'oldfriend'")
        self.before = everything()
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.clock = 1000.0
        self.settings("open = yes\nmax_accounts = 5\n")
        self.start(signup.Maker("127.0.0.1", "test"))

    def settings(self, text):
        with open(os.path.join(self.folder.name, "signup.conf"), "w", encoding="utf-8") as file:
            file.write(text)

    def start(self, maker):
        service = signup.Service(maker, os.path.join(self.folder.name, "signup.conf"), lambda: self.clock)
        server = signup.server(service, 0)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        self.port = server.server_address[1]

    def request(self, method, body=None, path="/signup", **headers):
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        sent = {"Host": SITE, "X-Real-IP": "203.0.113.5", "Content-Type": "application/json"}
        sent.update({name.replace("_", "-"): value for name, value in headers.items()})
        connection.request(method, path, body, {name: value for name, value in sent.items() if value is not None})
        answer = connection.getresponse()
        self.assertEqual(answer.getheader("Content-Type"), "application/json; charset=utf-8")
        self.assertEqual(answer.getheader("Cache-Control"), "no-store")
        data = json.loads(answer.read())
        connection.close()
        return answer.status, data

    def make(self, headers=None, **changes):
        return self.request("POST", json.dumps({**GOOD, **changes}), **(headers or {}))

    def refused(self, status, error, field=None, **changes):
        got, answer = self.make(**changes)
        self.assertEqual((got, answer.get("error"), answer.get("field"), answer["ok"]), (status, error, field, False), changes)
        self.assertTrue(answer["message"].endswith("."))
        return answer

    # --- making

    def test_makes_the_account_and_its_character(self):
        self.assertEqual(self.make(), (201, {"ok": True, "account": "ben", "character": "Ben Friend"}))
        password, kind = ask("SELECT password,type FROM ardora.accounts WHERE name='ben'")[0]
        owner = ask("SELECT a.name FROM ardora.players p JOIN ardora.accounts a ON a.id=p.account_id WHERE p.name='Ben Friend'")
        self.assertEqual(owner, (("ben",),))
        self.assertEqual((password, kind), (stored("Lamp-river-42", salt_of(password)), 1))
        self.assertNotEqual(password, stored("Lamp-river-43", salt_of(password)))

    def test_the_form_is_what_the_game_reads(self):
        known = "$MDEyMzQ1Njc4OWFiY2RlZg$CoVRUJjJm/d0s19RUAyjqYtlkodp8+jLEoXEgILc0rg"
        # first without password.py: Argon2's own check, with the costs from ardora/config.lua written out
        verify_secret(f"$argon2id$v=19$m=19456,t=2,p=1{known}".encode(), b"Lamp-river-42", Type.ID)
        self.assertEqual(stored("Lamp-river-42", b"0123456789abcdef"), known)
        self.assertNotEqual(stored("Lamp-river-42"), stored("Lamp-river-42"))  # a new salt each time

    def test_the_program_stores_the_password_from_its_input(self):
        program = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts", "password.py")
        done = subprocess.run([sys.executable, "-I", program], input="Lamp-river-42", capture_output=True, text=True)
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(done.stdout, stored("Lamp-river-42", salt_of(done.stdout)) + "\n")

    def test_a_new_character_is_the_same_as_one_made_by_hand(self):
        self.make()
        names = [row[0] for row in ask("SELECT column_name FROM information_schema.columns WHERE table_schema='ardora' AND table_name='players'")]
        rows = [dict(zip(names, ask(f"SELECT {','.join(names)} FROM ardora.players WHERE name=%s", name)[0])) for name in ("Old Friend", "Ben Friend")]
        for row in rows:
            for own in ("id", "name", "account_id"):
                del row[own]
        self.assertEqual(*rows)

    def test_a_woman_looks_like_one(self):
        self.make(sex="female")
        self.assertEqual(ask("SELECT sex,looktype FROM ardora.players WHERE name='Ben Friend'"), ((0, 136),))

    def test_capitals_and_spaces_around_do_not_matter(self):
        self.assertEqual(self.make(account=" Ben ", character=" Ben Friend ")[1]["account"], "ben")

    # --- refusing

    def test_taken_names_change_nothing(self):
        self.refused(409, "account_taken", "account", account="OldFriend")
        self.refused(409, "character_taken", "character", character="Old Friend")
        self.refused(409, "character_taken", "character", character="Old friend")
        self.assertEqual(everything(), self.before)

    def test_wrong_input_is_named_and_makes_nothing(self):
        for name in ("ab", "a" * 21, "ben friend", "ben'--", "bén", ""):
            self.refused(422, "account_invalid", "account", account=name)
        for name in ("Al", "ben Friend", "Ben  Friend", "Ben F1", "A" + "b" * 25, "Ben A B C D", "Ben';--", "Ben\nFriend"):
            self.clock += 10000
            self.refused(422, "character_invalid", "character", character=name)
        self.refused(422, "sex_invalid", "sex", sex="robot")
        self.assertEqual(everything(), self.before)

    def test_passwords(self):
        self.refused(422, "password_short", "password", password="Lamp-rive")
        self.refused(422, "password_long", "password", password="Lamp-river-42" * 3)
        self.refused(422, "password_characters", "password", password="Lamp river 42")
        self.refused(422, "password_characters", "password", password="Lämp-river-42")
        self.assertEqual(self.make(password="Lamp-river")[0], 201)

    def test_common_passwords(self):
        for word in ("1234567890", "0987654321", "password123", "P@ssw0rd2026", "qwertyuiop", "Qwerty12345", "1111111111", "abcabcabcabc", "iloveyou12",
                     "1q2w3e4r5t", "1qaz2wsx3edc", "tibia12345", "Ardora2026!", "benfriend1", "Friend-Ben-1", "letmein1234"):
            self.assertTrue(signup.easy(word, "ben", "Ben Friend"), word)
        for word in ("Lamp-river-42", "correcthorse", "k7$Qm2!xVp", "tibia-lamp-river"):
            self.assertFalse(signup.easy(word, "ben", "Ben Friend"), word)
        self.refused(422, "password_common", "password", password="password123")

    def test_the_first_problem_in_the_order_of_the_form(self):
        self.refused(422, "account_invalid", "account", account="!", password="x", character="x", sex="x")
        self.refused(422, "password_short", "password", password="x", character="x", sex="x")
        self.refused(422, "character_invalid", "character", character="x", sex="x")

    def test_only_a_proper_request_from_our_own_page(self):
        good = json.dumps(GOOD)
        for body, headers in ((good, {"Content_Type": "text/plain"}), (good, {"Content_Type": None}), (good, {"Origin": "https://evil.example"}),
                              (good, {"Origin": "null"}), (good, {"Origin": "https://["}), ("{", {}), ("[]", {}), ("null", {}), ("\xff", {}), ("[" * 1500, {}),
                              (json.dumps({**GOOD, "type": 6}), {}), (json.dumps({**GOOD, "account": 5}), {}), (json.dumps({"account": "ben"}), {}),
                              (json.dumps({**GOOD, "password": "x" * 3000}), {}), (good, {"Content_Length": "-1"}), (good, {"Content_Length": "x"}),
                              (good, {"Transfer_Encoding": "chunked"})):
            status, answer = self.request("POST", body.encode("latin1"), **headers)
            self.assertEqual((status, answer["error"]), (400, "bad_request"), (body[:60], headers))
        self.assertEqual(everything(), self.before)
        self.clock += 10000
        self.assertEqual(self.make({"Origin": f"https://{SITE}"})[0], 201)

    def test_nothing_else_is_there(self):
        for method, path in (("GET", "/"), ("GET", "/signup/x"), ("POST", "/"), ("PUT", "/signup"), ("DELETE", "/signup")):
            status, answer = self.request(method, "{}", path)
            self.assertEqual((status, answer["error"]), (404, "bad_request"), (method, path))
        connection = http.client.HTTPConnection("127.0.0.1", self.port, timeout=10)
        connection.request("HEAD", "/signup")
        self.assertEqual(connection.sock.recv(4096).partition(b"\r\n\r\n")[2], b"")
        connection.close()

    def test_only_this_machine_can_reach_it(self):
        with signup.server(None, 0) as server:
            self.assertEqual(server.server_address[0], "127.0.0.1")

    # --- limits

    def test_tries_per_address(self):
        for _ in range(signup.TRIES):
            self.refused(422, "sex_invalid", "sex", sex="x")
        self.assertGreater(self.refused(429, "too_many_tries")["retry_after"], 0)
        self.assertEqual(self.make({"X_Real_IP": "203.0.113.6"})[0], 201)  # another address is not held up
        self.clock += signup.TRIES_SECONDS + 1
        self.refused(422, "sex_invalid", "sex", sex="x")

    def test_new_accounts_per_address(self):
        self.settings("open = yes\nmax_accounts = 50\n")
        for n in range(signup.ACCOUNTS):
            self.assertEqual(self.make(account=f"ben{n}", character="Ben " + "abcdefgh"[n] * 3)[0], 201)
        self.refused(429, "too_many_tries", account="ben9", character="Ben Zzz")
        self.clock += signup.ACCOUNTS_SECONDS + 1
        self.assertEqual(self.make(account="ben9", character="Ben Zzz")[0], 201)

    def test_one_home_with_many_addresses_counts_once(self):
        for n in range(signup.TRIES):
            self.make({"X_Real_IP": f"2001:db8:1:2::{n:x}"}, sex="x")
        self.assertEqual(self.make({"X_Real_IP": "2001:db8:1:2:ffff::1"})[0], 429)
        self.assertEqual(self.make({"X_Real_IP": "2001:db8:1:3::1"})[0], 201)

    def test_only_the_address_from_our_own_web_server_counts(self):
        for n in range(signup.TRIES):
            self.make({"X_Forwarded_For": f"198.51.100.{n}", "CF_Connecting_IP": f"198.51.100.{n}", "Forwarded": f"for=198.51.100.{n}"}, sex="x")
        self.assertEqual(self.make({"X_Forwarded_For": "198.51.100.99"})[0], 429)

    def test_an_address_that_makes_no_sense_does_not_escape_the_limit(self):
        for n in range(signup.TRIES):
            self.make({"X_Real_IP": f"nonsense{n}" if n % 2 else None}, sex="x")
        self.assertEqual(self.make({"X_Real_IP": "more nonsense"})[0], 429)

    def test_the_total_number_of_accounts(self):
        self.settings("open = yes\nmax_accounts = 2\n")
        self.assertEqual(self.make()[0], 201)
        self.refused(403, "full", account="anna", character="Anna Bell")

    def test_two_at_once_do_not_pass_the_total(self):
        self.settings("open = yes\nmax_accounts = 3\n")
        got = []
        threads = [threading.Thread(target=lambda n=n: got.append(self.make({"X_Real_IP": f"203.0.113.{n}"}, account=f"ben{n}", character="Ben " + "abcdefgh"[n] * 3)[0]))
                   for n in range(8)]
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join()
        self.assertEqual(sorted(got), [201, 201] + [403] * 6)

    def test_accounts_are_made_one_after_the_other(self):
        inside, most, clear = [], [], threading.Event()

        class Slow:
            def make(self, *_):
                inside.append(1)
                most.append(len(inside))
                clear.wait(0.1)
                inside.pop()
                return "made"
        self.start(Slow())
        threads = [threading.Thread(target=self.make, args=({"X_Real_IP": f"203.0.113.{n}"},)) for n in range(4)]
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join()
        self.assertEqual(most, [1, 1, 1, 1])

    # --- switching off, and trouble

    def test_the_switch_works_without_a_restart(self):
        self.assertEqual(self.request("GET"), (200, {"open": True, "password_min": 10, "password_max": 29}))
        for text in ("open = no\nmax_accounts = 5\n", "", "open = yes\n", "open = yes\nmax_accounts = many\n", "# open = yes\nmax_accounts = 5\n"):
            self.settings(text)
            self.assertEqual(self.request("GET"), (200, {"open": False}), text)
            self.refused(403, "closed")
        os.unlink(os.path.join(self.folder.name, "signup.conf"))
        self.assertEqual(self.request("GET"), (200, {"open": False}))
        self.assertEqual(everything(), self.before)

    def test_without_a_database_it_says_so_and_no_password_is_written_down(self):
        self.start(signup.Maker("127.0.0.1", "wrong"))
        said = io.StringIO()
        with contextlib.redirect_stderr(said), contextlib.redirect_stdout(said):
            self.refused(503, "unavailable")
            self.request("POST", '{"password": "Lamp-river-42"')
        self.assertNotIn("Lamp", said.getvalue())
        self.assertNotRegex(said.getvalue(), r"\$[A-Za-z0-9+/]{22}\$")  # nor the stored form
        self.assertIn("OperationalError", said.getvalue())

    # --- what its database user may do

    def test_its_database_user_can_only_make_new_ones(self):
        for sql in ("SELECT name FROM ardora.accounts", "SELECT password FROM ardora.accounts", "SELECT name FROM ardora.players",
                    "UPDATE ardora.accounts SET password='x'", "UPDATE ardora.players SET level=100", "DELETE FROM ardora.players", "DELETE FROM ardora.accounts",
                    "INSERT INTO ardora.accounts (name,password,type) VALUES ('boss','x',6)",
                    "INSERT INTO ardora.players (name,account_id,conditions) SELECT 'Thief',1,''",
                    "DROP PROCEDURE ardora_signup.make", "CREATE TABLE ardora_signup.x (a INT)", "SELECT * FROM mysql.user"):
            with self.assertRaises(pymysql.err.MySQLError, msg=sql) as refused:
                ask(sql, user="ardora_signup", password="test")
            self.assertIn(refused.exception.args[0], (1044, 1142, 1143, 1370), sql)
        self.assertEqual(everything(), self.before)


if __name__ == "__main__":
    unittest.main()
