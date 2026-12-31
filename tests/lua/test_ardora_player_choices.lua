-- Ardora: a player's hotkeys and other choices, kept by the server. Two devices, one character: nothing older ever replaces something newer.
local stores, sent, now, registered, script = {}, {}, 1000, {}, {}
local queries, broken, unreadable = 0, false, false
db = { storeQuery = function() queries = queries + 1 return not broken and 7 end }
Result = { free = function(id) assert(id == 7) end }
os.time = function() return now end
CONDITION_REGENERATION, CONDITIONID_DEFAULT = 32768, -1
VOCATION_KNIGHT = { getBaseId = function() return 4 end }

local function scope(path)
	return {
		scoped = function(_, name) return scope(path .. "." .. name) end,
		get = function(_, key)
			assert(stores[path .. "." .. key], "asking for something that isn't there costs a query each time")
			return not unreadable and stores[path .. "." .. key] or nil
		end,
		keys = function()
			queries = queries + 1
			local found = {}
			for key in pairs(stores) do
				if key:sub(1, #path + 1) == path .. "." then found[#found + 1] = key:sub(#path + 2) end
			end
			return found
		end,
		set = function(_, key, value) stores[path .. "." .. key] = value end,
	}
end
Player = {}
Player.__index = Player
function Player.setVocation(self, vocation) self.vocation = vocation return true end
function Player.feed(self, seconds) self.food = (self.food or 0) + seconds return true end
function Player.getCondition(self, kind, id)
	assert(kind == CONDITION_REGENERATION and id == CONDITIONID_DEFAULT, "food, not a healing spell")
	return self.food and { getTicks = function() return self.food * 1000 + 999 end } or nil
end
local function character(guid)
	return setmetatable({
		vocation = { getBaseId = function() return 0 end },
		getGuid = function() return guid end,
		loggedIn = 500,
		getLastLoginSaved = function(self) return self.loggedIn end, -- another one for every connection
		kv = function() return scope("player." .. guid) end,
		getVocation = function(self) return self.vocation end,
		registerEvent = function(_, name) registered[name] = true end,
	}, Player)
end
function NetworkMessage()
	local bytes = {}
	return {
		addByte = function(_, byte) bytes[#bytes + 1] = byte end,
		addString = function(_, text) bytes[#bytes + 1] = text end,
		sendToPlayer = function(_, player)
			assert(bytes[1] == 0x32 and bytes[2] == 70, "only our own message")
			sent[#sent + 1] = player:getGuid() .. " " .. bytes[3]
		end,
		delete = function() end,
	}
end
function CreatureEvent(name) local event = { register = function() end } script[name] = event return event end
dofile("data/scripts/creaturescripts/player/player_choices.lua")

local function says(player, text, opcode)
	sent = {}
	script.PlayerChoices.onExtendedOpcode(player, opcode or 70, text)
	return table.concat(sent, "|")
end
local function equal(expected, got, what) assert(expected == got, string.format("%s: expected '%s', got '%s'", what, expected, got)) end
local anna, bert = character(1), character(2)
for _, player in ipairs({ anna, bert }) do assert(script.PlayerChoicesLogin.onLogin(player) == true) end
assert(registered.PlayerChoices, "the message reaches the script")

sent = {}
anna:setVocation({ getBaseId = function() return 0 end })
equal(0, #sent, "a client that never asked hears nothing")
equal("1 food 0|1 can loot-nearby|1 can loot-list|1 can items|1 can kills|1 end 0", says(anna, "get"), "nothing saved yet, no vocation yet")
equal("1 saved hotkeys 1000000", says(anna, "put hotkeys 0 {\"a\": [1, 2]}"), "the first save")
equal("1 part hotkeys 1000000 {\"a\": [1, 2]}|1 food 0|1 can loot-nearby|1 can loot-list|1 can items|1 can kills|1 end 0", says(anna, "get"), "what was saved comes back, spaces too")
equal("2 food 0|2 can loot-nearby|2 can loot-list|2 can items|2 can kills|2 end 0", says(bert, "get"), "nobody gets the choices of another character")

now = 1020
equal("1 saved hotkeys 1020000", says(anna, "put hotkeys 1000000 new"), "a later save")
equal("1 part hotkeys 1020000 new", says(anna, "put hotkeys 1000000 old"), "another device with an old number changes nothing and gets the new one")
equal("1 saved hotkeys 1020001", says(anna, "put hotkeys 1020000 newer"), "two saves in one second have two numbers")
now = 900
equal("1 saved hotkeys 1020002", says(anna, "put hotkeys 1020001 newest"), "a clock that was set back never gives an older number")
equal("1 part fight 0 ", says(anna, "put fight 77 x"), "after an old backup: the server says that it has nothing")
equal("1 saved fight 900000", says(anna, "put fight 0 "), "an empty choice is a choice")

now = 2000
equal("1 refused shoes name", says(anna, "put shoes 0 x"), "only the agreed names")
equal("1 refused preset_1 name", says(anna, "put preset_1 0 x"), "any wrong name gets an answer")
equal("1 refused preset6 name", says(anna, "put preset6 0 x"), "five presets")
equal("1 saved preset5 2000000", says(anna, "put preset5 0 " .. ("x"):rep(3500)), "the greatest size")
equal("1 refused preset4 size", says(anna, "put preset4 0 " .. ("x"):rep(3501)), "one byte more")
equal("1 refused phrases text", says(anna, "put phrases 0 caf\195\169"), "plain ASCII only")
equal("1 refused phrases text", says(anna, "put phrases 0 a\nb"), "no control characters")
for _, nonsense in ipairs({ "", "put", "put hotkeys", "put hotkeys x y", "put hotkeys -1 y", "delete hotkeys", "put hotkeys 99999999999999999999 y" }) do
	local before = stores["player.1.choices.hotkeys"]
	now = now + 20
	says(anna, nonsense)
	equal(before, stores["player.1.choices.hotkeys"], "nonsense changes nothing: " .. nonsense)
end
equal("", says(anna, "get", 1), "other numbers of this message aren't ours")

now = 3000
local parts = { "hotkeys", "preset1", "preset2", "preset3", "preset4", "preset5", "phrases", "markers1", "markers2", "markers3", "markers4", "fight", "letters" }
says(bert, "get")
for _, part in ipairs(parts) do equal("2 saved " .. part .. " 3000000", says(bert, "put " .. part .. " 0 x"), "a new player's client sends all parts at once") end
local refused
for _ = 1, 30 do refused = says(bert, "put fight 1 x") end
equal("2 refused fight wait", refused, "too many at once")
equal("", says(bert, "get"), "asking too often gets no answer")
equal("1 saved phrases 3000000", says(anna, "put phrases 0 x"), "one player's flood doesn't stop another")
now = 3010
equal("2 saved fight 3010000", says(bert, "put fight 3000000 y"), "ten seconds later it goes on")

sent = {}
equal(true, anna:feed(180), "eating works as before")
equal("1 food 180", table.concat(sent, "|"), "a meal: the seconds that the food lasts")
now = 3020
assert(says(anna, "get"):find("|1 food 180|1 can loot-nearby|1 can loot-list|1 can items|1 can kills|1 end 0", 1, true), "asking tells it too")
sent = {}
character(3):feed(60)
equal(0, #sent, "a client that never asked hears nothing of food")

sent = {}
anna:setVocation(VOCATION_KNIGHT)
equal("1 vocation 4", table.concat(sent, "|"), "the Oracle's choice reaches a client that asked")
anna.loggedIn = 501 -- another device took over, without a login event
sent = {}
anna:setVocation(VOCATION_KNIGHT)
equal(0, #sent, "after a new connection the client has to ask again")
anna:feed(1)
equal(0, #sent, "food neither")

now, queries = 5000, 0
local cleo = character(3)
says(cleo, "get")
says(cleo, "put hotkeys 0 mine")
says(cleo, "get")
equal(2, queries, "the database is asked once for each character, not for each part")
now = 5020
unreadable = true
equal("", says(cleo, "get"), "the database can't be read: no answer is better than 'you have nothing'")
equal("3 refused hotkeys wait", says(cleo, "put hotkeys 0 lost"), "and nothing is overwritten")
unreadable = false
equal("3 part hotkeys 5000000 mine|3 food 60|3 can loot-nearby|3 can loot-list|3 can items|3 can kills|3 end 0", (says(cleo, "get"):gsub("food 0", "food 60")), "what was there is still there")
broken = true
local dora = character(4)
equal("", says(dora, "get"), "no database at the first question either")
equal("4 refused fight wait", says(dora, "put fight 0 x"), "nor at the first save")
broken = false
equal("4 saved fight 5020000", says(dora, "put fight 0 x"), "and later it works")
now = 6000
local looter = character(5)
local lists = {}
function Player.setLootList(_, only, ids) lists[#lists + 1] = (only and "only" or "except") .. " " .. table.concat(ids, ",") return true end
says(looter, "get")
equal(0, #lists, "who has no list takes everything, as before")
equal("5 saved loot 6000000", says(looter, "put loot 0 except never 3031 2920 only 3035"), "never loot these")
equal("5 saved loot 6000001", says(looter, "put loot 6000000 only never 3031 only 3031 3035"), "only these; a number may be in both lists")
equal("5 saved loot 6000002", says(looter, "put loot 6000001 all never 3031 only 3035"), "everything, and both lists are kept")
equal("5 saved loot 6000003", says(looter, "put loot 6000002 only never 3031 only"), "an empty list")
equal("5 saved loot 6000004", says(looter, "put loot 6000003 except never only 3035"), "the other one empty")
equal("except 3031,2920|only 3031,3035|except |only |except ", table.concat(lists, "|"), "each counts at once")
now, lists = 6020, {}
says(looter, "put loot 6000002 all never only")
equal(0, #lists, "a device with an old number changes nothing")
for _, wrong in ipairs({ "", "all", "only 5", "some never only", "only never x only", "only never 0 only", "only never only 65536", "only never only 5 5", "only never 5 5 only", "only never only  5", "only never only 5 ", "only never5 only", "only never only5", "only only never", "only never only 5,6", "only never only -5", "only never only 1.5", "only never only 99999999999999999999" }) do
	now = now + 20
	equal("5 refused loot text", says(looter, "put loot 6000004 " .. wrong), "not a list: '" .. wrong .. "'")
end
local many = {}
for id = 1, 499 do many[id] = id end
local numbers = table.concat(many, " ")
equal("5 refused loot text", says(looter, "put loot 6000004 only never 1 2 only " .. numbers), "at most 500 in both together")
assert(says(looter, "put loot 6000004 only never 1 only " .. numbers):find("5 saved loot", 1, true), "500 fit")
now, lists = 9000, {}
assert(says(looter, "get"):find("5 part loot", 1, true), "it comes back with the other choices")
equal("only " .. table.concat(many, ","), table.concat(lists, "|"), "and counts again after a login")
stores["player.5.choices.loot"] = "7 rubbish"
now, lists = 9020, {}
assert(says(looter, "get"):find("5 end 0", 1, true))
equal(0, #lists, "a list that can't be read stops nothing")
print("player choices: ok")
