#!/usr/bin/env python3
"""Writes docs/ardora/api-examples from the fake world at a fixed time. `--check` only compares."""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from api import Query, fake_api

CALLS = {"index": "/v1", "health": "/v1/health", "players": "/v1/players", "player": "/v1/players/Fake%20Knight", "houses": "/v1/houses?all=1",
         "deaths": "/v1/deaths", "gold": "/v1/gold?hours=24", "gold_by_hour": "/v1/gold?hours=24&step=hour",
         "items": "/v1/items?hours=24", "kills": "/v1/kills?hours=24&by=monster", "monsters": "/v1/monsters", "rates": "/v1/rates?hours=24", "quests": "/v1/quests"}
api, _ = fake_api(lambda: 1798200000)


def ask(address):
    path, _, query = address.partition("?")
    return api.get(path, Query(query))


answers = {name: {"request": "GET " + address, "answer": ask(address)} for name, address in CALLS.items()}
kinds = api.get_index(None)["event_types"]
firsts = [e for k in kinds for e in ask(f"/v1/events?type={k}&limit=1")["events"]]
answers["events"] = {"request": "GET /v1/events?after=0&limit=1000 (here: the first of each type)",
                     "answer": {"events": firsts, "next_after": 1000, "more": True}}
folder = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../docs/ardora/api-examples")
bad = []
for name, answer in answers.items():
    path, text = os.path.join(folder, name + ".json"), json.dumps(answer, indent=2, ensure_ascii=False) + "\n"
    if "--check" in sys.argv:
        if not os.path.exists(path) or open(path, encoding="utf-8").read() != text:
            bad.append(name)
    else:
        open(path, "w", encoding="utf-8").write(text)
missing = set(kinds) - {e["type"] for e in firsts}
if bad or missing:
    sys.exit(f"examples out of date: {bad}; event types without an example: {sorted(missing)}")
print("examples ok")
