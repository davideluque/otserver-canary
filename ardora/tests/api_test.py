#!/usr/bin/env python3
"""The game API without a server: python3 ardora/tests/api_test.py"""
import json, os, sys, tempfile, threading, unittest, urllib.error, urllib.request
from http.server import ThreadingHTTPServer
root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(root, "api"))
from api import Api, Catalogue, Fake, Query, Store, fake_api, handler

NOW = 1798200000


def line(event, value=1, at=NOW, **a):
    return json.dumps({"t": at * 1000, "e": event, "v": value, "a": {k: str(v) for k, v in a.items()}})


class ApiTest(unittest.TestCase):
    def setUp(self):
        self.store = Store(":memory:", Catalogue(items=Fake.ITEMS), lambda: NOW)

    def kinds(self):
        return [(e["type"], e.get("reason"), e.get("gold")) for e in self.store.events()]

    def test_a_sale_is_an_item_event_and_new_gold(self):
        self.store.ingest(line("ardora_npc_sale", 293, player="A", item=3351, count=1, npc="Sam", currency=3031))
        self.assertEqual(self.kinds(), [("item_sold", None, None), ("gold_created", "npc_sale", 293)])

    def test_moving_gold_to_the_bank_is_not_spending(self):
        for context in ("bank_deposit", "bank_withdraw", "npc_purchase", "blessing"):
            self.store.ingest(line("balance_decrease", 100, player="A", context=context))
        self.store.ingest(line("balance_decrease", 100, player="A", context="house_rent"))
        self.assertEqual(self.kinds(), [("gold_spent", "house_rent", 100)])

    def test_unknown_events_and_fields_stay_inside(self):
        self.store.ingest(line("something_new", player="A", ip="10.0.0.1"))
        self.store.ingest(line("ardora_login", player="A", ip="10.0.0.1"))
        self.assertNotIn("10.0.0.1", json.dumps(self.store.events()))
        self.assertEqual(len(self.store.events()), 1)

    def test_both_traders_get_the_trade(self):
        self.store.ingest(line("ardora_trade", one="A", two="B", one_items="3297x1", two_items="3031x100,3035x2"))
        a, b = self.store.events(player="a")[0], self.store.events(player="B")[0]
        self.assertEqual((a["gave"][0]["item"], a["got_gold"]), ("serpent sword", 300))
        self.assertEqual((b["gave_gold"], b["got"][0]["item"], b["trade_id"]), (300, "serpent sword", a["trade_id"]))

    def test_a_file_is_read_once_and_a_half_line_waits(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "events-20261225.jsonl")
            whole = line("ardora_login", player="A") + "\n"
            with open(path, "w") as f:
                f.write(whole + "not json\n" + whole[:20])
            self.store.follow(d)
            self.store.follow(d)
            self.assertEqual(len(self.store.events()), 1)
            with open(path, "a") as f:
                f.write(whole[20:])
            self.store.follow(d)
            self.assertEqual(len(self.store.events()), 2)

    def test_quests_known_at_login_are_not_events(self):
        self.store.ingest(line("ardora_quests", player="A", first=1, completed="One"))
        self.store.ingest(line("ardora_quests", player="A", completed="One|Two"))
        self.assertEqual([e["quest"] for e in self.store.events()], ["Two"])

    def test_the_totals_fit_the_events(self):
        api, _ = fake_api(lambda: NOW)
        events = [e for page in range(9) for e in api.get("/v1/events", Query(f"limit=1000&after={page * 1000}"))["events"]]
        steps = api.get("/v1/gold", Query("hours=0&step=day"))["steps"]
        for side in ("created", "spent"):
            total = sum(e["gold"] for e in events if e["type"] == "gold_" + side)
            self.assertEqual(total, sum(s[side] for s in steps))
            self.assertEqual(total, api.get("/v1/gold", Query("hours=24"))[side]["total"])
        kills = sum(e["type"] in ("monster_killed", "boss_killed") for e in events)
        for by in ("monster", "area", "player"):
            self.assertEqual(kills, sum(k["kills"] for k in api.get("/v1/kills", Query("hours=0&by=" + by))["kills"]))
        sold = sum(e["price"] for e in events if e["type"] == "item_sold")
        self.assertEqual(sold, sum(i["sold"]["gold"] for i in api.get("/v1/items", Query("hours=0"))["items"]))
        self.assertTrue(all(d["position"] for d in api.get("/v1/deaths", Query(""))["deaths"]))

    def test_the_answers_hold_nothing_private(self):
        api, _ = fake_api(lambda: NOW)
        for name in api.get_index(None)["addresses"][1:]:
            text = json.dumps(api.get(name.replace("{name}", "Fake Knight"), Query(""))).lower()
            for word in ("password", "email", "lastip", "account"):
                self.assertNotIn(word, text, name)

    def test_over_http(self):
        api, _ = fake_api(lambda: NOW)
        server = ThreadingHTTPServer(("127.0.0.1", 0), handler(api))
        threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"

        def status(path, method="GET", **headers):
            try:
                return urllib.request.urlopen(urllib.request.Request(base + path, method=method, headers=headers)).status
            except urllib.error.HTTPError as e:
                return e.code
        self.assertEqual(status("/v1/players?online=1"), 200)
        self.assertEqual([status(p) for p in ("/v2/players", "/v1/nothing", "/v1/players/Nobody", "/v1/tables")], [404] * 4)
        self.assertEqual([status(p) for p in ("/v1/events?limit=x", "/v1/events?type=chat", "/v1/rates?by=id;--")], [400] * 3)
        self.assertEqual([status("/v1", m) for m in ("POST", "PUT", "DELETE")], [501] * 3)
        self.assertEqual(status("/v1", Host="evil.example"), 403)
        server.shutdown()
        server.server_close()


if __name__ == "__main__":
    unittest.main()
