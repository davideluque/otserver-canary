-- Ardora: talks to the banker without a server. Changing coins never changes the total, and the guild bank understands amounts.
unpack = unpack or table.unpack
Npc, Bank, Game = {}, {}, {}
ITEM_GOLD_COIN, ITEM_PLATINUM_COIN, ITEM_CRYSTAL_COIN = 3031, 3035, 3043
local worth = { [3031] = 1, [3035] = 100, [3043] = 10000 }
function isNumber(value) return type(value) == "number" end
function MsgContains(message, word) return message:lower():find(word, 1, true) ~= nil end
MsgFind = MsgContains
local source = io.open("data/libs/functions/functions.lua"):read("*a")
for _, name in ipairs({ "getMoneyCount", "isValidMoney" }) do
	assert(loadstring(assert(source:match("\nfunction " .. name .. ".-\nend\n"))))()
end

local coins, bank
local player = {}
function player.removeItem(_, id, count)
	assert(count >= 1 and count < 2 ^ 32, "an amount the engine cannot hold: " .. count)
	if (coins[id] or 0) < count then return false end
	coins[id] = coins[id] - count
	return true
end
function player.addItem(_, id, count) coins[id] = (coins[id] or 0) + count end
function player.getGuild() return { getName = function() return "Guild" end } end
function Player() return player end
function Bank.hasBalance(_, amount) return bank >= amount end

local topic, said = 0, ""
local handler = {
	getTopic = function() return topic end,
	setTopic = function(_, _, value) topic = value end,
	say = function(_, text) said = text end,
}
dofile("data/npclib/npc_system/bank_system.lua")
local creature = { getId = function() return 1 end }
local function talk(parse, ...)
	topic = 0
	for _, message in ipairs({ ... }) do
		if parse == "guild" then Npc:parseGuildBank(message, nil, creature, 1, handler) else Npc:parseBank(message, nil, creature, handler) end
	end
end
local function total()
	local sum = 0
	for id, count in pairs(coins) do sum = sum + count * worth[id] end
	return sum
end

local ways = { { "change gold" }, { "change platinum", "gold" }, { "change platinum", "crystal" }, { "change crystal" } }
for _, way in ipairs(ways) do
	for _, amount in ipairs({ "0", "0.5", "1", "3", "99", "100", "42949673", "42949672", "4294967295", "99999999999999999999" }) do
		coins = { [3031] = 1000, [3035] = 1000, [3043] = 10 }
		local before = total()
		local words = { unpack(way) }
		words[#words + 1] = amount
		words[#words + 1] = "yes"
		talk("player", unpack(words))
		assert(total() == before, ("%s with %s: %d became %d"):format(way[1], amount, before, total()))
	end
end
coins = { [3031] = 300 }
talk("player", "change gold", "3", "yes")
assert(coins[3031] == 0 and coins[3035] == 3, "a normal change still works")

bank = 500
talk("guild", "guild deposit 100")
assert(topic == 123 and said:find("100 gold", 1, true), "enough money: asks to confirm")
talk("guild", "guild deposit 900")
assert(topic == 0 and said:find("not have enough", 1, true), "too little money: refused")
print("bank: ok")
