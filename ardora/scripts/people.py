#!/usr/bin/env python3
"""Makes accounts and characters. Used by server.sh: people.py <command> [arguments] -- <program that runs SQL from its input>

new-account <account>                                   asks for the password (or reads it from its input)
new-character <account> "<Name>" <male|female>          level 1, no vocation, in Rookgaard: to the Oracle at level 8
new-password <account>                                  asks for the new password of an account that is there
lock <account> [...]                                    shows them and asks; then random passwords that nobody knows. Characters stay
new-bots <list> <output>                                with new random passwords, written only to <output>
  list: account, character, sex, vocation, town, level (8 to 200), with tabs between them
  a beginner, the same as new-character: none, Rookgaard, 1 as the last three
lock-all                                                the same for all, without asking: only "ardora move-in" does it
bot-passwords <output> <account> [...]                  new random passwords for bots that are there, written only to <output>
"""
import getpass
import json
import os
import re
import secrets
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from accounts import VOCATIONS, character, text  # noqa: E402
from password import stored  # noqa: E402

ROOKGAARD = 3
OWNER = "owner"  # never locked without being named alone
JOBS = {name.lower(): number for number, name in VOCATIONS.items()}
SEXES = {"female": 0, "male": 1}


def good_account(name):
    return re.fullmatch(r"[a-z0-9]{3,20}", name) is not None


def good_name(name):
    return re.fullmatch(r"[A-Z][a-z']+( [A-Za-z][a-z']*){0,3}", name) is not None and 3 <= len(name) <= 25


def stop(message):
    sys.exit(f"Nothing was made: {message}")


def check_account(name):
    if not good_account(name):
        stop(f"the account name '{name}' must be 3 to 20 small letters or digits.")
    return name


def check_name(name):
    if not good_name(name):
        stop(f"the character name '{name}' must be 3 to 25 letters, start with a capital, and have at most 4 words.")
    return name


def choice(value, choices, what):
    if value.lower() not in choices:
        stop(f"{what} '{value}' is unknown. Choose from: {', '.join(choices)}.")
    return choices[value.lower()]


def person(name, sex, vocation=0, level=1, town=ROOKGAARD):
    made = character(check_name(name), vocation, level)
    made.update(sex=sex, looktype=128 if sex else 136, town_id=town)
    return made


def new_password():
    first = getpass.getpass("New password (you will not see it): ") if sys.stdin.isatty() else sys.stdin.readline().rstrip("\n")
    if sys.stdin.isatty() and getpass.getpass("Again: ") != first:
        stop("the two passwords are different.")
    if not re.fullmatch(r"[\x21-\x7e]{8,29}", first):  # the 8.60 login window takes 29 characters
        stop("the password must have 8 to 29 letters, digits or signs, without spaces.")
    return first


def account_sql(name, password):
    return f"INSERT INTO accounts (name,email,password,type,creation) VALUES ('{name}','{name}@ardora.invalid','{stored(password)}',1,UNIX_TIMESTAMP());"


def password_sql(name, password):
    return f"UPDATE accounts SET password='{stored(password)}' WHERE name='{name}';"


def character_sql(account, made):
    return f"INSERT INTO players (account_id,{','.join(made)}) SELECT id,{','.join(map(text, made.values()))} FROM accounts WHERE name='{account}';"


def reason(said):
    """Only the line with the error, and only up to a stored password: the client can print the whole statement."""
    line = next((line for line in said.split("\n") if line.startswith("ERROR")), "")
    return line.split("$")[0] or "no reason. Is it running?"


