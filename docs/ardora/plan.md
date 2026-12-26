# Plan: Ardora on Canary

The owner agreed on 2026-12-24: **way C (15.25 in the web client), with way A (8.60) as the first stage.** The current state is in [STATUS](../STATUS.md).
Facts come from a trial on Canary commit `33761096`. **seen** = it happened on a running server, **read** = found in the source only, **guess** = neither.

## The owner's decisions (2026-12-24)

**Changed since then.** On 2026-12-25 the owner wished for a game that feels fast in sessions of 20 to 30 minutes. That replaces the rows about attacks, walking, experience, skills, magic, loot and respawn: today's numbers are in `ardora/pace.lua`, and the set `classic` is close to this table. Monsters stay as they are, and extra damage never counts against players. PvP is open as in today's Tibia, chosen with secure mode. For the real server, protection level 8 is the advice and the default; the owner decides. New players start in Rookgaard without a vocation.

| Topic | Decision |
|---|---|
| Start | Everybody starts again. The old server's database is kept, nothing is deleted |
| Protection level | 1, so nobody is protected. Chosen because PvP is open; one number in `ardora/config.lua` |
| Attacks | Every 2 seconds, as in Tibia (Canary's default) |
| Walking | As fast as on the 8.60 server: level 1 like a level 100 there. Base speed 209 instead of 110 |
| PvP | Open, with skulls. Who only fights back gets no skull and no block |
| Experience | 5x up to level 50, 3x up to 100, then 2x |
| Skills, magic, loot | 3x, 3x, 2x. Normal monster respawn |
| Prey, hunting tasks, wheel, forge, boosted boss, loyalty | Off until their windows exist |
| Spells | Known by level, no teacher |
| 15.25 graphics | Later. Until then a missing picture shows a placeholder and never crashes the client |
| Default administrator | Deleted from every database, with a test |

## The three ways that were compared

| | A: 8.60 as it is | B: 8.60 plus own additions | C: 15.25 in the web client |
|---|---|---|---|
| **World** | Everything, also the newest areas | same | same |
| **Spells** | All, also the new ones and the monk's. No cooldown bars | Bars possible | All, with cooldown bars |
| **Monk** | Playable, no harmony display | Display possible | Complete |
| **Bestiary, prey, forge, wheel, imbuing** | The server counts some of it, but there is no window | One by one | One by one |
| **Market** | No | Possible, large | Possible, large |
| **Mounts** | Not visible | Possible | Yes |
| **Health and mana above 65,535** | Shown wrong (capped) | Possible | Right |
| **Change to Canary** | One small patch | A growing patch in `protocolgame.cpp` | None |
| **Bots** | Need the Canary profile | Same, and every addition must be skippable | Nothing extra: they stay on 8.60 |
| **Work** | Web client medium, bots large | A, plus server, client and window for each feature | A, plus a large first block, plus each window |
| **Upkeep** | Low. 8.60 no longer changes | High, see below | Medium to high: Canary accepts exactly one modern version, and changed it 4 times in 12 months |

**Why not B.** Of 330 Canary commits in the last 12 months, 29 changed `protocolgame.cpp`, the file B must change for every feature. The windows, which are most of the work, cost the same in B and C. In C the server side already exists, and OTClient shows how each packet is read.

**If B is ever wanted.** Put every addition in one new packet with a length field, so older clients and bots can skip it. Keep the additions in own files with only one call in Canary's code. Keep them as a short list of patches and replay them on every new Canary version.

**Taking Canary's updates (A and C).** Pin one commit. Never follow `main` blindly.
1. Fetch the new commit and try the patch (merge it into `ardora` on a branch).
2. Compare `protocolgame.cpp` between the two commits.
3. Build it in a container and run the play tests and the recorded logins.
4. If Canary moved to a new Tibia version, update the client's 15.25 profile and the graphics **first**.

82 of the 330 commits touched only data files. They can usually be taken on their own.

**Licences.** Canary is GPL-2.0: read it, but do not copy its code into the web client, which is MIT. OTClient Redemption is MIT and may be ported if its copyright notice is kept. Exceptions: `modules/game_wheel` has its own closed licence, so do not use it; and do not copy its pictures, because their origin is unclear. This is not legal advice.

**OTClient in the browser.** OTClient can itself be built for the browser and would show most modern windows at once. It is made for mouse and keyboard, not for a controller and a TV. It was not tested.

## Steps

Sizes: small, medium, large. Every step is done in its own branch or folder and touches nothing that runs today.

### Stage 1: play on Canary with 8.60

| # | What | How | Test | Needs | Size |
|---|---|---|---|---|---|
| S1 | Server patch for 8.60 | The changes on the branch `ardora` | `ardora/server.sh test '*860*'` | none | small, **done** |
| S2 | Server setup | `ardora/server.sh`, see [server.md](server.md) | `ardora/server.sh check`; restart; restore a dump and log in | S1 | medium, **done** |
| A1 | Canary profile in the web client | One profile per server: ports, packet readers, rules. No shared code asks for a version | Tests with the [recorded messages](messages); the 8.60 server of today must behave exactly as before | none | medium |
| A2 | Choice window (0xFA) and quest log | Canary sends both in a form 8.60 can read | Open the quest log; answer one NPC choice | A1 | small |
| A3 | Longer play test | Shop, bank, fight, loot and trade with the controller and on the TV | Checklist, with pictures | A1, S2 | small |
| A4 | Graphics from 15.25 | Converter mode for Canary's files. Needs the official 15.25 files | No item of the map without a picture | none | medium |
| A5 | Logins from one address | Wait 700 ms between two bot connections | 10 logins in a row | S2 | small |
| A6 | Bots: profile and packets | Same differences as A1 | Tests with recorded packets | S1 | medium |
| A7 | Bots: items, spawns, monsters, NPCs, food, doors | One reader for each, tested on the files alone. A reader that finds nothing must stop with an error | Counts: 83,286 monsters of 897 kinds, 1,008 NPCs | none | medium |
| A8 | Bots: the big map | Read it piece by piece. Today's reader would need several GB (guess) | Memory below 1 GB; a path from the temple to the depot | none | large |
| A9 | Bots: choose hunting grounds | Start with Thais and its surroundings only | Sensible places for levels 8, 20 and 50 | A7, A8 | medium |
| A10 | Bots: live test | One bot in the container, then five, for several hours | No unreadable packets; it hunts, sells and banks | A5 to A9 | medium |

S1, A1, A4, A7 and A8 can start at once. Moving the characters is not needed: everybody starts again. **The owner can play after S1, S2, A1 and A3.** The bots follow later.

### Stage 2: 15.25 in the web client

| # | What | How | Test | Needs | Size |
|---|---|---|---|---|---|
| C1 | Item flags | Export 9 flags per item from Canary's `appearances.dat` and `items.xml` | Same answers as the running server for all items | none | small |
| C2 | Connection | Third packet frame, numbering, 15.25 login. Set `packetCompressionLevel = 0`, because the TV's old browser cannot unpack it | Log in without a window; log out cleanly | A1 | small |
| C3 | Read every packet | Port from OTClient. Use `parse1525.py` and the recordings as a check. About 60 packet types arrive without asking | All recordings to the last byte; then 2 hours of hunting with no unknown packet | C1, C2 | large |
| C4 | What the client sends | Walk, use, look, speak, attack, trade, shop, bags | A script does each action and checks the server's answer | C3 | medium |
| C5 | Play in the browser | Connect it to the game: stats, messages, effects, bags with pages, shop | The same checklist as A3 | C3, C4, A4 | large |
| C6 | Drawing | Mounts, creature icons, item tiers | Pictures beside the official look | C5 | medium |
| C7 | Update check | Recorded logins and a hunting script, run against each new Canary commit | Run it once against a newer commit | C3 | small |

### Stage 3: modern windows, in suggested order

1. Cooldown bars, monk display, blessings: small each.
2. Quick loot, quest tracker, prey: medium each.
3. Bestiary with charms: large. Imbuing: medium.
4. Outfit window with mounts and familiars, hunting statistics: medium each.
5. Wheel of destiny: large, and without OTClient's module. Forge, weapon proficiency, bosses: medium each.
6. Market and character pages: large. With three players the market is of little use. The store can stay closed.

Each needs C5, and a design for the controller. Test each one against the real server.

## Risks

1. **One wrong byte.** Packets carry no length. A small mistake loses the rest of the data without a clear error, and rare packets show up late. Against it: recordings, long tests, and an error log that names the packet.
2. **Canary moves on.** It accepts one modern version only, so an update can lock the 15.25 client out. Against it: a pinned commit, and the client updated before the server. The bots on 8.60 are not affected.
3. **The bots and the big world.** The map is about 40 times larger, with 83,000 monsters. The bots' map reader is the largest unknown of stage 1. It was not tried.

