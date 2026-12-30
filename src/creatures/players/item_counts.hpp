/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#pragma once

#include "creatures/players/stash_definitions.hpp"

#ifndef USE_PRECOMPILED_HEADERS
	#include <map>
	#include <string>

	#include <fmt/format.h>
#endif

/** Ardora: "items <number>:<amount> ...", everything a character carries, for the hotkeys of the web client. docs/ardora/canary-profile.md has the messages. */
inline std::string itemCountsText(const ItemsTierCountList &items) {
	constexpr size_t GREATEST = 8000; // bytes: several hundred kinds of things

	std::map<uint16_t, uint64_t> amounts; // 8.60 knows no tiers
	for (const auto &[key, amount] : items) {
		amounts[key.first] += amount;
	}

	std::string text = "items";
	for (const auto &[id, amount] : amounts) {
		text += fmt::format(" {}:{}", id, amount);
	}
	return text.size() > GREATEST ? "items-off" : text; // half a list would say that the rest is gone
}
