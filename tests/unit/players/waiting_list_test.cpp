/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include <gtest/gtest.h>

#include "config/configmanager.hpp"
#include "creatures/players/grouping/groups.hpp"
#include "creatures/players/management/waitlist.hpp"
#include "creatures/players/player.hpp"
#include "game/game.hpp"

// Ardora: one place on the server, somebody has it, and the others wait.
class WaitingListTest : public ::testing::Test {
protected:
	void SetUp() override {
		const auto now = std::chrono::steady_clock::now().time_since_epoch().count();
		file = std::filesystem::temp_directory_path() / ("canary-waiting-list-" + std::to_string(now) + ".lua");
		before = g_configManager().getConfigFileLua();
		useSettings("maxPlayers = 1\nfreePremium = false\n");
		online->setGroup(std::make_shared<Group>());
		online->setName("Somebody Online");
		online->setID();
		g_game().addPlayer(online);
	}

	void TearDown() override {
		if (g_game().getPlayersOnline() > 0) {
			g_game().removePlayer(online);
		}
		useSettings(""); // every setting back to its default, because the usual config.lua is not there in the tests
		(void)g_configManager().setConfigFileLua(before);
		std::filesystem::remove(file);
	}

	void useSettings(const std::string &lines) const {
		std::ofstream(file) << lines;
		(void)g_configManager().setConfigFileLua(file.string());
		ASSERT_TRUE(g_configManager().reload());
	}

	static void setPremium(const std::shared_ptr<Player> &player, bool premium) {
		const auto group = std::make_shared<Group>();
		group->flags[Groups::getFlagNumber(PlayerFlags_t::IsAlwaysPremium)] = premium;
		player->setGroup(group);
	}

	static std::shared_ptr<Player> somebody(uint32_t guid, bool premium) {
		auto player = std::make_shared<Player>();
		player->setGUID(guid);
		setPremium(player, premium);
		return player;
	}

	std::filesystem::path file;
	std::string before;
	std::shared_ptr<Player> online = std::make_shared<Player>();
	WaitingList list;
};

TEST_F(WaitingListTest, PremiumGoesFirstAndTheNextOneMovesUp) {
	const auto normal = somebody(1, false);
	const auto premium = somebody(2, true);
	EXPECT_FALSE(list.clientLogin(normal));
	EXPECT_FALSE(list.clientLogin(premium));
	EXPECT_EQ(1, list.getClientSlot(premium));
	EXPECT_EQ(2, list.getClientSlot(normal));

	g_game().removePlayer(online);
	EXPECT_FALSE(list.clientLogin(normal));
	EXPECT_TRUE(list.clientLogin(premium));

	// The premium player has left the list, so the normal one is first now.
	EXPECT_EQ(0, list.getClientSlot(premium));
	EXPECT_EQ(1, list.getClientSlot(normal));
	EXPECT_TRUE(list.clientLogin(normal));
	EXPECT_EQ(0, list.getClientSlot(normal));
}

TEST_F(WaitingListTest, WhoeverBuysPremiumWhileWaitingKeepsTheirPlace) {
	const auto first = somebody(1, false);
	const auto second = somebody(2, false);
	EXPECT_FALSE(list.clientLogin(first));
	EXPECT_FALSE(list.clientLogin(second));

	setPremium(second, true);
	EXPECT_EQ(2, list.getClientSlot(second));
	EXPECT_FALSE(list.clientLogin(second));

	g_game().removePlayer(online);
	EXPECT_TRUE(list.clientLogin(first));
	EXPECT_TRUE(list.clientLogin(second));
}
