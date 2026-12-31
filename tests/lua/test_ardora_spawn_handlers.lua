-- A boss keeps its own spawn handler when it is registered. Run from the repository root with luajit.
local metatables = {}
function rawgetmetatable(name)
	metatables[name] = metatables[name] or {}
	return metatables[name]
end
MonsterType, Game, logger = {}, { getEventCallbacks = function() return {} end }, { warn = function() end }
MONSTERS_EVENT_ON_SPAWN = "spawn"
configKeys, configManager = {}, { getNumber = function() return 1 end, getBoolean = function() return false end }
local hazards = 0
HazardMonster = { onSpawn = function() hazards = hazards + 1 end }
dofile("data/libs/functions/revscriptsys.lua")
dofile("data/scripts/lib/register_monster_type.lua")

local meta = rawgetmetatable("MonsterType")
local ignored = function() end
meta.__index = function(self, key)
	if key == "name" then
		return function(_, name)
			if name then rawset(self, "called", name) end
			return self.called
		end
	elseif key == "onSpawn" then
		return function(_, handler) rawset(self, "handler", handler) end
	end
	return MonsterType[key] or ignored
end
local function new(name) return setmetatable({ called = name, handler = false }, meta) end
local function spawn(mType)
	local rewards = 0
	hazards = 0
	if mType.handler then mType.handler({ setReward = function() rewards = rewards + 1 end }, "here") end
	return rewards, hazards
end

local seen
local own = function(_, position) seen = position end
local boss = new("Boss")
boss.onSpawn = own
boss:register({ flags = { rewardBoss = true } })
assert(spawn(boss) == 1 and seen == "here", "reward and own handler")

seen = nil
local other = new("Boss")
other:register({ flags = { rewardBoss = true } })
assert(spawn(other) == 1 and not seen, "another type of the same name has no handler of its own")

local named = new("Boss")
named.onSpawn = own
named:register({ name = "Shown Name", flags = { rewardBoss = true } })
local rewards, zones = spawn(named)
assert(rewards == 1 and zones == 1 and seen == "here", "reward, hazard and own handler")

seen = nil
local plain = new("Rat")
plain.onSpawn = own
plain:register({ flags = {} })
assert(spawn(plain) == 0 and seen == "here", "an ordinary monster keeps its handler")
assert(not next(MonsterTypeOwnSpawn))
print("Spawn handlers: ok")
