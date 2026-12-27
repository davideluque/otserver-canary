-- Tells the read-only game API what happens (docs/ardora/api.md). Every report goes through metrics.addCounter, which
-- appends a line to a file. Nothing here changes the game, and without the ARDORA_EVENTS folder nothing is written.
local PLAYER_INTERVAL = 60 * 1000
local PAUSE_INTERVAL = 100 -- the shortest that addEvent knows; a pause can be up to this much longer than what is reported

local function report(name, value, player, attributes)
	attributes = attributes or {}
	if player then
		if player:getGroup():getAccess() then -- game masters are not part of the game's economy
			return
		end
		local position = player:getPosition()
		attributes.player = player:getName()
		attributes.x, attributes.y, attributes.z = position.x, position.y, position.z
	end
	metrics.addCounter("ardora_" .. name, value, attributes)
end

-- Gold that NPCs and other scripts take or give. The reason comes from the function or file that asks for it.
local FILE_REASONS = { ["blessing.lua"] = "blessing", ["aol.lua"] = "npc_purchase", ["buy_house.lua"] = "house" }
local reason, npcName, inside

local function reportGold(name, amount, player)
	if inside or not amount or amount <= 0 then
		return
	end
	local source = debug.getinfo(3, "S")
	local folder, file = (source and source.source or ""):match("([^/\\]*)[/\\]([^/\\]*)$")
	local why = reason or FILE_REASONS[file]
	if not why then
		why = folder == "npc" and (name == "gold_created" and "npc_payment" or "npc_service") or "other"
	end
	local npc = npcName or folder == "npc" and file:gsub("%.lua$", ""):gsub("_", " ") or nil
	report(name, amount, player, { reason = why, npc = npc })
end

local function finish(name, amount, player, ...)
	inside = false
	if (...) then
		reportGold(name, amount, player)
	end
	return ...
end

for method, name in pairs({ removeMoneyBank = "gold_spent", removeMoney = "gold_spent", addMoney = "gold_created" }) do
	local original = Player[method]
	Player[method] = function(self, amount, ...)
		if inside then
			return original(self, amount, ...)
		end
		inside = true
		return finish(name, amount, self, original(self, amount, ...))
	end
end

local function withReason(module, method, why)
	local original = module[method]
	module[method] = function(npc, player, ...)
		reason, npcName = why, npc and npc:getName()
		local ok, result = pcall(original, npc, player, ...)
		reason, npcName, inside = nil, nil, false
		if not ok then
			error(result, 0)
		end
		return result
	end
end
withReason(StdModule, "travel", "travel")
withReason(StdModule, "learnSpell", "spell")
withReason(StdModule, "promotePlayer", "promotion")
withReason(StdModule, "bless", "blessing")
withReason(TravelModule, "onConfirm", "travel")
withReason(TravelModule, "bringMeTo", "travel")

-- Loot: what a player takes out of a monster's body. Canary calls "item moved" for refused moves as well, and a stack can
-- move in part, so what the player holds before and after decides.
local looting
local function rememberLoot(player, item, fromPosition, fromCylinder)
	looting = nil
	if fromPosition.x ~= CONTAINER_POSITION or not fromCylinder or not fromCylinder.isItem or not fromCylinder:isItem() then
		return
	end
	local body = fromCylinder
	while not ItemType(body:getId()):isCorpse() do
		body = body:getParent()
		if not body or not body.isItem or not body:isItem() then
			return
		end
	end
	local name = body:getName()
	if not name:find("human") then -- in a dead player's body are things that were somebody's before
		looting = { player = player:getId(), item = item:getId(), held = player:getItemCount(item:getId()), source = name }
	end
end

local beforeMove = EventCallback("ArdoraEventsBeforeMove")
function beforeMove.playerOnMoveItem(player, item, count, fromPosition, toPosition, fromCylinder, toCylinder)
	pcall(rememberLoot, player, item, fromPosition, fromCylinder)
	return true -- always: this only watches
end
beforeMove:register()

local afterMove = EventCallback("ArdoraEventsAfterMove")
function afterMove.playerOnItemMoved(player)
	local taken = looting
	looting = nil
	if taken and taken.player == player:getId() then
		local count = player:getItemCount(taken.item) - taken.held
		if count > 0 then
			report("loot", count, player, { item = taken.item, source = taken.source })
		end
	end
end
afterMove:register()

local kills = EventCallback("ArdoraEventsKill")
function kills.playerOnKill(player, monster)
	if player:getGroup():getAccess() then
		return
	end
	local monsterType = monster:getType()
	local boss = monsterType and (monsterType:isRewardBoss() or monsterType:bossRaceId() > 0)
	local position = monster:getPosition()
	metrics.addCounter("ardora_kill", 1, { player = player:getName(), monster = monster:getName(), boss = boss and 1 or 0, x = position.x, y = position.y, z = position.z })
end
kills:register()

