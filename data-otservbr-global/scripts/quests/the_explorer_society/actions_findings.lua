local UniqueTable = {
	-- Chests uniques
	[14029] = {
		-- Uzgod's Family Brooch
		rewardItemId = 4834,
		storageMission = Storage.Quest.U7_6.ExplorerSociety.JoiningTheExplorers,
		storageMissionValue = 3,
		storageQuestlineValue = 3,
	},
	[14030] = {
		-- Wrinkled parchment
		rewardItemId = 173,
		storageMission = Storage.Quest.U7_6.ExplorerSociety.TheBonelordSecret,
		storageMissionValue = 31,
		storageQuestlineValue = 30,
	},
	[14031] = {
		-- Strange powder
		rewardItemId = 13974,
		storageMission = Storage.Quest.U7_6.ExplorerSociety.TheOrcPowder,
		storageMissionValue = 34,
		storageQuestlineValue = 33,
	},
	[14032] = {
		-- Elven poetry book
		rewardItemId = 4844,
		storageMission = Storage.Quest.U7_6.ExplorerSociety.TheElvenPoetry,
		storageMissionValue = 37,
		storageQuestlineValue = 36,
	},
	[14033] = {
		-- Memory stone
		rewardItemId = 4841,
		storageMission = Storage.Quest.U7_6.ExplorerSociety.TheMemoryStone,
		storageMissionValue = 40,
		storageQuestlineValue = 39,
	},
	[14034] = {
		-- Spectral dress
		rewardItemId = 4836,
		storageMission = Storage.Quest.U7_6.ExplorerSociety.TheSpectralDress,
		storageMissionValue = 49,
		storageQuestlineValue = 48,
	},
	[14035] = {
		-- Damage logbook
		rewardItemId = 21378,
		storageMission = Storage.Quest.U7_6.ExplorerSociety.CalassaQuest,
		storageMissionValue = 2,
		storageQuestlineValue = 0,
	},
	-- Others uniques
	[40041] = {
		-- Funeral urn
		rewardItemId = 4847,
		storageMission = Storage.Quest.U7_6.ExplorerSociety.TheLizardUrn,
		storageMissionValue = 28,
		storageQuestlineValue = 27,
	},
}

local explorerSocietyFindings = Action()
function explorerSocietyFindings.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	local uniqueItem = UniqueTable[item.uid]
	if not uniqueItem then
		return true
	end
	if player:getStorageValue(uniqueItem.storageMission) ~= uniqueItem.storageMissionValue - 1 then -- only while the mission runs
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "It is empty.")
		return true
	end

	if player:getStorageValue(item.uid) >= 1 then
		-- An early find can still count once assigned, but only while carrying it.
		if player:getItemCount(uniqueItem.rewardItemId) == 0 then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "It is empty.")
			return true
		end
	else
		if not player:addItem(uniqueItem.rewardItemId, 1) then
			return true
		end
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You have found a " .. getItemName(uniqueItem.rewardItemId) .. ".")
		player:setStorageValue(item.uid, 1)
	end
	player:setStorageValue(uniqueItem.storageMission, uniqueItem.storageMissionValue)
	if uniqueItem.storageQuestlineValue > 0 and player:getStorageValue(Storage.Quest.U7_6.ExplorerSociety.TheAstralPortals) < 56 then -- never back once all is done
		player:setStorageValue(Storage.Quest.U7_6.ExplorerSociety.QuestLine, uniqueItem.storageQuestlineValue)
	end
	return true
end

for index, value in pairs(UniqueTable) do
	explorerSocietyFindings:uid(index)
end

explorerSocietyFindings:register()
