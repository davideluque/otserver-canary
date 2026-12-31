-- Ardora: keeps a player's hotkeys and other choices, so they are the same on every device, and shows their unjustified kills. docs/ardora/canary-profile.md has the messages.
-- The client asks first, always; whoever doesn't ask hears nothing of this. The character is the one that is logged in, never one that the client names.
local MESSAGE = 70 -- our number inside the 0x32 message
local GREATEST = 3500 -- bytes; the server closes a connection that sends more than 4096 at once
local EFFORT, SECONDS, ASKING = 20, 10, 5 -- a player may do this much in this time: a save counts 1, asking for everything 5
local PARTS = { "hotkeys", "preset1", "preset2", "preset3", "preset4", "preset5", "phrases", "markers1", "markers2", "markers3", "markers4", "fight", "letters", "loot" }

local known = {}
for _, part in ipairs(PARTS) do
	known[part] = true
end
local asked, effort, saved = {}, {}, {}

-- Another device can take over a character that is still in the game, without a login event. Each connection has its own login time.
local function listens(player)
	return asked[player:getGuid()] == player:getLastLoginSaved()
end

local function answer(player, text)
	-- Not Player.sendExtendedOpcode: that one answers only clients that call themselves OTClient
	local message = NetworkMessage()
	message:addByte(0x32)
	message:addByte(MESSAGE)
	message:addString(text)
	message:sendToPlayer(player)
	message:delete()
end

local function tooMuch(player, cost)
	local now, mine = os.time(), effort[player:getGuid()]
	if not mine or now >= mine.start + SECONDS or now < mine.start then
		mine = { start = now, used = 0 }
		effort[player:getGuid()] = mine
	end
	mine.used = mine.used + cost
	return mine.used > EFFORT
end

-- Seconds that the food still lasts. From 1200 on nothing more can be eaten (data/scripts/actions/items/foods.lua); in Tibia a character is hungry while it can still eat.
local function sayFood(player)
	local food = player:getCondition(CONDITION_REGENERATION, CONDITIONID_DEFAULT)
	answer(player, "food " .. (food and math.floor(food:getTicks() / 1000) or 0))
end

-- Which parts there are, asked once: a part that isn't there would cost a query each time. Nothing at all when the database can't be read.
local function partsOf(player)
	local guid = player:getGuid()
	if not saved[guid] then
		local works = db.storeQuery("SELECT 1")
		if not works then
			return nil
		end
		Result.free(works)
		saved[guid] = {}
		for _, part in ipairs(player:kv():scoped("choices"):keys()) do
			saved[guid][part] = true
		end
	end
	return saved[guid]
end

-- Number and text; 0 for a part that isn't there, nothing when it can't be read
local function load(player, part)
	local parts = partsOf(player)
	if parts and not parts[part] then
		return 0, ""
	end
	local number, text = tostring(parts and player:kv():scoped("choices"):get(part)):match("^(%d+) (.*)$")
	return number and tonumber(number), text
end

