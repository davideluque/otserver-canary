# The Canary profile

Everything that differs from the 8.60 server, for whoever writes a Canary profile in the web client or the bots.
Recorded examples of the messages that differ are in [messages](messages); `python3 ardora/tests/messages.py check docs/ardora/messages` reads each one to its last byte.
It describes **Ardora's branch**, not plain Canary: the server already corrects what it can (see "Corrected by the server").
Kinds: **protocol**, **data** (files), **rules**.

### Login

| What | Ours | Canary | Kind | Who |
|---|---|---|---|---|
| Order | Bots go straight to the game port | Both ways work: straight to the 8.60 game port, or login port first | protocol | no change |
| Signatures at login | 0, 0, 0 | Any value. The server always uses 16-bit effects | protocol | no change |
| Ports | Login and game | Login 7571, game for 8.60 7575 (named in the character list), game for 15.25 7572 | protocol | both |
| Quick logins | No such limit found | Blocked for 3 s after more than 5 quick connections from one address. 700 ms between two connections is enough | rules | both |
| Wrong passwords | No such limit found | After more than 10 wrong ones for an account, a login may be answered with "Too many login attempts for this account. Please wait a few seconds and try again." Wait and try again; the password may be right | rules | both |
| Packets per second | Own limit | At most 25 from one client, else it is disconnected | rules | both |
| Account | Name and password | Same | protocol | no change |
| RSA key | Stock key or own | From `key.pem` | protocol | both (a setting) |

### Messages

| Packet | Ours | Canary | Kind | Who |
|---|---|---|---|---|
| 0xA0 stats | Health and mana 32-bit | 16-bit | protocol | both |
| Outfit, everywhere | Ends with a mount (16-bit) | No mount | protocol | both |
| 0xC8 outfit window | 16-bit count | 8-bit count, then a list of mounts | protocol | both |
| 0x7B shop money | 32-bit | 64-bit, with the bank balance | protocol | both |
| 0x96 text window | Item number only | Whole item | protocol | both |
| 0xFA choice window | Does not exist | Sent by some scripts, must at least be skipped | protocol | both |
| 0xF0 quest log | Never sent | Answer to the client's 0xF0: count (16-bit), then per quest number (16-bit), name, completed (8-bit) | protocol | both |
| 0xF1 quest | Never sent | Answer to the client's 0xF1 with a quest number: quest (16-bit), count (8-bit), then per mission name and description | protocol | both |
| 0xE7 prey time | Our own extra | Same layout | protocol | no change |
| 0x8F loot nearby, from the client | Does not exist | 0x8F, then 0x02, nothing else: loots all bodies on the own tile and the eight around it. At most 80 things or 50 ms with one press; the player reads when there is more, and presses again. What the character's loot list leaves out stays, see the part `loot`. The answers are texts: at most one with what was taken and one with why something stayed. Pressed again too soon, it runs when the short pause between two actions is over. Send it only after `can loot-nearby`, see "Hotkeys and other choices of a player" | protocol | web client |

### Item ids

| What | Ours | Canary | Kind | Who |
|---|---|---|---|---|
| Numbers | Same numbers as the client | Same modern numbers. All 42,107 Canary ids exist on ours | data | no change |
| Only on ours | 12,545 ids, 567 of them with a name | Unknown | data | both, and the move of characters |
| Which items carry an amount | From `items.otb` | From `appearances.dat`. Only one item differs from the web graphics: 51380 | data | both |

### Assets

| What | Ours | Canary | Kind | Who |
|---|---|---|---|---|
| Graphics | Converted from 15.24 | Needs 15.25 for 8 items (53162 to 53164, 53168 to 53172), effects 318 to 342 and 347 to 349, missiles 64 to 68 | data | web client |
| Converter | Reads our `items.otb` and map | Needs a mode that reads `appearances.dat` and Canary's map | data | web client |
| Item flags for 15.25 | Not needed | 9 flags per item decide how each packet is read. Take them from Canary's own file | data | web client (stage 2) |

### Data files

