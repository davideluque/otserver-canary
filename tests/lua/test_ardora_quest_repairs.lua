-- Run from the repository root with luajit. Exercise the real conversations and item callbacks.
local root = "data-otservbr-global/"
local function read(path)
	local file = assert(io.open(path))
	local text = file:read("*a")
	file:close()
	return text
end

local function equal(expected, actual, what)
	assert(expected == actual, string.format("%s: expected %s, got %s", what, tostring(expected), tostring(actual)))
end

local function anything()
	return setmetatable({}, { __index = function(self) return function() return self end end })
end

dofile(root .. "lib/core/storages.lua")
local quest = Storage.Quest
assert(loadstring(assert(read("data/npclib/npc.lua"):match("function MsgContains.-\nend\n"))))()
function table.contains(list, value)
	for _, entry in ipairs(list) do
		if entry == value then return true end
	end
	return false
end

local values, items, money, experience, outfits, achievements, sex, now, position
local topic, talk, greet, shop, opened, event
local focused = true
local player, npc = anything(), anything()
local function new()
	values, items, outfits, achievements = {}, {}, {}, {}
	money, experience, now, position = 40000, 0, 1000000, nil
end

local positions = {}
function Position(x, y, z)
	local key = string.format("%d,%d,%d", x, y, z)
	positions[key] = positions[key] or { x = x, y = y, z = z, sendMagicEffect = function() end }
	return positions[key]
end

os.time = function() return now end
PLAYERSEX_MALE, PLAYERSEX_FEMALE = 1, 0
Player = function() return player end
player.getPlayer = Player
player.getId = function() return 1 end
player.getName = function() return "Test" end
player.getLevel = function() return 100 end
player.getSex = function() return sex end
player.isPremium = function() return true end
player.getPosition = function() return position or Position(1, 1, 1) end
player.teleportTo = function(_, pos)
	position = pos
	return true
end
player.addExperience = function(_, n) experience = experience + n end
player.addAchievement = function(_, name) achievements[name] = true end
player.addOutfit = function(_, id) outfits[id] = {} end
player.hasOutfit = function(_, id) return outfits[id] ~= nil end
player.addOutfitAddon = function(_, id, addon) outfits[id][addon] = true end
player.getMoney = function() return money end
player.getBankBalance = function() return 0 end
player.removeMoneyBank = function(_, amount)
	if money < amount then return false end
	money = money - amount
	return true
end
player.getStorageValue = function(_, key)
	assert(type(key) == "number", "undefined storage")
	return values[key] or -1
end
player.setStorageValue = function(_, key, value)
	assert(type(key) == "number", "undefined storage")
	values[key] = value
end
player.getItemCount = function(_, id) return items[id] or 0 end
player.addItem = function(_, id, count)
	items[id] = (items[id] or 0) + (count or 1)
	return true
end
player.removeItem = function(_, id, count)
	if (items[id] or 0) < count then return false end
	items[id] = items[id] - count
	return true
end
local function carried(id)
	assert(player:getItemCount(id) > 0, "missing item " .. id)
	local item = { itemid = id }
	function item:remove() assert(player:removeItem(self.itemid, 1)) end
	function item:transform(newId)
		self:remove()
		self.itemid = newId
		player:addItem(newId)
	end
	return item
end

Game = {
	createMonster = function() end,
	createNpcType = function()
		return { register = function(_, config) shop = config.shop end }
	end,
}
npc.openShopWindow = function() opened = true end
FocusModule = { new = function() end }
StdModule = {}
KeywordHandler = { new = anything }
CALLBACK_GREET, CALLBACK_MESSAGE_DEFAULT = "greet", "talk"
MESSAGE_GREET = "greeting"
local greeting, reply
NpcHandler = { new = function()
	local handler = anything()
	handler.setMessage = function(_, kind, text)
		if kind == MESSAGE_GREET then greeting = text end
	end
	handler.say = function(_, text) reply = text end
	handler.checkInteraction = function() return focused end
	handler.getTopic = function() return topic end
	handler.setTopic = function(_, _, value) topic = value end
	handler.setCallback = function(_, kind, callback)
		if kind == "talk" then talk = callback end
		if kind == "greet" then greet = callback end
	end
	return handler
end }

local function meet(name)
	greeting, reply = nil, nil
	topic, talk, greet, shop, opened = 0, nil, nil, nil, false
	dofile(root .. "npc/" .. name .. ".lua")
	assert(talk, name .. " listens")
	if greet then return greet(npc, player, "hi") end
