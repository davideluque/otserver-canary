# Game API, version 1

A read-only view of the game for the dashboard: who plays, what they own, where gold comes from and goes, what happens.

- **Local only**: `http://127.0.0.1:7580/v1`. Requests for another host name are refused.
- **Only GET, only JSON.** It has no way to change the game: it reads files the server writes, and the database through a user that can only read some columns.
- **Private data stays inside**: no passwords, emails, IP addresses, account names or chat. The database user cannot read them.
- **Versions**: the address starts with `/v1`. New fields and event types can appear in version 1, so ignore what you don't know. A field that goes away or changes its meaning makes `/v2`.

## Fake mode

Needs only Python 3.10 or newer: no server, no database, no containers.

    python3 ardora/api/api.py --fake --port 7580

It invents four players with six hours of history. Then one new game minute follows every minute, so new events keep coming. The code behind the answers is the same as in live mode; `/v1` says `"mode": "fake"`. Example answers are in [api-examples](api-examples), made from this fake world.

## Addresses

| Address | Answer | Options |
|---|---|---|
| `/v1` | version, mode, addresses, event types | |
| `/v1/health` | is the server up, since when, players, living monsters, memory, CPU, longest pause; is the database up; the last event | |
| `/v1/players` | everybody: level, skills, experience, gold, skull, time played, position | `online=1` |
| `/v1/players/{name}` | the same, and valuable items, houses, the last 20 deaths, finished quests | `min_value=1000` |
| `/v1/houses` | houses with an owner | `all=1` for empty ones too |
| `/v1/deaths` | newest first | `by_players=1`, `limit=100` |
| `/v1/events` | what happened, oldest first | `after`, `limit=100` (at most 1000), `type=a,b`, `player`, `hours` |
| `/v1/gold` | gold created and spent, by reason and by player | `hours=24`, `player` |
| `/v1/gold?step=hour` | the same over time, by reason, with all the gold that exists (carried, bank, depot) | `step=hour` or `day`, `hours=24` |
| `/v1/items` | per item: looted, bought and sold, with value or gold | `hours=24` |
| `/v1/kills` | kills added up, with bosses marked | `hours=24`, `by=monster` or `area` or `player` |
| `/v1/rates` | experience, gold and loot per hour | `hours=24`, `by=player,area` or `player` or `area`, `player`, `area` |
| `/v1/monsters` | the look of every monster (outfit type, colours, addons; `item_type` if it looks like an item) | |
| `/v1/quests` | finished quests of each player | |

**How far back:** `hours` goes up to 2160 (90 days) for `/v1/events` and for `/v1/gold` without `step`, because they count single events. For `/v1/gold?step=…`, `/v1/items`, `/v1/kills` and `/v1/rates` it goes up to 87,840, and `hours=0` means since the beginning. They count whole hours, so the first hour is complete even if you ask at half past.

`map_file` in `/v1` is the same id as in the bots' API: the map to draw on. It is null for about a minute after a new map. `outfit.colours` are head, body, legs, feet.

Mistakes answer `{"error": "..."}` with 400 (wrong option), 403 (not local), 404 (no such thing), 503 (database not ready). Times are UTC, gold is in gold coins.

**Following events:** ask `/v1/events?after=<next_after of the last answer>`. While `more` is true, ask again at once; otherwise every few seconds is plenty. Ids only grow. To start at the end instead of the beginning, take `events.last_id` from `/v1/health`.

## Events

Every event has `id`, `time`, `type`, `player` and `position` (`x`, `y`, `z`, `area`, `near`). `position` can be null.

| Type | More fields |
|---|---|
| `gold_created` | `gold`, `reason`: `loot`, `npc_sale`, `npc_payment` |
| `gold_spent` | `gold`, `reason`: `npc_purchase`, `travel`, `spell`, `promotion`, `blessing`, `house`, `house_rent`, `market_fee`, `npc_service`, `other` and Canary's names for imbuements and the like |
| `item_looted` | `item_id`, `item`, `count`, `value` (what an NPC pays), `source` (the monster) |
| `item_bought`, `item_sold` | `item_id`, `item`, `count`, `npc`, `price` (all together), `currency` |
| `trade` | one event for each of the two players, same `trade_id`: `partner`, `gave`, `gave_gold`, `got`, `got_gold` |
| `monster_killed`, `boss_killed` | `monster` |
| `death` | `level`, `killer`, `killer_is_player`, `most_damage_by`, `unjustified` |
| `level_up` | `level_from`, `level_to` |
| `quest_completed` | `quest` |
| `login`, `logout` | |

A shop sale gives two events: `item_sold` and `gold_created`. Add up gold only from the two gold types. Putting gold in the bank, or giving it to another player, creates and spends nothing.

## How fresh and how exact

- **Players online** report once a minute; `as_of` says when. For others the numbers are from their logout.
- **Items, depot gold and houses** come from the database, which the server saves every 15 minutes and at each logout.
- **Events** arrive within a few seconds. Single events stay for 90 days, the totals per hour stay for good.
- **Everything starts when the API starts.** What happened before is not known, except deaths and quests; a death before has no position, and a quest finished before has `completed: null`.
- **An area** is a square of 64 by 64 tiles on one floor, with the nearest town and its most killed monsters, because Canary has no names for hunting areas. Experience belongs to the area of the last known position, at most a minute old.
- **Rates** use the time a player was online in the area, also when they stood still. Under five minutes the rate is null.
- **Game masters** are left out of players and events.
- **A finished quest** is noticed within a minute. `position` is exact for all events except fees such as house rent, where it is the last known one.
- **A kill** is counted for everybody who took part, as in Canary's own bestiary. In a group the same monster appears once for each player.
- **Loot** is what a player takes out of a monster's body, by hand or by looting all bodies nearby (0x8F). What stays in the body was never created, so it is not counted.
- **All the gold** (`total_gold`) is noted once an hour and is null for an hour in which the API did not run. Players who are offline count with their last save.
- **Valuable items** use the best price an NPC pays. Items no NPC buys have value 0 and are left out.
- `longest_pause_ms` is the longest time in the last minute in which the game did nothing else, for example during a save. The real pause can be up to 0.1 seconds longer, and shorter ones can be missing. Older versions looked only once a second and missed most pauses under a second, saves too.

## Not included, and why

| What | Why |
|---|---|
| Gold and items from quest chests, or picked up from the floor | Canary has no single place where this happens; it would need changes in many quest scripts |
| Where a single item came from and went to | Items have no number of their own in Canary |
| Prices in trades with several items | The two sides are shown, but nobody says which item cost what |
| Items dropped on the floor for another player | The server sees two unrelated moves, not a trade |
| Living monsters by kind or area | Would mean walking through all of about 83,000 monsters; only the total is cheap |
| Names of hunting areas | Canary's map has none |
| Items of online players up to the second | Would mean reading every backpack each time; the last save is used |