| What | Ours | Canary | Kind | Who |
|---|---|---|---|---|
| Folders | One data folder | `data/`, `data-otservbr-global/` and the map file | data | bots |
| Items | `items.otb`, `items.xml` | `appearances.dat`, `items.xml` | data | both (web client: converter only) |
| Map | 4 MB, OTBM 2 | 185 MB, OTBM 4 | data | both (web client: converter only) |
| Spawns | One file | Two files, for monsters and NPCs, other names inside | data | bots |
| Monsters | `monsters/`, `monster.name` | `monster/`, `Game.createMonsterType("...")` | data | bots |
| NPCs | Folder name gives the job | Job and goods are in the script | data | bots |
| Food, ladders, doors | Three fixed files | Other files; ladders from `items.xml` | data | bots |
| Locked doors, some teleports | In the map | In JSON files beside the map | data | bots |
| Spells | Lua | Lua, under `data/scripts/spells` | data | bots |

### Game rules

| What | Ours | Canary | Kind | Who |
|---|---|---|---|---|
| Time between attacks | 250 ms | Set `fast`: fists 700 ms, every weapon 800 ms. Set `classic`: 2000 ms, wands and rods 1500 ms. In `ardora/pace.lua` | rules | bots |
| Walking | Base 418, +2 per level. Step time = 1000 × ground / speed | Set `fast`: base 400, +0.5 per level (`classic`: 209, +1), then `857.36 × ln(speed + 261.29) − 4795.01`. The client is told the result, so its own rule stays right. The server rounds each step **up to the next 50 ms**: 200 ms on grass at level 1 (`classic`: 350) | rules | both |
| Arrows and bolts | From the belt slot 10 | **From a quiver** (item 35562) in the right hand, slot 5, with the bow in slot 6. See "Quiver" | rules | both |
| PvP | Open, no protection | Open PvP as in today's Tibia, with skulls, no protection level. **Secure mode on:** attacks, area spells, runes and fields touch only players who attacked you. **Off:** everybody except your party and guild, and it gives a skull. You can walk through players you have no fight with | rules | secure mode must send 1 for on |
| Learning spells | Check the server's setting | Known by level | rules | both |
| Bank answers | "You have deposited", "You have withdrawn" | Other sentences | rules | bots |
| Towns | 3 | 30, Thais is number 8 | rules and data | bots |
| Premium | Check the server's setting | Everybody has premium | rules | both |
| House rent | Never | Monthly | rules | none |
| Equipment slots | `classicEquipmentSlots = true` | No such setting | rules | web client |
| Monk | Off | On | rules | both |

## Quiver

Tested over 8.60 with item 35562, arrows (3447), bolts (3446) and the bow (3350).

- The quiver is an ordinary container with 6 places. Using it in slot 5 opens it (0x6E), using it again closes it (0x6F).
- Each shot sends 0x71 with the new count of the stack, and 0x72 when a stack ends, **but only while the quiver is open**. So open it once after login, in the background, to know how many arrows are left.
- Slot 5 is sent again after each shot (0x78), without a count.
- Refill it by moving arrows or bolts into the open quiver, or onto slot 5. It takes both kinds, and nothing else.
- When it is empty the shots just stop. No message comes.
- The belt refuses arrows: "You cannot dress this object there."
- Putting a quiver on while a shield is worn puts the shield into the backpack.
- Shops put bought arrows into the backpack, not into the quiver.
- New paladins start with 50 arrows in it. 24 shops sell one for 400 gold, for example Galuna.

## Hotkeys and other choices of a player

The server keeps them for each character, so every device shows the same. Both directions use 0x32, then the byte 70, then a string (its length in 2 bytes). The client asks first; a client that never asks gets none of this. An older server doesn't answer at all.

| Client sends | Server answers |
|---|---|
| `get` | `part <name> <number> <text>` for each part it has, then `food <seconds>`, then `can <name>` for each extra, then `end <vocation>` |
| `put <name> <number> <text>` | `saved <name> <new number>` |
| the same with a number that isn't the current one | nothing is saved: `part <name> <number> <text>` with what the server has; number 0 and no text means it has nothing |
| the same with something it doesn't take | `refused <name> <why>`: `name`, `size`, `text` or `wait` |

