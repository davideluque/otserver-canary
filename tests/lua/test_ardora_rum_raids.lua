-- Run from the repository root with luajit.
local root = "data-otservbr-global/"
local function read(path)
	local file = assert(io.open(path))
	local text = file:read("*a")
	file:close()
	return text
end

-- Use the registered handler, including when two recipes mention the same ingredient.
local actions = {}
function Action()
	local action = {}
	function action:id(...) self.ids = { ... } end
	function action:register()
		for _, id in ipairs(self.ids) do
			assert(not actions[id], "duplicate action " .. id)
			actions[id] = self.onUse
		end
	end
	return action
end
local function noop() end
Condition = function() return { setParameter = noop } end
for name, value in read("src/utils/utils_definitions.hpp"):gmatch("(FLUID_%u+)%s*=%s*(%d+)") do
	_G[name] = tonumber(value)
end
local sources = {}
for name, constant in read("src/items/functions/item/item_parse.hpp"):gmatch('"(%w+)",%s*(FLUID_%u+)') do
	sources[name] = _G[constant]
end
for _, name in ipairs({ "baking", "create_sugar_oat", "fluids" }) do
	dofile(root .. "scripts/actions/other/" .. name .. ".lua")
end

local xml = read("data/items/items.xml")
local function attributes(id)
	return assert(xml:match('<item id="' .. id .. '".-</item>'))
end
function ItemType(id)
	local source = attributes(id):match('key="fluidsource" value="(%w+)"')
	return { isFluidContainer = function() return false end, getFluidSource = function() return sources[source] or 0 end }
end
local function stack(id)
	local item = { itemid = id, count = 2 }
	item.uid = item
	function item:remove(n) self.count = self.count - (n or self.count) end
	return item
end
Item = function(uid) return uid end
Player = function(player) return player end
local here = { x = 1, sendMagicEffect = noop }
local player = { getPosition = function() return here end }
for idle, pouring in pairs({ [5468] = 5512, [5469] = 5513 }) do
	local cane, machine = stack(5466), { itemid = idle, decays = 0 }
	function machine:transform(id) self.itemid = id end
	function machine:decay()
		assert(self.itemid == pouring, "transform before starting decay")
		self.decays = self.decays + 1
	end
	assert(actions[5466](player, cane, here, machine, here))
	assert(machine.itemid == pouring and machine.decays == 1 and cane.count == 1, "distilling machine " .. idle)
	actions[5466](player, cane, here, machine, here)
	assert(cane.count == 1 and machine.decays == 1, "already pouring")
	local info = attributes(pouring)
	assert(info:find('key="fluidsource" value="rum"') and info:find('key="duration" value="15"') and info:find('key="decayTo" value="' .. idle .. '"'))
	for _, id in ipairs({ 2874, 2875 }) do
		local vial = { itemid = id, type = 0 }
		function vial:transform(newId, fluid) self.itemid, self.type = newId, fluid end
		assert(actions[id](player, vial, here, machine, here))
		assert(vial.itemid == id and vial.type == FLUID_RUM and machine.itemid == pouring, "filled with rum")
	end
end
local cane, wheat, oats = stack(5466), stack(3605), 0
Game = { createItem = function(id, count, pos)
	assert(id == 12802 and pos == here)
	oats = oats + count
end }
assert(actions[5466](player, cane, here, wheat, here))
assert(oats == 1 and cane.count == 1 and wheat.count == 1, "sugar oat")

-- The second registration used to reset the first encounter.
Set, ParseDuration = noop, noop
Position = function(_, _, z) return z end
kv = { scoped = function() return kv end }
local floors = {}
Zone = function(name) return { getName = function() return name end, addArea = function(_, from, to) floors[name] = { from, to } end } end
dofile("data/libs/systems/encounters.lua")
dofile("data/libs/systems/raids.lua")
dofile(root .. "scripts/raids/monsters/draptor.lua")
dofile(root .. "scripts/raids/monsters/undead_cavebear.lua")
for _, name in ipairs({ "farmine.draptor", "liberty-bay.undead-cavebear" }) do
	local raid = assert(Raid.registry[name], name)
	assert(raid.zone == name and Encounter.registry[name] == raid)
end
local lichHell = floors["liberty-bay.undead-cavebear"]
assert(lichHell[1] == 10 and lichHell[2] == 10, "the bears come to the liches, floor 10, as in the old raid file")

-- Check the old time slots as well as the remaining Sunday raid.
local event = { interval = noop, register = noop }
GlobalEvent = function() return event end
dofile(root .. "scripts/globalevents/others/raids_schedule.lua")
local raids, started = read(root .. "raids/raids.xml"), {}
Game.startRaid = function(name)
	assert(raids:find('<raid name="' .. name .. '"', 1, true), "unknown raid " .. name)
	started[#started + 1] = name
end
for _, day in ipairs({ "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday" }) do
	os.date = function() return day end
	getRealDate = function() return "31/10" end
	for hour = 0, 23 do
		getRealTime = function() return string.format("%02d:00", hour) end
		local before = #started
		assert(event.onThink())
		if day == "Sunday" and hour == 13 then
			assert(started[1] == "Orc Backpack")
			event.onThink()
		else
			assert(#started == before, "unexpected raid on " .. day .. " at " .. getRealTime())
		end
	end
end
assert(#started == 1 and started[1] == "Orc Backpack")
print("rum and raids: ok")
