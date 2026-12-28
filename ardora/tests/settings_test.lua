-- Run from the repository root with luajit. Checks what a player would notice if it broke.
local function equal(expected, actual, what)
	if expected ~= actual then
		error(string.format("%s: expected %s, got %s", what, tostring(expected), tostring(actual)), 2)
	end
end

-- The pace: both sets are complete, and "fast" is the one in use.
local file = io.open("ardora/pace.lua"):read("*a")
local function set(name) return assert(loadstring((file:gsub('local use = "%w+"', 'local use = "' .. name .. '"', 1))))() end
local fast, classic = set("fast"), set("classic")
for _, pair in ipairs({ { fast, classic }, { classic, fast } }) do
	for key in pairs(pair[1]) do assert(pair[2][key] ~= nil, "missing in one set: " .. key) end
end
equal("fast", dofile("ardora/pace.lua").name, "the set in use")
for level = 1, 300 do
	assert(fast.at(fast.damageTimes, level) >= 1 and fast.at(fast.damagePlus, level) >= 0, "players never get weaker")
	assert(level <= 20 or fast.at(fast.experience, level) <= fast.at(fast.experience, level - 1), "after level 20 it only slows down")
	equal(level <= 50 and 5 or level <= 100 and 3 or 2, classic.at(classic.experience, level), "classic experience at " .. level)
end
equal(22, fast.at({ { 10, 20 }, { 20, 30 } }, 12), "between two pairs")
equal(9, classic.oracleUpTo, "classic: the Oracle as in Tibia")

local open_file, getenv = dofile, os.getenv
dofile = function(path) return open_file(path == "pace.lua" and "ardora/pace.lua" or path) end
dofile("ardora/config.lua")
equal("expert-pvp", worldType, "open PvP as in today's Tibia")
for _, off in ipairs({ "preySystemEnabled", "taskHuntingSystemEnabled", "wheelSystemEnabled", "toggleLearnSpells", "boostedBossSlot", "loyaltyEnabled", "toggleDownloadMap", "toggleSaveIntervalCleanMap" }) do
	equal(false, _G[off], off)
end
equal(0, houseLoseAfterInactivity, "nobody loses a house by being away")
equal(false, toggleCyclopediaHouseAuction, "no house auctions, so !buyhouse works")
equal(8, houseBuyLevel, "level for a house")
equal("never", houseRentPeriod, "no rent is promised that nobody collects")
equal(0, boostedBossLootBonus, "extra loot from the boosted boss")
equal(1, boostedBossKillBonus, "a kill of the boosted boss counts once")
equal(0, forgeInfluencedLimit, "forge, influenced monsters")
equal(0, forgeFiendishLimit, "forge, fiendish monsters")
equal(true, allowOldProtocol, "8.60 clients")
equal("", mysqlPass, "no password in the file")
local writer = io.open("ardora/scripts/password.py"):read("*a")
local rounds, memory, shift, lanes = writer:match("ROUNDS, MEMORY_KB, LANES = (%d+), (%d+) << (%d+), (%d+)")
equal(memory .. "<<" .. shift, memoryConst, "memory for passwords, in the game and in our scripts")
equal(tonumber(rounds), temporaryConst, "rounds for passwords")
equal(tonumber(lanes), parallelism, "lanes for passwords")

dofile("ardora/stages.lua")
-- Only this one function of Canary's library; the rest needs a running server.
local library = io.open("data/libs/functions/functions.lua"):read("*a")
assert(loadstring(assert(library:match("\nfunction getRateFromTable.-\nend\n"))))()
for level = 1, 300 do -- through Canary's own function: the stages have no gap
	equal(fast.at(fast.experience, level), getRateFromTable(experienceStages, level, -1), "experience at level " .. level)
	equal(fast.at(fast.skills, level), getRateFromTable(skillsStages, level, -1), "skill rate at " .. level)
	equal(fast.at(fast.magic, level), getRateFromTable(magicLevelStages, level, -1), "magic rate at " .. level)
end
for setting, key in pairs({ attackSpeedFist = "attackFist", attackSpeedMelee = "attackMelee", attackSpeedDistance = "attackDistance", attackSpeedMagic = "attackMagic", walkSpeedBase = "walkBase", rateLoot = "lootChance" }) do
	equal(fast[key], _G[setting], setting)
end
print("settings: ok")
