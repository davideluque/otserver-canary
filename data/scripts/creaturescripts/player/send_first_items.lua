local config = {
	[VOCATION.ID.NONE] = {
		items = {
			{ 3561, 1 }, -- jacket
			{ 3270, 1 }, -- club
		},

		container = {
			{ 2920, 1 }, -- torch
			{ 3585, 2 }, -- red apple
			{ 3003, 1 }, -- rope
			{ 3457, 1 }, -- shovel
		},
	},

	[VOCATION.ID.SORCERER] = {
		items = {
			{ 3059, 1 }, -- spellbook
			{ 3074, 1 }, -- wand of vortex
			{ 7991, 1 }, -- magician's robe
			{ 7992, 1 }, -- mage hat
			{ 3362, 1 }, -- studded legs
			{ 3552, 1 }, -- leather boots
			{ 3572, 1 }, -- scarf
		},

		container = {
			{ 3003, 1 }, -- rope
			{ 5710, 1 }, -- light shovel
			{ 268, 10 }, -- mana potion
		},
	},

	[VOCATION.ID.DRUID] = {
		items = {
			{ 3059, 1 }, -- spellbook
			{ 3066, 1 }, -- snakebite rod
			{ 7991, 1 }, -- magician's robe
			{ 7992, 1 }, -- mage hat
			{ 3362, 1 }, -- studded legs
			{ 3552, 1 }, -- leather boots
			{ 3572, 1 }, -- scarf
		},

		container = {
			{ 3003, 1 }, -- rope
			{ 5710, 1 }, -- light shovel
			{ 268, 10 }, -- mana potion
		},
	},

	[VOCATION.ID.PALADIN] = {
		items = {
			{ 3350, 1 }, -- bow
			{ 35562, 1, { 3447, 50 } }, -- quiver with 50 arrows
			{ 3571, 1 }, -- ranger's cloak
			{ 8095, 1 }, -- ranger legs
			{ 3552, 1 }, -- leather boots
			{ 3572, 1 }, -- scarf
			{ 3374, 1 }, -- legion helmet
		},

		container = {
			{ 3003, 1 }, -- rope
			{ 5710, 1 }, -- light shovel
			{ 266, 10 }, -- health potion
			{ 3425, 1 }, -- dwarven shield
			{ 3277, 1 }, -- spear
		},
	},

	[VOCATION.ID.KNIGHT] = {
		items = {
			{ 3425, 1 }, -- dwarven shield
			{ 7773, 1 }, -- steel axe
			{ 3359, 1 }, -- brass armor
			{ 3354, 1 }, -- brass helmet
			{ 3372, 1 }, -- brass legs
			{ 3552, 1 }, -- leather boots
			{ 3572, 1 }, -- scarf
		},

		container = {
			{ 7774, 1 }, -- jagged sword
			{ 3327, 1 }, -- daramanian mace
			{ 3003, 1 }, -- rope
			{ 5710, 1 }, -- light shovel
			{ 266, 10 }, -- health potion
		},
	},

	[VOCATION.ID.MONK] = {
		items = {
			{ 50171, 1 }, -- jo staff
			{ 3359, 1 }, -- brass armor
			{ 3354, 1 }, -- brass helmet
			{ 3372, 1 }, -- brass legs
			{ 3552, 1 }, -- leather boots
			{ 3572, 1 }, -- scarf
		},

		container = {
			{ 3425, 1 }, -- dwarven shield
			{ 3003, 1 }, -- rope
			{ 5710, 1 }, -- light shovel
			{ 266, 10 }, -- health potion
		},
	},
}

-- Ardora: the Oracle gives the set and potions of the new vocation to somebody who comes from Rookgaard. A place that is taken stays: the thing goes into the backpack then.
local places = { { SLOTP_HEAD, CONST_SLOT_HEAD }, { SLOTP_NECKLACE, CONST_SLOT_NECKLACE }, { SLOTP_ARMOR, CONST_SLOT_ARMOR }, { SLOTP_LEGS, CONST_SLOT_LEGS }, { SLOTP_FEET, CONST_SLOT_FEET } }
local function placeFor(itemType)
	for _, place in ipairs(places) do
		if bit.band(itemType:getSlotPosition(), place[1]) ~= 0 then
			return place[2]
		end
	end
	local kind = itemType:getWeaponType()
	return (kind == WEAPON_SHIELD or kind == WEAPON_NONE) and CONST_SLOT_RIGHT or CONST_SLOT_LEFT
end

function Player:giveVocationItems()
	local set = config[self:getVocation():getId()]
	for _, starter in ipairs(config[VOCATION.ID.NONE].items) do
		self:removeItem(starter[1], starter[2], -1, false) -- jacket and club make room
	end
	for _, entry in ipairs(set.items) do
		local slot = placeFor(ItemType(entry[1]))
		local item = self:addItem(entry[1], entry[2], true, 1, self:getSlotItem(slot) and CONST_SLOT_WHEREEVER or slot)
		if item and entry[3] then
			item:addItem(entry[3][1], entry[3][2])
		end
	end
	for _, entry in ipairs(set.container) do
		if entry[1] == 266 or entry[1] == 268 then -- potions; the rest would be too heavy at level 8
			self:addItem(entry[1], entry[2])
		end
	end
end

-- Ardora: a stamped letter is readable but cannot be rewritten.
local islandLetter = [[Welcome to Rookgaard!

First, visit Vascalir near the academy in the village.
He has a long quest for you.

Five places worth finding along the way:
- North-east caves, bear room: chain armor and a brass helmet.
- Underground to the north-east: a katana.
- Minotaurs' cave far to the north: a Carlin sword.
- Dead dragon underground to the south-east: a copper shield and a legion helmet.
- Orc fortress to the west: only with Vascalir's help.

When you've seen enough, visit the Oracle above the academy.
From level 8 on, the Oracle can send you to the mainland.

A friend on the island]]

local sendFirstItems = CreatureEvent("SendFirstItems")

function sendFirstItems.onLogin(player)
	local targetVocation = config[player:getVocation():getId()]
	if not targetVocation or player:getLastLoginSaved() ~= 0 then
		return true
	end

	if targetVocation.items then
		for i = 1, #targetVocation.items do
			local item = player:addItem(targetVocation.items[i][1], targetVocation.items[i][2])
			local content = targetVocation.items[i][3]
			if item and content then
				item:addItem(content[1], content[2])
			end
		end
	end

	local backpack = player:addItem(2854)
	if not backpack then
		return true
	end

	if targetVocation.container then
		for i = 1, #targetVocation.container do
			backpack:addItem(targetVocation.container[i][1], targetVocation.container[i][2])
		end
	end
	if targetVocation == config[VOCATION.ID.NONE] then
		local letter = backpack:addItem(3506, 1)
		if letter then
			letter:setAttribute(ITEM_ATTRIBUTE_TEXT, islandLetter)
		end
	end
	return true
end

sendFirstItems:register()
