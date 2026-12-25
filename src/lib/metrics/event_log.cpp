/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include "lib/metrics/event_log.hpp"

#include "items/containers/container.hpp"
#include "items/item.hpp"

std::string metrics::itemList(const std::shared_ptr<Item> &item) {
	if (!item) {
		return {};
	}
	auto list = fmt::format("{}x{}", item->getID(), item->getItemCount());
	if (const auto &container = item->getContainer()) {
		for (const auto &inside : container->getItemList()) {
			list += "," + itemList(inside);
		}
	}
	return list;
}
