-- Run from the repository root with luajit.
dofile("data-otservbr-global/lib/core/storages.lua")
local monsters, npcs, uses = {}, {}, {}
-- Known and left on purpose, with the reason
local exceptions = {
	["npc/wyda.lua: Storage.BloodHerbQuest"] = "missing Bored world change",
	["scripts/creaturescripts/monster/northern_pike.lua: slippery northern pike"] = "sources disagree on stats",
	["scripts/creaturescripts/monster/shargon_growth_check.lua: Death Reaper"] = "missing Shargon minion",
	["scripts/creaturescripts/monster/necromantic_minion.lua: necromantic energy"] = "missing Shargon mechanic",
	["scripts/creaturescripts/monster/omrafir_explode.lua: Omrafir2"] = "unverified final form",
	["scripts/spells/monster/mindmasher_summon.lua: Mindmasher summon"] = "missing boss and clones",
	["scripts/spells/monster/jewelry_chest_summon.lua: Chest Guard"] = "unknown chest encounter",
	["scripts/quests/what_a_foolish_quest/action_cat_basket.lua: Kitty"] = "missing invulnerable attacker",
}

-- The primal types are registered by a helper in the quest library.
Game = { createMonsterType = function(name)
	monsters[name:lower()] = true
	return { register = function() end }
end }
function table.copy() return { maxHealth = 1 } end
function string.titleCase(s) return s end -- lookup is case insensitive
dofile("data-otservbr-global/lib/quests/the_primal_ordeal.lua")

