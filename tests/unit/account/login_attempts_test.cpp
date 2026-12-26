/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include <gtest/gtest.h>

#include "account/login_attempts.hpp"

namespace {
	constexpr uint32_t anna = 1, ben = 2;

	/** One wrong password, if it is looked at. */
	bool guess(LoginAttempts &attempts, uint32_t account, int64_t now) {
		if (!attempts.mayTry(account, now)) {
			return false;
		}
		attempts.wrong(account, now);
		return true;
	}

	void reachLimit(LoginAttempts &attempts, uint32_t account, int64_t now) {
		for (int i = 0; i < LoginAttempts::FREE; ++i) {
			ASSERT_TRUE(guess(attempts, account, now));
		}
		ASSERT_TRUE(guess(attempts, account, now)); // the first turn
		ASSERT_FALSE(guess(attempts, account, now));
	}
}

TEST(LoginAttemptsTest, AFewMistakesChangeNothing) {
	LoginAttempts attempts(7);
	for (int i = 0; i < LoginAttempts::FREE - 1; ++i) {
		EXPECT_TRUE(guess(attempts, anna, 1000));
	}
	EXPECT_TRUE(attempts.mayTry(anna, 1000));
}

TEST(LoginAttemptsTest, AboveTheLimitOneInAboutFourSecondsIsLookedAt) {
	LoginAttempts attempts(7);
	reachLimit(attempts, anna, 0);
	int looked = 0;
	for (int64_t now = 0; now < 600'000; now += 100) {
		looked += guess(attempts, anna, now) ? 1 : 0;
	}
	EXPECT_LE(looked, 160);
	EXPECT_GE(looked, 130) << "refused attempts must not make the wait longer";
}

TEST(LoginAttemptsTest, OtherAccountsNoticeNothing) {
	LoginAttempts attempts(7);
	reachLimit(attempts, anna, 0);
	for (int i = 0; i < 50; ++i) {
		EXPECT_TRUE(attempts.mayTry(ben, i));
		attempts.right(ben, i);
	}
}

TEST(LoginAttemptsTest, ItIsCalmAgainAfterAFewMinutes) {
	LoginAttempts attempts(7);
	for (int64_t now = 0; now < 3'600'000; now += 1000) {
		guess(attempts, anna, now);
	}
	const int64_t later = 3'600'000 + 6 * LoginAttempts::FORGIVE_EVERY;
	EXPECT_TRUE(attempts.mayTry(anna, later));
	EXPECT_TRUE(attempts.mayTry(anna, later));
}

TEST(LoginAttemptsTest, TheGamePortFollowsTheLoginPortAtOnce) {
	LoginAttempts attempts(7);
	reachLimit(attempts, anna, 0);
	int64_t now = LoginAttempts::TURN_TO;
	while (!attempts.mayTry(anna, now)) {
		now += 100;
	}
	attempts.right(anna, now);
	EXPECT_TRUE(attempts.mayTry(anna, now + 100));
}

// Somebody tries without a pause while the player's connection drops in a fight.
TEST(LoginAttemptsTest, AfterALostConnectionThePlayerIsBackAtOnce) {
	LoginAttempts attempts(7);
	for (int64_t now = 0; now < 100'000; now += 2000) {
		guess(attempts, anna, now);
	}
	attempts.connectionLost(anna, 100'000);
	guess(attempts, anna, 100'500);
	guess(attempts, anna, 101'000);
	EXPECT_TRUE(attempts.mayTry(anna, 101'001));
}

TEST(LoginAttemptsTest, TheExtraAttemptsAreFew) {
	LoginAttempts attempts(7);
	reachLimit(attempts, anna, 0);
	attempts.connectionLost(anna, 0);
	int looked = 0;
	for (int i = 0; i < 1000; ++i) {
		looked += guess(attempts, anna, 1) ? 1 : 0;
	}
	EXPECT_EQ(LoginAttempts::EXTRA_AFTER_LOST, looked);
}

TEST(LoginAttemptsTest, BackInTheGameTheManyExtrasEnd) {
	LoginAttempts attempts(7);
	reachLimit(attempts, anna, 0);
	attempts.connectionLost(anna, 0);
	ASSERT_TRUE(attempts.mayTry(anna, 1));
	attempts.right(anna, 1);
	int looked = 0;
	for (int i = 0; i < 1000; ++i) {
		looked += guess(attempts, anna, 2) ? 1 : 0;
	}
	EXPECT_EQ(LoginAttempts::EXTRA_AFTER_LOGIN, looked);
}

TEST(LoginAttemptsTest, AfterACalmTimeItStartsAfresh) {
	for (uint32_t seed = 1; seed <= 50; ++seed) {
		LoginAttempts attempts(seed);
		reachLimit(attempts, anna, 0);
		const int64_t later = 60 * LoginAttempts::FORGIVE_EVERY;
		for (int i = 0; i < LoginAttempts::FREE; ++i) {
			ASSERT_TRUE(guess(attempts, anna, later));
		}
		EXPECT_TRUE(attempts.mayTry(anna, later));
	}
}

TEST(LoginAttemptsTest, CalmAccountsAreForgotten) {
	LoginAttempts attempts(7);
	for (uint32_t account = 1; account <= 100; ++account) {
		attempts.right(account, 0);
	}
	attempts.wrong(200, LoginAttempts::EXTRA_FOR - 1);
	attempts.right(300, LoginAttempts::EXTRA_FOR);
	EXPECT_EQ(2U, attempts.size());
}

// Somebody tries every 2 seconds, as often as the web client's proxy lets one address through, and a player every 3 seconds.
TEST(LoginAttemptsTest, NobodyIsKeptOutForLong) {
	std::vector<int64_t> waits;
	for (uint32_t run = 0; run < 2000; ++run) {
		LoginAttempts attempts(run + 1);
		const int64_t start = 100'000 + run * 137 % 10'000;
		int64_t other = 0, mine = start;
		while (mine - start < 600'000) {
			if (other <= mine) {
				guess(attempts, anna, other);
				other += 2000;
			} else if (attempts.mayTry(anna, mine)) {
				break;
			} else {
				mine += 3000;
			}
		}
		waits.push_back(mine - start);
	}
	std::ranges::sort(waits);
	RecordProperty("median_ms", std::to_string(waits[1000]));
	RecordProperty("p95_ms", std::to_string(waits[1900]));
	RecordProperty("longest_ms", std::to_string(waits.back()));
	EXPECT_LE(waits[1000], 15'000);
	EXPECT_LE(waits[1900], 60'000);
	EXPECT_LE(waits.back(), 180'000);
}