end
local function say(...)
	for _, message in ipairs({ ... }) do talk(npc, player, 0, message) end
end

function Action()
	local callback = anything()
	callback.register = function(self) event = self end
	callback.aid = function(self, id) self.actionId = id end
	callback.id = function(self, id) self.itemId = id end
	return callback
end
MoveEvent, CreatureEvent = Action, Action
local function script(path)
	event = nil
	dofile(root .. "scripts/" .. path .. ".lua")
	return assert(event, path)
end
local function scripts(path)
	local found, make = {}, Action
	Action = function()
		local callback = make()
		callback.register = function(self) found[#found + 1] = self end
		return callback
	end
	dofile(root .. "scripts/" .. path .. ".lua")
	Action = make
	return found
end

new()
meet("guide_behil")
assert(greeting:find("|PLAYERNAME|", 1, true), "Behil greets the visitor")

local kilmaresh = quest.U12_20.KilmareshQuest
meet("moe")
say("feathers")
equal(nil, reply, "no feathers before the quest")
say("ring")
equal(nil, reply, "no ring before the quest")
values[kilmaresh.Fourth.Moe] = 1
say("ring")
equal(2, values[kilmaresh.Fourth.Moe], "Moe asks for feathers")
reply = nil
say("ring")
equal(nil, reply, "no ring yet")
player.getItemById = function(_, id, count) return player:getItemCount(id) >= count end
items[31437] = 10
say("feathers", "feathers")
assert(reply:find("already delivered") and items[31437] == 0)
say("ring")
equal(nil, items[31306], "Moe needs an hour")
now = now + 3600
say("ring", "ring")
assert(reply:find("anymore") and items[31306] == 1)
player.getItemById = nil

new()
values[kilmaresh.Eighth.Narsai] = 1
meet("narsai")
say("yes")
equal(1, values[kilmaresh.Eighth.Narsai], "greeting alone did not offer a mission")
say("mission", "yes")
equal(2, values[kilmaresh.Eighth.Narsai], "Narsai accepts after asking")

new()
local frontier = quest.U8_54.TheNewFrontier
values[frontier.Questline], values[frontier.Mission05[1]], values[frontier.Mission05.Angus] = 14, 1, 1
meet("mortimer")
say("farmine", "bluff")
equal(1, values[frontier.Mission05[1]], "Mortimer cannot advance Farmine")
equal(1, values[frontier.Mission05.Angus], "Angus still needs convincing")
values[frontier.Mission05.AngusKeyword] = 1
meet("angus")
say("farmine", "bluff")
equal(3, values[frontier.Mission05.Angus], "Angus gives credit in Port Hope")

new()
meet("menesto")
say("ready")
meet("menesto")
equal(2, values[Storage.Dawnport.Tutorial], "Menesto remembers a finished tutorial")
equal(1, items[3577], "one ration")
meet("ceiron")
say("outfit", "faolan", "yes", "yes")
equal(1, values[Storage.OutfitQuest.DefaultStart], "Ceiron opens the outfit log")
equal(1, items[4867], "botanist's container")

new()
local burden = quest.U9_60.BigfootsBurden
values[burden.QuestLine], values[burden.Test] = 5, 98
meet("gnomerik")
topic = 33
say("result")
meet("gnomerik")
say("test")
equal(98, values[burden.Test], "failed test needs a beer")
items[15794] = 1
script("quests/bigfoot_burden/actions_beer").onUse(player, carried(15794))
say("test")
equal(0, values[burden.Test], "beer allows a fresh test")

new()
local display = script("actions/object/golden_outfit_display")
local statue = { getId = function() return 31509 end, getPosition = player.getPosition }
function statue:transform(id) self.result = id end
values[quest.U12_15.GoldenOutfits] = 2
display.onUse(player, statue)
equal(nil, statue.result, "incomplete outfit")
values[quest.U12_15.GoldenOutfits] = 3
display.onUse(player, statue)
equal(31500, statue.result, "full outfit")

do
	local world = {}
	Game.getStorageValue = function(key) return world[assert(key)] or -1 end
	Game.setStorageValue = function(key, value) world[assert(key)] = value end
	addEvent = function() end
	local hero = "quests/hero_of_rathleton/"
	local keys = GlobalStorage.HeroRathleton
	for i, room in ipairs({
		{ "glooth_horror", keys.SecondMachines, Position(33561, 31954, 15) },
		{ "lava", keys.FourthMachines, Position(33552, 32049, 15) },
		{ "professor_maxxen", keys.ThirdMachines, Position(33711, 32052, 15) },
	}) do
		new()
		world[room[2]] = 8
		local enter = script(hero .. "movements_" .. room[1]).onStepIn
		enter(player, {}, Position(1, 1, 1))
		assert(position ~= room[3], "needs the pipe")
		meet("strange_pipe" .. i)
		enter(player, {}, Position(1, 1, 1))
		equal(room[3], position, "pipe opens " .. room[1])
	end
	for _, machine in ipairs({
		{ "deep_terror", keys.DeepRunning, keys.FirstMachines },
		{ "glooth_horror", keys.HorrorRunning, keys.SecondMachines },
	}) do
		local use = script(hero .. "actions_machines_" .. machine[1]).onUse
		local item = { itemid = 21743, transform = function(self, id) self.itemid = id end }
		world[machine[2]], world[machine[3]] = 1, 0
		use(player, item)
		equal(21743, item.itemid, "busy room")
		world[machine[2]] = 0
		use(player, item)
		equal(1, world[machine[3]], "free room")
	end
	new()
	local shortcut = script(hero .. "movements_fast_way").onStepIn
	local pad = { actionid = 24869 }
	shortcut(player, pad, { y = 1, sendMagicEffect = function() end })
	assert(position ~= Position(33740, 31940, 15))
	script(hero .. "actions_reward").onUse(player)
	shortcut(player, pad, { y = 1, sendMagicEffect = function() end })
	equal(Position(33740, 31940, 15), position, "Maxxen's chest opens the shortcut")

	local boss, kind = anything(), anything()
	local court = quest.U12_00.TheDreamCourts
	local tiles = court.BurriedCatedralGlobal.FacelessTiles
	world[tiles] = 4
	Game.createMonsterType = function() return kind end
	dofile(root .. "monster/quests/the_dream_courts/bosses/faceless_bane.lua")
	boss.getName = function() return "Faceless Bane" end
	boss.registerEvent = function(self, name) self.shield = name end
	boss.unregisterEvent = function(self, name) if self.shield == name then self.shield = false end end
	boss.setStorageValue = player.setStorageValue
	Game.getSpectators = function() return { boss } end
	kind.onSpawn(boss)
	equal(0, values[court.BurriedCatedral.FacelessLifes], "new boss lives")
	equal(0, world[tiles], "no steps from the last team")
	equal("facelessHealth", boss.shield, "boss starts protected")
	local step = script("quests/the_dream_courts_quest/movements_facelessTiles").onStepIn
	for i = 1, 6 do step(player, anything()) end
	equal(false, boss.shield, "tiles remove protection")

	local spawn = Game.createMonster
	local sparks = 0
	Game.createMonster = function(name)
		equal("Spark of Destruction", name, "World Devourer spark")
		sparks = sparks + 1
	end
	script("quests/heart_of_destruction/actions_final_lever")
	sparkSpawnCount = 4
	sparkDevourerSpawn()
	equal(4, sparks, "four replacement sparks")
	Game.createMonster = spawn
	Game.createMonsterType, Game.getStorageValue, Game.setStorageValue, Game.getSpectators, addEvent = nil, nil, nil, nil, nil
end

new()
local foolish = quest.U8_1.WhatAFoolishQuest
values[foolish.Questline] = 19
Game.createItem = function() end
assert(script("quests/what_a_foolish_quest/action_cat_basket").onUse(player, nil, nil, nil, Position(32314, 31746, 9)))
equal(1, values[foolish.CatBasket], "basket still works if Kitty cannot spawn")
Game.createItem = nil

-- Santiago lets somebody who already has the club come back with the legs.
local start = quest.U8_2.TheBeginningQuest
new()
values[start.SantiagoNpcGreetStorage], items[3562] = 3, 1
player.getSlotItem = function() return { itemid = 3562 } end
meet("santiago")
say("yes", "action")
equal(1, items[3270], "club")
equal(5, values[start.SantiagoNpcGreetStorage], "after the club")
items[7882] = 2
assert(not meet("santiago"))
equal(2, items[7882], "two legs stay")
items[7882] = 6
assert(meet("santiago"))
equal(7, values[start.SantiagoNpcGreetStorage], "accepted at five")
meet("santiago")
equal(3, items[7882], "one hand-in")
equal(100, experience, "one reward")
say("right", "yes", "yes", "yes", "yes", "yes")
equal(13, values[start.SantiagoNpcGreetStorage], "sent to Zirella")
equal(11, values[start.SantiagoQuestLog], "Cockroach Plague complete")

-- Zirella's firewood: a branch from a dead tree, pushed to her cart and used with it.
local ground = {}
Tile = function(pos)
	return { getItemById = function(_, id) return ground[pos] == id and {} or nil end }
end
Game.createItem = function(id, _, pos) ground[pos] = id end
new()
meet("zirella")
local firewood = "quests/the_beginning/actions_firewood"
local tree, branch = unpack(scripts(firewood))
equal(7753, tree.itemId, "dead tree")
equal(7752, branch.itemId, "branch")
assert(not tree.onUse(player), "no branch before she asks")
say("yes", "yes", "yes", "yes", "yes", "yes", "yes")
equal(6, values[start.ZirellaNpcGreetStorage], "she explained it all")
local here = player:getPosition()
assert(tree.onUse(player))
equal(7752, ground[here], "the branch lies on the ground")
local removed = 0
local wood = { remove = function() removed = removed + 1 end }
assert(not branch.onUse(player, wood, here, { itemid = 7753 }, here), "only her cart takes it")
assert(branch.onUse(player, wood, here, { itemid = 7751 }, here))
equal(1, removed, "the branch is used up")
equal(7, values[start.ZirellaNpcGreetStorage], "delivered")
equal(7, values[start.ZirellaQuestLog], "quest log")
assert(not branch.onUse(player, wood, here, { itemid = 7751 }, here), "one branch is enough")
experience = 0
meet("zirella")
say("yes")
equal(50, experience, "reward")
equal(8, values[start.ZirellaNpcGreetStorage], "done")

-- Albinius buys tomes and still accepts the separate temple donation.
new()
meet("albinius")
say("tomes", "buy")
assert(opened)
local goods = {}
for _, offer in ipairs(shop) do goods[offer.clientId] = offer end
equal(3, #shop, "one shop with all three goods")
equal(30, goods[23986].sell, "heavy old tome")
equal(25000, goods[51442].buy, "scroll")
equal(30000, goods[51443].buy, "etcher")
items[23986] = 10
say("temple", "yes", "yes")
equal(5, items[23986], "one donation")
equal(1, values[quest.U11_02.ForgottenKnowledge.Tomes], "temple")

-- Hugo makes the outfit first. Both of Simon's offers lead to the staff.
local beggar = quest.U7_8.BeggarOutfits
for _, gender in ipairs({ PLAYERSEX_MALE, PLAYERSEX_FEMALE }) do
	new()
	sex, items[5883] = gender, 200
	meet("simon_the_beggar")
	say("100 ape fur", "yes")
	equal(200, items[5883], "no fur before Hugo")
	equal(40000, money, "no early payment")
	meet("hugo")
	say("outfit", "yes", "yes")
	items[5913], items[5878], items[5894], items[5921] = 20, 50, 10, 30
	say("20 brown pieces of cloth", "yes", "50 minotaur leathers", "yes", "10 bat wings", "yes", "30 heaven blossoms", "yes")
	equal(5, values[beggar.BeggarOutfit], "Hugo is sewing")
	now = now + 86401
	say("outfit", "yes")
	equal(6, values[beggar.BeggarOutfit], "Hugo is done")
	meet("simon_the_beggar")
	say("100 ape fur", "yes")
	equal(6, values[beggar.BeggarOutfit], "no deal yet")
	say("outfit", "yes", "yes")
	equal(7, values[beggar.BeggarOutfit], "deal")
	money = 19999
	say("100 ape fur", "yes")
	equal(200, items[5883], "no partial payment")
	money = 40000
	say("100 ape fur", "yes", "100 ape fur", "yes")
	equal(8, values[beggar.BeggarOutfit], "paid")
	equal(100, items[5883], "fur once")
	equal(20000, money, "gold once")
	if sex == PLAYERSEX_MALE then
		say("beard", "100 ape fur", "yes", "beard")
		equal(9, values[beggar.BeggarOutfit], "potion takes time")
		now = now + 432000
		say("beard")
		assert(outfits[153][1])
	else
		say("gypsy dress")
		assert(outfits[157][1])
	end
	equal(10, values[beggar.BeggarOutfit], "first addon")
	say("addon", "staff", "yes", "yes")
	equal(11, values[beggar.BeggarOutfit], "staff requested")
	items[6107] = 2
	say("staff", "yes", "staff", "yes", "100 ape fur", "yes")
	assert(outfits[153][2] and outfits[157][2])
	equal(1, items[6107], "staff once")
	equal(100, items[5883], "no more fur")
	equal(20000, money, "no further charge")
end

-- Bozo must not credit the prank until Sam has the signed contract.
local fool = quest.U8_1.WhatAFoolishQuest
local sign = script("quests/what_a_foolish_quest/action_contract").onUse
new()
values[fool.Questline] = 28
meet("bozo")
say("mission")
equal(4, values[fool.Mission9], "sign the contract")
local ink = carried(127)
assert(not sign(player, ink, nil, { itemid = 129 }))
meet("sam")
say("2000 steel shields", "yes", "yes", "2000 steel shields", "yes", "yes", "contract", "yes")
equal(1, items[129], "one unsigned contract")
equal(0, values[fool.Contract], "unsigned")
meet("bozo")
say("mission", "yes")
equal(29, values[fool.Questline], "too soon to report")
assert(sign(player, ink, nil, carried(129)))
equal(0, items[127], "ink used")
equal(1, items[128], "signed")
meet("sam")
say("2000 steel shields", "yes", "yes")
equal(0, items[129], "no second contract while carrying the signed one")
say("contract", "yes", "2000 steel shields", "yes", "yes")
equal(0, items[128], "Sam has it")
equal(0, items[129], "no new order")
equal(1, values[fool.Contract], "returned")
meet("bozo")
say("mission", "yes")
equal(5, values[fool.Mission9], "ninth mission complete")
equal(30, values[fool.Questline], "next prank")

local isles, ice = quest.U7_8.TheShatteredIsles, quest.U8_0.TheIceIslands
for _, progress in ipairs({ 8, 9 }) do
	new()
	values[isles.RaysMission2], values[ice.Questline] = 1, progress
	meet("duncan")
	say("mission", "yes")
	items[6125] = 2
	say("mission", "yes", "mission", "yes")
	equal(1, items[6125], "one tortoise egg")
	equal(2, values[isles.TortoiseEggNargorDoor], "egg rescued")
	equal(16, values[isles.ReputationInSabrehaven], "reputation")
	equal(progress == 9, achievements["Animal Activist"] == true, "seal mission also required")
end

new()
values[ice.Questline] = 5
meet("siflind")
say("mission", "yes")
local ants = script("quests/the_ice_islands_quest/actions_anthill").onUse
local jug = carried(7243)
ants(player, jug, nil, { itemid = 1079 }, Position(1, 1, 1))
equal(7244, jug.itemid, "filled")
items[7243] = 1
ants(player, jug, nil, { itemid = 4940 }, Position(32360, 31366, 7))
equal(1, items[7244], "wrong mast")
ants(player, jug, nil, { itemid = 4940 }, Position(32360, 31365, 7))
equal(0, items[7244], "filled jug used")
equal(1, items[7243], "spare empty jug stays")
equal(3, values[ice.Mission03], "ants released")
say("mission", "yes", "yes")
equal(8, values[ice.Questline], "Siflind gives the next mission")

local post = quest.U7_24.ThePostmanMissions
new()
values[post.Mission01], values[post.Mission02] = 6, 2
meet("kevin")
say("mission", "yes", "yes")
meet("a_strange_fellow")
say("yes", "hat", "yes")
equal(1, items[3216], "bill stays until he admits who he is")
say("hat", "hat", "hat", "hat", "bill", "yes")
equal(0, items[3216], "bill delivered")
equal(2, values[post.Mission03], "delivery counted")
meet("kevin")
say("mission", "yes")
equal(3, values[post.Mission03], "Kevin accepts the report")

new()
values[post.Mission01], values[post.Mission08], values[post.Rank] = 6, 2, 3
items[3219] = 1
meet("kevin")
say("mission", "yes", "advancement", "yes", "advancement", "yes")
equal(4, values[post.Rank], "special operations")
equal(1, items[2957], "one post horn")
equal(nil, items[3252], "no horn of sundering")
say("mission", "yes")
equal(1, values[post.Mission09], "letters to Santa")

local society = quest.U7_6.ExplorerSociety
new()
values[society.QuestLine] = 56
meet("lurik")
say("mission", "yes")
equal(nil, values[society.TheIslandofDragons], "portals required")
values[society.TheAstralPortals] = 56
say("mission", "yes")
equal(57, values[society.TheIslandofDragons], "offered after portals")
script("quests/the_explorer_society/actions_dragon").onUse(player, { uid = 40042 }, nil, nil, Position(1, 1, 1))
say("mission")
equal(59, values[society.QuestLine], "scale delivered")
equal(0, items[7314], "scale consumed")
equal(50, items[3035], "reward")
say("mission")
script("quests/the_explorer_society/actions_resonance").onUse(player, carried(7242), nil, { uid = 40043 }, Position(1, 1, 1))
say("mission")
equal(62, values[society.QuestLine], "ice music")
equal(1, values[society.IceMusicDoor], "astral bridge")

-- Each entrance remembers its own exit, even with earlier post officers already measured.
VOCATION = { BASE_ID = { KNIGHT = 4, PALADIN = 3, DRUID = 2, SORCERER = 1 } }
local enter = script("quests/elemental_spheres/movements_soil_entrance").onStepIn
local leave = script("quests/elemental_spheres/movements_soil_exit").onStepIn
local measurements = { post.MeasurementsDove, post.MeasurementsLiane, post.MeasurementsChrystal, post.MeasurementsOlrik }
local exits = { Position(33264, 31835, 10), Position(33272, 31835, 10), Position(33268, 31840, 10), Position(33268, 31831, 10) }
for i, exit in ipairs(exits) do
	new()
	for j, key in ipairs(measurements) do
		equal(10129 + j, key, "original Postman storage")
		values[key] = j == i and 0 or 1
	end
	player.getVocation = function() return { getBaseId = function() return 5 - i end } end
	enter(player, { uid = 1061 + i })
	equal(0, values[measurements[i]], "entry does not take measurements")
	equal(1, values[41662 + i], "sphere entered")
	leave(player)
	equal(exit, position, "correct exit " .. i)
	equal(0, values[41662 + i], "sphere cleared")
	for j, key in ipairs(measurements) do equal(j == i and 0 or 1, values[key], "measurements kept") end
end

-- The same AID is on the floor and door. Only the door takes the key.
dofile(root .. "startup/tables/door_quest.lua")
local guild = quest.U8_2.TheThievesGuildQuest
local door = { itemid = 7941, actionid = guild.Mission04 }
local tile = QuestDoorAction[door.actionid].itemPos[1]
assert(tile.x == 32359 and tile.y == 32787 and tile.z == 6)
local key = script("quests/the_thieves_guild_quest/actions_fish_napping_key")
local slip = script("quests/the_thieves_guild_quest/actions_fish_napping_door")
equal(door.actionid, slip.actionId, "door registered on map AID")
new()
values[guild.Questline], items[7939] = 6, 1
meet("dorian")
say("mission")
meet("chantalle")
say("key")
local stolen = carried(7934)
assert(not key.onUse(player, stolen, nil, { itemid = 409, actionid = door.actionid }))
slip.onUse(player, door)
equal(nil, position, "key required")
assert(key.onUse(player, stolen, nil, door))
equal(0, items[7934], "key broke")
equal(Position(32359, 32788, 6), position, "inside")

RETURNVALUE_NOERROR = 0
Game.createItem = function(id) return { itemid = id, getCount = function() return 1 end } end
ItemType = function()
	return { isRune = function() return false end, getArticle = function() return "a" end, getName = function() return "goldfish" end }
end
player.addItemEx = function(_, item)
	player:addItem(item.itemid)
	return RETURNVALUE_NOERROR
end
script("actions/other/others/quest_system2").onUse(player, { uid = 9266 })
equal(3, values[guild.Mission06], "fish taken")
slip.onUse(player, { itemid = 409, actionid = door.actionid })
equal(Position(32359, 32788, 6), position, "floor is not a door")
slip.onUse(player, door)
equal(Position(32359, 32786, 6), position, "out again")
meet("dorian")
say("mission", "yes")
equal(4, values[guild.Mission06], "Dorian takes the fish")

-- The book in the Dream Courts counts the step before it takes anybody away.
local court = quest.U12_00.TheDreamCourts
local bookUse
WorldBehavior = function() return { register = function(self) bookUse = self.onUse end } end
dofile(root .. "scripts/world_behaviors/dream_courts_book.lua")
local arrival = Position(33640, 32561, 13)
local context = { relation = function(_, name)
	assert(name == "destination")
	return { getPosition = function() return arrival end }
end }
new()
values[court.HauntedHouse.Questline], values[court.BurriedCatedral.WordCount] = 2, 3
assert(bookUse(context, player))
equal(2, values[court.HauntedHouse.Questline], "three words are too few")
equal(nil, position, "nobody is moved")
values[court.BurriedCatedral.WordCount] = 4
assert(bookUse(context, player))
equal(3, values[court.HauntedHouse.Questline], "the book is read")
equal(nil, position, "still at the table")
values[court.HauntedHouse.Questline] = 4
local bossRests = true
player.canFightBoss = function(_, name)
	equal("Faceless Bane", name, "the lever's own waiting time")
	return not bossRests
end
assert(bookUse(context, player))
equal(nil, position, "the boss needs its rest")
bossRests = false
assert(bookUse(context, player))
equal(arrival, position, "after the chants the book leads in")

-- The sea serpent's lookout goes by the tile, not by where the player is by then.
local plain = Position
Position = function(x, y, z)
	if type(x) == "table" then return plain(x.x, x.y, x.z) end
	return plain(x, y, z)
end
local ladder = script("quests/the_hunt_for_the_sea_serpent/movements_teleports").onStepIn
new()
position = Position(31943, 31046, 3)
ladder(player, nil, Position(31943, 31046, 2), nil)
equal(Position(31943, 31044, 7), position, "down from the lookout")

-- Only the travel word of a grand postman is cheaper, and Nargor needs the pirates' permission.
local discountOf = assert(read("data/npclib/npc_system/custom_modules.lua"):match("(local travelDiscounts.-\nend)\n"))
assert(loadstring(discountOf))()
new()
equal(0, StdModule.travelDiscount(npc, player, "postman"), "no postman")
values[post.Rank] = 2
equal(0, StdModule.travelDiscount(npc, player, { "postman" }), "a postman pays all")
values[post.Rank] = 3
equal(10, StdModule.travelDiscount(npc, player, "postman"), "grand postman")
equal(10, StdModule.travelDiscount(npc, player, { "postman" }), "grand postman in a list")
values[post.Rank] = 5
equal(10, StdModule.travelDiscount(npc, player, "postman"), "arch postman")

-- The captains' real keywords, with a travel that only notes where it goes.
local answer, sailed
StdModule.say = function(_, _, _, _, parameters)
	if not focused then return false end
	answer = parameters.text
	return true
end
StdModule.travel = function(_, _, _, _, parameters)
	sailed = parameters.destination
	return true
end
string.titleCase = string.titleCase or function(text) return text end
KeywordHandler = nil
dofile("data/npclib/npc_system/keyword_handler.lua")
local makeKeywords, keywords = KeywordHandler.new, nil
KeywordHandler.new = function(...)
	keywords = makeKeywords(...)
	return keywords
end
local function captain(name)
	dofile(root .. "npc/" .. name .. ".lua")
end
local function tell(...)
	answer, sailed = nil, nil
	for _, message in ipairs({ ... }) do keywords:processMessage(npc, player, message) end
end
captain("sebastian")
new()
tell("nargor", "yes")
assert(not answer and not sailed, "no way to Nargor")
tell("liberty bay", "yes")
equal(Position(32316, 32702, 7), sailed, "home is always open")
tell("liberty bay", "nargor", "yes")
equal(nil, sailed, "a refused Nargor does not sail to Liberty Bay")
values[isles.AccessToNargor] = 1
tell("liberty bay", "nargor", "yes")
equal(Position(32025, 32812, 7), sailed, "with permission")
focused = false
assert(not keywords:processMessage(npc, player, "hi nargor"), "a greeting is left for the greeting")
focused = true

-- A captain with a discount names the price that he takes.
local function prices(node)
	local text = node.parameters and node.parameters.text
	for _, child in ipairs(node.children) do
		if text and child.parameters and child.parameters.discount and child.callback == StdModule.travel then
			assert(not text:find("%d+ gold"), "fixed price: " .. text)
			assert(not text:find("|TRAVELCOST|", 1, true) or node.parameters.cost and node.parameters.discount, "price without a cost: " .. text)
		end
		prices(child)
	end
end
for _, name in ipairs({ "captain_max", "buddel", "buddel_helheim", "buddel_okolnir", "buddel_raider_camp", "buddel_tyrsung" }) do
	captain(name)
	prices(keywords:getRoot())
end

-- Buddel sometimes loses his way, but he never takes a ring that was not offered.
local ringTaken, chance = false, math.random
player.getItemCount = function(_, id) return id == 3097 and 1 or items[id] or 0 end
local takeItem = player.removeItem
player.removeItem = function() ringTaken = true return true end
math.random = function() return 1 end
for _, name in ipairs({ "buddel", "buddel_helheim", "buddel_okolnir", "buddel_raider_camp", "buddel_tyrsung" }) do
	captain(name)
	new()
	values[quest.U8_0.BarbarianTest.Questline] = 8
	tell("svargrond", "no", "yes")
	if not sailed then tell("okolnir", "no", "yes") end
	assert(sailed and not ringTaken, name .. " sails for gold")
end
math.random, player.removeItem = chance, takeItem

-- Who was turned away gets no quest by talking on.
KeywordHandler = { new = anything }
getPlayerStorageValue = function(_, key) return values[key] or -1 end
for name, word in pairs({ atrad = "addon", emperor_rehal = "nokmir" }) do
	new()
	values[quest.U8_4.TheHiddenCityOfBeregar.JusticeForAll] = 1
	player.getCondition = function() return false end
	meet(name)
	focused = false
	say(word)
	equal(0, topic, name .. " hears nothing")
	focused = true
	say(word)
	assert(topic > 0, name .. " listens in a conversation")
end

-- Jack sends the player to Zelos, including somebody sent there before the door was fixed.
dofile("data/libs/tables/doors.lua")
dofile("data/scripts/actions/doors/quest_door.lua")
local grave = quest.U12_20.GraveDanger
local zelos = grave.Bosses.KingZelos
local room = QuestDoorAction[zelos.Room].itemPos[1]
assert(room.x == 32173 and room.y == 31922 and room.z == 8)
local function useDoor(id, aid, pos)
	local gate = { itemid = id, actionid = aid, getPosition = anything }
	function gate:transform(newId) self.itemid = newId end
	event.onUse(player, gate, nil, nil, pos)
	return position == pos
end
new()
player.getLevel = function() return 250 end
meet("jack_springer")
say("late", "report", "ultimate", "threat")
equal(nil, values[zelos.Room], "the graves come first")
values[grave.Graves.Progress] = 12
say("report", "ultimate")
equal(nil, values[zelos.Room], "wait for the threat")
assert(not useDoor(6260, zelos.Room, room))
say("threat")
equal(1, values[grave.Stage], "sent to Zelos")
equal(2, values[grave.Questline], "last mission")
equal(1, values[zelos.Room], "Jack opens the door")
assert(useDoor(6260, zelos.Room, room))
values[zelos.Room] = nil
meet("jack_springer")
say("late", "report")
equal(1, values[zelos.Room], "Jack's reminder opens the door too")
values[zelos.Room], values[zelos.Killed] = nil, 1
say("report")
equal(nil, values[zelos.Room], "no reminder after Zelos")

-- The last two gates need the level on both the gate and the ground in World mode.
dofile(root .. "startup/tables/door_level.lua")
dofile("data/scripts/actions/doors/level_door.lua")
local layer = read(root .. "world/systems/door_level.layer.json")
local objects = assert(layer:match('"objects"%s*:%s*(%b[])'))
local seen, gates = {}, {}
for object in objects:gmatch("%b{}") do
	local id = assert(object:match('"id"%s*:%s*"([^"]+)"'))
	assert(not seen[id], "duplicate door " .. id)
	seen[id] = true
	if object:match('"aid"%s*:%s*1250%f[%D]') then
		gates[#gates + 1] = object:gsub("%s", "")
	end
end
for i, pos in ipairs({ Position(32094, 31945, 13), Position(32114, 31998, 13) }) do
	local slot = i + 3
	local entry = assert(LevelDoorAction[1250].itemPos[slot], "missing level gate " .. pos.x)
	assert(LevelDoorAction[1250].itemId == false and Position(entry) == pos)
	for j, part in ipairs({ "item", "ground" }) do
		local object = assert(gates[2 * (slot - 1) + j], "missing World " .. part)
		local hex = assert(object:match('"id":"legacy%.leveldooraction%.1250%.(%x+)"'))
		local selector = string.format('"itemId":%d,"part":"%s","position":{"x":%d,"y":%d,"z":13}', j == 1 and 30038 or 29022, part, pos.x, pos.y)
		assert(#hex == 12 and object:find(selector, 1, true), selector)
	end
	new()
	for _, level in ipairs({ 249, 250 }) do
		player.getLevel = function() return level end
		equal(level == 250, useDoor(30038, 1250, pos), "gate at level " .. level)
	end
end

-- A player can leave while the NPC's reply is waiting.
local errors = {}
logger = { error = function(message) errors[#errors + 1] = message end }
Npc = setmetatable({}, { __call = function(_, id) if id == 10 then return npc end end })
dofile("data/npclib/npc.lua")
Player = function() return nil end
SayEvent(10, 1, "Hello!")
equal(0, #errors, "no error after logout")
SayEvent(11, 1, "Hello!")
assert(#errors == 1 and errors[1]:find("Npc parameter"), "a missing NPC still matters")

-- The healing rock in Gray Beach had the banker rock's name.
assert(read("data-otservbr-global/npc/rock_with_a_soft_spot.lua"):find('^local internalNpcName = "Rock With A Soft Spot"\n'), "the healing rock's own name")
print("quest repairs: ok")
