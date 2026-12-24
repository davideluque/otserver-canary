#include "pch.hpp"

#include <gtest/gtest.h>

#include "lib/metrics/event_log.hpp"

namespace {
	class EventLogTest : public ::testing::Test {
	protected:
		std::filesystem::path folder = std::filesystem::temp_directory_path() / fmt::format("ardora-events-{}", std::chrono::steady_clock::now().time_since_epoch().count());

		void SetUp() override {
			std::filesystem::create_directory(folder);
		}

		void TearDown() override {
			std::filesystem::remove_all(folder);
		}

		std::vector<std::string> names() const {
			std::vector<std::string> found;
			for (const auto &entry : std::filesystem::directory_iterator(folder)) {
				found.push_back(entry.path().filename().string());
			}
			return found;
		}
	};
}

TEST_F(EventLogTest, ALineIsValidJson) {
	EXPECT_EQ("{\"t\":5,\"e\":\"ardora_loot\",\"v\":120000000,\"a\":{\"npc\":\"A \\\"B\\\" \\\\ C\",\"player\":\"X Y\"}}\n", metrics::EventLog::toLine("ardora_loot", 120000000, { { "player", "X Y" }, { "npc", "A \"B\" \\\nC" } }, 5));
}

TEST_F(EventLogTest, WritesOnlyWhatTheApiReadsAndRemovesOldFiles) {
	std::ofstream(folder / "events-20200101.jsonl") << "old\n";
	std::ofstream(folder / "notes.txt") << "not ours\n";
	metrics::EventLog log(folder.string());
	log.write("ardora_login", 1, { { "player", "A" } });
	log.write("query_latency", 1, {});
	log.write("balance_decrease", 7, { { "player", "A" } });

	const auto found = names();
	ASSERT_EQ(2u, found.size());
	const auto today = found[0] == "notes.txt" ? found[1] : found[0];
	std::ifstream file(folder / today);
	std::vector<std::string> lines;
	for (std::string line; std::getline(file, line);) {
		lines.push_back(line);
	}
	ASSERT_EQ(2u, lines.size());
	EXPECT_NE(std::string::npos, lines[1].find("\"e\":\"balance_decrease\",\"v\":7,"));
}

TEST_F(EventLogTest, WithoutAFolderOrWithAMissingOneNothingHappens) {
	metrics::EventLog("").write("ardora_login", 1, {});
	metrics::EventLog((folder / "missing").string()).write("ardora_login", 1, {});
	EXPECT_TRUE(names().empty());
}
