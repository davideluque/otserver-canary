-- Run from the repository root with luajit. The extra damage: only players and their summons, only against monsters, never healing.
local callback, fighting
EventCallback = function() callback = { register = function() fighting = true end } return callback end
COMBAT_HEALING, COMBAT_PHYSICALDAMAGE, ORIGIN_MELEE, ORIGIN_SPELL, ITEM_GOLD_COIN = 128, 1, 1, 3, 3031
MonsterType = { generateLootRoll = function() return { [3031] = { count = 50 }, [3447] = { count = 2 } } end }
local load_file = dofile
dofile = function(path) return load_file(path == "pace.lua" and "ardora/pace.lua" or path) end
local pace = dofile("pace.lua")
dofile("data-otservbr-global/scripts/ardora/pace.lua")
assert(fighting, "the set in use is not classic")

local function creature(kind, level, master)
	return { isPlayer = function() return kind == "player" end, isMonster = function() return kind == "monster" end, getLevel = function() return level end, getMaster = function() return master end }
end
local function hit(caster, target, value, type, origin)
	local damage = { primary = { value = value, type = type or COMBAT_PHYSICALDAMAGE }, secondary = { value = 0, type = 0 }, origin = origin or ORIGIN_MELEE }
	callback.creatureOnCombat(caster, target, damage)
	return damage.primary.value
end
local player, other, rat = creature("player", 1), creature("player", 1), creature("monster")
local pet, foreign = creature("monster", nil, player), creature("monster", nil, other)
assert(hit(player, rat, -4) == math.floor(-4 * pace.damageTimes[1][2] - pace.damagePlus[1][2]), "stronger against a monster")
assert(hit(pet, rat, -4) == hit(player, rat, -4), "a summon as well")
assert(hit(player, rat, 0) < 0, "a swing with no force still lands")
assert(hit(player, rat, 0, COMBAT_PHYSICALDAMAGE, ORIGIN_SPELL) == 0, "a spell without damage stays without")
assert(hit(player, other, -4) == -4, "the same against a player")
assert(hit(player, foreign, -4) == -4, "the same against a player's summon")
assert(hit(rat, player, -4) == -4, "monsters stay as they are")
assert(hit(pet, player, -4) == -4 and hit(nil, rat, -4) == -4)
assert(hit(player, rat, 40, COMBAT_HEALING) == 40, "healing stays")
local loot = MonsterType.generateLootRoll()
assert(loot[3031].count == 50 * pace.gold and loot[3447].count == 2, "only coins multiply")

local a, b, c = 857.36, 261.29, -4795.01
for _, base in ipairs({ 110, 209, 330, 400 }) do
	local speed = math.floor(a * math.log(base + b) + c + 0.5)
	print(("walking %d: %d ms a step on grass (150)"):format(base, math.ceil(math.floor(150000 / speed) / 50) * 50))
end
print("pace: ok")
