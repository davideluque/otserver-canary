-- Run from the repository root with luajit. Keep storage and inventory across conversations.
local root = "data-otservbr-global/"
dofile(root .. "lib/core/storages.lua")
local quest = Storage.Quest
local file = assert(io.open("data/npclib/npc.lua"))
assert(loadstring(assert(file:read("*a"):match("function MsgContains.-\nend\n"))))()
file:close()

function table.contains(list, value)
	for _, entry in ipairs(list) do
		if entry == value then return true end
	end
	return false
end

local function stub()
	return setmetatable({}, { __index = function(self) return function() return self end end })
end

local positions = {}
function Position(x, y, z)
	if type(x) == "table" then return Position(x.x, x.y, x.z) end
	local key = string.format("%d,%d,%d", x, y, z)
	positions[key] = positions[key] or { x = x, y = y, z = z, sendMagicEffect = function() end }
	return positions[key]
end

local values, items, money, position, addons, now
local topic, talk, greet, reply, npcType, events, entrances
local player, npc = stub(), stub()
player.uid = 1
Player = function(who) if who == player then return player end end
player.getPlayer = Player
player.getId = function() return 1 end
player.getPosition = function() return position or Position(1, 1, 7) end
player.teleportTo = function(_, pos) position = Position(pos) return true end
player.getStorageValue = function(_, key) return values[assert(key, "missing storage")] or -1 end
player.setStorageValue = function(_, key, value) values[assert(key)] = value end
player.getItemCount = function(_, id) return items[id] or 0 end
player.addItem = function(_, id, count)
	items[id] = player:getItemCount(id) + (count or 1)
	return true
end
player.removeItem = function(_, id, count)
	if player:getItemCount(id) < count then return false end
	items[id] = items[id] - count
	return true
end
player.getMoney = function() return money end
player.getBankBalance = function() return 0 end
player.removeMoneyBank = function(_, amount)
	if money < amount then return false end
	money = money - amount
	return true
end
player.hasOutfit = function(_, id, addon) return not addon or addons[id * 10 + addon] end
player.addOutfitAddon = function(_, id, addon)
	assert(not player:hasOutfit(id, addon), "duplicate addon")
	addons[id * 10 + addon] = true
end
os.time = function() return now end
Game = { createNpcType = function() npcType = stub() return npcType end }
FocusModule, KeywordHandler, StdModule = { new = stub }, { new = stub }, {}
CALLBACK_GREET, CALLBACK_MESSAGE_DEFAULT = "greet", "talk"
NpcHandler = { new = function()
	local handler = stub()
	handler.checkInteraction = function() return true end
	handler.getTopic = function() return topic end
	handler.setTopic = function(_, _, value) topic = value end
	handler.say = function(_, text, speaker, listener)
		assert(speaker == npc and listener == player, "wrong NPC speech arguments")
		reply = text
	end
	handler.setCallback = function(_, kind, callback)
		if kind == "talk" then talk = callback end
		if kind == "greet" then greet = callback end
	end
	return handler
end }

local function meet(name)
	topic, talk, greet, reply = 0, nil, nil, nil
	dofile(root .. "npc/" .. name .. ".lua")
	if greet then greet(npc, player, "hi") end
end
local function say(...)
	for _, message in ipairs({ ... }) do talk(npc, player, 0, message) end
end

