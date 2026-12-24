-- Run from the repository root with luajit. The login text names the boosted boss only when boosted bosses are on.
local boostedBosses
configKeys = setmetatable({}, { __index = function(_, key) return key end })
configManager = {
	getBoolean = function(key) return key == "BOOSTED_BOSS_SLOT" and boostedBosses end,
	getNumber = function() return 0 end,
}
Game = { getBoostedCreature = function() return "Rat" end, getBoostedBoss = function() return "Big Boss" end }
-- Only the lines about boosted monsters; the rest of the script needs a running server.
local script = io.open("data/scripts/creaturescripts/player/login.lua"):read("*a")
local lines = assert(script:match("\n(\t%-%- Boosted\n.-)\n\n"), "the boosted part is not in login.lua")
local run = assert(loadstring("return function(player)\n" .. lines .. "\nend"))()

local function texts(on)
	boostedBosses = on
	local seen = {}
	run({ sendTextMessage = function(_, _, text) seen[#seen + 1] = text end })
	return table.concat(seen, "|")
end
assert(texts(true) == "Today's boosted creature: Rat.|Today's boosted boss: Big Boss.", texts(true))
assert(texts(false) == "Today's boosted creature: Rat.", texts(false))
print("boosted boss text: ok")
