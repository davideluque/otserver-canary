#!/usr/bin/env python3
"""Prints SQL for the test accounts. Passwords come from the environment. Existing accounts are left alone.

owner     one character per vocation at level 8, and a level 1 beginner
client1   one character per vocation at level 60, and a level 1 beginner
client2   a second player at level 60, for parties and trades
bot1..20  one character each, level 8, vocations in turn
gm        a game master, for tests
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from password import stored  # noqa: E402

THAIS = 8
VOCATIONS = {4: "Knight", 3: "Paladin", 1: "Sorcerer", 2: "Druid", 9: "Monk"}
GAIN = {1: (5, 30, 10), 2: (5, 30, 10), 3: (10, 15, 20), 4: (15, 5, 25), 9: (10, 10, 25)}  # health, mana, capacity per level
BOTS = ("Thorvik Grim", "Kelvar Swift", "Zephiron", "Old Brannoc", "Brugmar Ironfist", "Lyra Moonbow", "Morvath", "Ysella Fern", "Sir Haldrek",
        "Renzik Arrow", "Nyxara", "Tobrin Moss", "Freyda Shield", "Kaelia Windshot", "Vexmir Flame", "Lady Orwenna", "Astrild Thorn",
        "Dario Kestrel", "Selmira Ash", "Maevis Rain")  # bot1 to bot20
WOMEN = {"Lyra Moonbow", "Ysella Fern", "Nyxara", "Freyda Shield", "Kaelia Windshot", "Lady Orwenna", "Astrild Thorn", "Selmira Ash", "Maevis Rain"}


def experience(level):
    level -= 1
    return (50 * level**3 - 150 * level**2 + 400 * level) // 3


def character(name, vocation, level, group=1):
    health, mana, capacity = 145 + 5 * min(level, 8), 50 + 5 * min(level, 8), 390 + 10 * min(level, 8)
    if level > 8:
        more = GAIN[vocation]
        health, mana, capacity = (base + per * (level - 8) for base, per in zip((health, mana, capacity), more))
    grown = level > 8
    magic = {1: 50, 2: 50, 3: 15, 9: 12}.get(vocation, 5) if grown else 0
    melee, distance, shield = (75, 80, 70) if grown else (10, 10, 10)
    if vocation in (1, 2):
        melee, distance, shield = 10, 10, 20 if grown else 10
    return dict(name=name, group_id=group, level=level, vocation=vocation, health=health, healthmax=health, experience=experience(level),
                mana=mana, manamax=mana, cap=capacity, maglevel=magic, skill_fist=melee if vocation == 9 else 10, skill_club=melee,
                skill_sword=melee, skill_axe=melee, skill_dist=distance, skill_shielding=shield, town_id=THAIS, soul=100, sex=0 if name in WOMEN else 1,
                looktype=75 if group > 1 else 136 if name in WOMEN else 128, lookhead=78, lookbody=69, looklegs=58, lookfeet=76, conditions="")


def accounts():
    team = lambda who, level: [character(f"{who} {job}", vocation, level) for vocation, job in VOCATIONS.items()]
    yield "owner", "OWNER_PASSWORD", 1, team("Owner", 8) + [character("Owner Beginner", 4, 1)]
    yield "client1", "CLIENT_PASSWORD", 1, team("Client", 60) + [character("Client Beginner", 4, 1)]
    yield "client2", "CLIENT_PASSWORD", 1, [character("Client Friend", 2, 60)]
    for i, name in enumerate(BOTS):
        vocation = list(VOCATIONS)[i % 4]  # no monks: 8.60 bots do not know them
        yield f"bot{i + 1}", "BOT_PASSWORD", 1, [character(name, vocation, 8)]
    yield "gm", "GM_PASSWORD", 6, [character("Ardora Tester", 0, 8, group=6)]


def text(value):
    return str(value) if isinstance(value, int) else "'" + value.replace("'", "''") + "'"


if __name__ == "__main__":
    print("START TRANSACTION;")
    for account, secret, kind, characters in accounts():
        password = stored(os.environ[secret])
        print(f"INSERT IGNORE INTO accounts (name,email,password,type) VALUES ('{account}','{account}@ardora.invalid','{password}',{kind});")
        for c in characters:
            print(f"INSERT IGNORE INTO players (account_id,{','.join(c)}) SELECT id,{','.join(map(text, c.values()))} FROM accounts WHERE name='{account}';")
    print("COMMIT;")
