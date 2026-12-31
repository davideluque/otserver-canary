/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include <gtest/gtest.h>

#include "database/database.hpp"

// Ardora: the database undoes an open transaction when the connection breaks. A save must then never go on with its second half.
class BrokenConnectionDBTest : public ::testing::Test {
protected:
	void SetUp() override {
		ASSERT_TRUE(g_database().executeQuery("CREATE TABLE IF NOT EXISTS `test_halves` (`half` INT PRIMARY KEY, `value` INT NOT NULL) ENGINE=InnoDB"));
		ASSERT_TRUE(g_database().executeQuery("REPLACE INTO `test_halves` VALUES (1, 0), (2, 0)"));
	}

	void TearDown() override {
		// A lock that is still held would let this wait for ever.
		std::thread([] { EXPECT_TRUE(g_database().executeQuery("DO 1")); }).join();
		(void)g_database().executeQuery("DROP TABLE `test_halves`");
	}

	static bool write(int half) {
		return g_database().executeQuery(fmt::format("UPDATE `test_halves` SET `value` = `value` + 1 WHERE `half` = {}", half));
	}

	static int read(int half) {
		const auto result = g_database().storeQuery(fmt::format("SELECT `value` FROM `test_halves` WHERE `half` = {}", half));
		return result ? result->getNumber<int>("value") : -1;
	}

	static std::string setting(const char* name, const char* usual) {
		const char* value = std::getenv(name);
		return value && *value ? value : usual;
	}

	// Somebody else ends our connection, as a restart of the database does.
	static void breakConnection() {
		const auto id = g_database().storeQuery("SELECT CONNECTION_ID() AS `id`");
		ASSERT_TRUE(id);
		Database other;
		const auto host = setting("TEST_DB_HOST", "127.0.0.1"), user = setting("TEST_DB_USER", "root"), password = setting("TEST_DB_PASSWORD", "root");
		const auto name = setting("TEST_DB_NAME", "canary_test"), port = setting("TEST_DB_PORT", "3306"), socket = setting("TEST_DB_SOCKET", "");
		ASSERT_TRUE(other.connect(&host, &user, &password, &name, std::stoul(port), &socket));
		ASSERT_TRUE(other.executeQuery(fmt::format("KILL {}", id->getNumber<uint64_t>("id"))));
		std::this_thread::sleep_for(std::chrono::milliseconds(200));
	}
};

TEST_F(BrokenConnectionDBTest, ASaveThatBreaksOnceIsRepeatedAsAWhole) {
	int runs = 0;
	EXPECT_TRUE(DBTransaction::executeWithinTransaction([&] {
		++runs;
		const bool first = write(1);
		if (runs == 1) {
			breakConnection();
		}
		return first && write(2);
	}));
	EXPECT_EQ(2, runs);
	EXPECT_EQ(1, read(1));
	EXPECT_EQ(1, read(2));
}

TEST_F(BrokenConnectionDBTest, ASaveThatBreaksAgainLeavesTheOldState) {
	int runs = 0;
	EXPECT_FALSE(DBTransaction::executeWithinTransaction([&] {
		++runs;
		(void)write(1);
		breakConnection();
		(void)write(2); // a caller that doesn't look at the answer
		return true;
	}));
	EXPECT_EQ(2, runs);
	EXPECT_EQ(0, read(1));
	EXPECT_EQ(0, read(2));
}

TEST_F(BrokenConnectionDBTest, ASaveThatThrowsAfterTheBreakIsRepeatedToo) {
	int runs = 0;
	EXPECT_TRUE(DBTransaction::executeWithinTransactionRollbackOnFailure([&] {
		++runs;
		(void)write(1);
		if (runs == 1) {
			breakConnection();
		}
		if (!write(2)) {
			throw DatabaseException("second half");
		}
		return true;
	}));
	EXPECT_EQ(2, runs);
	EXPECT_EQ(1, read(1));
	EXPECT_EQ(1, read(2));
}

TEST_F(BrokenConnectionDBTest, ReadingAfterTheBreakDoesNotHideIt) {
	int runs = 0;
	EXPECT_TRUE(DBTransaction::executeWithinTransaction([&] {
		++runs;
		(void)write(1);
		if (runs == 1) {
			breakConnection();
			EXPECT_EQ(-1, read(1));
		}
		(void)write(2);
		return true;
	}));
	EXPECT_EQ(2, runs);
	EXPECT_EQ(1, read(1));
	EXPECT_EQ(1, read(2));
}

TEST_F(BrokenConnectionDBTest, ABreakAtTheVeryEndIsAFailureAndIsNotRepeated) {
	int runs = 0;
	EXPECT_FALSE(DBTransaction::executeWithinTransaction([&] {
		++runs;
		(void)write(1);
		(void)write(2);
		breakConnection(); // from here on nobody could say whether the commit counted
		return true;
	}));
	EXPECT_EQ(1, runs);
	EXPECT_EQ(0, read(1));
	EXPECT_EQ(0, read(2));
}

TEST_F(BrokenConnectionDBTest, AFaultOfTheSaveItselfIsNotRepeated) {
	int runs = 0;
	EXPECT_FALSE(DBTransaction::executeWithinTransactionRollbackOnFailure([&] {
		++runs;
		(void)write(1);
		return g_database().executeQuery("UPDATE `no_such_table` SET `value` = 1");
	}));
	EXPECT_EQ(1, runs);
	EXPECT_EQ(0, read(1));
}

TEST_F(BrokenConnectionDBTest, OutsideASaveAStatementIsStillRepeated) {
	breakConnection();
	EXPECT_TRUE(write(1));
	EXPECT_EQ(1, read(1));
}
