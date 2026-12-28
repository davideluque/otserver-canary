#include "pch.hpp"

#include <gtest/gtest.h>

#ifndef _WIN32
	#include <fcntl.h>
	#include <future>
	#include <sstream>
	#include <sys/stat.h>
	#include "lib/logging/in_memory_logger.hpp"
#endif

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

		std::vector<std::string> eventLines() const {
			auto files = names();
			std::ranges::sort(files);
			std::vector<std::string> lines;
			for (const auto &name : files) {
				if (name.ends_with(".jsonl")) {
					std::ifstream file(folder / name);
					for (std::string line; std::getline(file, line);) {
						lines.push_back(line);
					}
				}
			}
			return lines;
		}
	};
}

TEST_F(EventLogTest, ALineIsValidJson) {
	EXPECT_EQ("{\"t\":5,\"e\":\"ardora_loot\",\"v\":120000000,\"a\":{\"npc\":\"A \\\"B\\\" \\\\ C\",\"player\":\"X Y\"}}\n", metrics::EventLog::toLine("ardora_loot", 120000000, { { "player", "X Y" }, { "npc", "A \"B\" \\\nC" } }, 5));
}

TEST_F(EventLogTest, WritesOnlyWhatTheApiReadsAndRemovesOldFiles) {
	std::ofstream(folder / "events-20200101.jsonl") << "old\n";
	std::ofstream(folder / "notes.txt") << "not ours\n";
	{
		metrics::EventLog log(folder.string());
		log.write("ardora_login", 1, { { "player", "A" } });
		log.write("query_latency", 1, {});
		log.write("balance_decrease", 7, { { "player", "A" } });
	}

	EXPECT_FALSE(std::filesystem::exists(folder / "events-20200101.jsonl"));
	EXPECT_TRUE(std::filesystem::exists(folder / "notes.txt"));
	const auto lines = eventLines();
	ASSERT_EQ(2u, lines.size());
	EXPECT_NE(std::string::npos, lines[1].find("\"e\":\"balance_decrease\",\"v\":7,"));
}

TEST_F(EventLogTest, DrainsTheQueueOnDestruction) {
	{
		metrics::EventLog log(folder.string());
		for (int i = 0; i < 100; ++i) {
			log.write("ardora_login", i, {});
		}
	}

	const auto lines = eventLines();
	ASSERT_EQ(100u, lines.size());
	for (size_t i = 0; i < lines.size(); ++i) {
		EXPECT_NE(std::string::npos, lines[i].find(fmt::format("\"v\":{},", i)));
	}
}

#ifndef _WIN32
namespace metrics {
	class EventLogPipeTest : public EventLogTest {
	protected:
		di::extension::injector<> injector;
		di::extension::injector<>* previous = DI::getTestContainer();
		std::filesystem::path pipe;
		std::shared_ptr<EventLog> log;
		std::shared_future<void> finished;

		void SetUp() override {
			EventLogTest::SetUp();
			DI::setTestContainer(&InMemoryLogger::install(injector));
			const auto today = std::chrono::floor<std::chrono::days>(std::chrono::system_clock::now());
			pipe = folder / fmt::format("events-{:%Y%m%d}.jsonl", std::chrono::year_month_day(today));
			ASSERT_EQ(0, ::mkfifo(pipe.c_str(), 0600));
			// Use the same pipe if the test crosses midnight.
			std::filesystem::create_hard_link(pipe, folder / fmt::format("events-{:%Y%m%d}.jsonl", std::chrono::year_month_day(today + std::chrono::days(1))));
			log = std::make_shared<EventLog>(folder.string(), 2, std::chrono::milliseconds(100));
			finished = log->finished;
		}

		void TearDown() override {
			log.reset();
			DI::setTestContainer(previous);
			EventLogTest::TearDown();
		}

		static bool batchTaken(const std::shared_ptr<EventLog> &log) {
			const auto deadline = std::chrono::steady_clock::now() + std::chrono::seconds(5);
			do {
				{
					std::scoped_lock lock(log->queue->mutex);
					if (log->queue->lines.empty()) {
						return true;
					}
				}
				std::this_thread::yield();
			} while (std::chrono::steady_clock::now() < deadline);
			return false;
		}

