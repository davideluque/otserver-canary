-- Run from the repository root with luajit.
math.randomseed(42)
local errors, spawned
logger = {
	debug = function() end,
	error = function(message, name)
		assert(name == "Thais")
		table.insert(errors, message)
	end,
}
Zone = {}
dofile("data/libs/systems/zones.lua")
dofile("data/libs/systems/encounters.lua")

local fetches, tiles, checks, visits
local square = {}
function square:getTile()
	tiles = tiles + 1
	visits[self.id] = (visits[self.id] or 0) + 1
	if self.id ~= 1 then
		return self
	end
end

function square:isWalkable(a, b, c, d, e)
	assert(a == false and b == false and c == false and d == false and e == true)
	checks = checks + 1
	return self.walkable
end

function Zone:getName()
	return "Thais"
end

function Zone:getPositions()
	fetches = fetches + 1
	local positions = {}
	for i = 1, self.size do
		positions[i] = setmetatable({ id = i, walkable = i % self.step == 0 }, { __index = square })
	end
	return positions
end

local function reset(size, step)
	Zone.size, Zone.step = size, step
	fetches, tiles, checks = 0, 0, 0
	visits, errors, spawned = {}, {}, {}
end

local raid = setmetatable({ timeToSpawnMonsters = 0 }, { __index = Encounter })
function raid:getSpawnZone()
	return Zone
end

function raid:addEvent(callback, delay, ...)
	callback(...)
end

Game = {}
function Game.createMonster(name, position)
	assert(name == "Rat" and position.walkable)
	table.insert(spawned, position.id)
end

local batch = { name = "Rat", amount = 40 }
reset(7680, 2)
raid:spawnMonsters(batch)
print(string.format("40 rats: %d fetches, %d tile lookups, %d walkability checks", fetches, tiles, checks))
assert(fetches == 1 and #spawned == 40 and #errors == 0)
assert(tiles < 300 and checks <= tiles)

reset(6, 2)
raid:spawnMonsters({ name = "Rat", amount = 6000 })
local counts = { [2] = 0, [4] = 0, [6] = 0 }
for _, id in ipairs(spawned) do
	counts[id] = counts[id] + 1
end
for _, count in pairs(counts) do
	assert(math.abs(count - 2000) < 200)
end
assert(#spawned == 6000 and tiles == 6 and checks == 5)
for _, count in pairs(visits) do
	assert(count == 1)
end

reset(1000, 1000)
assert(Zone:randomPosition().id == 1000)
reset(1000, 1000)
raid:spawnMonsters(batch)
assert(#spawned == 40 and tiles <= 1000 and checks <= 999)

local function unavailable(size, message)
	reset(size, size + 1)
	assert(Zone:randomPosition() == nil)
	assert(#errors == 1 and errors[1] == message)
	reset(size, size + 1)
	raid:spawnMonsters(batch)
	assert(#spawned == 0 and fetches == 1 and tiles == size)
	assert(#errors == 1 and errors[1] == message)
end
unavailable(0, "Zone:randomPosition() - Zone {} has no positions")
unavailable(30, "Zone:randomPosition() - No valid positions in Zone {}")

reset(0, 1)
local first, second = { id = 1, walkable = true }, { id = 2, walkable = true }
raid:spawnMonsters({ name = "Rat", position = first, amount = 2 })
raid:spawnMonsters({ name = "Rat", positions = { second, first } })
assert(fetches == 0 and table.concat(spawned, ",") == "1,1,2,1")
print("Zone positions passed")
