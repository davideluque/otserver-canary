local bloodBrothers = Storage.Quest.U8_4.BloodBrothers
local marks = bloodBrothers.MapMarks
local places = {
	{ position = Position(32949, 31521, 7), storage = marks.BottomlessPit, name = "bottomless pit" },
	{ position = Position(32941, 31495, 7), storage = marks.BoneCircle, name = "bone circle" },
	{ position = Position(32913, 31491, 7), storage = marks.HauntedRuin, name = "haunted ruin" },
	{ position = Position(32904, 31471, 7), storage = marks.LonelyGrave, name = "lonely grave" },
	{ position = Position(32884, 31501, 7), storage = marks.BurningTrees, name = "burning trees" },
	{ position = Position(32933, 31563, 4), storage = marks.OldShrine, name = "old shrine" },
	{ position = Position(32964, 31497, 6), storage = marks.CastleGarden, name = "castle garden" },
	{ position = Position(32953, 31488, 6), storage = marks.CastleEntrance, name = "castle entrance" },
}

local juliusMap = Action()

function juliusMap.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	if player:getStorageValue(bloodBrothers.Mission04) == 1 then
		local position = player:getPosition()
		for _, place in ipairs(places) do
			if position.z == place.position.z and position:getDistance(place.position) <= 3 then
				if player:getStorageValue(place.storage) == 1 then
					player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You have already marked this place.")
				else
					player:setStorageValue(place.storage, 1)
					player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You mark the " .. place.name .. " on the map.")
				end
				return true
			end
		end
	end
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "There is nothing remarkable here.")
	return true
end

juliusMap:id(8200)
juliusMap:register()
