-- Ardora: the kill list. The counts, their limits and what a player and a client get to see.
local now, dialog, sent, queries, scripts = 10000000, nil, {}, 0, {}
os.time = function() return now end
SKULL_NONE, SKULL_WHITE, SKULL_RED, SKULL_BLACK = 0, 3, 4, 5
configKeys = { DAY_KILLS_TO_RED = 3, WEEK_KILLS_TO_RED = 5, MONTH_KILLS_TO_RED = 10, RED_SKULL_DURATION = 1, BLACK_SKULL_DURATION = 33 }
configManager = { getNumber = function(key) return key == 33 and 3 or key end }
function getPlayerNameById(guid)
	queries = queries + 1
	return ({ "Kelvar Swift", "Bram Holt", "Mira Fenn" })[guid] or false
end
Player = { setVocation = function() end, feed = function() end }
Player.__index = Player
function TalkAction(words) local action = { setDescription = function() end, groupType = function() end, register = function() end } scripts[words] = action return action end
function CreatureEvent(name) local event = { register = function() end } scripts[name] = event return event end
function NetworkMessage()
	local bytes = {}
	return {
		addByte = function(_, byte) bytes[#bytes + 1] = byte end,
		addString = function(_, text) bytes[#bytes + 1] = text end,
		sendToPlayer = function() assert(bytes[1] == 0x32 and bytes[2] == 70) sent[#sent + 1] = bytes[3] end,
		delete = function() end,
	}
end
dofile("data/libs/functions/frags.lua")
dofile("data/scripts/talkactions/player/frags.lua")
dofile("data/scripts/creaturescripts/player/player_choices.lua")

local HOUR, DAY = 3600, 86400
local function character(guid, skull, left, kills)
	return setmetatable({
		getGuid = function() return guid end,
		getSkull = function() return skull end,
		getSkullTime = function() return left end,
		getKills = function()
			local list = {}
			for index, kill in ipairs(kills) do list[index] = { kill[1], now - kill[2], true } end
			return list
		end,
		showTextDialog = function(_, _, text) dialog = text end,
	}, Player)
end
local function equal(expected, got, what) if expected ~= got then error(string.format("%s\nexpected: %s\ngot:      %s", what, tostring(expected), tostring(got)), 2) end end
local function ask(player) sent = {} scripts.PlayerChoices.onExtendedOpcode(player, 70, "kills") return table.concat(sent, "|") end
local function type(player) scripts["!frags"].onSay(player, "!frags", "") return dialog end

local nobody = character(1, SKULL_NONE, 0, {})
equal("kills 0 0 0 3 0 5 0 10 1 3", ask(nobody), "no kills")
assert(type(nobody):find("Last 24 hours: 0 of 3\nLast 7 days: 0 of 5\nLast 30 days: 0 of 10\n", 1, true), dialog)

local red = character(2, SKULL_RED, 80100, { { 3, 900000 }, { 1, 7000 }, { 2, 4000 }, { 1, 300 } })
equal("kills 4 80100 3 3 3 5 4 10 1 3;300:Kelvar Swift;4000:Bram Holt;7000:Kelvar Swift;900000:Mira Fenn", ask(red), "the example in the docs")
equal(3, queries, "a name is looked up once")
local text = type(red)
assert(text:find("Last 24 hours: 3 of 3, the next one runs out in 22 h 4 min", 1, true), text)
assert(text:find("Your red skull lasts another 22 h 15 min.", 1, true), text)
assert(text:find("red skull for 1 day, twice as many a black skull for 3 days", 1, true), text)
assert(text:find("Mira Fenn, 10 d 10 h ago", 1, true), text)

equal("kills 0 0 1 3 1 5 1 10 1 3;86400:Bram Holt", ask(character(3, 0, 0, { { 2, DAY } })), "the last second of a day still counts, as in the program")
equal("kills 0 0 0 3 1 5 1 10 1 3;86401:Bram Holt", ask(character(4, 0, 0, { { 2, DAY + 1 } })), "one later it doesn't")
equal("kills 0 0 0 3 0 5 0 10 1 3", ask(character(5, 0, 0, { { 2, 30 * DAY + 1 } })), "after 30 days a kill is gone from the list")
equal("kills 3 0 0 3 0 5 0 10 1 3", ask(character(6, SKULL_WHITE, 55, {})), "a white skull has no time here")
equal("kills 0 0 1 3 1 5 1 10 1 3;0:a deleted character", ask(character(7, 0, 0, { { 9, 0 } })), "the victim was deleted")

local many = {}
for index = 1, 300 do many[index] = { 1, index * HOUR } end
local answer = ask(character(8, SKULL_BLACK, 5, many))
assert(#answer <= 3500, "never more than one message holds")
equal(100, select(2, answer:gsub(";", ";")), "at most 100 kills")
text = type(character(9, SKULL_BLACK, 5, many))
assert(#text < 2000 and text:find("and 280 more", 1, true), text)
assert(type(character(11, SKULL_RED, 0, {})):find("Your red skull lasts until your fight is over.", 1, true), dialog)
assert(type(character(12, 0, 0, { { 2, DAY } })):find("Last 24 hours: 1 of 3, the next one runs out in 0 h 1 min", 1, true), dialog)

local curious = character(10, 0, 0, {})
for _ = 1, 20 do equal("kills 0 0 0 3 0 5 0 10 1 3", ask(curious), "20 in 10 seconds") end
equal("kills later", ask(curious), "then a word instead of silence")
now = now + 10
equal("kills 0 0 0 3 0 5 0 10 1 3", ask(curious), "and later it works again")
print("ok")
