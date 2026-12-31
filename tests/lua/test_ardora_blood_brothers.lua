-- Run from the repository root with luajit. Use Julius, his map and the real quest log.
local root = "data-otservbr-global/"
local function equal(expected, actual, what)
	assert(expected == actual, string.format("%s: expected %s, got %s", what, tostring(expected), tostring(actual)))
end

local values, maps, experience, position, answer, topic, talk, action
local full, equipped = false, false
local player = {}
Player = setmetatable(player, { __call = function(_, creature) return creature end })
function player:getId() return 1 end
function player:getStorageValue(key)
	assert(type(key) == "number", "undefined storage")
	return values[key] or -1
end
function player:setStorageValue(key, value)
	assert(type(key) == "number", "undefined storage")
	values[key] = value
end
function player:getItemCount(id)
	equal(8200, id, "map")
	return maps
end
function player:addItem(id, count, canDropOnMap)
	equal(8200, id, "map")
	if full then
		equal(false, canDropOnMap, "never drop replacements on the floor")
		return nil
	end
	maps = maps + (count or 1)
	return true
end
function player:removeItem(id, count, subType, ignoreEquipped, ignoreStoreInbox)
	if equipped and ignoreEquipped then return false end
	if self:getItemCount(id) < count then return false end
	maps = maps - count
	return true
end
function player:addExperience(amount, show)
	assert(show and amount > 0, "only show a positive bonus")
	experience = experience + amount
end
function player:getPosition() return position end
function player:sendTextMessage(_, text) answer = text end
function Position(x, y, z)
	return { x = x, y = y, z = z, getDistance = function(self, other)
		return math.max(math.abs(self.x - other.x), math.abs(self.y - other.y), math.abs(self.z - other.z))
	end }
end

local function noop() end
Game = { createNpcType = function() return { register = noop } end }
KeywordHandler = { new = function() return { addKeyword = noop, addAliasKeyword = noop } end }
FocusModule = { new = noop }
Npc, StdModule = {}, {}
CALLBACK_MESSAGE_DEFAULT = "talk"
NpcHandler = { new = function()
	return {
		setCallback = function(_, kind, callback) if kind == CALLBACK_MESSAGE_DEFAULT then talk = callback end end,
		getTopic = function() return topic end,
		setTopic = function(_, _, value) topic = value end,
		say = function(_, text) answer = text end,
		setMessage = noop,
		addModule = noop,
	}
end }
function Action()
	return {
		id = function(self, id) self.itemId = id end,
		register = function(self) action = self end,
	}
end

dofile("data/libs/functions/tables.lua")
dofile("data/npclib/npc.lua")
dofile(root .. "lib/core/storages.lua")
dofile(root .. "lib/functions/players.lua")
dofile(root .. "npc/julius.lua")
local quest = Storage.Quest.U8_4.BloodBrothers
local mission = dofile(root .. "lib/core/quests/catalog/046_blood_brothers.lua").missions[4]
equal(quest.Mission04, mission.storageId, "mission storage")
equal(1, mission.startValue, "start")
equal(2, mission.endValue, "end")
dofile(root .. "scripts/quests/blood_brothers_quest/actions_julius_map.lua")
equal(8200, action.itemId, "registered item")

local function say(message)
	answer = nil
	talk({}, player, 0, message)
	return answer
end
local function start()
	values = { [quest.QuestLine] = 1, [quest.Mission03] = 3 }
	maps, experience, topic = 0, 0, 0
	say("mission")
	say("yes")
	equal(1, maps, "Julius gives a map")
	equal(1, values[quest.Mission04], "mapping started")
end
local function report()
	equal("Are you back with a useful map of Vengoth?", say("mission"), "report")
	return say("yes")
end
local function use(pos)
	position, answer = pos, nil
	assert(action.onUse(player, { itemid = 8200 }))
	return answer
end
local places = {
	Position(32949, 31521, 7), Position(32941, 31495, 7), Position(32913, 31491, 7),
	Position(32904, 31471, 7), Position(32884, 31501, 7), Position(32933, 31563, 4),
	Position(32964, 31497, 6), Position(32953, 31488, 6),
}
local function progress(count)
	assert(mission.states[1](player):find(count .. "/8", 1, true), "quest log should show " .. count .. "/8")
end

local nothing = "There is nothing remarkable here."
values, maps = { [quest.VengothAccess] = 1 }, 0
say("map")
equal(0, maps, "no replacement before the mission")
equal(nothing, use(places[1]), "free access alone")
start()
progress(0)
equal(nothing, use(Position(32945, 31521, 7)), "four west")
equal(nothing, use(Position(32949, 31525, 7)), "four south")
equal(nothing, use(Position(32949, 31521, 6)), "wrong floor")
progress(0)
equal("You mark the bottomless pit on the map.", use(Position(32952, 31518, 7)), "three diagonally")
progress(1)

start()
for i, place in ipairs(places) do
	assert(use(place):find("You mark the ", 1, true), "place " .. i)
	equal("You have already marked this place.", use(place), "repeat " .. i)
	progress(i)
end
equal(1, maps, "marking keeps the map")

local function refused(reason, remaining)
	assert(report():find(reason, 1, true), "missing " .. reason)
	equal(remaining, maps, "no map taken")
	equal(0, experience, "no reward")
	equal(1, values[quest.Mission04], "still mapping")
end
start()
maps = 0
refused("lost", 0)
full = true
say("map")
equal(0, maps, "no room for the replacement")
full = false
say("map")
equal(1, maps, "replacement before the first mark")
for i = 1, 4 do use(places[i]) end
use(places[7]) -- The garden is not the entrance.
refused("castle entrance", 1)
start()
use(places[8])
for i = 1, 3 do use(places[i]) end
refused("five", 1)
use(places[4])
equipped = true
refused("backpack", 1)
equipped = false
maps = 0
refused("lost", 0)
say("lost map")
equal(1, maps, "replacement")
say("map")
equal(1, maps, "no spare")
progress(5)
say("mission")
say("no")
say("yes")
equal(1, maps, "cancelled report")
equal("Well done, you even marked five places! Come back later and ask me about your next mission. I have to think.", report(), "minimum")
equal(0, maps, "map handed in")
equal(0, experience, "no bonus at five")
equal(2, values[quest.Mission04], "finished")
equal("You have mapped Vengoth and reported back to Julius.", mission.states[2], "completed log")
assert(say("mission"):find("think"), "Julius is still thinking")
say("map")
equal(0, maps, "no replacement after completion")
equal(nothing, use(places[5]), "no more marks")

for extra, word in ipairs({ "six", "seven", "eight" }) do
	start()
	use(places[8])
	for i = 1, 4 + extra do use(places[i]) end
	maps = 2
	equal("Well done, you even marked " .. word .. " places! I'll grant you a little bonus for that. Come back later and ask me about your next mission. I have to think.", report(), word)
	say("yes")
	equal(1, maps, "only one map taken")
	equal(2500 * extra, experience, "one bonus for " .. word)
	equal(2, values[quest.Mission04], "finished with " .. word)
end
print("blood brothers: ok")
