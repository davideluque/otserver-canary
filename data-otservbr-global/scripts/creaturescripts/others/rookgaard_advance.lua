local pace = dofile(os.getenv("ARDORA_PACE") or "pace.lua")
local rookgaardAdvance = CreatureEvent("RookgaardAdvance")
function rookgaardAdvance.onAdvance(player, skill, oldLevel, newLevel)
	if skill ~= SKILL_LEVEL or oldLevel >= 8 or newLevel < 8 or player:getVocation():getId() ~= 0 then
		return true
	end

	local hurry = pace.oracleUpTo > 0 and " before you advance to level " .. pace.oracleUpTo + 1 or ""
	player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Congratulations! You are ready to leave this island and choose a vocation now. Go see the Oracle over the academy in Rookgaard" .. hurry .. "!")
	return true
end

rookgaardAdvance:register()
