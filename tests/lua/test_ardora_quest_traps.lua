-- Run from the repository root with luajit. One natural mistake must not end these quests for good.
local function equal(expected, actual, what)
	assert(expected == actual, string.format("%s: expected %s, got %s", what, tostring(expected), tostring(actual)))
end

local function names(path) -- Storage.Quest.A.B is the key "Storage.Quest.A.B"
	return setmetatable({}, { __index = function(_, key) return names(path .. "." .. key) end, __tostring = function() return path end })
end
Storage = names("Storage")
local function anything() -- every call answers with the thing itself
	return setmetatable({}, { __index = function(self) return function() return self end end })
end

local values, items, answer, topic, talk, greet
Player = function(player) return player end
assert(loadstring(assert(io.open("data/npclib/npc.lua"):read("*a"):match("function MsgContains.-\nend\n"))))() -- Canary's own
Game = { createNpcType = anything }
FocusModule = { new = function() end }
StdModule = {}
KeywordHandler = { new = function()
	local handler = anything()
	handler.addCustomGreetKeyword = function(_, _, callback) greet = callback end
	return handler
end }
NpcHandler = { new = function()
	local handler = anything()
	handler.checkInteraction = function() return true end
	handler.refuse = function() return false, true end
	handler.getTopic = function() return topic end
	handler.setTopic = function(_, _, new) topic = new end
	handler.say = function(_, text) answer = type(text) == "table" and table.concat(text, " ") or text end
	handler.setCallback = function(_, kind, callback) if kind == "talk" then talk = callback end end
	return handler
end }
CALLBACK_MESSAGE_DEFAULT = "talk"
addEvent = function() end

local player = anything()
player.getId = function() return 1 end
player.getName = function() return "Test" end
player.getLevel = function() return 100 end
player.getMoney = function() return 1000 end
player.getBankBalance = function() return 0 end
player.removeMoneyBank = function() return true end
player.getStorageValue = function(_, key) return values[tostring(key)] or -1 end
player.setStorageValue = function(_, key, value) values[tostring(key)] = value end
player.getItemCount = function(_, id) return items[id] or 0 end
player.addItem = function(_, id, count) items[id] = (items[id] or 0) + (count or 1) end
player.removeItem = function(_, id, count)
	if (items[id] or 0) < count then return false end
	items[id] = items[id] - count
	return true
end

local function meet(name)
	topic, answer, talk, greet = 0, nil, nil, nil
	dofile("data-otservbr-global/npc/" .. name .. ".lua")
	assert(talk, name .. " listens")
end
local function say(...)
	for _, message in ipairs({ ... }) do
		answer = nil
		talk(anything(), player, 0, message)
	end
end
local function new() values, items = {}, {} end

-- The Postman Missions, mission 7: Kevin waits for exactly 8
local mission = tostring(Storage.Quest.U7_24.ThePostmanMissions.Mission07)
new()
values[mission] = 5
meet("lokur")
say("measurements")
equal(5, values[mission], "Lokur is the last one")
values[mission] = 6
say("measurements", "measurements", "measurements")
equal(7, values[mission], "Lokur counts once")
assert(answer:find("Kroox"), "and still names Kroox")
meet("kroox")
say("Lokur's measurements", "measurements")
equal(8, values[mission], "Kroox counts once")
meet("lokur")
say("measurements")
equal(8, values[mission], "Lokur afterwards")

math.random = function() return 6 end
new()
values[mission] = 1
meet("olrik")
say("yes")
equal(1, values[mission], "Olrik: a yes to nothing")
say("measurements", "yes", "yes", "yes")
equal(2, values[mission], "Olrik counts once")

-- Into the Bone Pit
local pit = tostring(Storage.Quest.U8_1.TibiaTales.IntoTheBonePit)
for _, carried in ipairs({ 0, 1 }) do
	new()
	values[pit], items[131] = 2, carried
	meet("muriel")
	local addItem = player.addItem
	player.addItem = function(self, id, count)
		equal(0, items[131], "she takes the heavy container before she gives the ring")
		addItem(self, id, count)
	end
	say("mission", "mission")
	player.addItem = addItem
	equal(3, values[pit], "Muriel is done")
	equal(1, items[6299], "one reward, container carried: " .. carried)
	equal(0, items[131], "she keeps the container")
end

-- The Exterminator
local slimes = tostring(Storage.Quest.U8_1.TibiaTales.TheExterminator)
new()
meet("padreia")
say("mission", "yes")
equal(1, items[135], "the first flask")
say("mission")
equal(1, items[135], "no second one while the first is there")
items[135] = 0
say("mission")
equal(1, items[135], "a new one for a lost one")
values[slimes], items[135] = 2, 0
say("mission", "mission")
equal(3, values[slimes], "the pool is poisoned")
equal(0, items[135], "no flask afterwards")

-- To Appease the Mighty: first Umar, then Ubaid
local envoy = tostring(Storage.Quest.U8_1.TibiaTales.ToAppeaseTheMightyQuest)
local war = Storage.Quest.U7_4.DjinnWar
for _, case in ipairs({ { "umar", 1, war.EfreetFaction.Start }, { "ubaid", 2, war.MaridFaction.Start } }) do
	local name, state, enemy = case[1], case[2], tostring(case[3])
	new()
	values[envoy] = state
	meet(name)
	say("mission", "kazzan", "kazzan", "kazzan")
	equal(state + 1, values[envoy], name .. " answers Kazzan once")

	values = { [enemy] = 1, [tostring(war.Faction.Greeting)] = 0 }
	for other = 0, 4 do
		values[envoy] = other
		equal(other == state, greet(anything(), player, "djanni'hah"), name .. " and the other side's friend, state " .. other)
	end
end

-- Going Down
new()
items[5880] = 2
meet("a_sweaty_cyclops")
say("gear wheel", "yes", "gear wheels", "yes", "gear wheel", "yes")
equal(2, items[8775], "gear wheels from iron ore")
equal(0, items[5880], "one ore for each")
print("quest traps: ok")
