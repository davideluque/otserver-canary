-- Run from the repository root with luajit. No monster gets loot that is not its own: Canary ships an example that gives every monster 1 to 10 tokens.
local given, startup = {}, nil
local function monsterType(name)
	return { getName = function() return name end, createLoot = function(_, loot) given[#given + 1] = name .. " x" .. #loot end }
end
local types = { Rat = monsterType("Rat"), Dragon = monsterType("Dragon") }
logger = { debug = function() end, error = function(...) error(table.concat({ ... }, " ")) end }
Game = { getMonsterTypeByName = function(name) return types[name] end, getMonsterTypes = function() return types end }
GlobalEvent = function()
	startup = { register = function() end }
	return startup
end
dofile("data/scripts/systems/custom_monster_loot.lua")
startup.onStartup()
assert(#given == 0, "extra loot for " .. table.concat(given, ", "))
print("no extra loot for monsters: ok")
