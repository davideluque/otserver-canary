local questline = Storage.Quest.U12_00.TheDreamCourts.HauntedHouse.Questline
local wordsCount = Storage.Quest.U12_00.TheDreamCourts.BurriedCatedral.WordCount
local facelessTime = Storage.Quest.U12_00.TheDreamCourts.BurriedCatedralGlobal.FacelessTimer

-- The world file owns this one book, so an action for its item id would never run.
local book = WorldBehavior("world.dream_courts_book", 1)

function book.onUse(context, player, item, fromPosition, target, toPosition, isHotkey)
	if player:getStorageValue(questline) == 2 and player:getStorageValue(wordsCount) >= 4 then
		player:setStorageValue(questline, 3)
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "This book tells you about a spell that draws its wielder towards the most energetic being next to him.")
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "It consists of four parts wich have been scratched out of this book. They need to be read in conjunction with chants.")
	elseif player:getStorageValue(questline) >= 4 then
		if player:getStorageValue(facelessTime) > os.time() then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You have to wait to challange this enemy again!")
			return true
		else
			player:teleportTo(context:relation("destination"):getPosition())
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "All chants have been sung in the right order, you are deemed worthy. You are transported away...")
			player:getPosition():sendMagicEffect(CONST_ME_TELEPORT)
		end
	end

	return true
end

book:register()
