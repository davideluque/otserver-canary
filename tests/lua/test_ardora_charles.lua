-- Run from the repository root with luajit. Charles in Port Hope, with Canary's own keyword handler.
local function equal(expected, actual, what)
	assert(expected == actual, string.format("%s: expected %s, got %s", what, tostring(expected), tostring(actual)))
end

local answer, trip, paid, topic, callback, keywords
Position = function(x, y, z) return { x = x, y = y, z = z } end
Player = function(player) return player end
MsgContains = function(message, word) return message:lower():find(word, 1, true) ~= nil end
Game = { createNpcType = function() return { register = function() end } end }
FocusModule = { new = function() end }
Storage = { Quest = {
	U11_80 = { TheSecretLibrary = { SmallIslands = { Questline = "library" } } },
	U8_4 = { InServiceOfYalahar = { SearoutesAroundYalahar = { PortHope = "port", TownsCounter = "towns" } } },
} }
StdModule = {
	kick = function() end,
	say = function(_, _, _, _, parameters) answer = parameters.text return true end,
	travel = function(_, _, _, _, parameters) trip = parameters.destination paid = parameters.cost return true end,
}
NpcHandler = { new = function()
	return {
		checkInteraction = function() return true end,
		getTopic = function() return topic end,
		setTopic = function(_, _, new) topic = new end,
		say = function(_, text) answer = text end,
		setMessage = function() end,
		addModule = function() end,
		setCallback = function(_, _, new) callback = new end,
	}
end }
dofile("data/npclib/npc_system/keyword_handler.lua")
local new = KeywordHandler.new
KeywordHandler.new = function(self) keywords = new(self) return keywords end
assert(loadstring(assert(io.open("data/libs/functions/string.lua"):read("*a"):match("string%.titleCase = function.-\nend\n"))))()

local values
local player = {
	getId = function() return 1 end,
	getStorageValue = function(_, key) return values[key] or -1 end,
	setStorageValue = function(_, key, value) values[key] = value end,
	removeMoney = function(_, price) paid = price return true end,
	teleportTo = function(_, position) trip = position end,
	getPosition = function() return { sendMagicEffect = function() end } end,
}
local function start(storage) -- a server start and a first "hi"
	values, topic = storage or {}, 0
	dofile("data-otservbr-global/npc/charles.lua")
end
local function say(message) -- as in NpcHandler:onSay
	answer, trip, paid = nil, nil, nil
	if not keywords:processMessage({}, player, message) then callback({}, player, 0, message) end
end

for _, town in ipairs({ "Edron", "Venore", "Ankrahmun", "Darashia", "Thais", "Liberty Bay", "Carlin" }) do
	start()
	say(town:lower())
	equal("Do you seek a passage to " .. town .. " for |TRAVELCOST|?", answer, "first request after a start")
	say("yes")
	assert(trip and paid, "passage to " .. town)
end

start()
say("yalahar")
equal("I'm sorry but I don't sail there.", answer, "Yalahar before the quest")
start({ port = 1 })
say("yalahar")
equal("Do you seek a passage to Yalahar for |TRAVELCOST|?", answer, "Yalahar with the quest")

start()
local known = #keywords:getRoot().children
for _ = 1, 5 do say("nonsense") end
equal(known, #keywords:getRoot().children, "unknown words add nothing")

math.random = function(low) return low end -- the lucky trip
for town, price in pairs({ thais = 100, edron = 90, ["liberty bay"] = 20, yalahar = 200 }) do
	start({ library = 1 })
	say("thais")
	say("shortcut")
	say("yes")
	equal(6, topic, "the shortcut is offered, and no earlier passage is taken")
	equal(nil, trip, "no trip yet")
	say(town)
	equal(price, paid, "shortcut to " .. town)
	assert(trip, "shortcut trip to " .. town)
end
print("charles: ok")
