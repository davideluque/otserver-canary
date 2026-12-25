#!/usr/bin/env python3
"""Ardora's read-only game API. See docs/ardora/api.md.

It never talks to the game server. It reads two things: the event files the server appends to,
and the database, through a user that can only read some columns. Its own memory is an SQLite file.
`--fake` needs neither: it invents a small world and pushes it through the same code.
"""
import argparse, json, os, random, re, sqlite3, sys, threading, time
from datetime import datetime, timezone
from glob import glob
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, unquote, urlsplit

VERSION = "1.0.0"
AREA = 64  # an area is a square of 64x64 tiles on one floor
KEEP_DAYS = 90  # single events; the totals per hour stay
STATE_SECONDS = 30  # the database is asked at most this often
OFFLINE_AFTER = 150  # seconds without a sign of life
COINS = {3031: 1, 3035: 100, 3043: 10000}
VOCATIONS = ["None", "Sorcerer", "Druid", "Paladin", "Knight", "Master Sorcerer", "Elder Druid", "Royal Paladin",
             "Elite Knight", "Monk", "Exalted Monk"]
SKULLS = ["none", "yellow", "green", "white", "red", "black", "orange"]
SKILLS = ["magic", "fist", "club", "sword", "axe", "distance", "shielding", "fishing"]
# Canary's own money reports: which reasons take gold out of the world. Moves between purse and bank do not,
# and shops, blessings and houses are reported by our own events with more detail.
FEES = {"house_rent", "market_fee", "apply_imbuement", "clear_imbuement", "charm_removal", "bosstiary_remove",
        "forge_fuse", "forge_convergence_fuse", "forge_transfer", "prey_reroll", "hunting_task_reroll",
        "hunting_task_cancel"}
EVENT_TYPES = ["gold_created", "gold_spent", "item_looted", "item_bought", "item_sold", "trade", "monster_killed",
               "boss_killed", "death", "level_up", "quest_completed", "login", "logout"]


