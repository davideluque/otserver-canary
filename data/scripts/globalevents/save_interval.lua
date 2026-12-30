local save = GlobalEvent("save")

-- Ardora: players are told nothing. The game goes on meanwhile, and nobody has to find a safe place for that.
function save.onTime(interval)
	if not configManager.getBoolean(configKeys.TOGGLE_SAVE_INTERVAL) then
		return true
	end

	if configManager.getBoolean(configKeys.TOGGLE_SAVE_INTERVAL_CLEAN_MAP) then
		cleanMap()
	end

	saveServer(true) -- Ardora: in steps, so the game never waits for all characters at once
	local message = string.format("Server save started. Next save in %d %s%s!", SAVE_INTERVAL_CONFIG_TIME, SAVE_INTERVAL_TYPE, SAVE_INTERVAL_CONFIG_TIME > 1 and "s" or "")
	logger.info(message)
	Webhook.sendMessage("Server save", message, WEBHOOK_COLOR_WARNING)
	return true
end

if SAVE_INTERVAL_TIME ~= 0 then
	save:interval(SAVE_INTERVAL_CONFIG_TIME * SAVE_INTERVAL_TIME)
else
	return logger.error(string.format("[save.onTime] - Save interval type '%s' is not valid, use 'second', 'minute' or 'hour'", SAVE_INTERVAL_TYPE))
end

save:register()