function Action()
	local event = stub()
	event.register = function(self) events[#events + 1] = self end
	event.position = function(_, pos) entrances[#entrances + 1] = Position(pos) end
	return event
end
MoveEvent, CreatureEvent = Action, Action
local function script(path)
	events, entrances = {}, {}
	dofile(root .. "scripts/" .. path .. ".lua")
	return unpack(events)
end

local failed, total = 0, 0
local function check(name, run)
	values, items, money, position, addons, now = {}, {}, 4000, nil, {}, 1000000
	total = total + 1
	local ok, err = pcall(run)
	if not ok then
		failed = failed + 1
		print(name, err)
	end
end

local society = quest.U7_6.ExplorerSociety
check("1 Angus", function()
	values[society.TheSpectralStone], values[society.QuestLine], values[society.SpectralStone] = 51, 51, 1
	meet("mortimer")
	say("mission")
	assert(values[society.QuestLine] == 52)
	meet("angus")
	say("mission", "yes")
	assert(#reply == 2 and values[society.SpectralStoneDoor] == 1)
	say("yes", "mission", "yes")
	assert(items[4840] == 1 and values[society.QuestLine] == 53 and values[society.TheSpectralStone] == 53)
end)

local isles = quest.U7_8.TheShatteredIsles
check("2 Counterspell", function()
	meet("chondur")
	say("counterspell")
	assert(not values[isles.TheCounterspell])
	values[isles.DragahsSpellbook] = 1
	say("counterspell")
	assert(values[isles.TheCounterspell] == 0)
	meet("chondur")
	say("counterspell", "yes", "yes")
	assert(values[isles.TheCounterspell] == 1, "cannot resume at zero")
	for step, corpse in ipairs({ 4330, 3994, 4095 }) do -- chicken, rat, black sheep
		items[corpse] = 2
		say("counterspell", "yes", "yes")
		assert(values[isles.TheCounterspell] == step + 1 and items[corpse] == 1, "a second yes takes a second corpse")
	end
	values[isles.TheCounterspell], items[4330] = 4, 1
	say("counterspell", "yes", "yes")
	assert(values[isles.TheCounterspell] == 4 and items[4330] == 1)
end)

check("3 Julius", function()
	local blood = quest.U8_4.BloodBrothers
	meet("julius")
	player.getSlotItem = function() return { itemid = 3083 } end
	say("mission", "yes", "mission")
	assert(values[blood.Mission01] == 2)
	player.getSlotItem = function() end
	meet("julius")
	say("mission")
	assert(topic == 2 and reply:find("garlic bread"), "missing bread question")
	items[8194] = 2
	say("garlic bread", "yes", "mission", "aaah", "mission", "aaah")
	assert(values[blood.Mission01] == 4 and items[8194] == 1)
end)

check("4 Mahrdis", function()
	local tomb = quest.U7_4.TheAncientTombs
	local enter = script("quests/the_ancient_tombs/movements_enter_mahrdis_room").onStepIn
	local exit = script("quests/the_ancient_tombs/movements_tomb_teleport").onStepIn
	local outside = Position(1, 2, 3)
	enter(player, nil, nil, outside)
	assert(position == outside)
	values[tomb.DefaultStart] = 1
	enter(player, nil, nil, outside)
	assert(position == outside, "another tomb opens this one")
	values[tomb.MahrdisTreasure] = 1
	enter(player, nil, nil, outside)
	assert(values[tomb.MahrdisTreasure] == 2)
	exit(player, { uid = 3952 })
	assert(position == Position(33250, 32832, 8))
	enter(player, nil, nil, outside)
	assert(position == Position(33190, 32947, 15), "locked out at two")
	assert(values[tomb.MahrdisTreasure] == 2 and not next(items))
	items[3240] = 1
	exit(player, { uid = 3952 })
	assert(position == Position(33126, 32591, 15) and items[3240] == 0)
	enter(player, nil, nil, outside)
	exit(player, { uid = 3952 })
	assert(position == Position(33250, 32832, 8) and items[3240] == 0)
end)

local boss = script("quests/killing_in_the_name_of/movements_boss").onStepIn
assert(#entrances == 35)
for _, pad in ipairs(entrances) do
	check("6 boss pad " .. pad.x .. "," .. pad.y, function()
		local center, dx, dy, spawn, name, timer
		local outside = Position(1, 2, 3)
		local busy = true
		roomIsOccupied = function(pos, players, x, y)
			assert(players)
			center, dx, dy = pos, x, y
			return busy
		end
		Game.createMonster = function(kind, pos)
			assert(type(kind) == "string", "expected one boss name")
			assert(not spawn, "second boss")
			name, spawn = kind, pos
			return {}
		end
		local cleared, stopped = 0, nil
		clearBossRoom = function(id, pos, players)
			assert(id == nil and pos == center and not players)
			cleared = cleared + 1
		end
		stopEvent = function(event) stopped = event end
		addEvent = function(callback, delay, id, pos, players, x, y, exit)
			assert(callback == clearBossRoom)
			assert(delay == 600000 and id == player.uid and exit == outside)
			assert(pos == center and not players and x == dx and y == dy)
			timer = 77
			return timer
		end
		local function step()
			position = pad
			boss(player, nil, pad, outside)
		end
		step()
		assert(position == outside and not spawn)
		setmetatable(values, { __index = function() return 1 end })
		step()
		assert(position == outside and not spawn and not next(values))
		busy = false
		local create = Game.createMonster
		Game.createMonster = function() end
		step()
		assert(position == outside and not timer and not next(values), "the chance is lost without a boss")
		Game.createMonster = create
		step()
		assert(timer and spawn and cleared == 0 and not stopped)
		if pad == Position(31978, 32853, 1) then
			assert(table.contains({ "brutus bloodbeard", "deadeye devious", "lethal lissy", "ron the ripper" }, name:lower()))
		end
		for _, pos in ipairs({ position, spawn }) do
			assert(pos.z == center.z and math.abs(pos.x - center.x) <= dx and math.abs(pos.y - center.y) <= dy, name .. " outside room")
		end
		step()
		assert(position == outside)
		for key in pairs(values) do values[key] = nil end -- the next one, before the ten minutes of the first are over
		spawn = nil
		step()
		assert(spawn and stopped == 77 and cleared == 1, "the old timer ends the new fight")
		addEvent = nil
	end)
end

check("7 Miraia", function()
	local cheese = quest.U8_1.TheTravellingTrader.Mission03
	meet("miraia")
	values[cheese] = 1
	say("scarab cheese", "yes", "scarab cheese", "yes")
	assert(items[169] == 2 and money == 3800 and values[cheese] == 2)
	for _, state in ipairs({ 3, -1 }) do
		values[cheese] = state
		say("scarab cheese", "yes")
		assert(values[cheese] == state and items[169] == 2 and money == 3800, "unoffered cheese")
	end
end)

for i, count in ipairs({ 5, 10 }) do
	check("8 Hjaern addon " .. i, function()
		local ice = quest.U8_0.TheIceIslands
		local done = 40 + 2 * i
		values[ice.Questline], values[ice.NorsemanOutfit], items[7290] = done - 2, i, 2 * count
		meet("hjaern")
		say("shard", "yes", "reward", "yes")
		assert(items[7290] == count and values[ice.Questline] == done, "extra shards taken")
		assert(player:hasOutfit(251, i) and player:hasOutfit(252, i))
		values[ice.Questline] = done - 1 -- old second payment
		meet("hjaern")
		say("reward", "reward")
		assert(values[ice.Questline] == done and items[7290] == count)
	end)
end

for i, word in ipairs({ "mandrake", "tribal masks" }) do
	check("9 Chondur " .. word, function()
		local shaman = quest.U7_8.ShamanOutfits
		local mission = i == 1 and shaman.MissionStaff or shaman.MissionMask
		local first, second, count = 3002, 5014, 1
		if i == 2 then
			first, second, count = 3348, 3403, 5
			values[shaman.AddonStaffMask], values[shaman.MissionStaff] = 2, 2
			player:addOutfitAddon(158, 2)
		end
		items[first], items[second] = 10, count * 2
		values[isles.TheCounterspell], values[isles.ADjinnInLove], values[isles.ReputationInSabrehaven] = 4, 5, 10
		meet("chondur")
		say(word)
		local early = topic
		meet("chondur")
		say("addon", i == 1 and "task" or "yes", "yes")
		assert(values[mission] == 1)
		meet("chondur")
		say(word, "yes")
		assert(values[mission] == 2 and player:hasOutfit(158, 3 - i))
		say(word, "yes")
		if i == 2 then say("addon", "yes", "yes", word, "yes") end
		assert(items[first] == 5 and items[second] == count and values[mission] == 2)
		assert(values[shaman.AddonStaffMask] == 2 * i and early == 0)
		topic = 4 + i
		say("yes")
		assert(items[first] == 5 and items[second] == count)
	end)
end

check("10 timed chest", function()
	local use = script("actions/other/others/quest_system2").onUse
	local key = quest.U7_6.TheApeCity.WitchesCapSpot
	ItemType = function()
		return { isRune = function() return false end, getArticle = function() return "" end, getName = function() return "item" end }
	end
	Game.createItem = function(id)
		return { itemid = id, getCount = function() return 1 end, decay = function() end }
	end
	RETURNVALUE_NOERROR = 0
	player.addItemEx = function(_, item) player:addItem(item.itemid) return 0 end
	local chest = { uid = 9256 }
	use(player, chest)
	assert(values[key] == now + 86400)
	now = now + 86399
	use(player, chest)
	assert(items[4829] == 1)
	now = now + 1
	use(player, chest)
	use(player, chest)
	assert(items[4829] == 2 and values[key] == now + 86400, "expired chest still empty")
	use(player, { uid = 9255 })
	use(player, { uid = 9255 })
	assert(items[4839] == 1)
	use(player, { uid = 9259 })
	assert(not items[10159])
	values[quest.U8_54.UnnaturalSelection.Mission01] = 1
	use(player, { uid = 9259 })
	use(player, { uid = 9259 })
	assert(items[10159] == 1)
end)

check("11 pie guards", function()
	local step = script("quests/what_a_foolish_quest/movements_destroy_pies").onStepIn
	local timer = quest.U8_1.WhatAFoolishQuest.PieBoxTimer
	local contents = 1
	local box = { getSize = function() return contents end }
	function box:transform(id)
		assert(player:removeItem(119, 1))
		player:addItem(id)
	end
	player.getItemById = function(_, id, deep) if deep and id == 119 and items[119] == 1 then return box end end
	meet("mirabell")
	items[3603] = 24
	say("flour", "yes", "pies", "yes")
	assert(items[119] == 1 and values[timer] > now)
	step(player, nil, nil, Position(1, 2, 3))
	local protected = position == Position(1, 2, 3) and items[119] == 1 and values[timer] > now
	contents = 0
	step(player)
	assert(items[119] == 0 and items[3135] == 1 and values[timer] == 1, "box not confiscated")
	assert(protected, "contents at risk")
	values[timer] = now + 100
	step(player)
	assert(values[timer] == now + 100)
end)

check("12 skulls", function()
	local step = script("quests/the_paradox_tower/movement_sacrifice_skulls").onStepIn
	local skulls, notices, flames = {}, 0, 0
	Tile = function(pos)
		return { getItemById = function(_, id)
			if id == 3114 and skulls[pos.x] then
				return { remove = function() skulls[pos.x] = nil end }
			end
		end }
	end
	Game.createItem = function(id) assert(id == 105) flames = flames + 1 end
	player.sendTextMessage = function(_, _, text)
		assert(not text:find("Krailos"))
		notices = notices + 1
	end
	for _, x in ipairs({ 32563, 32565, 32567 }) do skulls[x] = true end
	step(player)
	assert(not position and flames == 0)
	skulls[32569] = true
	step(player)
	assert(not next(skulls) and flames == 4)
	for _, x in ipairs({ 32563, 32565, 32567, 32569 }) do skulls[x] = true end
	step(player)
	assert(not next(skulls) and flames == 8)
	assert(values[quest.U7_24.TheParadoxTower.FirstParadoxAcess] == 1 and notices == 1)
	assert(position == Position(32479, 31923, 7))
	player.sendTextMessage = nil
end)

check("13 Carlos", function()
	local start = quest.U8_2.TheBeginningQuest
	values[start.CarlosNpcGreetStorage], items[3577] = 5, 1
	meet("carlos")
	say("yes", "ready")
	assert(values[start.CarlosNpcGreetStorage] == 6)
	npcType.onSellItem(npc, player, 3577, 0, 0, false, "meat", 0)
	assert(values[start.CarlosNpcGreetStorage] == 6)
	npcType.onSellItem(npc, player, 3577, 0, 1, false, "meat", 2)
	say("ready")
	assert(values[start.CarlosNpcGreetStorage] == 8 and values[start.CarlosQuestLog] == 7, "ready ignored")
	assert(reply[1]:find("bridge"))
	npcType.onSellItem(npc, player, 3582, 0, 1, false, "ham", 2)
	assert(values[start.CarlosNpcGreetStorage] == 8)
	values[start.CarlosNpcGreetStorage] = 6
	meet("carlos")
	npcType.onSellItem(npc, player, 3582, 0, 1, false, "ham", 2)
	assert(values[start.CarlosNpcGreetStorage] == 7)
	meet("carlos")
	assert(values[start.CarlosNpcGreetStorage] == 8)
end)

check("14 Haba", function()
	local hunt = quest.U8_2.TheHuntForTheSeaSerpent
	values[hunt.Direction] = 2
	meet("captain_haba_open_sea")
	for _, answers in ipairs({ { "wrong", "wrong", "wrong" }, { "straight", "larboard", "starboard" } }) do
		say("instructions", answers[1])
		assert(topic == 2)
		say(answers[2])
		assert(topic == 3, "missing third question")
		say(answers[3])
		assert(topic == 0 and values[hunt.Direction] == 2 and not values[hunt.SuccessSwitch])
	end
	say("starboard")
	assert(values[hunt.SuccessSwitch] == 1)
end)

local find = script("quests/the_explorer_society/actions_findings").onUse
getItemName = function(id) return tostring(assert(id)) end
for _, row in ipairs({
	{ 14029, 4834, society.JoiningTheExplorers, 2 },
	{ 40041, 4847, society.TheLizardUrn, 27 },
	{ 14030, 173, society.TheBonelordSecret, 30 },
	{ 14031, 13974, society.TheOrcPowder, 33 },
	{ 14032, 4844, society.TheElvenPoetry, 36 },
	{ 14033, 4841, society.TheMemoryStone, 39 },
	{ 14034, 4836, society.TheSpectralDress, 48 },
	{ 14035, 21378, society.CalassaQuest, 1 },
}) do
	check("15 finding " .. row[1], function()
		local uid, id, key, assigned = unpack(row)
		local chest = { uid = uid, itemid = 2473 }
		find(player, chest)
		assert(not next(items) and not next(values), "early reward")
		values[key], values[society.QuestLine] = assigned + 2, 56
		find(player, chest)
		assert(not items[id] and values[society.QuestLine] == 56)
		values[key] = assigned -- the main line is still wrong, from an old early find
		local give = player.addItem
		player.addItem = function() return nil end
		find(player, chest)
		player.addItem = give
		assert(not values[uid] and values[key] == assigned)
		find(player, chest)
		assert(items[id] == 1 and values[uid] == 1 and values[key] == assigned + 1)
		assert(values[society.QuestLine] == (uid == 14035 and 56 or uid == 14029 and 3 or assigned))
		find(player, chest)
		assert(items[id] == 1)
		values[key], values[society.QuestLine], values[society.TheAstralPortals], values[uid] = assigned, 56, 56, nil
		find(player, chest)
		assert(values[society.QuestLine] == 56, "a finished society goes back")
		values[society.TheAstralPortals], items[id] = nil, 1
		-- An old early pickup was later assigned again.
		values[key], items[id] = assigned, 0
		find(player, chest)
		assert(items[id] == 0 and values[key] == assigned)
		items[id] = 1
		find(player, chest)
		assert(items[id] == 1 and values[key] == assigned + 1)
	end)
end

check("16 Pythius", function()
	local death = script("quests/the_hidden_city_of_beregar/creaturescripts_pythius_the_rotten_kill").onDeath
	local summon = { getMaster = function() return player end }
	local destination = Position(32577, 31403, 15)
	death(npc, nil, nil, summon)
	assert(position == destination)
	position = nil
	death(npc, nil, nil, player)
	assert(position == destination)
	position = nil
	death(npc, nil, player, nil)
	death(npc, nil, player, { getMaster = function() end })
	death(npc, nil, player, { getMaster = function() return npc end })
	assert(not position and not next(items))
end)

check("17 Ahmet", function()
	local guild = quest.U8_2.TheThievesGuildQuest
	local kill = script("quests/thieves_guild/creaturescripts_nomad_kill").onDeath
	onDeathForParty = function(creature, killer, callback) callback(creature, killer) end
	values[guild.Mission04] = 2
	meet("ahmet")
	say("documents", "documents", "yes")
	assert(values[guild.Mission04] == 3 and not items[7866])
	kill(npc, nil, nil, player)
	assert(values[guild.Mission04] == 4)
	meet("ahmet")
	say("documents", "yes")
	assert(items[7866] == 1 and values[guild.Mission04] == 5, "kill ignored")
	values[guild.RewardOasis] = 1
	say("documents", "yes")
	assert(items[7866] == 1 and money == 3000)
	values[guild.Mission04], items[7866] = 3, nil
	meet("ahmet")
	say("documents", "yes")
	assert(not items[7866] and money == 3000, "documents without a kill")
end)

check("18 Collector", function()
	local rare, sample = script("quests/sea_of_light/actions_sea_of_light")
	local sea = quest.U8_54.SeaOfLight
	local well = Position(32011, 31709, 7)
	local crystals, samples = 3, 0
	local crystal = { remove = function() crystals = crystals - 1 end }
	local device = { transform = function(_, id) assert(id == 9699) samples = samples + 1 end }
	values[sea.Questline], values[sea.Mission3] = 7, 1
	assert(rare.onUse(player, crystal, nil, nil, well))
	position = nil
	assert(not rare.onUse(player, crystal, nil, nil, Position(1, 2, 3)))
	assert(rare.onUse(player, crystal, nil, nil, well), "replacement crystal rejected")
	assert(position == Position(32017, 31730, 8) and values[sea.Questline] == 8 and values[sea.Mission3] == 2)
	assert(sample.onUse(player, device, nil, { itemid = 9695 }), "the used collector looks refused")
	sample.onUse(player, device, nil, { itemid = 9695 })
	assert(not rare.onUse(player, crystal, nil, nil, well))
	assert(values[sea.Questline] == 9 and samples == 1 and crystals == 1)
end)

check("19 Rahemos' door", function()
	local lever = script("quests/the_ancient_tombs/actions_oasis_lever_door")
	local random = math.random
	math.random = function() return 1 end
	Tile = function() return { getItemById = function() end } end
	addEvent, Game.createItem = function() end, function() end
	lever.onUse(player, { itemid = 2772, transform = function() end }, nil, nil, Position(33122, 32764, 14))
	math.random = random
	assert(values[12107] == 1, "the open door sends the player back")
end)

check("20 Ape City's jars", function()
	local hammer = script("quests/the_ape_city/actions_mission09_snake_destroyer")
	local later
	addEvent = function(run, delay, ...)
		local args = { ... }
		assert(delay == 300000)
		later = function() run(unpack(args)) end
	end
	local place = Position(32800, 32500, 11)
	local jar = { itemid = 4995, getUniqueId = function() return 40092 end, getPosition = function() return place end }
	jar.transform = function(self, id) self.itemid = id end
	jar.decay = function() end -- the server never lets an item with a unique id decay
	Tile = function(pos) return { getItemById = function(_, id) if pos == place and jar.itemid == id then return jar end end } end
	assert(hammer.onUse(player, {}, nil, jar, place) and jar.itemid == 4996)
	assert(later, "a broken jar stays broken for everybody")
	later()
	assert(jar.itemid == 4995)
	jar = { itemid = 1 }
	later() -- nothing there to repair
end)

check("21 Cursed Crystal", function()
	local crystal = quest.U10_70.TheCursedCrystal
	local _, bones = script("quests/the_cursed_crystal/actions_Misc")
	local hollow = { actionid = 40002, itemid = 21572, getPosition = function() return Position(1, 1, 7) end }
	bones.onUse(player, hollow)
	assert(not items[21504], "blood without the bell")
	values[crystal.Oneeyedjoe], values[crystal.SheetOfPaper], values[crystal.SmallCrystalBell] = 2, 1, 1
	bones.onUse(player, hollow)
	assert(items[21504] == 1 and values[crystal.Oneeyedjoe] == 2, "wax before blood ends the quest")
	bones.onUse(player, hollow)
	assert(items[21504] == 1, "blood without a pause")
	items[21504], now = nil, now + 601
	bones.onUse(player, hollow)
	assert(items[21504] == 1, "lost blood ends the quest")
	values[crystal.Oneeyedjoe], now = 0, now + 601
	bones.onUse(player, hollow)
	assert(values[crystal.Oneeyedjoe] == 1)
	values[crystal.Oneeyedjoe], items[21504], now = 3, nil, now + 601
	bones.onUse(player, hollow)
	assert(not items[21504], "blood after the crystal is destroyed")

	-- The bell: also after the wax, once more for whoever lost it
	local bell = { actionid = 40001, getPosition = function() return Position(32031, 32914, 8) end }
	local paper = { actionid = 40001, getPosition = function() return Position(31974, 32907, 8) end }
	player.addItem = function(_, id)
		items[id] = player:getItemCount(id) + 1
		return { setAttribute = function() end }
	end
	values[crystal.Oneeyedjoe], values[crystal.SheetOfPaper], values[crystal.SmallCrystalBell] = 2, nil, nil
	bones.onUse(player, paper)
	bones.onUse(player, bell)
	assert(values[crystal.SheetOfPaper] == 1 and items[21554] == 1, "wax before paper and bell ends the quest")
	now = now + 601
	bones.onUse(player, bell)
	assert(items[21554] == 1, "a second bell for whoever has one")
	items[21554] = nil
	bones.onUse(player, bell)
	assert(items[21554] == 1, "a lost bell ends the quest")
	items[21554] = nil
	bones.onUse(player, bell)
	assert(not items[21554], "bells without a pause")
end)

check("21b Cursed Crystal, once more", function()
	local crystal = quest.U10_70.TheCursedCrystal
	values[crystal.Time], values[crystal.Oneeyedjoe] = now - 1, 4
	meet("one_eyed_joe")
	say("mission", "yes", "yes")
	assert(values[crystal.Oneeyedjoe] == 0)
	values[crystal.Oneeyedjoe] = 2
	say("job")
	assert(values[crystal.Oneeyedjoe] == 2, "talking wipes the second run")
end)

check("21c Cursed Crystal, two at the end", function()
	local crystal = quest.U10_70.TheCursedCrystal
	TCC_PILLARPETRIFIED = Position(31942, 32936, 10)
	position = TCC_PILLARPETRIFIED
	local ointment = script("quests/the_cursed_crystal/actions_Ointment")
	Tile = function() return { getItemById = function() end } end -- the one before has just destroyed it
	doSendMagicEffect = function() end
	local gone = { remove = function() end }
	values[crystal.Oneeyedjoe] = 2
	ointment.onUse(player, setmetatable({ itemid = 21506 }, { __index = gone }), nil, setmetatable({ itemid = 10420 }, { __index = gone }))
	assert(values[crystal.Oneeyedjoe] == 3)
end)

check("22 Names of the hunting tasks", function()
	local source = assert(io.open(root .. "lib/quests/killing_in_the_name_of.lua")):read("*a")
	assert(source:find('"muglex clan footman"', 1, true) and source:find('"minotaur bruiser"', 1, true), "kills don't count")
end)

assert(failed == 0, failed .. " of " .. total .. " quest step checks failed")
print("quest steps: " .. total .. " ok")
