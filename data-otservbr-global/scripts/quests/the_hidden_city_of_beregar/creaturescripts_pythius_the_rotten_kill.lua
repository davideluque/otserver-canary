local firewalkerBootsKill = CreatureEvent("PythiusTheRottenDeath")
function firewalkerBootsKill.onDeath(creature, _corpse, _lastHitKiller, mostDamageKiller)
	local player = Player(mostDamageKiller)
	if not player and mostDamageKiller then
		player = Player(mostDamageKiller:getMaster())
	end
	if not player then
		return true
	end

	creature:say("NICE FIGHTING LITTLE WORM, YOUR VICTORY SHALL BE REWARDED!", TALKTYPE_MONSTER_SAY, false, player, Position(32572, 31405, 15))

	player:teleportTo(Position(32577, 31403, 15))
	player:getPosition():sendMagicEffect(CONST_ME_TELEPORT)
	return true
end

firewalkerBootsKill:register()
