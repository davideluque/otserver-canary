-- Run from the repository root with luajit. The reports for the game API: right values, and the game gets the same answers as without them.
local seen, callbacks = {}, {}
metrics = { addCounter = function(name, value, a) seen[#seen + 1] = { name = name, value = value, a = a } end }
local function registry(name)
	local event = { interval = function() end, register = function() end }
	callbacks[name] = event
	return event
end
EventCallback, CreatureEvent, GlobalEvent = registry, registry, registry
CONTAINER_POSITION, SKILL_FIST, SKILL_FISHING, SKILL_LEVEL = 0xFFFF, 0, 6, 8
local clock = 1000
local look, beat -- the timer that looks for pauses
addEvent = function(call, delay) look, beat = call, delay end
systemTime = function() return clock end
Quests = { { name = "Two" }, { name = "One" }, { name = "Never" } }
local bodies = { [100] = true }
ItemType = function(id) return { isCorpse = function() return bodies[id] or false end } end
Player = {
	getName = function() return "A" end, getPosition = function() return { x = 1, y = 2, z = 7 } end, getId = function() return 5 end,
	removeMoney = function(self, amount) if amount > self.money then return false end self.money = self.money - amount return true end,
	addMoney = function(self, amount) self.money = self.money + amount return true, amount, 0 end,
	questIsStarted = function(self, id) return self.quests[id] ~= nil end, questIsCompleted = function(self, id) return self.quests[id] end,
	getMoney = function(self) return self.money end,
}
Player.removeMoneyBank = function(self, amount) return self:removeMoney(amount) end
setmetatable(Player, { __index = function() return function() return 1 end end })
local player = setmetatable({ money = 1000, quests = { true, false } }, { __index = Player })
StdModule, TravelModule = {}, {}
for _, method in ipairs({ "travel", "learnSpell", "promotePlayer", "bless" }) do
	StdModule[method] = function(_, who, _, _, parameters) if parameters.fail then error("broken") end return who:removeMoneyBank(parameters.cost) end
end
TravelModule.onConfirm, TravelModule.bringMeTo = StdModule.travel, StdModule.travel
local access = false
Player.getGroup = function() return { getAccess = function() return access end } end
Player.getVocation = function() return { getId = function() return 3 end } end
Game = { getPlayers = function() return { player } end, getPlayerCount = function() return 1 end, getMonsterCount = function() return 38000 end, getNpcCount = function() return 9 end }
dofile("data-otservbr-global/scripts/ardora/game_events.lua")

local function last(name)
	local event = seen[#seen]
	assert(event and event.name == "ardora_" .. name, name .. " expected, got " .. tostring(event and event.name))
	return event
end
local npc = { getName = function() return "Captain" end }

-- Gold: one report for each payment, with its reason, and nothing for a payment that fails.
assert(StdModule.travel(npc, player, "", {}, { cost = 160 }) == true and player.money == 840)
local paid = last("gold_spent")
assert(#seen == 1 and paid.value == 160 and paid.a.reason == "travel" and paid.a.npc == "Captain" and paid.a.x == 1)
assert(StdModule.learnSpell(npc, player, "", {}, { cost = 5000 }) == false and #seen == 1, "a refused payment is not reported")
assert(not pcall(StdModule.bless, npc, player, "", {}, { fail = true }), "errors still come through")
local file = assert(loadstring("return function(p) local ok = p:removeMoney(40) return ok end", "@/canary/data-otservbr-global/npc/queen_eloise.lua"))()
assert(file(player) == true and #seen == 2)
assert(last("gold_spent").a.reason == "npc_service" and last("gold_spent").a.npc == "queen eloise")
local ok, added, code = player:addMoney(50)
assert(ok == true and added == 50 and code == 0 and last("gold_created").value == 50, "all three answers of addMoney stay")

access = true
assert(StdModule.travel(npc, player, "", {}, { cost = 1 }) == true and last("gold_created").value == 50, "nothing about game masters")
access = false

-- Loot: only out of a monster's body, also from a bag in it.
local function thing(id, name, parent)
	return { getId = function() return id end, getName = function() return name end, isItem = function() return true end, getParent = function() return parent end }
end
local inside, ground = { x = 0xFFFF }, { x = 100 }
local coin, rat, human, backpack = thing(3031, "gold coin"), thing(100, "dead rat"), thing(100, "dead human"), thing(7, "backpack", { isItem = function() return false end })
local held = 0
Player.getItemCount = function() return held end
local before = #seen
local function move(from, cylinder, arrives)
	assert(callbacks.ArdoraEventsBeforeMove.playerOnMoveItem(player, coin, 9, from, inside, cylinder, backpack) == true, "a move is never stopped")
	held = held + arrives
	callbacks.ArdoraEventsAfterMove.playerOnItemMoved(player, coin, 9, from, inside, cylinder, backpack)
end
move(inside, backpack, 0)
move(inside, human, 9)
move(ground, {}, 9)
move(inside, nil, 9)
move(inside, rat, 0)
assert(#seen == before, "not loot: own bag, dead player, floor, and a move the server refused")
move(inside, thing(8, "bag", rat), 5)
assert(last("loot").value == 5 and last("loot").a.item == 3031 and last("loot").a.source == "dead rat", "only what arrived")
callbacks.ArdoraEventsAfterMove.playerOnItemMoved(player)
assert(#seen == before + 1, "once")

-- Quests: the known ones at login, later only changes.
callbacks.ArdoraEventsLogin.onLogin(player)
assert(last("quests").a.completed == "Two" and last("quests").a.first == 1)
player.quests[2] = true
callbacks.ArdoraEventsMinute.onThink()
assert(seen[#seen - 1].name == "ardora_player", "no lookup without a changed quest value")
callbacks.ArdoraEventsStorage.playerOnStorageUpdate(player)
callbacks.ArdoraEventsMinute.onThink()
assert(seen[#seen - 1].a.completed == "One|Two" and seen[#seen - 1].a.first == 0)

-- The longest pause of the last minute.
callbacks.ArdoraEventsPause.onStartup()
assert(beat <= 100, "a pause of a sixth of a second, like a save, must not fall between two looks")
clock = clock + 11000; look() -- the start of the server is no pause
clock = clock + beat; look()
clock = clock + beat + 400; look()
clock = clock + beat; look()
callbacks.ArdoraEventsMinute.onThink()
assert(last("server").a.pause_ms == 400 and last("server").a.monsters == 38000)
print("game events: ok")
