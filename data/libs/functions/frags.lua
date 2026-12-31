-- Ardora: the unjustified kills of a character, counted as Player::addUnjustifiedDead does it.
local DAY = 24 * 60 * 60
local SPANS = {
	{ name = "24 hours", seconds = DAY, limit = configKeys.DAY_KILLS_TO_RED },
	{ name = "7 days", seconds = 7 * DAY, limit = configKeys.WEEK_KILLS_TO_RED },
	{ name = "30 days", seconds = 30 * DAY, limit = configKeys.MONTH_KILLS_TO_RED },
}
local names = {} -- until the next restart, because each one costs a query

local function nameOf(guid)
	names[guid] = names[guid] or getPlayerNameById(guid) or nil
	return names[guid] or "a deleted character"
end

-- The skull and the seconds that a red or black one still lasts; the three spans, each with the kills, how many bring the red
-- skull, and the seconds until the next kill runs out; the kills of the last 30 days as { seconds ago, name }, newest first.
function Player.getFrags(self)
	local now, frags = os.time(), { skull = self:getSkull(), seconds = 0, spans = {}, kills = {} }
	if frags.skull == SKULL_RED or frags.skull == SKULL_BLACK then
		frags.seconds = math.max(0, self:getSkullTime())
	end
	for index, span in ipairs(SPANS) do
		frags.spans[index] = { name = span.name, count = 0, limit = configManager.getNumber(span.limit) }
	end
	for _, kill in ipairs(self:getKills()) do
		local ago = math.max(0, now - kill[2])
		for index, span in ipairs(SPANS) do
			if ago <= span.seconds then
				local mine = frags.spans[index]
				mine.count = mine.count + 1
				mine.next = math.min(mine.next or math.huge, span.seconds - ago + 1)
			end
		end
		if ago <= 30 * DAY then
			frags.kills[#frags.kills + 1] = { ago = ago, guid = kill[1] }
		end
	end
	table.sort(frags.kills, function(a, b)
		return a.ago < b.ago
	end)
	for index, kill in ipairs(frags.kills) do
		if index > 100 then
			frags.kills[index] = nil
		else
			kill.name = nameOf(kill.guid)
		end
	end
	return frags
end
