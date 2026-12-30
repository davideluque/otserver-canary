local theThievesDoor = Action()
function theThievesDoor.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	if item.itemid == 7941 and player:getStorageValue(Storage.Quest.U8_2.TheThievesGuildQuest.Mission06) == 3 then
		player:say("You slip through the door", TALKTYPE_MONSTER_SAY)
		player:teleportTo(Position(32359, 32786, 6))
	end
	return true
end

theThievesDoor:aid(Storage.Quest.U8_2.TheThievesGuildQuest.Mission04) -- map action on both the door and its ground
theThievesDoor:register()
