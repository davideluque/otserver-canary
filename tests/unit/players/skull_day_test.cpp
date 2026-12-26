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
#include "creatures/players/player.hpp"

// Ardora: 3 unjustified kills within 24 hours bring the red skull, 6 the black one (#88).
class SkullDayTest : public ::testing::Test {
protected:
	void SetUp() override {
		file = std::filesystem::temp_directory_path() / "canary-skull-day.lua";
		std::ofstream(file) << "dayKillsToRedSkull = 3\nweekKillsToRedSkull = 50\nmonthKillsToRedSkull = 100\n";
		before = g_configManager().getConfigFileLua();
		(void)g_configManager().setConfigFileLua(file.string());
		ASSERT_TRUE(g_configManager().reload());

		killer->setGroup(std::make_shared<Group>());
		victim->setGroup(std::make_shared<Group>());
	}

	void TearDown() override {
		(void)g_configManager().setConfigFileLua(before);
		(void)g_configManager().reload();
		std::filesystem::remove(file);
	}

	void killedHoursAgo(std::initializer_list<int> hours) const {
		for (const int ago : hours) {
			killer->unjustifiedKills.emplace_back(1, time(nullptr) - ago * 60 * 60, true);
		}
	}

	std::filesystem::path file;
	std::string before;
	std::shared_ptr<Player> killer = std::make_shared<Player>();
	std::shared_ptr<Player> victim = std::make_shared<Player>();
};

TEST_F(SkullDayTest, ThreeKillsSpreadOverADayBringTheRedSkull) {
	killedHoursAgo({ 23, 12 });
	killer->addUnjustifiedDead(victim);
	EXPECT_EQ(SKULL_RED, killer->getSkull());
}

TEST_F(SkullDayTest, SixKillsSpreadOverADayBringTheBlackSkull) {
	killedHoursAgo({ 23, 20, 16, 12, 8 });
	killer->addUnjustifiedDead(victim);
	EXPECT_EQ(SKULL_BLACK, killer->getSkull());
}

TEST_F(SkullDayTest, AKillFromMoreThanADayAgoDoesNotCountForTheDay) {
	killedHoursAgo({ 25, 12 });
	killer->addUnjustifiedDead(victim);
	EXPECT_EQ(SKULL_NONE, killer->getSkull());
}
