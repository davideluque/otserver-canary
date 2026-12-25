-- Run from the repository root with luajit. Checks what a player would notice if it broke.
local function equal(expected, actual, what)
	if expected ~= actual then
		error(string.format("%s: expected %s, got %s", what, tostring(expected), tostring(actual)), 2)
	end
end

dofile("ardora/config.lua")
equal("expert-pvp", worldType, "open PvP as in today's Tibia")
equal(true, rateUseStages, "rates by level")
equal(2, rateLoot, "loot")
equal(1, rateSpawn, "monster respawn")
for _, off in ipairs({ "preySystemEnabled", "taskHuntingSystemEnabled", "wheelSystemEnabled", "toggleLearnSpells", "boostedBossSlot", "loyaltyEnabled", "toggleDownloadMap" }) do
	equal(false, _G[off], off)
end
equal(0, boostedBossLootBonus, "extra loot from the boosted boss")
equal(1, boostedBossKillBonus, "a kill of the boosted boss counts once")
equal(0, forgeInfluencedLimit, "forge, influenced monsters")
equal(0, forgeFiendishLimit, "forge, fiendish monsters")
equal(true, allowOldProtocol, "8.60 clients")
equal("", mysqlPass, "no password in the file")

dofile("ardora/stages.lua")
-- Only this one function of Canary's library; the rest needs a running server.
local library = io.open("data/libs/functions/functions.lua"):read("*a")
assert(loadstring(assert(library:match("\nfunction getRateFromTable.-\nend\n"))))()
for level, rate in pairs({ [1] = 5, [50] = 5, [51] = 3, [100] = 3, [101] = 2, [1000] = 2 }) do
	equal(rate, getRateFromTable(experienceStages, level, -1), "experience at level " .. level)
end
for _, level in ipairs({ 0, 10, 60, 130 }) do
	equal(3, getRateFromTable(skillsStages, level, -1), "skill rate at " .. level)
	equal(3, getRateFromTable(magicLevelStages, level, -1), "magic rate at " .. level)
end

local vocations = 0
for line in io.lines("data/XML/vocations.xml") do
	local name, attack = line:match('<vocation id.- name="(.-)".- attackspeed="(%d+)"')
	if name then
		vocations = vocations + 1
		equal("2000", attack, name .. " attacks every 2 seconds")
	end
end
equal(11, vocations, "vocations")
print("settings: ok")
