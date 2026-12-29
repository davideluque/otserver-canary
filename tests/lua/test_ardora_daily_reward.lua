-- An 8.60 client has no daily reward to collect, so its login must not speak about lost joker tokens or a lost streak.
-- Run from the repository root: luajit tests/lua/test_ardora_daily_reward.lua
local version, asked
Player = setmetatable({}, {
	__call = function()
		return setmetatable({}, {
			__index = function(_, name)
				if name == "getClient" then
					return function()
						return { version = version }
					end
				end
				asked = name
				error("stop here")
			end,
		})
	end,
})
VOCATION = { BASE_ID = { SORCERER = 1, DRUID = 2, PALADIN = 3, KNIGHT = 4, MONK = 5 } }
dofile("data/modules/scripts/daily_reward/daily_reward.lua")

version, asked = 860, nil
assert(pcall(DailyReward.init, 1), "the daily reward starts for an 8.60 client: " .. tostring(asked))
version, asked = 1525, nil
assert(not pcall(DailyReward.init, 1) and asked == "getJokerTokens", "a new client must still get its daily reward")
print("Daily reward passed")
