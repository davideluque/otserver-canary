local setting = {
	[1062] = { destination = Position(33085, 32096, 13), vocation = VOCATION.BASE_ID.KNIGHT, storage = Storage.Quest.U8_2.ElementalSpheres.KnightSoil },
	[1063] = { destination = Position(33264, 32201, 13), vocation = VOCATION.BASE_ID.PALADIN, storage = Storage.Quest.U8_2.ElementalSpheres.PaladinSoil },
	[1064] = { destination = Position(33330, 32077, 13), vocation = VOCATION.BASE_ID.DRUID, storage = Storage.Quest.U8_2.ElementalSpheres.DruidSoil },
	[1065] = { destination = Position(33183, 32198, 13), vocation = VOCATION.BASE_ID.SORCERER, storage = Storage.Quest.U8_2.ElementalSpheres.SorcererSoil },
}

local soilEntrance = MoveEvent()

function soilEntrance.onStepIn(creature, item, position, fromPosition)
	local player = creature:getPlayer()
	if not player then
		return true
	end

	local teleport = setting[item.uid]
	if not teleport or player:getVocation():getBaseId() ~= teleport.vocation or player:getLevel() < 10 then
		player:teleportTo(fromPosition, true)
		player:getPosition():sendMagicEffect(CONST_ME_TELEPORT)
		player:say("Your vocation cant enter in this teleport.", TALKTYPE_MONSTER_SAY)
		return true
	end

	player:teleportTo(teleport.destination)
	player:getPosition():sendMagicEffect(CONST_ME_TELEPORT)
	player:setStorageValue(teleport.storage, 1)
	return true
end

soilEntrance:type("stepin")

for index, value in pairs(setting) do
	soilEntrance:uid(index)
end

soilEntrance:register()
