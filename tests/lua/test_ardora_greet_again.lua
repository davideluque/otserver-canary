-- Run from the repository root with luajit. Keep the NPC's conversation across a lost tab.
Npc = {}
Player = function(player) return player end
Storage = { Quest = {} }
TALKTYPE_SAY, TALKTYPE_PRIVATE_PN = 1, 2
dofile("data/npclib/npc.lua")
dofile("data/npclib/npc_system/keyword_handler.lua")
dofile("data/npclib/npc_system/npc_handler.lua")
dofile("data/npclib/npc_system/modules.lua")
dofile("data/npclib/npc_system/custom_modules.lua")

local pending, stopped, serial = {}, {}, 0
function addEvent(fn, delay, npcId, target, message)
	serial = serial + 1
	pending[serial] = fn == SayEvent and message or target
	return serial
end
function stopEvent(id)
	if id then pending[id], stopped[id] = nil, true end
end

local player = {
	uid = 1,
	getId = function() return 1 end,
	getName = function() return "Ada" end,
	getPosition = function() return {} end,
}
local npc = {
	uid = 10,
	getId = function() return 10 end,
	getName = function() return "Guide" end,
	isInTalkRange = function(self) return not self.far end,
	isInteractingWithPlayer = function(self) return self.open end,
	setPlayerInteraction = function(self) self.open = true end,
	removePlayerInteraction = function(self) self.open = false end,
	isMerchant = function() return true end,
	openShopWindow = function(self) self.shop = true end,
	closeShopWindow = function(self) self.shop = false end,
	sayWithDelay = Npc.sayWithDelay,
}
local keywords = KeywordHandler:new()
local handler = NpcHandler:new(keywords)
local function say(message, channel)
	local before = serial
	handler:onSay(npc, player, channel or TALKTYPE_SAY, message)
	if serial > before then return pending[serial] end
end

local calls, refuse = 0, false
handler:setCallback(CALLBACK_GREET, function()
	calls = calls + 1
	if refuse then
		handler:say("Go away.", npc, player)
		return false
	end
	return true
end)
handler:addModule(FocusModule:new(), "Guide", true, true, true)
local greeting = "Greetings, Ada."
assert(say("hi") == greeting and calls == 1 and npc.open, "first greeting")
local first = handler:getEventSay(1)
local branch = keywords:addKeyword({ "mission" }, function()
	handler:setTopic(1, 7)
	handler:say({ "Wait.", "Listen." }, npc, player)
	return true
end)
branch:addChildKeyword({ "" }, function() error("old branch answered") end)
say("mission", TALKTYPE_PRIVATE_PN)
local delayed = handler:getEventDelayedSay(1)
local other = addEvent(SayEvent, 1000, 10, 2, "Other player")
handler:setEventSay(2, other)
assert(say("HI") == greeting, "a second hi aloud should greet again")
assert(calls == 2 and npc.open and handler:getTopic(1) == 0)
assert(not pending[first] and not pending[delayed[1].event] and not pending[delayed[2].event] and pending[other])
say("mission", TALKTYPE_PRIVATE_PN)
assert(say("hello", TALKTYPE_PRIVATE_PN) == greeting and calls == 3, "private greeting before an old reply")
assert(say("trade", TALKTYPE_PRIVATE_PN) and npc.shop, "private trade")

handler:setTopic(1, 8)
handler:setCallback(CALLBACK_MESSAGE_DEFAULT, function() error("unexpected default reply") end)
for _, message in ipairs({ "mission", "trade", "bye", "this is chatter" }) do
	assert(not say(message) and handler:getTopic(1) == 8 and npc.open, message)
end
npc.far = true
assert(not say("hi") and handler:getTopic(1) == 8)
npc.far = false
refuse = true
assert(say("hello", TALKTYPE_PRIVATE_PN) == "Go away." and calls == 4, "refusal only once")
assert(npc.shop and handler:getTopic(1) == 0)
assert(say("bye", TALKTYPE_PRIVATE_PN) == "Good bye, Ada." and not npc.open and not npc.shop)

