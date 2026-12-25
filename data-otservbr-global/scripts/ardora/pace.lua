-- The parts of ardora/pace.lua that Canary has no setting for: damage against monsters, and tiredness.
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
	if hit.primary.value == 0 and (hit.origin == ORIGIN_MELEE or hit.origin == ORIGIN_FIST) then
		hit.primary.value = -1 -- a swing with no force still lands
	end
	hit.primary.value = stronger(hit.primary.value, times, plus)
	hit.secondary.value = stronger(hit.secondary.value, times, 0)
end
if pace.name ~= "classic" then
	damage:register()
end

-- Without the rest bonus tiredness means nothing, but Canary still gives no experience at 0 and no loot below 14 hours.
if not pace.restBonus then
	local rested = CreatureEvent("ArdoraRested")
	function rested.onLogin(player)
		player:setStamina(42 * 60)
		return true
	end
	rested:register()
end
