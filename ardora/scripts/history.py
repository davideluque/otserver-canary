"""What the dashboard knows about the past, on its way to another machine.

history.py save <api.sqlite> <folder with events> <new file>    a whole copy, also while the API runs
history.py put <file> <api.sqlite> <folder with events>         in its place; only while the API is stopped
"""
import os
import re
import sqlite3
import sys
import time


def sizes(folder):
    with os.scandir(folder) as files:
        return {file.name: file.stat().st_size for file in files if re.fullmatch(r"events-.*\.jsonl", file.name)}


def copy(source, target):
    """Checked before it gets its name, so that no half file is ever used."""
    os.close(os.open(target + ".part", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600))
    old, new = sqlite3.connect(f"file:{source}?mode=ro", uri=True), sqlite3.connect(target + ".part")
    try:
        old.backup(new)
        if new.execute("PRAGMA integrity_check").fetchone()[0] != "ok":
            raise sqlite3.DatabaseError("damaged")
        return new
    except sqlite3.Error as error:
        new.close()
        os.unlink(target + ".part")
        sys.exit(f"{source}: {error}. Nothing was changed.")


def uncounted(source, folder):
    there, read = sizes(folder), {}
    try:
        known = sqlite3.connect(f"file:{source}?mode=ro", uri=True)
        try:
            read = dict(known.execute("SELECT name,offset FROM files"))
        finally:
            known.close()
    except sqlite3.OperationalError:  # the API is just starting for the first time
        there = there or {"anything": 1}
    return [name for name, size in there.items() if read.get(name, 0) < size]


def save(source, folder, target):
    end = time.monotonic() + float(os.environ.get("HISTORY_WAIT", "60"))
    while late := uncounted(source, folder):
        if time.monotonic() >= end:
            sys.exit(f"the API has not counted {', '.join(late)} yet. Does it run?")
        time.sleep(1)
    copy(source, target).close()
    os.rename(target + ".part", target)


def put(source, target, folder):
    new = copy(source, target)
    # Which part of which file was read is about the old machine. What is in the files here is from before the move.
    with new:
        new.execute("DELETE FROM files")
        new.executemany("INSERT INTO files VALUES(?,?)", sizes(folder).items())
    new.close()
    if os.path.exists(target):  # what was here stays next to it, whole: its last changes may still be in a second file
        before = sqlite3.connect(target)
        before.execute("PRAGMA wal_checkpoint(TRUNCATE)")
        before.close()
        os.rename(target, target + ".before-move")
    os.rename(target + ".part", target)


match sys.argv[1:]:
    case ["save", source, folder, target]:
        save(source, folder, target)
    case ["put", source, target, folder]:
        put(source, target, folder)
    case _:
        sys.exit(__doc__)
