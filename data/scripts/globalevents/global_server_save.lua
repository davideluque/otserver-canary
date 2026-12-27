local function ServerSave()
	-- Open the next daily reward claim window before players are kicked and saved
	UpdateDailyRewardServerSave()

	if configManager.getBoolean(configKeys.GLOBAL_SERVER_SAVE_CLEAN_MAP) then
		cleanMap()
	end

	if configManager.getBoolean(configKeys.GLOBAL_SERVER_SAVE_CLOSE) then
		Game.setGameState(GAME_STATE_CLOSED)
	end
	if configManager.getBoolean(configKeys.GLOBAL_SERVER_SAVE_SHUTDOWN) then
		Game.setGameState(GAME_STATE_SHUTDOWN)
	end

	-- Reset raid daily counters
	for name, raid in pairs(Raid.registry) do
		raid.kv:set("checks-today", 0)
		raid.kv:set("last-check-date", os.date("%Y%m%d"))
	end
end

-- Ardora: two calm messages, at the start and one minute before the end. The bots listen for them: tell their project before changing the words.
local function announce(minutes)
	if not configManager.getBoolean(configKeys.GLOBAL_SERVER_SAVE_NOTIFY_MESSAGE) then
		return
	end
	local message = string.format("Ardora restarts in %d minutes. Please find a safe place.", minutes)
	if minutes <= 1 then
		message = "Ardora restarts in 1 minute. Please log out now. It will be back shortly."
	end
	Webhook.sendMessage("Server save", message, WEBHOOK_COLOR_WARNING)
	Game.broadcastMessage(message, MESSAGE_GAME_HIGHLIGHT)
end

-- One timer after the other: the restart always comes a whole minute after this message.
local function lastMinute()
	announce(1)
	addEvent(ServerSave, 60000)
end

local globalServerSave = GlobalEvent("GlobalServerSave")

function globalServerSave.onTime(interval)
	local minutes = configManager.getNumber(configKeys.GLOBAL_SERVER_SAVE_NOTIFY_DURATION)
	if minutes > 1 then
		announce(minutes)
		addEvent(lastMinute, (minutes - 1) * 60000)
	else
		lastMinute()
	end
	return not configManager.getBoolean(configKeys.GLOBAL_SERVER_SAVE_SHUTDOWN)
end

globalServerSave:time(configManager.getString(configKeys.GLOBAL_SERVER_SAVE_TIME))
globalServerSave:register()
