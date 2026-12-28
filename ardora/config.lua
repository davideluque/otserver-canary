-- Ardora's settings. Everything not named here keeps Canary's default from config.lua.dist.
-- Change a value, then run ardora/scripts/deploy.sh and restart the server.
-- The pace of the game (speeds, damage, experience, skills, loot, gold) is in ardora/pace.lua.
dofile("config.lua.dist")

serverName = "Ardora"
serverMotd = "Welcome to Ardora!"

-- PvP: open, with skulls, as in today's Tibia. Who only fights back gets no skull.
-- 8.60 clients choose with secure mode. On: spells, area spells and fields touch only players who attacked you.
-- Off: they touch everybody except your party and guild, and attacking gives a skull.
worldType = "expert-pvp"
protectionLevel = 1 -- players can be attacked from this level on

-- How fast players attack, walk, grow and earn: change it in ardora/pace.lua, not here.
local pace = dofile(os.getenv("ARDORA_PACE") or "pace.lua")
rateUseStages = true -- by level, through stages.lua
rateLoot = pace.lootChance
rateSpawn = pace.monstersReturn
attackSpeedFist = pace.attackFist
attackSpeedMelee = pace.attackMelee
attackSpeedDistance = pace.attackDistance
attackSpeedMagic = pace.attackMagic
walkSpeedBase = pace.walkBase
walkSpeedPerLevel = pace.walkPerLevel
rateSpellCooldown = pace.spellCooldown
rateManaRegen = pace.manaBack -- the amount: Canary looks only once a second
rateHealthRegen = pace.healthBack
staminaSystem = pace.restBonus
lowLevelBonusExp = pace.lowLevelBonus

-- Close to classic Tibia. Their windows need a newer client.
preySystemEnabled = false
taskHuntingSystemEnabled = false
wheelSystemEnabled = false
forgeInfluencedLimit = 0
forgeFiendishLimit = 0
boostedBossSlot = false -- no text and no window; the two bonuses have settings of their own:
boostedBossLootBonus = 0
boostedBossKillBonus = 1
loyaltyEnabled = false
toggleLearnSpells = false -- spells are known by level
freePremium = true

-- Clients: 8.60 and 15.25. The containers map these ports to 127.0.0.1 only.
allowOldProtocol = true
ip = os.getenv("ARDORA_PUBLIC_IP") or "127.0.0.1"
loginProtocolPort = 7571
gameProtocolPort = 7572
statusProtocolPort = 7573
legacy1100GameProtocolPort = 7574
legacy860GameProtocolPort = 7575

-- How strongly passwords are stored (Argon2). The same numbers are in ardora/scripts/password.py.
-- Never change them while there are accounts: nobody could log in any more.
memoryConst = "19<<10"
temporaryConst = 2
parallelism = 1

-- Save every 15 minutes. What players dropped stays on the floor until the daily restart.
toggleSaveInterval = true
saveIntervalType = "minute"
saveIntervalTime = 15
toggleSaveIntervalCleanMap = false

-- Nobody loses a house because they were away for a while. Canary takes it after 30 days.
houseLoseAfterInactivity = 0
-- Houses are bought at their door with !buyhouse: 8.60 has no window for the auctions.
toggleCyclopediaHouseAuction = false
houseBuyLevel = 8
-- Canary promises a monthly rent at the door, but never collects it.
houseRentPeriod = "never"

-- Nothing is fetched from or sent to the internet.
toggleDownloadMap = false
generateLuaApiDocs = false
discordWebhookURL = ""

-- The database login comes from the environment, never from this file.
mysqlHost = os.getenv("ARDORA_DB_HOST") or "db"
mysqlUser = os.getenv("ARDORA_DB_USER") or "ardora"
mysqlPass = os.getenv("ARDORA_DB_PASSWORD") or ""
mysqlDatabase = os.getenv("ARDORA_DB_NAME") or "ardora"

-- The real server keeps its own settings (ports, protection level) in a file that updates never touch: ardora/live/server.lua
if os.getenv("ARDORA_CONFIG") then
	dofile(os.getenv("ARDORA_CONFIG"))
end
