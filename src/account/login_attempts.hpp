/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#pragma once

#ifndef USE_PRECOMPILED_HEADERS
	#include <algorithm>
	#include <chrono>
	#include <cstdint>
	#include <mutex>
	#include <random>
	#include <unordered_map>
#endif

// Ardora: a limit for login attempts for each account, shared by the login and the game port. Times are in milliseconds.
// Nobody waits long: above the limit one attempt every few seconds is still looked at, and refused ones do not make the wait longer.
class LoginAttempts {
public:
	static constexpr const char* WAIT_TEXT = "Too many login attempts for this account. Please wait a few seconds and try again.";

	static constexpr int FREE = 10; // wrong passwords without any effect
	static constexpr int MOST = 15; // more are not counted, so it is calm again soon
	static constexpr int64_t FORGIVE_EVERY = 60'000;
	// The next turn comes at a random moment and goes to every second attempt by chance. Otherwise somebody who tries in the right rhythm would take them all.
	static constexpr int64_t TURN_FROM = 2'500;
	static constexpr int64_t TURN_TO = 5'500;
	static constexpr int64_t EXTRA_FOR = 60'000;
	static constexpr int EXTRA_AFTER_LOGIN = 3; // the login port, then the game port
	static constexpr int EXTRA_AFTER_LOST = 20; // back into a fight at once

	explicit LoginAttempts(uint32_t seed = std::random_device {}()) :
		random(seed) { }

	static LoginAttempts &getInstance() {
		static LoginAttempts instance;
		return instance;
	}

	/** Safe in every thread, unlike OTSYS_TIME(), and never steps back. */
	static int64_t now() {
		return std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
	}

	/** Whether this attempt may be looked at. Ask once for each attempt, before the password is compared. */
	bool mayTry(uint32_t accountId, int64_t now) {
		const std::scoped_lock guard(lock);
		const auto it = accounts.find(accountId);
		if (it == accounts.end()) {
			return true;
		}
		Entry &entry = it->second;
		forgive(entry, now);
		if (entry.wrong < FREE) {
			entry.nextTurn = 0;
			return true;
		}
		if (now >= entry.nextTurn && (entry.nextTurn == 0 || std::bernoulli_distribution(0.5)(random))) {
			entry.nextTurn = now + std::uniform_int_distribution<int64_t>(TURN_FROM, TURN_TO)(random);
			return true;
		}
		if (entry.extra > 0 && now < entry.extraUntil) {
			--entry.extra;
			return true;
		}
		return false;
	}

	void wrong(uint32_t accountId, int64_t now) {
		const std::scoped_lock guard(lock);
		Entry &entry = entryOf(accountId, now);
		forgive(entry, now);
		entry.wrong = std::min(entry.wrong + 1, MOST);
	}

	void right(uint32_t accountId, int64_t now) {
		allowExtra(accountId, now, EXTRA_AFTER_LOGIN);
	}

	/** The connection ended while the character is still in the game. */
	void connectionLost(uint32_t accountId, int64_t now) {
		allowExtra(accountId, now, EXTRA_AFTER_LOST);
	}

	size_t size() {
		const std::scoped_lock guard(lock);
		return accounts.size();
	}

private:
	struct Entry {
		int wrong = 0;
		int extra = 0;
		int64_t since = 0;
		int64_t nextTurn = 0;
		int64_t extraUntil = 0;
	};

	/** Before a new entry comes in, those that no longer matter go. */
	Entry &entryOf(uint32_t accountId, int64_t now) {
		if (!accounts.contains(accountId)) {
			std::erase_if(accounts, [now](auto &item) {
				forgive(item.second, now);
				return item.second.wrong == 0 && now >= item.second.extraUntil;
			});
		}
		return accounts.try_emplace(accountId, Entry { .since = now }).first->second;
	}

	static void forgive(Entry &entry, int64_t now) {
		const int64_t minutes = std::max<int64_t>(0, now - entry.since) / FORGIVE_EVERY;
		entry.wrong = static_cast<int>(std::max<int64_t>(0, entry.wrong - minutes));
		entry.since = entry.wrong == 0 ? now : entry.since + minutes * FORGIVE_EVERY;
	}

	void allowExtra(uint32_t accountId, int64_t now, int count) {
		const std::scoped_lock guard(lock);
		Entry &entry = entryOf(accountId, now);
		entry.extra = count; // the first right password ends the many extras after a lost connection
		entry.extraUntil = now + EXTRA_FOR;
	}

	std::mutex lock;
	std::minstd_rand random;
	std::unordered_map<uint32_t, Entry> accounts; // only accounts that exist
};

constexpr auto g_loginAttempts = LoginAttempts::getInstance;