- After a `get`, `vocation <vocation>` comes whenever the vocation changes, until the next login. Vocation: 0 none, 1 sorcerer, 2 druid, 3 paladin, 4 knight, 9 monk. A promoted character has the same number as before.
- After a `get`, `food <seconds>` comes after every meal too: how long the food still lasts. The client counts down by itself. In today's Tibia the hungry icon shows as long as the character can still eat something; here that is below 1200. One very big meal can give more than that. After a death the food is gone and no message comes: ask again with `get`.
- `can <name>`: something this server understands beyond 8.60; `loot-nearby`, see 0x8F under "Messages", `loot-list`, the part `loot`, `items` and `kills`, see the next lines. A client ignores names it doesn't know.
- `items`, sent once after each new connection, asks how many of each thing the character carries. The answer is `items <number>:<amount> <number>:<amount> ...`, and it comes again by itself after every change, at most four times a second. It is always the whole list: what isn't in it is gone, and `items` alone means nothing is carried. Worn things and all bags count, closed ones and the bags themselves too; the depot doesn't. Fluid containers have one number whatever is in them. `items-off` instead: too many kinds for one message, so no amount is known until the next list.
- `kills` asks for the character's own unjustified kills of players; it costs 1 point. The answer is `kills <skull> <seconds> <day> <limit> <week> <limit> <month> <limit> <red days> <black days>` and then `;<seconds ago>:<name>` for each kill, newest first. Example: `kills 4 80100 3 3 3 5 4 10 1 3;300:Kelvar Swift;4000:Bram Holt;7000:Kelvar Swift;900000:Mira Fenn`. Skull: as in the creature messages (0 none, 3 white, 4 red, 5 black). Seconds: how long a red or black one still lasts, otherwise 0. The three counts are those of the last 24 hours, 7 days and 30 days, each followed by the number that brings the red skull; twice that number brings the black one. The last two numbers are the days that a red and a black skull last. Only kills of the last 30 days, at most 100. Too many questions: `kills later`. A player with any client can type `!frags` for the same.
- Names: `hotkeys`, `preset1` to `preset5`, `phrases`, `markers1` to `markers4`, `fight`, `letters` (which messages to new players were read), `loot`.
- `loot` is what the loot button (0x8F) takes. The server reads this part itself, so its text has a fixed form, always with both lists: `except never 2920 only 3031 3035`. The first word decides: `all` takes everything, `except` everything but the list after `never`, `only` nothing but the list after `only`, gold too. The other list is only kept. Before each number stands one space; an empty list is the word alone, as in `all never only`. Numbers go from 1 to 65535, each once in a list, at most 500 in both lists together; anything else is `refused loot text`. It counts from `saved` on, and after a login from the `get` on. A bag in a body is one thing: it comes with all that is in it, or stays. Without this part everything is taken.
- Number: 0 for a part that the server doesn't have yet, otherwise the last one it gave. It always grows and has 13 digits, too many for 32 bits.
- Text: at most 3,500 bytes, only the ASCII characters from space to `~`. It may be empty.
- In 10 seconds: at most 20 points. A `put` costs 1, a `get` 5. Too many `put`: `wait`. Too many `get`: no answer. The same two when the database can't be read; then the client keeps its copy and tries again later.
- The choices reach the database when the whole server saves, every 15 minutes and at a normal stop. After a crash the number can be lower than the one the client knows. Then send the client's copy again, with the server's number.

## Corrected by the server

After a new connection to a character that is still in the game, every container that is open is announced again (0x6E). Plain Canary keeps it open without a word, and the next press closes it.

Plain Canary gets these wrong for 8.60. On the branch `ardora` they are as on the 8.60 server, so a profile needs nothing for them:

- Effects and missiles are always 16-bit.
- Speech numbers from the client are the ones of 8.60 (to an NPC 4, private 6).
- Shop (0x7A) and bag changes (0x70, 0x71, 0x72) have the 8.60 form.
- Speeds are the real step speed.
- Friend list (0xD2): the last byte is "online" again. Plain Canary sends "notify" there, so friends online look offline.
- Own private channel (0xB2): only number and name.
- The packet that removes one spell effect (it reuses 0x84, the animated text) is not sent.
- Packets that 8.60 does not have are not sent: 0x1C, 0x87, 0x89, 0x94, 0x95, 0xE8, 0xEC, 0xED, 0xF3.

Two more endings and beginnings:

- A 0x14 text while the character is in the game means the end: show it and do not come back by yourself. There are two: a training statue or a bed was used, or the character came in through another client. A restart, a kick or a lost connection closes without a text.
- An NPC answers a second greeting, for example after a reloaded page: the conversation starts anew. Everything else said aloud to an NPC you already talk to is still ignored; use the NPC's own channel.

A client should still survive an unknown packet: packets carry no length, so it must log the number and the packet before it, drop the rest of that frame and stay connected.
