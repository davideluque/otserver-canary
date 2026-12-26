-- Ardora: a player's hotkeys and other choices, kept by the server. Two devices, one character: nothing older ever replaces something newer.
local stores, sent, now, registered, script = {}, {}, 1000, {}, {}
os.time = function() return now end
CONDITION_REGENERATION, CONDITIONID_DEFAULT = 32768, -1
VOCATION_KNIGHT = { getBaseId = function() return 4 end }

local function scope(path)
	return {
		scoped = function(_, name) return scope(path .. "." .. name) end,
		get = function(_, key) return stores[path .. "." .. key] end,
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
equal("1 food 0|1 end 0", says(anna, "get"), "nothing saved yet, no vocation yet")
equal("1 saved hotkeys 1000", says(anna, "put hotkeys 0 {\"a\": [1, 2]}"), "the first save")
equal("1 part hotkeys 1000 {\"a\": [1, 2]}|1 food 0|1 end 0", says(anna, "get"), "what was saved comes back, spaces too")
equal("2 food 0|2 end 0", says(bert, "get"), "nobody gets the choices of another character")

now = 1020
equal("1 saved hotkeys 1020", says(anna, "put hotkeys 1000 new"), "a later save")
equal("1 part hotkeys 1020 new", says(anna, "put hotkeys 1000 old"), "another device with an old number changes nothing and gets the new one")
equal("1 saved hotkeys 1021", says(anna, "put hotkeys 1020 newer"), "two saves in one second have two numbers")
now = 900
equal("1 saved hotkeys 1022", says(anna, "put hotkeys 1021 newest"), "a clock that was set back never gives an older number")
equal("1 part fight 0 ", says(anna, "put fight 77 x"), "after an old backup: the server says that it has nothing")
equal("1 saved fight 900", says(anna, "put fight 0 "), "an empty choice is a choice")

now = 2000
equal("1 refused shoes name", says(anna, "put shoes 0 x"), "only the agreed names")
equal("1 refused preset6 name", says(anna, "put preset6 0 x"), "five presets")
equal("1 saved preset5 2000", says(anna, "put preset5 0 " .. ("x"):rep(3500)), "the greatest size")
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
local parts = { "hotkeys", "preset1", "preset2", "preset3", "preset4", "preset5", "phrases", "markers1", "markers2", "markers3", "markers4", "fight" }
says(bert, "get")
for _, part in ipairs(parts) do equal("2 saved " .. part .. " 3000", says(bert, "put " .. part .. " 0 x"), "a new player's client sends all parts at once") end
local refused
for _ = 1, 30 do refused = says(bert, "put fight 1 x") end
equal("2 refused fight wait", refused, "too many at once")
equal("", says(bert, "get"), "asking too often gets no answer")
equal("1 saved phrases 3000", says(anna, "put phrases 0 x"), "one player's flood doesn't stop another")
now = 3010
equal("2 saved fight 3010", says(bert, "put fight 3000 y"), "ten seconds later it goes on")

sent = {}
equal(true, anna:feed(180), "eating works as before")
equal("1 food 180", table.concat(sent, "|"), "a meal: the seconds that the food lasts")
now = 3020
assert(says(anna, "get"):find("|1 food 180|1 end 0", 1, true), "asking tells it too")
sent = {}
character(3):feed(60)
equal(0, #sent, "a client that never asked hears nothing of food")

sent = {}
anna:setVocation(VOCATION_KNIGHT)
equal("1 vocation 4", table.concat(sent, "|"), "the Oracle's choice reaches a client that asked")
script.PlayerChoicesLogin.onLogin(anna)
sent = {}
anna:setVocation(VOCATION_KNIGHT)
equal(0, #sent, "after a new login the client has to ask again")
print("player choices: ok")
