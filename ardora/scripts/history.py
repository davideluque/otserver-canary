"""What the dashboard knows about the past, on its way to another machine.

history.py save <api.sqlite> <folder with events> <new file>    a whole copy, also while the API runs
history.py put <file> <api.sqlite> <folder with events>         in its place; only while the API is stopped
"""
import glob
import os
import sqlite3
import sys
import time


def sizes(folder):
    return {os.path.basename(path): os.path.getsize(path) for path in glob.glob(os.path.join(folder, "events-*.jsonl"))}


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
    known = sqlite3.connect(f"file:{source}?mode=ro", uri=True)
    try:
        read = dict(known.execute("SELECT name,offset FROM files"))
    finally:
        known.close()
    return [name for name, size in sizes(folder).items() if read.get(name, 0) < size]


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
    for rest in ("-wal", "-shm"):
        if os.path.exists(target + rest):
            os.unlink(target + rest)
    os.rename(target + ".part", target)


match sys.argv[1:]:
    case ["save", source, folder, target]:
        save(source, folder, target)
    case ["put", source, target, folder]:
        put(source, target, folder)
    case _:
        sys.exit(__doc__)
