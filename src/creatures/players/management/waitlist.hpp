/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#pragma once

class Player;

struct WaitListInfo;

struct Wait {
	constexpr Wait(std::size_t initTimeout, uint32_t initPlayerGUID, bool initPriority) :
		timeout(initTimeout), playerGUID(initPlayerGUID), priority(initPriority) { }

	std::size_t timeout;
	uint32_t playerGUID;
	bool priority; // Ardora: which list it is in; premium can begin or end while the player waits
};

using WaitList = std::list<Wait>;

struct WaitListInfo {
	WaitList priorityWaitList;
	WaitList waitList;

	phmap::flat_hash_map<uint32_t, std::pair<WaitList::iterator, std::size_t>> playerReferences;
};

class WaitingList {
public:
	WaitingList();
	static WaitingList &getInstance();
	bool clientLogin(const std::shared_ptr<Player> &player) const;
	std::size_t getClientSlot(const std::shared_ptr<Player> &player) const;
	static std::size_t getTime(std::size_t slot);

private:
	void cleanupList(WaitList &list) const;
	std::size_t getTimeout(std::size_t slot) const;
	void addPlayerToList(const std::shared_ptr<Player> &player) const;
	std::unique_ptr<WaitListInfo> info;
};
