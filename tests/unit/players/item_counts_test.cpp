/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include <gtest/gtest.h>

#include "creatures/players/item_counts.hpp"

TEST(ItemCountsTest, NothingCarriedIsAnEmptyList) {
	EXPECT_EQ("items", itemCountsText({}));
}

TEST(ItemCountsTest, OneNumberForEachThingWithAllTiersTogether) {
	EXPECT_EQ("items 3031:250 7618:7", itemCountsText({ { { 7618, 0 }, 6 }, { { 3031, 0 }, 250 }, { { 7618, 2 }, 1 } }));
}

TEST(ItemCountsTest, TooManyThingsAreNoHalfList) {
	ItemsTierCountList items;
	for (uint16_t id = 10000; id < 11000; ++id) {
		items[{ id, 0 }] = 100;
	}
	EXPECT_EQ("items-off", itemCountsText(items));
}
