-- Run from the repository root with luajit. A newcomer in Rookgaard has a weapon, clothes and food. A new paladin starts with a bow and a quiver with arrows, ready to shoot.
bit = bit or require("bit")
SLOTP_HEAD, SLOTP_NECKLACE, SLOTP_ARMOR, SLOTP_LEGS, SLOTP_FEET = 1, 2, 8, 64, 128
CONST_SLOT_WHEREEVER, CONST_SLOT_HEAD, CONST_SLOT_NECKLACE, CONST_SLOT_ARMOR, CONST_SLOT_RIGHT, CONST_SLOT_LEFT, CONST_SLOT_LEGS, CONST_SLOT_FEET = 0, 1, 2, 4, 5, 6, 7, 8
WEAPON_NONE, WEAPON_SHIELD = 0, 4
Player = {}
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
local vocation = VOCATION.ID.PALADIN
function player:getVocation() return { getId = function() return vocation end } end
function player:getLastLoginSaved() return 0 end

assert(login.onLogin(player))
assert(worn[3350], "no bow in the hand")
assert(worn[35562], "no quiver")
assert(worn[35562].inside[3447] == 50, "no arrows in the quiver")
assert(not worn[3425] and worn[2854].inside[3425], "the shield is in the backpack, because the quiver needs that hand")

for id in pairs(worn) do worn[id] = nil end
vocation = VOCATION.ID.NONE
assert(login.onLogin(player))
assert(worn[3270] and worn[3561] and worn[2854].inside[3585] == 2, "a newcomer has a club, a jacket and apples")

-- From Rookgaard, through the Oracle: jacket and club go, the paladin's bow and full quiver come.
local gone = {}
function player:removeItem(id) gone[id] = true end
for id in pairs(worn) do worn[id] = nil end
vocation = VOCATION.ID.PALADIN
local kinds = { [3350] = { 48, 5 }, [35562] = { 16, 0 }, [3571] = { 8, 0 }, [8095] = { 64, 0 }, [3552] = { 128, 0 }, [3572] = { 2, 0 }, [3374] = { 1, 0 } }
function ItemType(id) return { getSlotPosition = function() return kinds[id][1] end, getWeaponType = function() return kinds[id][2] end } end
local at, add = {}, player.addItem
function player:getSlotItem(slot) return at[slot] end
function player:addItem(id, count, _, _, slot) if slot and slot > 0 then at[slot] = id end return add(self, id, count) end
Player.giveVocationItems(player)
assert(at[6] == 3350 and at[5] == 35562 and at[4] == 3571 and at[7] == 8095 and at[8] == 3552 and at[1] == 3374, "everything is worn")
assert(not worn[3425] and not worn[3277], "no heavy spare weapons")
assert(gone[3270] and gone[3561], "jacket and club make room")
assert(worn[3350] and worn[35562].inside[3447] == 50 and worn[266].count == 10, "bow, quiver with arrows, potions")
print("first items: ok")