-- "<all|except|only> never <item numbers> only <item numbers>": the loot button takes everything, everything but the first list, or only the second.
-- Returns the first word and both lists, or nothing when it isn't such a text
local function lootLists(text)
	local mode, never, only = text:match("^(%l+) never([ %d]*) only([ %d]*)$")
	if mode ~= "all" and mode ~= "except" and mode ~= "only" then
		return nil
	end
	local count = 0
	local function numbers(list)
		local ids, seen = {}, {}
		for number in list:gmatch(" (%d+)") do
			local id = tonumber(number)
			count = count + 1
			if id < 1 or id > 65535 or seen[id] or count > 500 then
				return nil
			end
			seen[id] = true
			ids[#ids + 1] = id
		end
		return list:gsub(" %d+", "") == "" and ids or nil
	end
	never, only = numbers(never), numbers(only)
	if never and only then
		return mode, never, only
	end
end

local function useLootLists(player, text)
	local mode, never, only = lootLists(text)
	if mode then
		player:setLootList(mode == "only", mode == "only" and only or mode == "except" and never or {})
	end
end

local function sendAll(player)
	local found = {}
	for _, part in ipairs(PARTS) do
		local number, text = load(player, part)
		if not number then
			return -- "you have nothing" would make the client send an old copy
		elseif number > 0 then
			found[#found + 1] = string.format("part %s %.0f %s", part, number, text)
			if part == "loot" then
				useLootLists(player, text)
			end
		end
	end
	asked[player:getGuid()] = player:getLastLoginSaved()
	for _, text in ipairs(found) do
		answer(player, text)
	end
	sayFood(player)
	answer(player, "can loot-nearby") -- the message 0x8F of an 8.60 client
	answer(player, "can loot-list") -- the part "loot"
	answer(player, "can items") -- the server itself answers "items", see ProtocolGame::sendItemCounts
	answer(player, "can kills")
	answer(player, "end " .. player:getVocation():getBaseId())
end

local function save(player, part, base, text)
	if tooMuch(player, 1) then
		return "refused " .. part .. " wait"
	elseif not known[part] then
		return "refused " .. part .. " name"
	elseif #text > GREATEST then
		return "refused " .. part .. " size"
	elseif text:find("[^\32-\126]") then
		return "refused " .. part .. " text"
	elseif part == "loot" and not lootLists(text) then
		return "refused " .. part .. " text"
	end
	local number, current = load(player, part)
	if not number then
		return "refused " .. part .. " wait"
	elseif tonumber(base) ~= number then
		return string.format("part %s %.0f %s", part, number, current) -- another device was faster
	end
	-- The clock in thousandths of a second. The limit above keeps it from running ahead, so after a crash no number comes twice
	number = math.max(os.time() * 1000, number + 1)
	player:kv():scoped("choices"):set(part, string.format("%.0f %s", number, text))
	partsOf(player)[part] = true
	if part == "loot" then
		useLootLists(player, text)
	end
	return string.format("saved %s %.0f", part, number)
end

-- "kills <skull> <seconds> <day> <limit> <week> <limit> <month> <limit> <days of a red skull> <days of a black one>", then ";<seconds ago>:<name>" for each kill
local function kills(player)
	local mine = player:getFrags()
	local numbers = { "kills", mine.skull, mine.seconds }
	for _, span in ipairs(mine.spans) do
		numbers[#numbers + 1] = span.count
		numbers[#numbers + 1] = span.limit
	end
	numbers[#numbers + 1] = configManager.getNumber(configKeys.RED_SKULL_DURATION)
	numbers[#numbers + 1] = configManager.getNumber(configKeys.BLACK_SKULL_DURATION)
	local text = table.concat(numbers, " ")
	for _, kill in ipairs(mine.kills) do
		local more = string.format(";%d:%s", kill.ago, kill.name)
		if #text + #more > GREATEST then
			break
		end
		text = text .. more
	end
	return text
end

local choices = CreatureEvent("PlayerChoices")

function choices.onExtendedOpcode(player, message, text)
	if message ~= MESSAGE then
		return
	end
	if text == "get" then
		if not tooMuch(player, ASKING) then
			sendAll(player)
		end
		return
	end
	if text == "kills" then
		answer(player, tooMuch(player, 1) and "kills later" or kills(player))
		return
	end
	local part, number, value = text:match("^put (%S+) (%d+) (.*)$")
	if part then
		answer(player, save(player, part, number, value))
	end
end

choices:register()

local login = CreatureEvent("PlayerChoicesLogin")

function login.onLogin(player)
	player:registerEvent("PlayerChoices")
	return true
end

login:register()

-- The Oracle or a promotion: the first hotkeys depend on the vocation, and 8.60 tells the client nothing about it
ArdoraSetVocation = ArdoraSetVocation or Player.setVocation -- kept once, also when the scripts are loaded again
function Player.setVocation(self, ...)
	local result = ArdoraSetVocation(self, ...)
	if listens(self) then
		answer(self, "vocation " .. self:getVocation():getBaseId())
	end
	return result
end

-- 8.60 has no hungry icon. The client counts down by itself, so a meal is all it has to hear of
ArdoraFeed = ArdoraFeed or Player.feed
function Player.feed(self, ...)
	local result = ArdoraFeed(self, ...)
	if listens(self) then
		sayFood(self)
	end
	return result
end