-- Finished quests are looked up only for players whose quest values changed.
local questsChanged, questsKnown = {}, {}
local storage = EventCallback("ArdoraEventsStorage")
function storage.playerOnStorageUpdate(player)
	questsChanged[player:getId()] = true
end
storage:register()

local function reportQuests(player)
	local id, names = player:getId(), {}
	questsChanged[id] = nil
	for questId, quest in pairs(Quests or {}) do
		if player:questIsStarted(questId) and player:questIsCompleted(questId) then
			names[#names + 1] = quest.name
		end
	end
	table.sort(names)
	local completed = table.concat(names, "|")
	if questsKnown[id] ~= completed then
		report("quests", #names, player, { completed = completed, first = questsKnown[id] and 0 or 1 })
		questsKnown[id] = completed
	end
end

local function reportPlayer(player)
	local skills = { player:getBaseMagicLevel() }
	for skill = SKILL_FIST, SKILL_FISHING do
		skills[#skills + 1] = player:getSkillLevel(skill)
	end
	report("player", 1, player, {
		level = player:getLevel(),
		experience = string.format("%.0f", player:getExperience()),
		vocation = player:getVocation():getId(),
		gold = string.format("%.0f", player:getMoney()),
		bank = string.format("%.0f", player:getBankBalance()),
		skull = player:getSkull(),
		health = player:getHealth(),
		health_max = player:getMaxHealth(),
		skills = table.concat(skills, ","),
	})
end

local login = CreatureEvent("ArdoraEventsLogin")
function login.onLogin(player)
	player:registerEvent("ArdoraEventsDeath")
	player:registerEvent("ArdoraEventsLevel")
	report("login", 1, player)
	reportPlayer(player)
	reportQuests(player)
	return true
end
login:register()

local logout = CreatureEvent("ArdoraEventsLogout")
function logout.onLogout(player)
	reportPlayer(player)
	report("logout", 1, player)
	questsKnown[player:getId()], questsChanged[player:getId()] = nil, nil
	return true
end
logout:register()

local level = CreatureEvent("ArdoraEventsLevel")
function level.onAdvance(player, skill, oldLevel, newLevel)
	if skill == SKILL_LEVEL and newLevel > oldLevel then
		report("level", newLevel, player, { from = oldLevel })
	end
	return true
end
level:register()

local death = CreatureEvent("ArdoraEventsDeath")
function death.onDeath(player, corpse, killer, mostDamageKiller, unjustified)
	local function owner(creature)
		return creature and (creature:getMaster() or creature)
	end
	killer, mostDamageKiller = owner(killer), owner(mostDamageKiller)
	report("death", 1, player, {
		level = player:getLevel(),
		killer = killer and killer:getName() or "field item",
		by_player = killer and killer:isPlayer() and 1 or 0,
		most_damage = mostDamageKiller and mostDamageKiller:getName() or "field item",
		unjustified = unjustified and 1 or 0,
	})
	return true
end
death:register()

-- The longest time in which this did not run although it should have: the game was busy with something else.
local lastRun, longestPause = nil, 0 -- counts from the first run: the start itself is no pause
local function look()
	local now = systemTime()
	longestPause = math.max(longestPause, now - (lastRun or now) - PAUSE_INTERVAL)
	lastRun = now
	addEvent(look, PAUSE_INTERVAL)
end
-- A timer of its own: a fast GlobalEvent would change when all the others run, because they share one.
local pause = GlobalEvent("ArdoraEventsPause")
function pause.onStartup()
	addEvent(look, PAUSE_INTERVAL) -- the first look comes when the start is over
	return true
end
pause:register()

local function readFile(path)
	local file = io.open(path)
	local text = file and file:read("*a") or ""
	if file then
		file:close()
	end
	return text
end

local started, lastTicks, lastMinute = os.time(), nil, nil
local minute = GlobalEvent("ArdoraEventsMinute")
function minute.onThink()
	inside = false -- should a script have failed halfway
	for _, player in ipairs(Game.getPlayers()) do
		reportPlayer(player)
		if questsChanged[player:getId()] then
			reportQuests(player)
		end
	end

	-- Fields 14 and 15 of the kernel's line about this process: processor time in hundredths of a second.
	local user, system = readFile("/proc/self/stat"):match("%) " .. ("%S+ "):rep(11) .. "(%d+) (%d+)")
	local ticks, now = (tonumber(user) or 0) + (tonumber(system) or 0), systemTime()
	local cpu = lastTicks and (ticks - lastTicks) * 1000 / math.max(now - lastMinute, 1) or 0
	lastTicks, lastMinute = ticks, now
	report("server", 1, nil, {
		started = started,
		players = Game.getPlayerCount(),
		monsters = Game.getMonsterCount(),
		npcs = Game.getNpcCount(),
		memory_kb = readFile("/proc/self/status"):match("VmRSS:%s*(%d+)") or 0,
		cpu_percent = math.floor(cpu + 0.5),
		pause_ms = math.max(longestPause, 0),
	})
	longestPause = 0
	return true
end
minute:interval(PLAYER_INTERVAL)
minute:register()
