-- The parts of ardora/pace.lua that Canary has no setting for: damage against monsters, and gold.
local pace = dofile(os.getenv("ARDORA_PACE") or "pace.lua")

local function stronger(value, times, plus)
	return value < 0 and math.floor(value * times - plus) or value -- damage is negative here
end

-- Before the monster's defence and armour, so weak hits get through too. Only a player (or a player's summon) against a real monster.
local damage = EventCallback("ArdoraPaceDamage")
function damage.creatureOnCombat(caster, target, hit)
	if not caster or not target or not target:isMonster() or target:getMaster() or hit.primary.type == COMBAT_HEALING then
		return
	end
	local player = caster:isPlayer() and caster or caster:getMaster()
	if not player or not player:isPlayer() then
		return
	end
	local level = player:getLevel()
	local times, plus = pace.at(pace.damageTimes, level), pace.at(pace.damagePlus, level)
	if hit.primary.value == 0 and hit.origin == ORIGIN_MELEE then
		hit.primary.value = -1 -- a swing with no force still lands
	end
	hit.primary.value = stronger(hit.primary.value, times, plus)
	hit.secondary.value = stronger(hit.secondary.value, times, 0)
end
if pace.name ~= "classic" then
	damage:register()
end

local generateLootRoll = MonsterType.generateLootRoll
function MonsterType.generateLootRoll(...)
	local loot = generateLootRoll(...)
	local coins = loot[ITEM_GOLD_COIN]
	if coins and coins.count then
		coins.count = math.floor(coins.count * pace.gold)
	end
	return loot
end
