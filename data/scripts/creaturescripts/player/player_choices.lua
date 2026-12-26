-- Ardora: keeps a player's hotkeys and other choices, so they are the same on every device. docs/ardora/canary-profile.md has the messages.
-- The client asks first, always; whoever doesn't ask hears nothing of this. The character is the one that is logged in, never one that the client names.
local MESSAGE = 70 -- our number inside the 0x32 message
local GREATEST = 3500 -- bytes; the server closes a connection that sends more than 4096 at once
local EFFORT, SECONDS, ASKING = 20, 10, 5 -- a player may do this much in this time: a save counts 1, asking for everything 5
local PARTS = { "hotkeys", "preset1", "preset2", "preset3", "preset4", "preset5", "phrases", "markers1", "markers2", "markers3", "markers4", "fight" }

local known = {}
for _, part in ipairs(PARTS) do
	known[part] = true
end
local asked, effort = {}, {}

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

-- Seconds that the food still lasts. Full is 1200 (data/scripts/actions/items/foods.lua); in Tibia a character is hungry while it can still eat.
local function sayFood(player)
	local food = player:getCondition(CONDITION_REGENERATION, CONDITIONID_DEFAULT)
	answer(player, "food " .. (food and math.floor(food:getTicks() / 1000) or 0))
end

local function load(player, part)
	local number, text = tostring(player:kv():scoped("choices"):get(part) or ""):match("^(%d+) (.*)$")
	return tonumber(number) or 0, text or ""
end

local function sendAll(player)
	asked[player:getGuid()] = true
	for _, part in ipairs(PARTS) do
		local number, text = load(player, part)
		if number > 0 then
			answer(player, string.format("part %s %d %s", part, number, text))
		end
	end
	sayFood(player)
	answer(player, "end " .. player:getVocation():getBaseId())
end

local function save(player, part, base, text)
	if tooMuch(player, 1) then
		return "refused " .. part .. " wait"
	elseif not known[part] then
		return "refused " .. part:sub(1, 20) .. " name"
	elseif #text > GREATEST then
		return "refused " .. part .. " size"
	elseif text:find("[^\32-\126]") then
		return "refused " .. part .. " text"
	end
	local number, current = load(player, part)
	if tonumber(base) ~= number then
		return string.format("part %s %d %s", part, number, current) -- another device was faster
	end
	number = math.max(os.time(), number + 1)
	player:kv():scoped("choices"):set(part, string.format("%d %s", number, text))
	return string.format("saved %s %d", part, number)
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
	local part, number, value = text:match("^put (%w+) (%d+) (.*)$")
	if part then
		answer(player, save(player, part, number, value))
	end
end

choices:register()

local login = CreatureEvent("PlayerChoicesLogin")

function login.onLogin(player)
	asked[player:getGuid()] = nil -- perhaps another client this time
	player:registerEvent("PlayerChoices")
	return true
end

login:register()

-- The Oracle or a promotion: the first hotkeys depend on the vocation, and 8.60 tells the client nothing about it
ArdoraSetVocation = ArdoraSetVocation or Player.setVocation -- kept once, also when the scripts are loaded again
function Player.setVocation(self, ...)
	local result = ArdoraSetVocation(self, ...)
	if asked[self:getGuid()] then
		answer(self, "vocation " .. self:getVocation():getBaseId())
	end
	return result
end

-- 8.60 has no hungry icon. The client counts down by itself, so a meal is all it has to hear of
ArdoraFeed = ArdoraFeed or Player.feed
function Player.feed(self, ...)
	local result = ArdoraFeed(self, ...)
	if asked[self:getGuid()] then
		sayFood(self)
	end
	return result
end
