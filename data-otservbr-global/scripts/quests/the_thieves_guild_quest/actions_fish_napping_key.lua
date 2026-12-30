-- Theodore Loveless' key

local theThievesKey = Action()
function theThievesKey.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	if player:getStorageValue(Storage.Quest.U8_2.TheThievesGuildQuest.Mission06) == 2 then
		if target.itemid == 7941 and target.actionid == Storage.Quest.U8_2.TheThievesGuildQuest.Mission04 and item.itemid == 7934 then
			player:removeItem(7934, 1)
			player:say("In your haste you break the key while slipping in.", TALKTYPE_MONSTER_SAY)
			player:teleportTo(Position(32359, 32788, 6))
			return true
		end
	end
	return false
end

theThievesKey:id(7934)
theThievesKey:register()
