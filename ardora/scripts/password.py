"""How a password is stored: "$salt$hash" with Argon2id, the form Canary checks first. The costs must be the same as in
ardora/config.lua, or nobody can log in: they are not part of the stored text. Never change them while there are accounts.

As a program it reads one password from its input and prints the stored text. ARDORA_PASSWORD_COMMAND can name a command that does
the same, for a machine whose Python has no argon2: ardora/server.sh runs this file in a container.
"""
import base64
import os
import re
import secrets
import shlex
import subprocess
import sys

ROUNDS, MEMORY_KB, LANES = 2, 19 << 10, 1  # temporaryConst, memoryConst, parallelism


def stored(password, salt=None):
    try:
        from argon2.low_level import Type, hash_secret_raw
    except ImportError:
        if command := os.environ.get("ARDORA_PASSWORD_COMMAND"):
            return stored_by(command, password)
        sys.exit("Nothing was made: python3-argon2 is missing. Install it: sudo apt-get install python3-argon2")
    salt = salt or secrets.token_bytes(16)
    made = hash_secret_raw(password.encode(), salt, ROUNDS, MEMORY_KB, LANES, 32, Type.ID)
    return "".join("$" + base64.b64encode(part).decode().rstrip("=") for part in (salt, made))


def stored_by(command, password):
    try:
        done = subprocess.run(shlex.split(command), input=password.encode(), capture_output=True)
        made = "" if done.returncode else done.stdout.decode("ascii", "replace").rstrip("\n")
    except OSError:
        made = ""
    if not re.fullmatch(r"\$[A-Za-z0-9+/]{22}\$[A-Za-z0-9+/]{43}", made):  # never what the command said: it could hold the password
        sys.exit("Nothing was made: the container that stores passwords gave no answer. Is Docker running? "
                 "Is the API image older than this version? Then: ardora/server.sh images")
    return made


if __name__ == "__main__":
    print(stored(sys.stdin.buffer.read().decode()))
