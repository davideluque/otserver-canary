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
		const auto now = std::chrono::steady_clock::now().time_since_epoch().count();
		file = std::filesystem::temp_directory_path() / ("canary-skull-day-" + std::to_string(now) + ".lua");
		before = g_configManager().getConfigFileLua();
		useSettings("dayKillsToRedSkull = 3\nweekKillsToRedSkull = 50\nmonthKillsToRedSkull = 100\n");

		killer->setGroup(std::make_shared<Group>());
		victim->setGroup(std::make_shared<Group>());
	}

	void TearDown() override {
		useSettings(""); // every setting back to its default, because the usual config.lua is not there in the tests
		(void)g_configManager().setConfigFileLua(before);
		std::filesystem::remove(file);
	}

	void useSettings(const std::string &lines) const {
		std::ofstream(file) << lines;
		(void)g_configManager().setConfigFileLua(file.string());
		ASSERT_TRUE(g_configManager().reload());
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
