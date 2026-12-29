#include "lua/creature/raids.hpp"

#ifndef USE_PRECOMPILED_HEADERS
	#include <gtest/gtest.h>
#endif

// interval2="500" in raids.xml: one chance in 500 a minute
TEST(RaidsTest, WithoutTheSettingRaidsComeAsInCanary) {
	EXPECT_EQ(static_cast<uint64_t>(MAX_RAND_RANGE) / 500, raidStartsUpTo(500 * 60, 1));
}

TEST(RaidsTest, RaidsComeAsManyTimesRarerAsTheSettingSays) {
	EXPECT_EQ(static_cast<uint64_t>(MAX_RAND_RANGE) / 500 / 50, raidStartsUpTo(500 * 60, 50));
	EXPECT_GT(raidStartsUpTo(6000 * 60, 50), 0) << "the rarest raid of raids.xml can still come";
	EXPECT_EQ(0, raidStartsUpTo(500 * 60, 143166)) << "a product above 32 bits must not start small again";
}

TEST(RaidsTest, AWrongSettingChangesNothing) {
	EXPECT_EQ(raidStartsUpTo(500 * 60, 1), raidStartsUpTo(500 * 60, 0));
	EXPECT_EQ(raidStartsUpTo(500 * 60, 1), raidStartsUpTo(500 * 60, -5));
}
