-- Ardora: level 1 walks like a level 100 elsewhere, and steps take as long as on the owner's 8.60 server.
-- That server uses 418 + 2 per level (220 + 2 * 99) and the step time 1000 * ground / speed.
local function read(path, pattern)
	local file = assert(io.open(path), "run from the repository root")
	local text = file:read("*a")
	file:close()
	local value = assert(text:match(pattern), pattern .. " not in " .. path)
	return tonumber(value)
end

local header = "src/creatures/creature.hpp"
local a, b, c = read(header, "speedA = ([%d%.%-]+)"), read(header, "speedB = ([%d%.%-]+)"), read(header, "speedC = ([%d%.%-]+)")
local function canaryStep(base, level, ground)
	local speed = math.floor(a * math.log(base + level - 1 + b) + c + 0.5)
	return math.ceil(math.floor(1000 * ground / speed) / 50) * 50
end

local vocations = 0
for line in io.lines("data/XML/vocations.xml") do
	local name, base = line:match('<vocation id.- name="(.-)".- basespeed="(%d+)"')
	if name then
		vocations = vocations + 1
		assert(base == "209", name .. ": level 1 must have the speed of level 100 (110 + 99), got " .. base)
	end
end
assert(vocations == 11, "expected 11 vocations, found " .. vocations)

for _, ground in ipairs({ 100, 150, 200 }) do
	for _, level in ipairs({ 1, 8, 20, 50, 100, 200 }) do
		local ours, theirs = canaryStep(209, level, ground), 1000 * ground / (418 + 2 * (level - 1))
		-- The server rounds up to the next 50 ms, so one such unit is as close as it can promise.
		assert(math.abs(ours - theirs) <= 60, ("level %d on ground %d: %d ms, the 8.60 server %d ms"):format(level, ground, ours, theirs))
	end
end
print("walking speed: ok")
