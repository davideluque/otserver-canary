-- Ardora: before the server is closed for a while, the players hear it in the game.
-- Whoever runs the server writes the number of minutes into the file "closing" in the events folder. This reads it, says it to everybody and takes the file away; only a number is ever used.
local folder = os.getenv("ARDORA_EVENTS")
local path = folder and folder .. "/closing"

local function look()
	addEvent(look, 5000)
	local file = io.open(path)
	if not file then
		return
	end
	local minutes = tonumber((file:read(8) or ""):match("^(%d%d?)%s*$"))
	file:close()
	os.remove(path)
	if minutes and minutes > 0 then
		Game.broadcastMessage(string.format("Ardora closes in %d minute%s. Please go to a safe place and log out.", minutes, minutes == 1 and "" or "s"))
	end
end

local closing = GlobalEvent("ArdoraClosing")
function closing.onStartup()
	if path then
		os.remove(path) -- from before the start: nobody shall hear an old one
		addEvent(look, 5000)
	end
	return true
end
closing:register()
