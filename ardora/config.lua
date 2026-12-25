-- Ardora's settings. Everything not named here keeps Canary's default from config.lua.dist.
-- Change a value, then run ardora/scripts/deploy.sh and restart the server.
-- Rates by level are in ardora/stages.lua.
dofile("config.lua.dist")

serverName = "Ardora"
serverMotd = "Welcome to Ardora!"

-- PvP: open, with skulls, as in today's Tibia. Who only fights back gets no skull.
-- 8.60 clients choose with secure mode. On: spells, area spells and fields touch only players who attacked you.
-- Off: they touch everybody except your party and guild, and attacking gives a skull.
worldType = "expert-pvp"
protectionLevel = 1 -- players can be attacked from this level on

-- Rates. The numbers for experience, skills and magic are in stages.lua.
rateUseStages = true
rateLoot = 2
rateSpawn = 1

-- Speeds. Attacks: milliseconds between two attacks. Walking: speed at level 1, and what each level adds.
-- 209 is the speed of a level 100 in Tibia; the owner's 8.60 server feels the same.
attackSpeedMagic = 1500 -- wands and rods
attackSpeedDistance = 2000 -- bows, crossbows, spears
attackSpeedMelee = 2000 -- swords, axes, clubs, fists
walkSpeedBase = 209
walkSpeedPerLevel = 1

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

-- Save every 15 minutes.
toggleSaveInterval = true
saveIntervalType = "minute"
saveIntervalTime = 15

-- Nothing is fetched from or sent to the internet.
toggleDownloadMap = false
generateLuaApiDocs = false
discordWebhookURL = ""

-- The database login comes from the environment, never from this file.
mysqlHost = os.getenv("ARDORA_DB_HOST") or "db"
mysqlUser = os.getenv("ARDORA_DB_USER") or "ardora"
mysqlPass = os.getenv("ARDORA_DB_PASSWORD") or ""
mysqlDatabase = os.getenv("ARDORA_DB_NAME") or "ardora"
