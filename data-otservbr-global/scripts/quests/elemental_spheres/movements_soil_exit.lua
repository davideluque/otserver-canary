local setting = {
	{ storage = Storage.Quest.U8_2.ElementalSpheres.KnightSoil, toPosition = Position(33264, 31835, 10) }, --EK
	{ storage = Storage.Quest.U8_2.ElementalSpheres.PaladinSoil, toPosition = Position(33272, 31835, 10) }, --RP
	{ storage = Storage.Quest.U8_2.ElementalSpheres.DruidSoil, toPosition = Position(33268, 31840, 10) }, --ED
	{ storage = Storage.Quest.U8_2.ElementalSpheres.SorcererSoil, toPosition = Position(33268, 31831, 10) }, -- SORC
}

local soilExit = MoveEvent()

function soilExit.onStepIn(creature, item, position, fromPosition)
	local player = creature:getPlayer()
	if not player then
		return
	end

	for i = 1, #setting do
		local config = setting[i]
		if player:getStorageValue(config.storage) >= 1 then
			player:teleportTo(config.toPosition)
			config.toPosition:sendMagicEffect(CONST_ME_TELEPORT)
			player:setStorageValue(config.storage, 0)
			return true
		end
	end

	player:teleportTo(player:getTown():getTemplePosition())
	player:getPosition():sendMagicEffect(CONST_ME_TELEPORT)
	return true
end

soilExit:type("stepin")
soilExit:aid(24545)
soilExit:register()