def write_passwords(output, rows, run_sql):
    """The file first: accounts nobody knows the password of would be useless. And no file if the database refuses."""
    try:
        with open(os.open(output, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w", encoding="utf-8") as file:
            json.dump(rows, file, indent=1)
    except FileExistsError:
        stop(f"{output} is already there.")
    try:
        run_sql()
    except SystemExit:
        os.unlink(output)
        raise


def main():
    if "--" not in sys.argv:
        sys.exit(__doc__)
    split = sys.argv.index("--")
    arguments, client = sys.argv[1:split], sys.argv[split + 1:]

    def run(sql):
        done = subprocess.run([*client, "-N"], input=sql, capture_output=True, text=True)
        if done.returncode:
            stop("the database answered: " + reason(done.stderr))
        return done.stdout.split("\n")[:-1]

    def taken(table, names):
        return run(f"SELECT name FROM {table} WHERE name IN ({','.join(map(text, names))});")

    def refuse_taken(accounts, names):
        for table, wanted in (("accounts", accounts), ("players", names)):
            if wanted and (known := taken(table, wanted)):
                stop(f"already there: {', '.join(known)}.")

    def need_accounts(names):
        # older accounts may have a shorter name than new ones, such as gm
        unusual = {name for name in names if not re.fullmatch(r"[a-z0-9]{1,32}", name)}
        if missing := unusual or set(names) - set(taken("accounts", names)):
            stop(f"there is no account '{', '.join(sorted(missing))}'.")

    match arguments:
        case ["new-account", account]:
            refuse_taken([check_account(account)], [])
            run(account_sql(account, new_password()))
            print(f"Account '{account}' is ready. Now make a character for it.")
        case ["new-character", account, name, sex]:
            made = person(name, choice(sex, SEXES, "sex"))
            need_accounts([account])
            refuse_taken([], [name])
            run(character_sql(account, made))
            print(f"'{name}' starts in Rookgaard at level 1. Log in with the account '{account}'.")
        case ["new-password", account]:
            need_accounts([account])
            run(password_sql(account, new_password()))
            print(f"Account '{account}' has the new password. Who is in the game with it stays there until they log out.")
        case ["lock", *accounts] if accounts:
            need_accounts(accounts)
            if OWNER in accounts and len(accounts) > 1:
                stop(f"'{OWNER}' is the owner's own account. Leave it out, or lock it alone.")
            print("Nobody can log in with these accounts after this. Their characters stay.\n")
            for name in accounts:
                print("\n".join(run("SELECT CONCAT('  ',a.name,': ',IFNULL(GROUP_CONCAT(CONCAT(p.name,' (level ',p.level,')') ORDER BY p.id SEPARATOR ', '),'no characters'),"
                                    "'; last played: ',IF(MAX(p.lastlogin)>0,FROM_UNIXTIME(MAX(p.lastlogin),'%Y-%m-%d'),'never')) "
                                    f"FROM accounts a LEFT JOIN players p ON p.account_id=a.id WHERE a.name='{name}' GROUP BY a.id;")))
            word = f"lock {OWNER}" if OWNER in accounts else "yes"
            print(f"\n{'THIS IS THE OWNER OF THE SERVER. ' if OWNER in accounts else ''}Type '{word}' to do it, anything else to change nothing: ", end="", flush=True)
            if sys.stdin.readline().rstrip("\n") != word:
                stop("you did not agree.")
            run("\n".join(["START TRANSACTION;", *(password_sql(name, secrets.token_urlsafe(18)) for name in accounts), "COMMIT;"]))
            print(f"\nLocked: {len(accounts)}. To open one again: new-password.")
        case ["lock-all"]:
            accounts = run("SELECT name FROM accounts ORDER BY id;")
            if accounts:
                run("\n".join(["START TRANSACTION;", *(password_sql(name, secrets.token_urlsafe(18)) for name in accounts), "COMMIT;"]))
        case ["new-bots", source, output]:
            towns = {name.lower(): int(number) for number, name in (line.split("\t") for line in run("SELECT id,name FROM towns;"))}
            rows, sql = [], ["START TRANSACTION;"]
            with open(source, encoding="utf-8") as lines:
                for line in filter(str.strip, lines):
                    fields = [field.strip() for field in line.split("\t")]
                    beginner = [field.lower() for field in fields[3:]] == ["none", "rookgaard", "1"]
                    if len(fields) != 6 or not beginner and not (fields[5].isdigit() and 8 <= int(fields[5]) <= 200):
                        stop(f"this line needs 6 fields, the last three a vocation, a town and a level from 8 to 200, or none, Rookgaard and 1: {line.strip()}")
                    account, name, sex, job, town, level = fields
                    if beginner:
                        made = person(name, choice(sex, SEXES, "sex"))
                    else:
                        made = person(name, choice(sex, SEXES, "sex"), choice(job, JOBS, "vocation"), int(level), choice(town, towns, "town"))
                    rows.append({"account": check_account(account), "password": secrets.token_urlsafe(18), "character": name})
                    sql += [account_sql(account, rows[-1]["password"]), character_sql(account, made)]
            if not rows:
                stop("the list is empty.")
            refuse_taken([row["account"] for row in rows], [row["character"] for row in rows])
            write_passwords(output, rows, lambda: run("\n".join([*sql, "COMMIT;"])))
            print(f"{len(rows)} bots are ready. Their passwords are only in {output}.")
        case ["bot-passwords", output, *accounts] if accounts:
            need_accounts(accounts)
            if OWNER in accounts:
                stop(f"'{OWNER}' is the owner's own account, not a bot.")
            names = dict(line.split("\t") for line in run("SELECT a.name,MIN(p.name) FROM accounts a JOIN players p ON p.account_id=a.id "
                                                          f"WHERE a.name IN ({','.join(map(text, accounts))}) GROUP BY a.name;"))
            if without := set(accounts) - set(names):
                stop(f"no character on {', '.join(sorted(without))}.")
            rows = [{"account": account, "password": secrets.token_urlsafe(18), "character": names[account]} for account in accounts]
            sql = ["START TRANSACTION;", *(password_sql(row["account"], row["password"]) for row in rows), "COMMIT;"]
            write_passwords(output, rows, lambda: run("\n".join(sql)))
            print(f"{len(rows)} bots have new passwords. They are only in {output}.")
        case _:
            sys.exit(__doc__)


if __name__ == "__main__":
    main()
