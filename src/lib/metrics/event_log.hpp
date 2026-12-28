/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#pragma once

#include <cstdlib>
#include <future>

#ifndef USE_PRECOMPILED_HEADERS
	#include <chrono>
	#include <condition_variable>
	#include <cstddef>
	#include <cstdint>
	#include <deque>
	#include <filesystem>
	#include <fstream>
	#include <map>
	#include <memory>
	#include <mutex>
	#include <stop_token>
	#include <string>
	#include <string_view>
	#include <thread>
	#include <utility>
	#include <fmt/chrono.h>
	#include "lib/logging/log_with_spd_log.hpp"
#endif

class Item;

namespace metrics {
	// Ardora: writes some of the metrics as lines of JSON for the read-only game API (docs/ardora/api.md), one file a day.
	// Off unless ARDORA_EVENTS names a folder. The game waits for neither the API nor the disk.
	// A thread of its own writes them. Lines are dropped if its queue is full, and then counted, or if a write fails.
	class EventLog final {
	public:
		explicit EventLog(std::string folder, size_t limit = 100'000, std::chrono::milliseconds timeout = std::chrono::seconds(5)) :
			limit(limit), timeout(timeout) {
			if (!folder.empty()) {
				queue = std::make_shared<Queue>();
				std::promise<void> done;
				finished = done.get_future();
				writer = std::jthread(writeLoop, queue, std::move(folder), std::move(done));
			}
		}

		~EventLog() {
			if (!queue) {
				return;
			}
			writer.request_stop();
			if (finished.wait_for(timeout) != std::future_status::ready) {
				writer.detach();
			}
		}

		static EventLog &getInstance() {
			static EventLog log(std::getenv("ARDORA_EVENTS") ? std::getenv("ARDORA_EVENTS") : "");
			return log;
		}

		void write(std::string_view name, double value, const std::map<std::string, std::string> &attrs) {
			if (!queue || !wanted(name)) {
				return;
			}
			const auto now = std::chrono::system_clock::now();
			auto line = toLine(name, value, attrs, std::chrono::duration_cast<std::chrono::milliseconds>(now.time_since_epoch()).count());
			uint64_t dropped = 0;
			bool full = false;
			{
				std::scoped_lock lock(queue->mutex);
				full = queue->lines.size() >= limit;
				if (full) {
					dropped = ++queue->dropped;
				} else {
					queue->lines.emplace_back(std::chrono::floor<std::chrono::days>(now), std::move(line));
					dropped = std::exchange(queue->dropped, 0);
				}
			}
			if (full) {
				if (dropped == 1) {
					g_logger().warn("The disk does not answer: the event log drops events until it does.");
				}
				return;
			}
			queue->ready.notify_one();
			if (dropped > 0) {
				g_logger().warn("The disk was too slow: {} events are missing in the event log.", dropped);
			}
		}

		static bool wanted(std::string_view name) {
			return name.starts_with("ardora_") || name == "balance_decrease" || name == "player_experience_actual" || name == "player_experience_bonus_actual";
		}

		static std::string toLine(std::string_view name, double value, const std::map<std::string, std::string> &attrs, int64_t time) {
			std::string line = fmt::format(R"({{"t":{},"e":"{}","v":{:.0f},"a":{{)", time, escape(name), value);
			for (const auto &[key, text] : attrs) {
				line += fmt::format(R"({}"{}":"{}")", line.back() == '{' ? "" : ",", escape(key), escape(text));
			}
			return line + "}}\n";
		}

	private:
		friend class EventLogPipeTest;

		using Lines = std::deque<std::pair<std::chrono::sys_days, std::string>>;
		struct Queue {
			std::mutex mutex;
			std::condition_variable_any ready;
			Lines lines;
			uint64_t dropped = 0;
		};

		// Uses only what it was given: if the disk hangs at the end of the program, this thread outlives the EventLog.
		static void writeLoop(std::stop_token stop, std::shared_ptr<Queue> queue, std::string folder, std::promise<void> done) {
			// Include closing the file in the shutdown timeout.
			done.set_value_at_thread_exit();
			std::ofstream file;
			std::chrono::sys_days day {};
			Lines batch;
			for (;;) {
				{
					std::unique_lock lock(queue->mutex);
					if (!queue->ready.wait(lock, stop, [&queue] { return !queue->lines.empty(); })) {
						return;
					}
					batch.swap(queue->lines);
				}
				for (const auto &[today, line] : batch) {
					if (today != day) {
						day = today;
						file.close();
						file.clear();
						try {
							file.open(std::filesystem::path(folder) / fmt::format("events-{:%Y%m%d}.jsonl", std::chrono::year_month_day(today)), std::ios::app);
							removeOld(folder, today);
						} catch (const std::filesystem::filesystem_error &) {
							// A bad path or directory entry must not stop the writer.
						}
					}
					file.clear();
					file << line << std::flush;
				}
				batch.clear();
			}
		}

		static std::string escape(std::string_view text) {
			std::string out;
			for (const char c : text) {
				if (c == '"' || c == '\\') {
					out += '\\';
					out += c;
				} else if (static_cast<unsigned char>(c) < 0x20) {
					out += ' ';
				} else {
					out += c;
				}
			}
			return out;
		}

		static void removeOld(const std::string &folder, std::chrono::sys_days today) {
			const auto oldest = fmt::format("events-{:%Y%m%d}.jsonl", std::chrono::year_month_day(today - std::chrono::days(7)));
			std::error_code error;
			for (const auto &entry : std::filesystem::directory_iterator(folder, error)) {
				const auto name = entry.path().filename().string();
				if (name.starts_with("events-") && name.ends_with(".jsonl") && name < oldest) {
					std::filesystem::remove(entry.path(), error);
				}
			}
		}

		const size_t limit;
		const std::chrono::milliseconds timeout;
		std::shared_ptr<Queue> queue;
		std::shared_future<void> finished;
		std::jthread writer;
	};

	// "3031x100,3297x1": an item with everything in it, for the trade event.
	std::string itemList(const std::shared_ptr<Item> &item);
}
