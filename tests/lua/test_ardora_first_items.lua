-- Run from the repository root with luajit. A new paladin starts with a bow and a quiver with arrows, ready to shoot.
VOCATION = { ID = { NONE = 0, SORCERER = 1, DRUID = 2, PALADIN = 3, KNIGHT = 4, MONK = 9 } }
local login
function CreatureEvent()
	login = { register = function() end }
	return login
end
dofile("data/scripts/creaturescripts/player/send_first_items.lua")

local function container(list)
	return {
		addItem = function(_, id, count)
			local item = { id = id, count = count, inside = {} }
			item.addItem = function(_, innerId, innerCount) item.inside[innerId] = innerCount end
			list[id] = item
			return item
		end,
	}
end
local worn = {}
local player = container(worn)
function player:getVocation() return { getId = function() return VOCATION.ID.PALADIN end } end
function player:getLastLoginSaved() return 0 end

assert(login.onLogin(player))
assert(worn[3350], "no bow in the hand")
assert(worn[35562], "no quiver")
assert(worn[35562].inside[3447] == 50, "no arrows in the quiver")
assert(not worn[3425] and worn[2854].inside[3425], "the shield is in the backpack, because the quiver needs that hand")
print("first items: ok")
