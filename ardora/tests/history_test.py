"""The dashboard's history moves to another machine: whole, and new events there are counted from their start."""
import os
import sqlite3
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "api"))
import api  # noqa: E402

TOOL = os.path.join(HERE, "..", "scripts", "history.py")


class Catalogue:
    boss = set()


def tool(*arguments):
    return subprocess.run([sys.executable, "-I", TOOL, *arguments], capture_output=True, text=True, env={**os.environ, "HISTORY_WAIT": "0"})


class History(unittest.TestCase):
    def setUp(self):
        self.box = tempfile.TemporaryDirectory()
        self.addCleanup(self.box.cleanup)
        for folder in ("old", "new"):
            os.mkdir(self.path(folder))
        self.old, self.new, self.moved = self.path("old/api.sqlite"), self.path("new/api.sqlite"), self.path("moved.sqlite")

    def path(self, name):
        return os.path.join(self.box.name, name)

    def events(self, where, count, name="events-20261226.jsonl"):
        with open(self.path(f"{where}/{name}"), "a", encoding="utf-8") as file:
            file.writelines('{"t":%d,"e":"test"}\n' % n for n in range(count))

    def store(self, path):
        store = api.Store(path, Catalogue())
        self.addCleanup(store.db.close)
        return store

    def test_everything_comes_along_and_new_events_count(self):
        self.events("old", 5)
        old = self.store(self.old)  # still open, as while the API runs
        old.db.execute("INSERT INTO events(time,type,player) VALUES(1,'death','Anna')")
        old.follow(self.path("old"))
        self.assertEqual(tool("save", self.old, self.path("old"), self.moved).returncode, 0)
        self.assertEqual(os.stat(self.moved).st_mode & 0o777, 0o600)
        self.store(self.new).db.close()
        self.events("new", 3)  # from before the move: another world
        done = tool("put", self.moved, self.new, self.path("new"))
        self.assertEqual(done.returncode, 0, done.stderr)
        new = self.store(self.new)
        self.assertEqual(new.db.execute("SELECT player FROM events WHERE type='death'").fetchall()[0][0], "Anna")
        self.assertEqual(new.follow(self.path("new")), 0)
        self.events("new", 2)  # the same day, and a shorter file than on the old machine
        self.assertEqual(new.follow(self.path("new")), 2)

    def test_events_that_are_not_counted_yet_stop_the_move(self):
        self.store(self.old)
        self.events("old", 1)
        self.assertIn("not counted", tool("save", self.old, self.path("old"), self.moved).stderr)
        self.assertFalse(os.path.exists(self.moved))

    def test_a_damaged_file_changes_nothing(self):
        self.store(self.new).db.close()
        with open(self.new, "rb") as file:
            before = file.read()
        with open(self.moved, "wb") as file:
            file.write(b"not a database")
        self.assertNotEqual(tool("put", self.moved, self.new, self.path("new")).returncode, 0)
        with open(self.new, "rb") as file:
            self.assertEqual(file.read(), before)


if __name__ == "__main__":
    unittest.main()
