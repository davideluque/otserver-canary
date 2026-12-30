-- Run from the repository root with luajit. A number in the file "closing" is said once to everybody; anything else is never said.
local folder = os.tmpname()
os.remove(folder)
assert(os.execute("mkdir " .. folder) == 0)
local path, real = folder .. "/closing", os.getenv
os.getenv = function(name) return name == "ARDORA_EVENTS" and folder or real(name) end

local said, later, event = {}, {}, nil
Game = { broadcastMessage = function(text) said[#said + 1] = text end }
addEvent = function(call, delay) later[#later + 1] = { call, delay } end
GlobalEvent = function() event = { register = function() end } return event end

local function write(text)
	local file = assert(io.open(path, "w"))
	file:write(text)
	file:close()
end
local function look() -- one look plans exactly the next one, five seconds later
	assert(#later == 1 and later[1][2] == 5000)
	table.remove(later)
	event.look()
	local file = io.open(path)
	assert(not file, "the file is taken away, so that nobody hears it twice")
	assert(#said <= 1)
	return table.remove(said)
end

write("9\n") -- left over from before the start
dofile("data-otservbr-global/scripts/ardora/closing.lua")
assert(event.onStartup() == true)
event.look = later[1][1]
assert(look() == nil, "an old one is not said")

for text, expected in pairs({ ["5\n"] = "in 5 minutes.", ["1\n"] = "in 1 minute.", ["10"] = "in 10 minutes." }) do
	write(text)
	assert(look():find("Ardora closes " .. expected, 1, true), text)
	assert(look() == nil, "said once")
end
for _, text in ipairs({ "", "0\n", "-5\n", "100\n", "5 minutes\n", "%s\n", "free gold at example\n", ("9"):rep(5000) }) do
	write(text)
	assert(look() == nil, text)
end

os.execute("rmdir " .. folder)
folder, later = nil, {} -- a server without the events folder
dofile("data-otservbr-global/scripts/ardora/closing.lua")
assert(event.onStartup() == true and #later == 0, "nothing to look at")
print("closing: all passed")