		auto fillQueue() {
			return std::async(std::launch::async, [log = log] {
				log->write("ardora_login", 0, {});
				// One line in the writer, two in the queue, three dropped.
				EXPECT_TRUE(batchTaken(log));
				for (int i = 1; i <= 5; ++i) {
					log->write("ardora_login", i, {});
				}
				std::scoped_lock lock(log->queue->mutex);
				EXPECT_EQ(2u, log->queue->lines.size());
				EXPECT_EQ(3u, log->queue->dropped);
			});
		}

		void checkOutput(int reader, const std::vector<int> &values) {
			// Without a reader the writer's next line would end all tests, so the pipe stays open if it is not finished.
			ASSERT_EQ(std::future_status::ready, finished.wait_for(std::chrono::seconds(10)));
			char buffer[512];
			const auto count = ::read(reader, buffer, sizeof(buffer));
			::close(reader);
			ASSERT_GT(count, 0);
			std::istringstream lines(std::string(buffer, static_cast<size_t>(count)));
			std::string line;
			for (const int value : values) {
				ASSERT_TRUE(std::getline(lines, line));
				EXPECT_NE(std::string::npos, line.find(fmt::format("\"v\":{},", value)));
			}
			EXPECT_FALSE(std::getline(lines, line));
		}
	};
}

using metrics::EventLogPipeTest;

TEST_F(EventLogPipeTest, WritesReturnAndDropsAreReportedAtTheFirstAndCountedAfterwards) {
	auto writes = fillQueue();
	const auto status = writes.wait_for(std::chrono::seconds(10));
	// Unblock even a synchronous write before joining.
	const int reader = ::open(pipe.c_str(), O_RDONLY | O_NONBLOCK);
	EXPECT_EQ(std::future_status::ready, status);
	writes.get();
	EXPECT_TRUE(batchTaken(log));
	auto &logger = dynamic_cast<InMemoryLogger &>(g_logger());
	EXPECT_EQ(1u, logger.logCount());
	EXPECT_TRUE(logger.hasLogEntry("warning", "The disk does not answer: the event log drops events until it does."));
	log->write("ardora_login", 6, {});
	log->write("ardora_login", 7, {});
	log.reset();
	ASSERT_NO_FATAL_FAILURE(checkOutput(reader, { 0, 1, 2, 6, 7 }));
	EXPECT_EQ(2u, logger.logCount());
	EXPECT_TRUE(logger.hasLogEntry("warning", "The disk was too slow: 3 events are missing in the event log."));
}

TEST_F(EventLogPipeTest, ShutdownTimesOutAndTheWriterFinishesAlone) {
	auto writes = fillQueue();
	const auto status = writes.wait_for(std::chrono::seconds(10));
	if (status != std::future_status::ready) {
		const int reader = ::open(pipe.c_str(), O_RDONLY | O_NONBLOCK);
		writes.get();
		log.reset();
		::close(reader);
		FAIL() << "Writing waited for the reader";
	}
	writes.get();
	auto stopped = std::async(std::launch::async, [log = std::move(log)]() mutable {
		const auto start = std::chrono::steady_clock::now();
		log.reset();
		return std::chrono::steady_clock::now() - start;
	});
	const auto result = stopped.wait_for(std::chrono::seconds(10));
	const int reader = ::open(pipe.c_str(), O_RDONLY | O_NONBLOCK);
	EXPECT_EQ(std::future_status::ready, result);
	EXPECT_GE(stopped.get(), std::chrono::milliseconds(100));
	ASSERT_NO_FATAL_FAILURE(checkOutput(reader, { 0, 1, 2 }));
	EXPECT_EQ(1u, dynamic_cast<InMemoryLogger &>(g_logger()).logCount()); // only from the first dropped event
}
#endif

TEST_F(EventLogTest, WithoutAFolderOrWithAMissingOneNothingHappens) {
	metrics::EventLog("").write("ardora_login", 1, {});
	metrics::EventLog((folder / "missing").string()).write("ardora_login", 1, {});
	EXPECT_TRUE(names().empty());
}