-- Keep quoted names separate from code. Skip short and long comments.
local function tokens(source)
	local words, lines, seen = {}, {}, {}
	local pos, line = 1, 1
	while pos <= #source do
		local first, last = source:find("%S", pos)
		if not first then break end
		local _, count = source:sub(pos, first - 1):gsub("\n", "")
		line = line + count
		local comment = source:sub(first, first + 1) == "--"
		local start = first + (comment and 2 or 0)
		local char = source:sub(start, start)
		local level = char == "[" and source:match("^%[(=*)%[", start)
		local word
		if level then
			local a, b = source:find("]" .. level .. "]", start + #level + 2, true)
			last = b or #source
			word = '"' .. source:sub(start + #level + 2, (a or last + 1) - 1)
		elseif comment then
			last = (source:find("\n", start, true) or #source + 1) - 1
		elseif char == '"' or char == "'" then
			repeat
				last = source:find("[\\'\"]", last + 1) or #source + 1
				if source:sub(last, last) == "\\" then
					last = last + 1
				elseif source:sub(last, last) == char then
					break
				end
			until last >= #source
			word = '"' .. source:sub(start + 1, last - 1):gsub("\\(.)", "%1")
		else
			word = source:match("^[%w_]+", start) or char
			last = start + #word - 1
		end
		if not comment then
			words[#words + 1], lines[#lines + 1] = word, line
			if word:sub(1, 1) ~= '"' then seen[word] = true end
		end
		if comment or level or char == '"' or char == "'" then
			local _, extra = source:sub(first, last):gsub("\n", "")
			line = line + extra
		end
		pos = last + 1
	end
	return words, lines, seen
end

local function literal(word)
	return word and word:match('^"(.*)')
end

-- Only a plain local assignment binds an alias. An indexed expression can
-- select a different table at run time, as in Grave Danger's room timers.
local function checkStorage(w, use)
	local aliases = { Storage = "Storage", GlobalStorage = "GlobalStorage" }
	for i, word in ipairs(w) do
		if word == "function" or word == "do" or word == "then" or word == "repeat" then
			aliases = setmetatable({}, { __index = aliases })
		elseif word == "end" or word == "until" or word == "elseif" or word == "else" then
			aliases = getmetatable(aliases).__index
			if word == "else" then aliases = setmetatable({}, { __index = aliases }) end
		end
		local prev, key = w[i - 1], w[i - 2]
		local assign = prev == "=" and w[i - 3] == "local"
		local name = aliases[word]
		if assign then aliases[key] = false end
		if name and (prev ~= "." or key == ".") and prev ~= "local" then
			local j = i
			while w[j + 1] == "." and w[j + 2] and w[j + 2]:match("^[%w_]") do
				name = name .. "." .. w[j + 2]
				j = j + 2
			end
			local value = _G
			for part in name:gmatch("[%w_]+") do
				value = type(value) == "table" and value[part] or nil
			end
			local asKey = prev == "(" and (key == "getStorageValue" or key == "setStorageValue")
			if value == nil or (asKey and type(value) == "table" and w[j + 1] ~= "[") then
				use(i, nil, name)
			elseif assign and w[j + 1] ~= "[" then
				aliases[key] = name
			end
		end
	end
end

local fields = {
	monster = true, bossName = true, boss = true, firstboss = true, trap = true,
	newForm = true, cosmicNormal = true, cosmicInvu = true, createNew = true,
	monsterName = true, summonName = true, spawnMonsterName = true, apparitionType = true,
}
local lists = {
	summons = true, summon = true, monsters = true, boss = true, bossName = true,
	addSpawnMonsters = true, spawnMonsters = true, MonsterPool = true, monstersList = true,
	monstersToKeepSpawning = true, raid = true, servants = true, bossDate = true,
	chakoyas = true, guards = true, feroxas = true, Monster = true,
	creatureName = true, creatureNames = true, apparitionNames = true,
}
local calls = {
	createMonster = monsters, doSummonCreature = monsters, addSummon = monsters,
	createNpc = npcs, doCreateNpc = npcs, CreateGoshnarsGreedMonster = monsters,
	MonsterType = monsters, NpcType = npcs, getMonsterTypeByName = monsters, setMonsterOutfit = monsters,
	summonMonster = monsters, spawnSandMonster = monsters, spawnSandBoss = monsters, doSpawn = monsters,
}

local function scan(path, source)
	local w, lines, seen = tokens(source)
	local strings, stack, template = {}, {}, {}
	local spawns = seen.createMonster or seen.doSummonCreature
	local function use(i, types, name)
		if name then
			uses[#uses + 1] = { path, lines[i], types, name }
		end
	end
	if seen.Storage or seen.GlobalStorage then checkStorage(w, use) end
	for i, word in ipairs(w) do
		local prev, key = w[i - 1], w[i - 2]
		if word == "local" and w[i + 2] == "=" then
			local name = literal(w[i + 3])
			strings[w[i + 1]] = name ~= "" and name or nil
		end
		if word == "createMonsterType" or word == "createNpcType" then
			local name = literal(w[i + 2]) or strings[w[i + 2]]
			if name then
				local types = word == "createMonsterType" and monsters or npcs
				types[name:lower()] = true
			end
		elseif word == "RegisterPrimalPackBeast" and prev ~= "function" then
			RegisterPrimalPackBeast(template)
		elseif calls[word] and (w[i + 1] == "(" or w[i + 1] == ",") then
			local arg = i + 2
			if w[i + 1] == "," then -- addEvent(Game.createMonster, delay, name, ...)
				while w[arg] and w[arg] ~= "," and w[arg] ~= ")" do arg = arg + 1 end
				arg = arg + 1
			end
			use(arg, calls[word], literal(w[arg]) or strings[w[arg]])
		elseif word == "and" and spawns and literal(w[i + 1]) and w[i + 2] == "or" then
			-- A spawn can choose between two literal names.
			local j = i
			while lines[j] == lines[i] and not calls[w[j]] and w[j] ~= "local" do j = j - 1 end
			local var = w[j + 1]
			if calls[w[j]] or var == "monsterName" or var == "monsterType" or var == "name" then
				use(i + 1, monsters, literal(w[i + 1]))
				use(i + 3, monsters, literal(w[i + 3]))
			end
		elseif word == "setType" and key ~= "spell" then
			use(i + 2, monsters, literal(w[i + 2]))
		elseif word == "spawn" and w[i + 2] == "state" then
			use(i + 4, monsters, literal(w[i + 4]))
		elseif word == "{" then
			local group = stack[#stack]
			if key == "npcSpawns" then
				group = npcs
			elseif lists[key] or (key == "creatures" and seen.ARENA) then
				group = monsters
			elseif spawns and (key == "bosses" or key == "creatures" or key == "stages" or key == "changes") then
				group = monsters
			elseif (key == "config" and seen.randomSummon) or (key == "monster" and spawns and not seen.createMonsterType) then
				group = monsters
			elseif seen.spawnMonsters and (prev == "and" or prev == "or") then
				group = monsters
			elseif prev == "=" and key ~= "]" and key ~= "name" then
				group = false
			end
			stack[#stack + 1] = group or false
		elseif word == "}" then
			stack[#stack] = nil
		elseif word:sub(1, 1) == '"' then
			local group, name = stack[#stack], literal(word)
			if prev == "=" and w[i - 4] == "monster" and (key == "name" or key == "description") then
				template[key] = name
			end
			-- Task boss labels are for dialogue. The actual spawns are in movements_boss.
			if prev == "=" and fields[key] and (key ~= "bossName" or spawns) and name ~= "" then
				use(i, monsters, name)
			elseif group and (key == "name" or key == "]" or prev == "{" or prev == ",") and name ~= "" then
				use(i, group, name)
			end
		end
	end
end

local files = assert(io.popen([[find data data-otservbr-global -type f \( -name '*.lua' -o -path '*/raids/*.xml' -o -name 'otservbr-monster.xml' -o -name 'otservbr-npc.xml' \)]]))
for path in files:lines() do
	local file = assert(io.open(path))
	local source = file:read("*a")
	file:close()
	if path:match("%.lua$") then
		scan(path, source)
	else
		source = source:gsub("<!%-%-.-%-%->", function(s) return (s:gsub("[^\n]", " ")) end)
		local offset, line = 1, 1
		for pos, tag, body in source:gmatch("()<(%w+)([^>]*)>") do
			if tag == "monster" or tag == "singlespawn" or tag == "npc" then
				local name = body:match('name%s*=%s*"(.-)"') or body:match("name%s*=%s*'(.-)'")
				if name then
					local _, count = source:sub(offset, pos):gsub("\n", "")
					offset, line = pos + 1, line + count
					uses[#uses + 1] = { path, line, tag == "npc" and npcs or monsters, name }
				end
			end
		end
	end
end
assert(files:close())
local failed, known = false, {}
for _, entry in ipairs(uses) do
	local path, line, types, name = unpack(entry, 1, 4)
	if not types or not types[name:lower()] then
		local key = path:gsub("^data%-otservbr%-global/", "") .. ": " .. name
		if exceptions[key] then
			known[key] = true
		else
			print(path .. ":" .. line .. ": " .. name .. " is defined nowhere")
			failed = true
		end
	end
end
for key in pairs(exceptions) do
	if not known[key] then
		print("no longer missing, take it off the list: " .. key)
		failed = true
	end
end
if failed then os.exit(1) end
print("Storage and creature names: ok")
