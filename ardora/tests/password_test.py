#!/usr/bin/env python3
"""Passwords without a database: how they are stored where Python has no argon2, and that no error shows one."""
import contextlib
import io
import os
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
for folder in ("scripts", "signup"):
    sys.path.insert(0, os.path.join(HERE, "..", folder))
import people  # noqa: E402
import signup  # noqa: E402
from password import stored  # noqa: E402

TYPED = "Lamp-river-42"
STORED = "$MDEyMzQ1Njc4OWFiY2RlZg$CoVRUJjJm/d0s19RUAyjqYtlkodp8+jLEoXEgILc0rg"
WITHOUT_ARGON2 = {"argon2": None, "argon2.low_level": None}
PROGRAM = os.path.join(HERE, "..", "scripts", "password.py")


def stopped(do, *arguments):
    """The message it stops with, and everything it printed."""
    said = io.StringIO()
    with contextlib.redirect_stdout(said), contextlib.redirect_stderr(said):
        try:
            do(*arguments)
        except SystemExit as end:
            return f"{end.code}{said.getvalue()}"
    raise AssertionError("it did not stop")


class PasswordTest(unittest.TestCase):
    def setUp(self):
        box = tempfile.TemporaryDirectory()
        self.addCleanup(box.cleanup)
        self.box = box.name
        for patcher in (mock.patch.dict(sys.modules, WITHOUT_ARGON2), mock.patch.dict(os.environ)):
            patcher.start()
            self.addCleanup(patcher.stop)
        os.environ.pop("ARDORA_PASSWORD_COMMAND", None)

    def program(self, name, text):
        path = os.path.join(self.box, name)
        with open(path, "w", encoding="utf-8") as file:
            file.write(text)
        return path

    def command(self, text):
        os.environ["ARDORA_PASSWORD_COMMAND"] = f"sh '{self.program('a command', text)}'"

    def run_program(self):
        """password.py in a process of its own, without argon2: this also sees what a command writes past Python."""
        start = f"import runpy, sys; sys.modules.update({WITHOUT_ARGON2}); runpy.run_path(sys.argv[1], run_name='__main__')"
        return subprocess.run([sys.executable, "-I", "-c", start, PROGRAM], input=TYPED, capture_output=True, text=True)

    def test_without_argon2_nothing_is_stored(self):
        self.assertIn("python3-argon2 is missing", stopped(stored, TYPED))
        done = self.run_program()  # signup_test.py runs it with argon2
        self.assertEqual((done.returncode, done.stdout), (1, ""))
        self.assertIn("python3-argon2 is missing", done.stderr)

    def test_a_command_stores_it_instead(self):
        self.command(f"[ \"$(cat)\" = {TYPED} ] && [ $# = 0 ] && ! env | grep -q {TYPED} && echo '{STORED}'")
        self.assertEqual(stored(TYPED), STORED)

    def test_a_command_that_fails_stores_nothing_even_with_a_good_answer(self):
        self.command(f"cat >/dev/null; echo '{STORED}'; exit 1")
        said = stopped(stored, TYPED)
        self.assertIn("Nothing was made", said)
        self.assertNotIn(STORED, said)

    def test_what_a_command_writes_as_an_error_is_not_shown(self):
        self.command(f"cat >&2; echo '{STORED}'")
        done = self.run_program()
        self.assertEqual((done.returncode, done.stdout, done.stderr), (0, STORED + "\n", ""))
        self.command("cat >&2; exit 1")
        done = self.run_program()
        self.assertEqual((done.returncode, done.stdout), (1, ""))
        self.assertIn("Nothing was made", done.stderr)
        self.assertNotIn(TYPED, done.stderr)

    def test_a_wrong_answer_stores_nothing_and_is_not_shown(self):
        for text in ("cat", "cat | sha1sum | cut -d' ' -f1", "true", f"echo '{STORED}'; echo '{STORED}'"):
            with self.subTest(text):
                self.command(text)
                said = stopped(stored, TYPED)
                self.assertIn("Nothing was made", said)
                self.assertNotIn(TYPED, said)
                self.assertNotIn(STORED, said)
        os.environ["ARDORA_PASSWORD_COMMAND"] = os.path.join(self.box, "not-there")
        self.assertIn("Nothing was made", stopped(stored, TYPED))

    def test_an_error_of_the_database_shows_no_stored_password(self):
        # the account is there; then the client prints the statement, as the real one can, and a line with a part of it
        client = self.program("client", f"""statement=$(cat)
case $statement in SELECT*) echo anna; exit ;; esac
{{ echo --------------; echo "$statement"; echo --------------; echo; echo "$ERROR"; echo "$statement"; }} >&2; exit 1""")
        self.command(f"echo '{STORED}'")
        for error, shown in (("ERROR 1062 (23000) at line 1: Duplicate entry 'anna' for key 'name'",) * 2,
                             (f"ERROR 1064 (42000) at line 1: You have an error near ''{STORED}' WHERE name='anna'' at line 1", "ERROR 1064 (42000) at line 1: You have an error near"),
                             (f"ERROR 1064 (42000) at line 1: You have an error near ''{STORED[:30]}' at line 1", "ERROR 1064 (42000) at line 1: You have an error near"),
                             ("no line with a reason", "Is it running?")):
            with self.subTest(error):
                os.environ["ERROR"] = error
                with mock.patch.object(sys, "argv", ["people.py", "new-password", "anna", "--", "sh", client]), mock.patch.object(sys, "stdin", io.StringIO(TYPED + "\n")):
                    said = stopped(people.main)
                self.assertIn(shown, said)
                self.assertNotIn("UPDATE", said)
                self.assertNotIn(STORED[:8], said)
                self.assertNotIn(STORED[-8:], said)

    def test_the_website_service_does_not_start_without_argon2(self):
        with mock.patch.object(sys, "argv", ["signup.py"]), mock.patch.object(signup, "server", side_effect=AssertionError("it started")):
            self.assertIn("python3-argon2 is missing", stopped(signup.main))


if __name__ == "__main__":
    unittest.main()
