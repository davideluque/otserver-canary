-- Run from the repository root with luajit. A normal save tells players nothing, the daily restart tells them twice.
local shown, logged, later, saves, state, events = {}, {}, {}, 0, nil, {}
MESSAGE_GAME_HIGHLIGHT, WEBHOOK_COLOR_WARNING, GAME_STATE_CLOSED, GAME_STATE_SHUTDOWN = 1, 1, 2, 3
SAVE_INTERVAL_TYPE, SAVE_INTERVAL_CONFIG_TIME, SAVE_INTERVAL_TIME = "minute", 15, 60 * 1000
Game = { broadcastMessage = function(text) shown[#shown + 1] = text end, setGameState = function(new) state = new end }
Webhook = { sendMessage = function() end }
logger = { info = function(text) logged[#logged + 1] = text end, error = function(text) error(text) end }
Raid = { registry = {} }
cleanMap = function() end
saveServer = function() saves = saves + 1 end
UpdateDailyRewardServerSave = function() end
addEvent = function(call, delay, ...) later[#later + 1] = { call = call, delay = delay, args = { ... } } end
local config = { toggleSave = true, notify = true, duration = 5, shutdown = true, time = "06:00:00" }
configKeys = {
	TOGGLE_SAVE_INTERVAL = "toggleSave", TOGGLE_SAVE_INTERVAL_CLEAN_MAP = "clean", GLOBAL_SERVER_SAVE_NOTIFY_MESSAGE = "notify",
	GLOBAL_SERVER_SAVE_NOTIFY_DURATION = "duration", GLOBAL_SERVER_SAVE_SHUTDOWN = "shutdown", GLOBAL_SERVER_SAVE_TIME = "time",
	GLOBAL_SERVER_SAVE_CLOSE = "close", GLOBAL_SERVER_SAVE_CLEAN_MAP = "clean",
}
local function read(key) return config[assert(key, "unknown setting")] end
configManager = { getBoolean = function(key) return read(key) or false end, getNumber = read, getString = read }
GlobalEvent = function(name)
	events[name] = { interval = function(self, every) self.every = every end, time = function(self, at) self.at = at end, register = function() end }
	return events[name]
end

-- Runs what was put off, in order, and returns the minute in which each message was shown.
local function playOut()
	local minute, when = 0, {}
	for _ = 1, 20 do
		local known = #when
		for i = known + 1, #shown do when[i] = minute end
		local task = table.remove(later, 1)
		if not task then return when end
		minute = minute + task.delay / 60000
		task.call(unpack(task.args))
	end
	error("it never ends")
end

dofile("data/scripts/globalevents/save_interval.lua")
assert(events.save.every == 15 * 60 * 1000)
for turn = 1, 3 do
	assert(events.save.onTime(events.save.every) == true)
	assert(saves == turn and #later == 0, "the save comes at once, every time")
end
assert(#shown == 0, "players see nothing at a normal save")
assert(#logged == 3 and logged[1]:find("Next save in 15 minutes", 1, true), "the log keeps it")
SAVE_INTERVAL_CONFIG_TIME = 1
events.save.onTime(events.save.every)
assert(logged[4]:find("Next save in 1 minute!", 1, true))
config.toggleSave = false
events.save.onTime(events.save.every)
assert(saves == 4, "switched off")

dofile("data/scripts/globalevents/global_server_save.lua")
local function restart(minutes)
	config.duration, shown, state = minutes, {}, nil
	events.GlobalServerSave.onTime(0)
	assert(state == nil, "nobody is thrown out at once")
	return playOut()
end
local when = restart(5)
assert(#shown == 2, "two messages, got " .. #shown)
assert(shown[1] == "Ardora restarts in 5 minutes. Please find a safe place." and when[1] == 0)
assert(shown[2] == "Ardora restarts in 1 minute. Please log out now. It will be back shortly." and when[2] == 4)
assert(state == GAME_STATE_SHUTDOWN)
restart(1)
assert(#shown == 1 and shown[1]:find("in 1 minute. Please log out now", 1, true) and state == GAME_STATE_SHUTDOWN, "one minute: only the last message")
config.notify = false
restart(5)
assert(#shown == 0 and state == GAME_STATE_SHUTDOWN, "the setting for silence still works")
print("save messages: ok")
