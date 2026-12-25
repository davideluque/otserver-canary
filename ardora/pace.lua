-- THE PACE OF THE GAME: how fast players attack, walk, grow and earn. All of it is in this one file.
-- Monsters are never changed here: their speed, attacks and health stay as in Tibia.
--
-- After a change: "ardora/server.sh deploy" and "restart" (on the real server: "sudo ardora restart"). No new build.
--
-- Where a line has several { level, number } pairs, the number moves smoothly from one pair to the next,
-- and stays the same after the last one.

local use = "fast" -- "fast" or "classic"

local sets = {}

sets.fast = {
	-- Milliseconds between two attacks. Smaller is faster. Below 500 a phone or a slow line will not keep up.
	attackFist = 700,
	attackMelee = 800, -- swords, axes, clubs
	attackDistance = 800, -- bows, crossbows, spears
	attackMagic = 800, -- wands and rods

	-- Extra damage of players against monsters, by level. Never against players. Poison or fire that keeps burning stays as in Tibia.
	-- "Times" multiplies every hit; "plus" is added to it, which is what makes the first levels feel strong.
	damageTimes = { { 1, 2.5 }, { 20, 2.2 }, { 50, 1.8 }, { 100, 1.5 }, { 200, 1.2 } },
	damagePlus = { { 1, 9 }, { 20, 15 }, { 50, 20 }, { 100, 20 } },

	-- Walking. 110 is a level 1 in Tibia, 209 a level 100, 400 about a level 290.
	walkBase = 400,
	walkPerLevel = 0.5,

	-- Experience from monsters, by level: 20 means twenty times Tibia.
	experience = { { 1, 25 }, { 8, 35 }, { 20, 35 }, { 30, 24 }, { 50, 15 }, { 80, 9 }, { 100, 6 }, { 150, 3 }, { 200, 2 } },
	restBonus = false, -- true: half as much again while well rested, less when tired (Tibia's stamina)
	lowLevelBonus = 0, -- extra percent of experience up to level 50

	-- Skills and magic level, by the skill itself: how much faster than Tibia.
	skills = { { 10, 40 }, { 40, 40 }, { 60, 20 }, { 80, 8 }, { 100, 3 } },
	magic = { { 0, 30 }, { 20, 25 }, { 40, 12 }, { 70, 5 }, { 90, 3 } },

	-- Loot. "Chance" is how much more often things drop; "gold" how many more coins are in a body.
	lootChance = 2,
	gold = 3,

	-- What would slow a short session down.
	spellCooldown = 2, -- spells are ready again this many times faster
	manaBack = 5, -- this many times more mana comes back (while not hungry)
	healthBack = 5,
	monstersReturn = 3, -- killed monsters return this many times faster
	oracleUpTo = 0, -- up to this level the Oracle lets newcomers leave Rookgaard. 0: at any level from 8 on
	oracleGifts = true, -- the Oracle gives weapon, clothes and potions of the new vocation
}

sets.classic = {
	attackFist = 2000,
	attackMelee = 2000,
	attackDistance = 2000,
	attackMagic = 1500,
	damageTimes = { { 1, 1 } },
	damagePlus = { { 1, 0 } },
	walkBase = 209, -- level 1 walks like a level 100
	walkPerLevel = 1,
	experience = { { 50, 5 }, { 51, 3 }, { 100, 3 }, { 101, 2 } },
	restBonus = true,
	lowLevelBonus = 50,
	skills = { { 10, 3 } },
	magic = { { 0, 3 } },
	lootChance = 2,
	gold = 1,
	spellCooldown = 1,
	manaBack = 1,
	healthBack = 1,
	monstersReturn = 1,
	oracleUpTo = 9,
	oracleGifts = false,
}

-- Nothing to change below this line.
local pace = assert(sets[use], "pace.lua: there is no set named " .. tostring(use))
pace.name = use

--- The number for a level, on the line between two pairs.
function pace.at(pairsByLevel, level)
	local before = pairsByLevel[1]
	for _, pair in ipairs(pairsByLevel) do
		if level < pair[1] then
			if pair == before then
				return pair[2]
			end
			return before[2] + (pair[2] - before[2]) * (level - before[1]) / (pair[1] - before[1])
		end
		before = pair
	end
	return before[2]
end

--- The same as one stage for each level, the form Canary reads.
function pace.stages(pairsByLevel)
	local last, stages = pairsByLevel[#pairsByLevel][1], {}
	for level = 0, last - 1 do
		stages[#stages + 1] = { minlevel = level, maxlevel = level, multiplier = pace.at(pairsByLevel, level) }
	end
	stages[#stages + 1] = { minlevel = last, multiplier = pace.at(pairsByLevel, last) }
	return stages
end

return pace
