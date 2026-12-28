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
	EXPECT_LT(raidStartsUpTo(1000000 * 60, 1000000), 10) << "large numbers do not run over";
}

TEST(RaidsTest, AWrongSettingChangesNothing) {
	EXPECT_EQ(raidStartsUpTo(500 * 60, 1), raidStartsUpTo(500 * 60, 0));
	EXPECT_EQ(raidStartsUpTo(500 * 60, 1), raidStartsUpTo(500 * 60, -5));
}
