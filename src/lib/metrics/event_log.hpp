/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#pragma once

#include <filesystem>
#include <fstream>

class Item;

namespace metrics {
	// Ardora: writes some of the metrics as lines of JSON for the read-only game API (docs/ardora/api.md), one file a day.
	// Off unless ARDORA_EVENTS names a folder. A failed write is dropped: the game never waits for the API.
	class EventLog final {
	public:
		explicit EventLog(std::string folder) :
			folder(std::move(folder)) { }

		static EventLog &getInstance() {
			static EventLog log(std::getenv("ARDORA_EVENTS") ? std::getenv("ARDORA_EVENTS") : "");
			return log;
		}

		void write(std::string_view name, double value, const std::map<std::string, std::string> &attrs) {
			if (folder.empty() || !wanted(name)) {
				return;
			}
			const auto now = std::chrono::system_clock::now();
			const auto line = toLine(name, value, attrs, std::chrono::duration_cast<std::chrono::milliseconds>(now.time_since_epoch()).count());

			std::scoped_lock lock(mutex);
			if (const auto today = std::chrono::floor<std::chrono::days>(now); today != day) {
				day = today;
				file.close();
				file.clear();
				file.open(std::filesystem::path(folder) / fmt::format("events-{:%Y%m%d}.jsonl", std::chrono::year_month_day(today)), std::ios::app);
				removeOld(now);
			}
			file.clear();
			file << line << std::flush;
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

		void removeOld(std::chrono::system_clock::time_point now) const {
			const auto oldest = fmt::format("events-{:%Y%m%d}.jsonl", std::chrono::year_month_day(std::chrono::floor<std::chrono::days>(now - std::chrono::days(7))));
			std::error_code error;
			for (const auto &entry : std::filesystem::directory_iterator(folder, error)) {
				const auto name = entry.path().filename().string();
				if (name.starts_with("events-") && name.ends_with(".jsonl") && name < oldest) {
					std::filesystem::remove(entry.path(), error);
				}
			}
		}

		std::string folder;
		std::mutex mutex;
		std::ofstream file;
		std::chrono::sys_days day {};
	};

	// "3031x100,3297x1": an item with everything in it, for the trade event.
	std::string itemList(const std::shared_ptr<Item> &item);
}
