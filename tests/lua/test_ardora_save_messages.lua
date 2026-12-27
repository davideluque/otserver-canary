-- Run from the repository root with luajit. A normal save tells players nothing.
local shown, logged, later, saves, events = {}, {}, {}, 0, {}
MESSAGE_GAME_HIGHLIGHT, WEBHOOK_COLOR_WARNING = 1, 1
SAVE_INTERVAL_TYPE, SAVE_INTERVAL_CONFIG_TIME, SAVE_INTERVAL_TIME = "minute", 15, 60 * 1000
Game = { broadcastMessage = function(text) shown[#shown + 1] = text end }
Webhook = { sendMessage = function() end }
logger = { info = function(text) logged[#logged + 1] = text end, error = function(text) error(text) end }
cleanMap = function() end
saveServer = function() saves = saves + 1 end
addEvent = function(call, delay, ...) later[#later + 1] = { call = call, delay = delay, args = { ... } } end
local config = { toggleSave = true }
configKeys = { TOGGLE_SAVE_INTERVAL = "toggleSave", TOGGLE_SAVE_INTERVAL_CLEAN_MAP = "clean" }
local function read(key) return config[assert(key, "unknown setting")] end
configManager = { getBoolean = function(key) return read(key) or false end }
GlobalEvent = function(name)
	events[name] = { interval = function(self, every) self.every = every end, register = function() end }
	return events[name]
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
print("save messages: ok")