def iso(ts):
    return None if ts is None else datetime.fromtimestamp(int(ts), timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def num(value, default=0):
    try:
        return int(float(value))
    except (TypeError, ValueError):
        return default


def outfit(kind, colours, addons):
    return {"type": kind, "colours": colours, "addons": addons}


class Catalogue:
    """Item names and NPC prices, read once from the server's data files."""

    def __init__(self, items_xml=None, npc_dir=None, monster_dir=None, items=None, monsters=None):
        self.monsters = monsters or {}
        for path in glob(os.path.join(monster_dir, "**", "*.lua"), recursive=True) if monster_dir else []:
            text = open(path, encoding="utf-8", errors="replace").read()
            name = re.search(r'createMonsterType\("([^"]+)"\)', text)
            look = re.search(r"monster\.outfit\s*=\s*\{(.*?)\}", text, re.S)
            if name and look:
                v = {k: int(n) for k, n in re.findall(r"look(\w+)\s*=\s*(\d+)", look[1])}
                self.monsters[name[1]] = {**outfit(v.get("Type", 0), [v.get(k, 0) for k in ("Head", "Body", "Legs", "Feet")], v.get("Addons", 0)),
                                          "item_type": v.get("TypeEx", 0)}
        self.names, self.sell, self.buy, self.single = {}, {}, {}, set()
        for item_id, name, sell, buy in items or []:
            self.names[item_id], self.sell[item_id], self.buy[item_id] = name, sell, buy
        if items_xml and os.path.exists(items_xml):
            current = []
            for line in open(items_xml, encoding="utf-8", errors="replace"):
                m = re.search(r'<item (?:id="(\d+)"|fromid="(\d+)" toid="(\d+)")', line)
                if m:
                    first = int(m[1] or m[2])
                    current = range(first, int(m[3] or first) + 1)
                    name = re.search(r' name="([^"]*)"', line)
                    for i in current:
                        self.names[i] = name[1] if name else ""
                elif 'key="charges"' in line or 'key="fluidsource"' in line.lower():
                    self.single.update(current)  # their database count is charges or a fluid, not a number of items
        for path in glob(os.path.join(npc_dir, "**", "*.lua"), recursive=True) if npc_dir else []:
            for row in re.findall(r"\{[^{}]*clientId\s*=\s*\d+[^{}]*\}", open(path, encoding="utf-8", errors="replace").read()):
                item = int(re.search(r"clientId\s*=\s*(\d+)", row)[1])
                for key, prices, best in (("sell", self.sell, max), ("buy", self.buy, min)):
                    price = re.search(r"\b" + key + r"\s*=\s*(\d+)", row)
                    if price:
                        prices[item] = best(prices.get(item, int(price[1])), int(price[1]))

    def name(self, item):
        return self.names.get(item) or f"item {item}"

    def value(self, item):
        """What an NPC pays for one, at best. 0 = no NPC buys it."""
        return COINS.get(item) or self.sell.get(item, 0)


class Store:
    """Events and totals. One lock: the readers are few and the queries small."""

    def __init__(self, path, catalogue, now=time.time):
        self.db = sqlite3.connect(path, check_same_thread=False)
        self.db.row_factory = sqlite3.Row
        self.lock, self.cat, self.now = threading.RLock(), catalogue, now
        self.live, self.server, self.towns = {}, None, []
        self.db.executescript("""
            PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;
            CREATE TABLE IF NOT EXISTS events(id INTEGER PRIMARY KEY AUTOINCREMENT, time REAL, type TEXT, player TEXT,
                reason TEXT, gold INTEGER, x INTEGER, y INTEGER, z INTEGER, data TEXT);
            CREATE INDEX IF NOT EXISTS events_time ON events(time);
            CREATE INDEX IF NOT EXISTS events_type ON events(type, id);
            CREATE INDEX IF NOT EXISTS events_player ON events(player, id);
            CREATE TABLE IF NOT EXISTS hourly(hour INTEGER, player TEXT, area TEXT, seconds INTEGER DEFAULT 0,
                xp INTEGER DEFAULT 0, created INTEGER DEFAULT 0, spent INTEGER DEFAULT 0, loot_value INTEGER DEFAULT 0,
                kills INTEGER DEFAULT 0, PRIMARY KEY(hour, player, area));
            CREATE TABLE IF NOT EXISTS kills(hour INTEGER, player TEXT, area TEXT, monster TEXT, boss INTEGER, kills INTEGER,
                PRIMARY KEY(hour, player, area, monster));
            CREATE TABLE IF NOT EXISTS gold(hour INTEGER, type TEXT, reason TEXT, gold INTEGER, times INTEGER, PRIMARY KEY(hour, type, reason));
            CREATE TABLE IF NOT EXISTS items(hour INTEGER, item INTEGER, looted INTEGER DEFAULT 0, looted_value INTEGER DEFAULT 0,
                bought INTEGER DEFAULT 0, bought_gold INTEGER DEFAULT 0, sold INTEGER DEFAULT 0, sold_gold INTEGER DEFAULT 0, PRIMARY KEY(hour, item));
            CREATE TABLE IF NOT EXISTS wealth(hour INTEGER PRIMARY KEY, carried INTEGER, bank INTEGER, depot INTEGER);
            CREATE TABLE IF NOT EXISTS facts(name TEXT PRIMARY KEY, value TEXT);
            CREATE TABLE IF NOT EXISTS quests(player TEXT, quest TEXT, time REAL, PRIMARY KEY(player, quest));
            CREATE TABLE IF NOT EXISTS files(name TEXT PRIMARY KEY, offset INTEGER);
            CREATE TABLE IF NOT EXISTS last(player TEXT PRIMARY KEY, data TEXT);""")
        for row in self.db.execute("SELECT * FROM last"):
            self.live[row["player"]] = json.loads(row["data"])

    # --- writing

    def add(self, ts, kind, player, reason=None, gold=None, pos=None, **data):
        x, y, z = pos or self.position(player) or (None, None, None)
        self.db.execute("INSERT INTO events(time,type,player,reason,gold,x,y,z,data) VALUES(?,?,?,?,?,?,?,?,?)",
                        (ts, kind, player, reason, gold, x, y, z, json.dumps(data)))
        if kind in ("gold_created", "gold_spent") and player:
            self.total(ts, player, pos, created=gold if kind == "gold_created" else 0, spent=gold if kind == "gold_spent" else 0)
            self.db.execute("INSERT INTO gold VALUES(?,?,?,?,1) ON CONFLICT DO UPDATE SET gold=gold+excluded.gold, times=times+1",
                            (int(ts // 3600), kind, reason, gold))

    def count_item(self, ts, item, what, count, gold):
        value = "looted_value" if what == "looted" else what + "_gold"
        self.db.execute("INSERT OR IGNORE INTO items(hour,item) VALUES(?,?)", (int(ts // 3600), item))
        self.db.execute(f"UPDATE items SET {what}={what}+?, {value}={value}+? WHERE hour=? AND item=?", (count, gold, int(ts // 3600), item))

    def total(self, ts, player, pos=None, **add):
        area = area_id(pos or self.position(player))
        self.db.execute("INSERT OR IGNORE INTO hourly(hour,player,area) VALUES(?,?,?)", (int(ts // 3600), player, area))
        self.db.execute("UPDATE hourly SET " + ",".join(f"{k}={k}+?" for k in add) + " WHERE hour=? AND player=? AND area=?",
                        (*add.values(), int(ts // 3600), player, area))

    def position(self, player):
        seen = self.live.get(player)
        return seen["pos"] if seen else None

    def ingest(self, line):
        """One line of the server's event file. Unknown events are skipped: only known fields get out."""
        raw = json.loads(line)
        ts, name, value, a = raw["t"] / 1000, raw["e"], raw.get("v", 0), raw.get("a", {})
        player = a.get("player")
        pos = tuple(num(a[k]) for k in "xyz") if "x" in a else None
        if name == "ardora_player":
            before = self.live.get(player)
            seen = {"time": ts, "pos": pos, "level": num(a["level"]), "experience": num(a["experience"]),
                    "vocation": num(a["vocation"]), "gold": num(a["gold"]), "bank": num(a["bank"]), "skull": num(a["skull"]),
                    "health": num(a["health"]), "health_max": num(a["health_max"]), "online": True,
                    "skills": [num(s) for s in a["skills"].split(",")], "since": before["since"] if before and before["online"] else ts}
            if before and before["online"] and 0 < ts - before["time"] <= OFFLINE_AFTER:
                self.live[player] = {**before, "pos": pos}
                self.total(ts, player, seconds=round(ts - before["time"]))
            self.live[player] = seen
            self.db.execute("REPLACE INTO last VALUES(?,?)", (player, json.dumps(seen)))
        elif name == "ardora_server":
            self.server = {"time": ts, **{k: num(v) for k, v in a.items()}}
        elif name in ("player_experience_actual", "player_experience_bonus_actual"):
            self.total(ts, player, xp=num(value))
        elif name == "ardora_kill":
            boss = a.get("boss") == "1"
            self.add(ts, "boss_killed" if boss else "monster_killed", player, pos=pos, monster=a["monster"])
            self.total(ts, player, pos, kills=1)
            self.db.execute("INSERT INTO kills VALUES(?,?,?,?,?,1) ON CONFLICT DO UPDATE SET kills=kills+1",
                            (int(ts // 3600), player, area_id(pos), a["monster"], int(boss)))
        elif name == "ardora_loot":
            item, count = num(a["item"]), num(value)
            if item in COINS:
                self.add(ts, "gold_created", player, "loot", COINS[item] * count, pos, source=a.get("source"))
            else:
                worth = self.cat.value(item) * count
                self.add(ts, "item_looted", player, pos=pos, **self.item(item, count), value=worth, source=a.get("source"))
                self.total(ts, player, pos, loot_value=worth)
                self.count_item(ts, item, "looted", count, worth)
        elif name in ("ardora_npc_sale", "ardora_npc_purchase"):
            sale, item, count, gold = name.endswith("sale"), num(a["item"]), num(a["count"]), num(value)
            in_gold = a.get("currency", "3031") == "3031"
            extra = {**self.item(item, count), "npc": a.get("npc"), "price": gold, "currency": "gold" if in_gold else self.cat.name(num(a["currency"]))}
            self.add(ts, "item_sold" if sale else "item_bought", player, pos=pos, **extra)
            if in_gold:
                self.count_item(ts, item, "sold" if sale else "bought", count, gold)
            if in_gold and gold:
                self.add(ts, "gold_created" if sale else "gold_spent", player, "npc_sale" if sale else "npc_purchase", gold, pos, npc=a.get("npc"))
        elif name in ("ardora_gold_spent", "ardora_gold_created"):
            self.add(ts, name[7:], player, a["reason"], num(value), pos, **({"npc": a["npc"]} if a.get("npc") else {}))
        elif name == "balance_decrease" and a.get("context") in FEES:
            self.add(ts, "gold_spent", player, a["context"], num(value))
        elif name == "ardora_trade":
            sides = [{"player": a[s], "gives": [self.item(num(i), num(n)) for i, n in (p.split("x") for p in a[s + "_items"].split(",") if p)]}
                     for s in ("one", "two")]
            for side in sides:
                side["gold"] = sum(COINS.get(i["item_id"], 0) * i["count"] for i in side["gives"])
            for me, other in (sides, sides[::-1]):  # once per player, so a filter on a player finds it
                self.add(ts, "trade", me["player"], pos=pos, trade_id=f"{raw['t']}-{sides[0]['player']}", partner=other["player"],
                         gave=[i for i in me["gives"] if i["item_id"] not in COINS], gave_gold=me["gold"],
                         got=[i for i in other["gives"] if i["item_id"] not in COINS], got_gold=other["gold"])
        elif name == "ardora_death":
            self.add(ts, "death", player, pos=pos, level=num(a["level"]), killer=a["killer"], killer_is_player=a["by_player"] == "1",
                     most_damage_by=a["most_damage"], unjustified=a["unjustified"] == "1")
        elif name == "ardora_level":
            self.add(ts, "level_up", player, pos=pos, level_from=num(a["from"]), level_to=num(value))
        elif name == "ardora_quests":
            known = {r[0] for r in self.db.execute("SELECT quest FROM quests WHERE player=?", (player,))}
            for quest in filter(None, a["completed"].split("|")):
                if quest not in known:
                    self.db.execute("INSERT INTO quests VALUES(?,?,?)", (player, quest, None if a.get("first") == "1" else ts))
                    if a.get("first") != "1":  # what was already done at login has no known time
                        self.add(ts, "quest_completed", player, pos=pos, quest=quest)
        elif name in ("ardora_login", "ardora_logout"):
            self.add(ts, name[7:], player, pos=pos)
            if name == "ardora_logout" and player in self.live:
                self.live[player]["online"] = False
                self.db.execute("REPLACE INTO last VALUES(?,?)", (player, json.dumps(self.live[player])))

    def item(self, item, count):
        return {"item_id": item, "item": self.cat.name(item), "count": count}

    def follow(self, folder):
        """Reads what is new in the event files. Returns the number of lines."""
        lines = 0
        for path in sorted(glob(os.path.join(folder, "events-*.jsonl"))):  # sorted by day
            name = os.path.basename(path)
            with self.lock:
                row = self.db.execute("SELECT offset FROM files WHERE name=?", (name,)).fetchone()
                offset = row[0] if row else 0
                if os.path.getsize(path) <= offset:
                    continue
                with open(path, "rb") as f:
                    f.seek(offset)
                    chunk = f.read(4 << 20)
                end = chunk.rfind(b"\n") + 1  # a half-written last line waits for its end
                for line in chunk[:end].splitlines():
                    try:
                        self.ingest(line.decode("utf-8", "replace"))
                    except (ValueError, KeyError, TypeError, AttributeError) as e:
                        print(f"skipped a line of {name}: {type(e).__name__} {e}", file=sys.stderr)
                    lines += 1
                self.db.execute("REPLACE INTO files VALUES(?,?)", (name, offset + end))
                self.db.commit()
        return lines

    def clean(self):
        with self.lock:
            self.db.execute("DELETE FROM events WHERE time<?", (self.now() - KEEP_DAYS * 86400,))
            self.db.commit()

    # --- reading

    def place(self, pos):
        if not pos or pos[0] is None:
            return None
        x, y, z = pos
        return {"x": x, "y": y, "z": z, "area": area_id(pos), "near": self.near(x, y, z)}

    def near(self, x, y, z):
        if not self.towns:
            return None
        town = min(self.towns, key=lambda t: (t["x"] - x) ** 2 + (t["y"] - y) ** 2)
        dx, dy = x - town["x"], y - town["y"]
        way = ("" if abs(dy) * 2 < abs(dx) else "north" if dy < 0 else "south") + ("" if abs(dx) * 2 < abs(dy) else "west" if dx < 0 else "east")
        where = town["name"] if max(abs(dx), abs(dy)) < 60 else f"{way} of {town['name']}"
        return where + (", underground" if z > 7 else "")

    def query(self, sql, args=()):
        with self.lock:
            return [dict(r) for r in self.db.execute(sql, args)]

    def events(self, after=0, limit=100, types=None, player=None, since=None):
        where, args = ["id>?"], [after]
        if types:
            where.append(f"type IN ({','.join('?' * len(types))})")
            args += types
        if player:
            where.append("player=? COLLATE NOCASE")
            args.append(player)
        if since:
            where.append("time>=?")
            args.append(since)
        rows = self.query(f"SELECT * FROM events WHERE {' AND '.join(where)} ORDER BY id LIMIT ?", (*args, limit))
        out = []
        for r in rows:
            e = {"id": r["id"], "time": iso(r["time"]), "type": r["type"], "player": r["player"],
                 "position": self.place((r["x"], r["y"], r["z"]))}
            if r["gold"] is not None:
                e.update(gold=r["gold"], reason=r["reason"])
            out.append({**e, **json.loads(r["data"])})
        return out


def area_id(pos):
    return "unknown" if not pos or pos[0] is None else f"{pos[0] // AREA}-{pos[1] // AREA}-{pos[2]}"


class Database:
    """The game's database, through a user that can only SELECT the columns named here."""
    SQL = {
        "players": "SELECT id,name,level,vocation,experience,balance,onlinetime,skull,lastlogin,lastlogout,maglevel,skill_fist,"
                   "skill_club,skill_sword,skill_axe,skill_dist,skill_shielding,skill_fishing,health,healthmax,posx,posy,posz,"
                   "town_id,sex,looktype,lookhead,lookbody,looklegs,lookfeet,lookaddons FROM players WHERE group_id<4 AND deletion=0",
        "towns": "SELECT id,name,posx x,posy y,posz z FROM towns WHERE posx>0",
        "houses": "SELECT id,name,owner,rent,paid,town_id,size,beds FROM houses",
        "deaths": "SELECT player_id,time,level,killed_by,is_player,mostdamage_by,unjustified FROM player_deaths ORDER BY time DESC LIMIT 1000",
        "carried": "SELECT player_id,itemtype,SUM(count) total,COUNT(*) pieces FROM player_items GROUP BY 1,2",
        "depot": "SELECT player_id,itemtype,SUM(count) total,COUNT(*) pieces FROM player_depotitems GROUP BY 1,2",
        "inbox": "SELECT player_id,itemtype,SUM(count) total,COUNT(*) pieces FROM player_inboxitems GROUP BY 1,2",
        "stash": "SELECT player_id,item_id itemtype,item_count total,1 pieces FROM player_stash",
    }

    def __init__(self, host, password, socket=None):  # with a socket, the system user is the login and there is no password
        self.host, self.password, self.socket = host, password, socket

    def read(self):
        import pymysql
        con = pymysql.connect(host=self.host, unix_socket=self.socket, user="ardora_api", password=self.password, database="ardora", connect_timeout=5,
                              read_timeout=10, charset="utf8mb4", cursorclass=pymysql.cursors.DictCursor)
        try:
            with con.cursor() as cur:
                out = {}
                for key, sql in self.SQL.items():
                    cur.execute(sql)
                    out[key] = [{k: int(v) if k in ("total", "pieces") else v for k, v in r.items()} for r in cur.fetchall()]
                return out
        finally:
            con.close()


class Api:
    def __init__(self, store, database, mode, now=time.time):
        self.store, self.database, self.mode, self.now = store, database, mode, now
        self.state, self.state_time, self.state_error = None, 0, None
        self.lock = threading.Lock()

    def tables(self):
        with self.lock:
            if self.now() - self.state_time >= STATE_SECONDS:
                try:
                    self.state, self.state_error = self.database.read(), None
                    self.store.towns = self.state["towns"]
                except Exception as e:  # the last good answer stays; /health says that it is old
                    self.state_error = type(e).__name__
                    if self.state is None:
                        raise Problem(503, "the database does not answer yet")
                else:
                    self.data_time = self.now()
                self.state_time = self.now()
            return self.state

    def is_online(self, name, row=None):
        seen = self.store.live.get(name)
        return bool(seen and seen["online"] and self.now() - seen["time"] <= OFFLINE_AFTER)

    def player(self, p, t):
        live = self.store.live.get(p["name"])
        online = self.is_online(p["name"])
        # The server's own report is newer than the database while somebody plays; the last save counts otherwise.
        fresh = live if online or (live and live["time"] > max(p["lastlogout"], p["lastlogin"])) else None
        carried = {r["itemtype"]: r["total"] for r in t["carried"] if r["player_id"] == p["id"]}
        depot = [r for k in ("depot", "inbox") for r in t[k] if r["player_id"] == p["id"]]
        skills = fresh["skills"] if fresh else [p["maglevel"], p["skill_fist"], p["skill_club"], p["skill_sword"], p["skill_axe"],
                                                p["skill_dist"], p["skill_shielding"], p["skill_fishing"]]
        return {
            "name": p["name"], "online": online, "level": fresh["level"] if fresh else p["level"],
            "vocation": VOCATIONS[p["vocation"]] if p["vocation"] < len(VOCATIONS) else str(p["vocation"]),
            "sex": "male" if p["sex"] == 1 else "female",
            "outfit": outfit(p["looktype"], [p["lookhead"], p["lookbody"], p["looklegs"], p["lookfeet"]], p["lookaddons"]),
            "experience": fresh["experience"] if fresh else p["experience"], "skills": dict(zip(SKILLS, skills)),
            "health": fresh["health"] if fresh else p["health"], "health_max": fresh["health_max"] if fresh else p["healthmax"],
            "gold": {"carried": fresh["gold"] if fresh else sum(COINS[i] * n for i, n in carried.items() if i in COINS),
                     "bank": fresh["bank"] if fresh else p["balance"],
                     "depot": sum(COINS[r["itemtype"]] * r["total"] for r in depot if r["itemtype"] in COINS)},
            "skull": SKULLS[fresh["skull"] if fresh else p["skull"]],
            "played_seconds": p["onlinetime"] + (max(0, int(live["time"] - max(live["since"], p["lastlogin"]))) if online else 0),
            "last_login": iso(p["lastlogin"]) if p["lastlogin"] else None,
            "position": self.store.place(fresh["pos"] if fresh else (p["posx"], p["posy"], p["posz"])),
            "as_of": iso(fresh["time"] if fresh else p["lastlogout"] or p["lastlogin"] or None),
        }

    def valuables(self, t, player_id, minimum):
        out = []
        for where in ("carried", "depot", "inbox", "stash"):
            for r in t[where]:
                item = r["itemtype"]
                worth = self.store.cat.value(item)
                if r["player_id"] == player_id and item not in COINS and worth >= minimum:
                    count = r["pieces"] if item in self.store.cat.single else max(r["total"], r["pieces"])
                    out.append({**self.store.item(item, count), "npc_value_each": worth, "npc_value": worth * count, "where": where})
        return sorted(out, key=lambda i: -i["npc_value"])

    def house(self, h, t):
        names = {p["id"]: p["name"] for p in t["players"]}
        towns = {x["id"]: x["name"] for x in t["towns"]}
        return {"id": h["id"], "name": h["name"], "town": towns.get(h["town_id"]), "owner": names.get(h["owner"]), "rent": h["rent"],
                "size": h["size"], "beds": h["beds"], "paid_until": iso(h["paid"]) if h["owner"] and h["paid"] else None}

    def death(self, d, names):
        name = names.get(d["player_id"])
        # Canary's table has no place; our own event of the same moment does.
        seen = self.store.query("SELECT x,y,z FROM events WHERE type='death' AND player=? AND time BETWEEN ? AND ? LIMIT 1",
                                (name, d["time"] - 5, d["time"] + 5))
        return {"position": self.store.place(tuple(seen[0].values())) if seen else None, "time": iso(d["time"]), "player": name, "level": d["level"], "killer": d["killed_by"],
                "killer_is_player": bool(d["is_player"]), "most_damage_by": d["mostdamage_by"], "unjustified": bool(d["unjustified"])}

    # --- the addresses

    def get(self, path, q):
        parts = [unquote(p) for p in path.strip("/").split("/")]
        if parts == [""]:
            parts = ["v1"]
        if parts[0] != "v1":
            raise Problem(404, "unknown version; this is /v1")
        name = parts[1] if len(parts) > 1 else "index"
        handler = getattr(self, "get_" + name, None)
        if not handler or len(parts) > (3 if name == "players" else 2):
            raise Problem(404, "no such address; see /v1")
        return handler(q, *parts[2:])

    def get_index(self, q):
        return {"name": "Ardora game API", "version": VERSION, "mode": self.mode, "read_only": True, "docs": "docs/ardora/api.md",
                "addresses": ["/v1", "/v1/health", "/v1/players", "/v1/players/{name}", "/v1/houses", "/v1/deaths", "/v1/events",
                              "/v1/gold", "/v1/items", "/v1/kills", "/v1/rates", "/v1/quests", "/v1/monsters"],
                "map_file": self.map_file(),
                "event_types": EVENT_TYPES}

    def map_file(self):
        found = self.store.query("SELECT value FROM facts WHERE name='map_file'")
        return found[0]["value"].split()[0] if found else None

    def get_health(self, q):
        s, now = self.store.server, self.now()
        fresh = bool(s and now - s["time"] <= OFFLINE_AFTER)
        try:
            self.tables()
        except Problem:
            pass
        out = {"server_online": fresh, "last_report": iso(s["time"]) if s else None, "started": None, "uptime_seconds": None,
               "players_online": None, "monsters_alive": None, "npcs": None, "memory_mb": None, "cpu_percent": None, "longest_pause_ms": None}
        if fresh:
            out.update(started=iso(s["started"]), uptime_seconds=int(s["time"] - s["started"]), players_online=s["players"],
                       monsters_alive=s["monsters"], npcs=s["npcs"], memory_mb=s["memory_kb"] // 1024, cpu_percent=s["cpu_percent"],
                       longest_pause_ms=s["pause_ms"])
        last = self.store.query("SELECT MAX(id) id, MAX(time) time FROM events")[0]
        return {**out, "database": {"ok": self.state_error is None, "read_at": iso(getattr(self, "data_time", None)), "error": self.state_error},
                "events": {"last_id": last["id"] or 0, "last_time": iso(last["time"])}}

    def get_players(self, q, name=None):
        t = self.tables()
        if name is None:
            players = [self.player(p, t) for p in t["players"]]
            if q.flag("online"):
                players = [p for p in players if p["online"]]
            return {"players": sorted(players, key=lambda p: (not p["online"], -p["experience"], p["name"]))}
        row = next((p for p in t["players"] if p["name"].lower() == name.lower()), None)
        if not row:
            raise Problem(404, "no such player")
        names = {p["id"]: p["name"] for p in t["players"]}
        return {**self.player(row, t), "valuables": self.valuables(t, row["id"], q.number("min_value", 1000, 0, 10**9)),
                "houses": [self.house(h, t) for h in t["houses"] if h["owner"] == row["id"]],
                "deaths": [self.death(d, names) for d in [d for d in t["deaths"] if d["player_id"] == row["id"]][:20]],
                "quests_completed": self.quests(row["name"])}

    def get_houses(self, q):
        t = self.tables()
        return {"houses": [self.house(h, t) for h in t["houses"] if h["owner"] or q.flag("all")], "total": len(t["houses"])}

    def get_deaths(self, q):
        t = self.tables()
        names = {p["id"]: p["name"] for p in t["players"]}
        rows = [d for d in t["deaths"] if d["player_id"] in names and (d["is_player"] or not q.flag("by_players"))]
        return {"deaths": [self.death(d, names) for d in rows[:q.number("limit", 100, 1, 1000)]]}

    def get_events(self, q):
        types = [x for x in q.text("type", "").split(",") if x]
        wrong = set(types) - set(EVENT_TYPES)
        if wrong:
            raise Problem(400, f"unknown event type: {', '.join(sorted(wrong))}")
        limit = q.number("limit", 100, 1, 1000)
        after = q.number("after", 0, 0, 1 << 60)
        hours = q.number("hours", 0, 0, 24 * KEEP_DAYS)
        found = self.store.events(after, limit + 1, types, q.text("player"), self.now() - hours * 3600 if hours else None)
        return {"events": found[:limit], "next_after": found[:limit][-1]["id"] if found else after, "more": len(found) > limit}

    def hours(self, q):
        """From which hour on. hours=0 is everything since the beginning."""
        hours = q.number("hours", 24, 0, 24 * 3660)
        return hours, int((self.now() - hours * 3600) // 3600) if hours else 0

    def wealth(self):
        t = self.tables()
        players = [self.player(p, t)["gold"] for p in t["players"]]
        return {k: sum(p[k] for p in players) for k in ("carried", "bank", "depot")}

    def note_wealth(self):
        """Once an hour, so that the history does not depend on anybody asking."""
        hour = int(self.now() // 3600)
        if not self.store.query("SELECT 1 FROM wealth WHERE hour=?", (hour,)):
            w = self.wealth()
            with self.store.lock:
                self.store.db.execute("INSERT INTO wealth VALUES(?,?,?,?)", (hour, *w.values()))
                self.store.db.commit()

    def gold_history(self, q, step):
        if step not in ("hour", "day"):
            raise Problem(400, "step is hour or day")
        if q.text("player"):
            raise Problem(400, "step works for everybody together, not with player")
        hours, first = self.hours(q)
        size, steps = 24 if step == "day" else 1, {}
        def at(hour):
            start = hour // size * size
            return steps.setdefault(start, {"from": iso(start * 3600), "created": 0, "spent": 0, "created_by_reason": {}, "spent_by_reason": {}, "total_gold": None})
        for r in self.store.query("SELECT hour,type,reason,gold FROM gold WHERE hour>=? ORDER BY hour,gold DESC", (first,)):
            s, side = at(r["hour"]), r["type"][5:]
            s[side] += r["gold"]
            s[side + "_by_reason"][r["reason"]] = s[side + "_by_reason"].get(r["reason"], 0) + r["gold"]
        for r in self.store.query("SELECT * FROM wealth WHERE hour>=? ORDER BY hour", (first,)):
            at(r["hour"])["total_gold"] = {k: r[k] for k in ("carried", "bank", "depot")} | {"all": r["carried"] + r["bank"] + r["depot"]}
        return {"hours": hours, "step": step, "steps": [steps[k] for k in sorted(steps)]}

    def get_items(self, q):
        hours, first = self.hours(q)
        rows = self.store.query("SELECT item,SUM(looted) looted,SUM(looted_value) lv,SUM(bought) bought,SUM(bought_gold) bg,SUM(sold) sold,"
                                "SUM(sold_gold) sg FROM items WHERE hour>=? GROUP BY item ORDER BY lv+bg+sg DESC, item", (first,))
        return {"hours": hours, "items": [{"item_id": r["item"], "item": self.store.cat.name(r["item"]), "looted": {"count": r["looted"], "value": r["lv"]},
                                           "bought": {"count": r["bought"], "gold": r["bg"]}, "sold": {"count": r["sold"], "gold": r["sg"]}} for r in rows]}

    def get_kills(self, q):
        hours, first = self.hours(q)
        by = q.text("by", "monster")
        if by not in ("monster", "area", "player"):
            raise Problem(400, "by is monster, area or player")
        columns = "monster,MAX(boss) boss" if by == "monster" else by
        rows = self.store.query(f"SELECT {columns},SUM(kills) kills,SUM(kills*boss) bosses FROM kills WHERE hour>=? GROUP BY {by} ORDER BY kills DESC,{by}", (first,))
        self.tables()
        name = {"monster": lambda r: {"monster": r["monster"], "boss": bool(r["boss"])}, "area": lambda r: {"area": self.area(r["area"])},
                "player": lambda r: {"player": r["player"]}}[by]
        return {"hours": hours, "by": by, "kills": [{**name(r), "kills": r["kills"], **({} if by == "monster" else {"boss_kills": r["bosses"]})} for r in rows]}

    def get_monsters(self, q):
        return {"monsters": [{"monster": n, "outfit": o} for n, o in sorted(self.store.cat.monsters.items())]}

    def get_gold(self, q):
        if q.text("step"):
            return self.gold_history(q, q.text("step"))
        hours = q.number("hours", 24, 1, 24 * KEEP_DAYS)
        args, extra = [self.now() - hours * 3600], ""
        if q.text("player"):
            extra, args = " AND player=? COLLATE NOCASE", args + [q.text("player")]
        rows = self.store.query("SELECT type,reason,player,SUM(gold) gold,COUNT(*) times FROM events WHERE time>=? AND type IN "
                                f"('gold_created','gold_spent'){extra} GROUP BY 1,2,3", args)
        def side(kind):
            mine, by = [r for r in rows if r["type"] == kind], {}
            for r in mine:
                b = by.setdefault(r["reason"], {"reason": r["reason"], "gold": 0, "times": 0})
                b["gold"] += r["gold"]
                b["times"] += r["times"]
            players = {}
            for r in mine:
                players[r["player"]] = players.get(r["player"], 0) + r["gold"]
            return {"total": sum(r["gold"] for r in mine), "by_reason": sorted(by.values(), key=lambda b: -b["gold"]),
                    "by_player": [{"player": n, "gold": g} for n, g in sorted(players.items(), key=lambda i: -i[1])]}
        created, spent = side("gold_created"), side("gold_spent")
        return {"hours": hours, "created": created, "spent": spent, "net": created["total"] - spent["total"]}

    def get_rates(self, q):
        hours, first = self.hours(q)
        by = q.text("by", "player,area")
        if by not in ("player", "area", "player,area"):
            raise Problem(400, "by is player, area or player,area")
        args, extra = [first], ""
        for key in ("player", "area"):
            if q.text(key):
                extra += f" AND {key}=? COLLATE NOCASE"
                args.append(q.text(key))
        rows = self.store.query(f"SELECT {by},SUM(seconds) seconds,SUM(xp) xp,SUM(created) created,SUM(spent) spent,SUM(loot_value) loot,"
                                f"SUM(kills) kills FROM hourly WHERE hour>=?{extra} GROUP BY {by} ORDER BY xp DESC", args)
        self.tables()
        out = []
        for r in rows:
            played = r["seconds"] / 3600
            per = lambda n: round(n / played) if r["seconds"] >= 300 else None  # under five minutes a rate says nothing
            row = {k: r[k] for k in by.split(",") if k == "player"}
            if "area" in by:
                row["area"] = self.area(r["area"])
            out.append({**row, "played_seconds": r["seconds"], "experience": r["xp"], "gold_created": r["created"], "gold_spent": r["spent"],
                        "item_loot_value": r["loot"], "kills": r["kills"], "experience_per_hour": per(r["xp"]),
                        "gold_per_hour": per(r["created"]), "item_loot_value_per_hour": per(r["loot"])})
        return {"hours": hours, "by": by, "rates": out}

    def area(self, area):
        if area == "unknown":
            return {"id": area}
        ax, ay, z = map(int, area.split("-"))
        x, y = ax * AREA, ay * AREA
        top = self.store.query("SELECT monster FROM kills WHERE area=? GROUP BY 1 ORDER BY SUM(kills) DESC, monster LIMIT 3", (area,))
        return {"id": area, "from": {"x": x, "y": y, "z": z}, "to": {"x": x + AREA - 1, "y": y + AREA - 1, "z": z},
                "near": self.store.near(x + AREA // 2, y + AREA // 2, z), "monsters": [r["monster"] for r in top]}

    def quests(self, player):
        return [{"quest": r["quest"], "completed": iso(r["time"])} for r in
                self.store.query("SELECT quest,time FROM quests WHERE player=? ORDER BY time DESC, quest", (player,))]

    def get_quests(self, q):
        return {"players": [{"player": p["name"], "quests_completed": self.quests(p["name"])} for p in self.tables()["players"]
                            if self.store.query("SELECT 1 FROM quests WHERE player=? LIMIT 1", (p["name"],))]}


class Problem(Exception):
    def __init__(self, status, text):
        super().__init__(text)
        self.status = status


class Query:
    def __init__(self, text):
        self.q = {k: v[-1] for k, v in parse_qs(text).items()}

    def text(self, key, default=None):
        return self.q.get(key, default)

    def flag(self, key):
        return self.q.get(key) in ("1", "true")

    def number(self, key, default, low, high):
        try:
            value = int(self.q.get(key, default))
        except ValueError:
            raise Problem(400, f"{key} is a whole number") from None
        if not low <= value <= high:
            raise Problem(400, f"{key} is between {low} and {high}")
        return value


def handler(api):
    class Handler(BaseHTTPRequestHandler):
        server_version, sys_version, protocol_version, timeout = "ardora-api", "", "HTTP/1.1", 30

        def do_GET(self):
            try:
                # A web page the user happens to visit must not reach this through another host name.
                if self.headers.get("Host", "").rsplit(":", 1)[0] not in ("127.0.0.1", "localhost", "api"):
                    raise Problem(403, "local only")
                url = urlsplit(self.path)
                status, body = 200, api.get(url.path, Query(url.query))
            except Problem as e:
                status, body = e.status, {"error": str(e)}
            except Exception as e:
                print(f"{self.path}: {type(e).__name__} {e}", file=sys.stderr)
                status, body = 500, {"error": "internal error"}
            data = json.dumps(body, ensure_ascii=False).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Api-Version", VERSION)
            self.end_headers()
            self.wfile.write(data)

        def log_message(self, *args):
            pass

    return Handler


# --- the fake world


class Fake:
    """Three invented players hunting, shopping and dying. The same seed gives the same world."""
    ITEMS = [(3031, "gold coin", 0, 0), (3264, "sword", 25, 85), (3351, "steel helmet", 293, 580), (3370, "knight armor", 5000, 0),
             (3392, "royal helmet", 30000, 0), (3447, "arrow", 0, 3), (3582, "ham", 0, 6), (268, "mana potion", 0, 56), (3297, "serpent sword", 900, 6000)]
    LOOKS = [("Rat", 21), ("Cyclops", 22), ("Dragon", 34), ("Demodras", 204)]
    TOWNS = [("Thais", 32369, 32241, 7), ("Carlin", 32360, 31782, 7), ("Venore", 32957, 32076, 7)]
    HUNTS = [("Rat", 5, (32380, 32290, 8), 20), ("Cyclops", 150, (32460, 32100, 9), 60), ("Dragon", 700, (32830, 32155, 10), 120)]

    def __init__(self, store, now):
        self.store, self.rng = store, random.Random(860)
        self.start = now - 6 * 3600
        self.people = [self.person(*p) for p in (("Fake Knight", 4, 42, 1_200_000, 2), ("Fake Druid", 2, 35, 700_000, 1), ("Fake Paladin", 3, 12, 25_000, 0))]
        self.clock = self.start
        for p in self.people:
            self.put("ardora_login", p)
        self.put("ardora_quests", self.people[0], first=1, completed="The Annihilator")
        self.run(now)

    @staticmethod
    def person(name, vocation, level, experience, hunt):
        return {"player": name, "vocation": vocation, "level": level, "experience": experience, "hunt": hunt, "gold": 350, "bank": 12000 * (hunt + 1), "skull": 0}

    def put(self, event, person=None, value=1, **a):
        if person:
            x, y, z = self.HUNTS[person["hunt"]][2]
            a = {"player": person["player"], "x": x + self.rng.randint(-9, 9), "y": y + self.rng.randint(-9, 9), "z": z, **a}
        self.store.ingest(json.dumps({"t": int(self.clock * 1000), "e": event, "v": value, "a": {k: str(v) for k, v in a.items()}}))

    def run(self, until):
        with self.store.lock:
            while self.clock + 60 <= until:
                self.clock += 60
                self.minute(round((self.clock - self.start) / 60))
            self.store.db.commit()

    def minute(self, n):
        for i, p in enumerate(self.people):
            monster, xp, _, gold = self.HUNTS[p["hunt"]]
            for _ in range(self.rng.randint(0, 3)):
                self.put("ardora_kill", p, monster=monster, boss=0)
                self.store.ingest(json.dumps({"t": int(self.clock * 1000), "e": "player_experience_actual", "v": xp * 5, "a": {"player": p["player"]}}))
                p["experience"] += xp * 5
                coins = self.rng.randint(1, gold)
                p["gold"] += coins
                self.put("ardora_loot", p, coins, item=3031, source=monster)
            if self.rng.random() < 0.05:
                self.put("ardora_loot", p, 1, item=self.rng.choice([3264, 3351, 3370]), source=monster)
            if n % 45 == 15 * i:
                p["gold"] += 293
                self.put("ardora_npc_sale", p, 293, item=3351, count=1, npc="Sam", currency=3031)
                self.put("ardora_npc_purchase", p, 112, item=268, count=2, npc="Xodet", currency=3031)
                p["gold"] -= 112
            skills = ",".join(str(s) for s in (4 + 10 * (p["vocation"] == 2), 10, 12, 70 if p["vocation"] == 4 else 10, 10, 60 if p["vocation"] == 3 else 10, 55, 10))
            self.put("ardora_player", p, level=p["level"], experience=p["experience"], vocation=p["vocation"], gold=p["gold"], bank=p["bank"],
                     skull=p["skull"], health=180 + 5 * p["level"], health_max=200 + 5 * p["level"], skills=skills)
        knight, druid, paladin = self.people
        if n % 90 == 20:
            self.put("ardora_gold_spent", druid, 160, reason="travel", npc="Captain Bluebear")
        if n % 180 == 40:
            druid["bank"] -= 800
            self.put("ardora_gold_spent", druid, 800, reason="spell", npc="Gundralph")
        if n % 120 == 50:
            paladin["level"] += 1
            self.put("ardora_level", paladin, paladin["level"], **{"from": paladin["level"] - 1})
        if n % 240 == 70:
            self.put("ardora_trade", knight, one=knight["player"], two=paladin["player"], one_items="3297x1", two_items="3031x100,3031x100")
        if n % 240 == 100:
            self.put("ardora_death", paladin, level=paladin["level"], killer="a cyclops", by_player=0, most_damage="a cyclops", unjustified=0)
        if n % 240 == 130:
            knight["skull"] = 3
            self.put("ardora_death", druid, level=druid["level"], killer=knight["player"], by_player=1, most_damage=knight["player"], unjustified=1)
        if n % 240 == 150:
            knight["skull"] = 0
            self.put("ardora_kill", knight, monster="Demodras", boss=1)
        if n % 240 in (10, 60):  # the fourth player only looks in
            self.put("ardora_login" if n % 240 == 10 else "ardora_logout", self.person("Fake Sorcerer", 1, 8, 4200, 0))
        if n == 200:
            self.put("ardora_quests", knight, completed="The Annihilator|The Paradox Tower")
        self.store.ingest(json.dumps({"t": int(self.clock * 1000), "e": "ardora_server", "v": 1, "a": {
            "started": int(self.start), "players": 3, "monsters": 82500 + self.rng.randint(0, 900), "npcs": 1012, "memory_kb": 1540000 + n * 10,
            "cpu_percent": self.rng.randint(2, 5), "pause_ms": 380 if n % 15 == 0 else self.rng.randint(2, 30)}}))

    def read(self):
        start = int(self.start)
        players = [{"id": i + 1, "name": p["player"], "level": p["level"], "vocation": p["vocation"], "experience": p["experience"], "balance": p["bank"],
                    "onlinetime": 90000 * (i + 1), "skull": p["skull"], "lastlogin": start, "lastlogout": start - 9000, "maglevel": 4, "skill_fist": 10,
                    "skill_club": 12, "skill_sword": 10, "skill_axe": 10, "skill_dist": 10, "skill_shielding": 55, "skill_fishing": 10, "health": 200,
                    "sex": i % 2, "looktype": [131, 144, 129][i], "lookhead": 95, "lookbody": 113, "looklegs": 39, "lookfeet": 115, "lookaddons": 0, "healthmax": 200, "posx": 32369, "posy": 32241, "posz": 7, "town_id": 1} for i, p in enumerate(self.people)]
        players.append({**players[0], "id": 4, "name": "Fake Sorcerer", "level": 8, "vocation": 1, "experience": 4200, "balance": 55, "onlinetime": 4000,
                        "lastlogin": start - 90000, "lastlogout": start - 86000})
        deaths = self.store.query("SELECT player,time,data FROM events WHERE type='death' ORDER BY id DESC")
        ids = {p["name"]: p["id"] for p in players}
        def item(player, itemtype, total):
            return {"player_id": player, "itemtype": itemtype, "total": total, "pieces": 1}
        return {"players": players, "towns": [{"id": i + 1, "name": n, "x": x, "y": y, "z": z} for i, (n, x, y, z) in enumerate(self.TOWNS)],
                "houses": [{"id": 1, "name": "Sorcerer's Avenue 1", "owner": 1, "rent": 50000, "paid": start + 2592000, "town_id": 1, "size": 21, "beds": 2},
                           {"id": 2, "name": "Lower Swamp Lane 1", "owner": 0, "rent": 80000, "paid": 0, "town_id": 1, "size": 33, "beds": 1}],
                "deaths": [{"player_id": ids[d["player"]], "time": d["time"], "level": e["level"], "killed_by": e["killer"], "is_player": e["killer_is_player"],
                            "mostdamage_by": e["most_damage_by"], "unjustified": e["unjustified"]} for d in deaths for e in [json.loads(d["data"])]],
                "carried": [item(1, 3370, 1), item(1, 3031, 80), item(4, 3031, 12)], "depot": [item(1, 3392, 1), item(2, 3031, 100)], "inbox": [], "stash": []}


def note_map(store, path):
    """The bots' API calls the map by the same id: FNV-1a over the whole file. Slow here, so only for a new map."""
    stat = os.stat(path)
    mark = f"{stat.st_size}-{int(stat.st_mtime)}"
    found = store.query("SELECT value FROM facts WHERE name='map_file'")
    if found and found[0]["value"].endswith(" " + mark):
        return
    h = 0xCBF29CE484222325
    with open(path, "rb") as f:
        while chunk := f.read(1 << 16):
            for byte in chunk:
                h = (h ^ byte) * 0x100000001B3 & 0xFFFFFFFFFFFFFFFF
            time.sleep(0.005)  # answers go first
    with store.lock:
        store.db.execute("REPLACE INTO facts VALUES('map_file',?)", (f"{h:016x} {mark}",))
        store.db.commit()


def fake_api(now=time.time, path=":memory:"):
    store = Store(path, Catalogue(items=Fake.ITEMS, monsters={n: {**outfit(k, [0, 0, 0, 0], 0), "item_type": 0} for n, k in Fake.LOOKS}), now)
    store.towns = [{"id": i + 1, "name": n, "x": x, "y": y, "z": z} for i, (n, x, y, z) in enumerate(Fake.TOWNS)]
    store.db.execute("REPLACE INTO facts VALUES('map_file','invented 0')")
    fake = Fake(store, now())
    api = Api(store, fake, "fake", now)
    first = int(fake.start // 3600)
    for hour in range(first, int(now() // 3600)):
        store.db.execute("INSERT INTO wealth VALUES(?,?,?,?)", (hour, 9000 + 14000 * (hour - first), 73000 - 800 * ((hour - first) // 3), 10000))
    api.note_wealth()
    return api, fake


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--fake", action="store_true", help="an invented world; needs no server and no database")
    ap.add_argument("--port", type=int, default=7580)
    ap.add_argument("--bind", default="127.0.0.1")
    args = ap.parse_args()
    if args.fake:
        api, fake = fake_api()
        work = lambda: fake.run(time.time())
    else:
        data = os.environ.get("ARDORA_DATA", "/canary")
        store = Store(os.environ.get("ARDORA_API_STATE", "/state") + "/api.sqlite", Catalogue(f"{data}/data/items/items.xml", f"{data}/data-otservbr-global/npc", f"{data}/data-otservbr-global/monster"))
        api = Api(store, Database("db", os.environ.get("ARDORA_API_DB_PASSWORD", ""), os.environ.get("ARDORA_API_DB_SOCKET")), "live")
        work = lambda: store.follow(os.environ.get("ARDORA_API_EVENTS", "/events"))
        threading.Thread(target=note_map, args=(store, f"{data}/data-otservbr-global/world/otservbr.otbm"), daemon=True).start()

    def loop():
        n = 0
        while True:
            try:
                while work():
                    pass
                if n % 60 == 0:
                    api.note_wealth()
                if n % 3600 == 0:
                    api.store.clean()
            except Exception as e:
                print(f"reading events: {type(e).__name__} {e}", file=sys.stderr)
            n += 1
            time.sleep(1)

    threading.Thread(target=loop, daemon=True).start()
    print(f"Ardora game API {VERSION} ({api.mode}) on http://{args.bind}:{args.port}/v1", flush=True)
    server = ThreadingHTTPServer((args.bind, args.port), handler(api))
    server.daemon_threads = True
    server.serve_forever()


if __name__ == "__main__":
    main()