-- The standard matcher accepts a whole greeting word in a sentence.
refuse = false
assert(say("say hello there") == greeting and say("say hello there") == greeting and calls == 6)

-- A royal greeting has its own keyword and follow-up, without a FocusModule.
keywords = KeywordHandler:new()
handler = NpcHandler:new(keywords)
npc.open = false
NpcDialogProfessionByName = { guide = "king" }
local royal = keywords:addGreetKeyword({ "hail king" }, { npcHandler = handler, text = "Welcome, |PLAYERNAME|." })
royal:addChildKeyword({ "yes" }, function()
	handler:say("My subject.", npc, player)
	return true
end)
keywords:addAliasKeyword({ "salutations king" })
assert(say("hail king") == "Welcome, Ada." and not say("hello"))
assert(say("hi") == "Welcome, Ada." and say("salutations king") == "Welcome, Ada.")
assert(say("hail king") == "Welcome, Ada." and say("yes", TALKTYPE_PRIVATE_PN) == "My subject.")

local customCalls = 0
local function custom()
	customCalls = customCalls + 1
	if customCalls > 1 then
		handler:say("No.", npc, player)
		return false
	end
	handler:say("Welcome back.", npc, player)
	handler:setTopic(1, 3)
	return true
end
keywords:addCustomGreetKeyword({ "hi maryza" }, custom, { npcHandler = handler })
handler:setCallback(CALLBACK_GREET, custom)
handler:addModule(FocusModule:new(), "Guide", true, true, true)
assert(say("hi maryza") == "Welcome back." and handler:getTopic(1) == 3)
assert(say("hi maryza", TALKTYPE_PRIVATE_PN) == "No." and customCalls == 2, "no fallback to hi after refusal")

-- An NPC that turns somebody away hears nothing more, says all it had to say, and closes an open talk.
keywords = KeywordHandler:new()
handler = NpcHandler:new(keywords)
npc.open, npc.shop = false, false
NpcDialogProfessionByName = nil
local welcome, heard = false, 0
local function guard()
	if welcome then return true end
	handler:say({ "Hahahaha!", "Humans, how cute." }, npc, player)
	return handler:refuse(npc, player)
end
handler:setCallback(CALLBACK_GREET, guard)
handler:setCallback(CALLBACK_MESSAGE_DEFAULT, function()
	if npc.open then heard = heard + 1 end
	return true
end)
keywords:addCustomGreetKeyword({ "djanni'hah" }, guard, { npcHandler = handler })
handler:addModule(FocusModule:new(), "Guide", true, true, true)
local function turnedAway(word)
	say(word)
	local parts = handler:getEventDelayedSay(1)
	assert(#parts == 2 and not stopped[parts[1].event] and not stopped[parts[2].event], word .. ": both sentences come")
	assert(not npc.open, word .. ": no conversation")
	say("mission", TALKTYPE_PRIVATE_PN)
	assert(heard == 0, word .. ": nothing more is heard")
end
turnedAway("hi")
turnedAway("djanni'hah")
welcome = true
say("hi")
assert(npc.open and say("mission", TALKTYPE_PRIVATE_PN) == nil and heard == 1, "welcome again")
say("trade", TALKTYPE_PRIVATE_PN)
assert(npc.shop, "shop open")
welcome, heard = false, 0
turnedAway("hi")
assert(not npc.shop, "the shop closes too")

-- The second sentence is for one player. Once that player is gone, nobody else hears it.
local late, spoken = nil, 0
function addEvent(fn, _, ...)
	late = { fn, ... }
	return 1
end
local speaker = { sayWithDelay = Npc.sayWithDelay, say = function() spoken = spoken + 1 end, getPosition = function() return {} end }
Npc = function() return speaker end
local online = true
Player = function() return online and player or nil end
local function speak(target)
	speaker:sayWithDelay(10, "Humans, how cute.", TALKTYPE_SAY, 1000, {}, target)
	late[1](unpack(late, 2, 6))
end
speak(1)
assert(spoken == 1, "the player hears it")
online = false
speak(1)
assert(spoken == 1, "nobody hears it for a player who left")
speak(nil)
assert(spoken == 2, "words for everybody are still said")
print("greet again: ok")
