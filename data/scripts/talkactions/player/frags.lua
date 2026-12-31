-- Ardora: the unjustified kills of one's own character. Newer clients have a window for it, 8.60 has nothing.
local SHOWN = 20 -- more would not fit into one text for the 8.60 client

local function duration(seconds)
	local minutes = math.ceil(seconds / 60)
	local days, hours = math.floor(minutes / 1440), math.floor(minutes / 60) % 24
	if days > 0 then
		return string.format("%d d %d h", days, hours)
	end
	return string.format("%d h %d min", hours, minutes % 60)
end

local frags = TalkAction("!frags")

function frags.onSay(player, words, param)
	local mine = player:getFrags()
	local lines = { "Unjustified kills\n" }
	for _, span in ipairs(mine.spans) do
		local runsOut = span.next and ", the next one runs out in " .. duration(span.next) or ""
		lines[#lines + 1] = string.format("Last %s: %d of %d%s", span.name, span.count, span.limit, runsOut)
	end
	local red, black = configManager.getNumber(configKeys.RED_SKULL_DURATION), configManager.getNumber(configKeys.BLACK_SKULL_DURATION)
	lines[#lines + 1] = string.format("\nReaching one of these brings a red skull for %d %s, twice as many a black skull for %d %s.", red, red == 1 and "day" or "days", black, black == 1 and "day" or "days")
	if mine.skull == SKULL_RED or mine.skull == SKULL_BLACK then
		local left = mine.seconds > 0 and "another " .. duration(mine.seconds) or "until your fight is over"
		lines[#lines + 1] = string.format("Your %s skull lasts %s.", mine.skull == SKULL_RED and "red" or "black", left)
	end
	if #mine.kills > 0 then
		lines[#lines + 1] = ""
	end
	for index, kill in ipairs(mine.kills) do
		if index > SHOWN then
			lines[#lines + 1] = string.format("and %d more", mine.spans[3].count - SHOWN)
			break
		end
		lines[#lines + 1] = string.format("%s, %s ago", kill.name, duration(kill.ago))
	end
	player:showTextDialog(639, table.concat(lines, "\n"))
	return true
end

frags:setDescription("[Usage]: !frags to see your unjustified kills and how long they count")
frags:groupType("normal")
frags:register()
