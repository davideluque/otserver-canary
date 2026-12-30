/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include "game/scheduling/save_manager.hpp"

#include "config/configmanager.hpp"
#include "creatures/players/grouping/guild.hpp"
#include "game/game.hpp"
#include "game/scheduling/dispatcher.hpp"
#include "io/ioguild.hpp"
#include "io/iologindata.hpp"
#include "kv/kv.hpp"
#include "lib/di/container.hpp"
#include "creatures/players/player.hpp"

SaveManager::SaveManager(ThreadPool &threadPool, KVStore &kvStore, Logger &logger, Game &game) :
	threadPool(threadPool), kv(kvStore), logger(logger), game(game) { }

SaveManager &SaveManager::getInstance() {
	return inject<SaveManager>();
}

void SaveManager::saveAll() {
	Benchmark bm_saveAll;
	m_dropSteps = true; // what a save in steps has not reached yet is saved here
	logger.info("Saving server...");
	Benchmark bm_players;
	const auto &players = game.getPlayers();
	const bool savePlayersInParallel = threadPool.get_thread_count() > 1 && players.size() > 1;
	std::vector<std::pair<std::future<void>, std::string>> pending;
	logger.info("Saving {} players...", players.size());
	if (savePlayersInParallel) {
		pending.reserve(players.size());
	}

	for (const auto &[_, player] : players) {
		updateLoginPosition(player);

		if (savePlayersInParallel) {
			auto fut = threadPool.submit_task([this, player] {
				doSavePlayer(player);
			});
			pending.emplace_back(std::move(fut), player->getName());
		} else {
			try {
				doSavePlayer(player);
			} catch (const std::exception &e) {
				logger.error("Failed to save player {}: {}", player->getName(), e.what());
			}
		}
	}

	for (auto &[future, name] : pending) {
		try {
			future.get();
		} catch (const std::exception &e) {
			logger.error("Failed to save player {}: {}", name, e.what());
		}
	}

	double duration_players = bm_players.duration();
	if (duration_players > 1000.0) {
		logger.info("Players saved in {:.2f} seconds.", duration_players / 1000.0);
	} else {
		logger.info("Players saved in {} milliseconds.", duration_players);
	}

	Benchmark bm_guilds;
	const auto &guilds = game.getGuilds();
	for (const auto &[_, guild] : guilds) {
		saveGuild(guild);
	}
	double duration_guilds = bm_guilds.duration();
	if (duration_guilds > 1000.0) {
		logger.info("Guilds saved in {:.2f} seconds.", duration_guilds / 1000.0);
	} else {
		logger.info("Guilds saved in {} milliseconds.", duration_guilds);
	}

	saveMap();
	saveKV();

	double duration_saveAll = bm_saveAll.duration();
	if (duration_saveAll > 1000.0) {
		logger.info("Server saved in {:.2f} seconds.", duration_saveAll / 1000.0);
	} else {
		logger.info("Server saved in {} milliseconds.", duration_saveAll);
	}
}

void SaveManager::updateLoginPosition(const std::shared_ptr<Player> &player) const {
	if (player->isDead()) {
		player->loginPosition = player->getTemplePosition();
	} else if (player->loginPosition != player->getTemplePosition()) {
		player->loginPosition = player->getPosition();
	}
}

void SaveManager::saveInSteps() {
	if (g_configManager().getBoolean(TOGGLE_SAVE_ASYNC)) {
		scheduleAll();
		return;
	}
	if (game.getGameState() == GAME_STATE_SHUTDOWN) {
		return; // the stop saves everything
	}
	if (!m_steps.empty() && !m_dropSteps) {
		logger.warn("The save before is still running, so this one is left out.");
		return;
	}

	m_steps.clear();
	m_dropSteps = false;
	for (const auto &[_, onlinePlayer] : game.getPlayers()) {
		m_steps.emplace_back([this, weakPlayer = std::weak_ptr<Player>(onlinePlayer)] {
			// Who left meanwhile was saved at that moment, and may be back as a new object: the old one must not be saved over it
			const auto &player = weakPlayer.lock();
			if (!player || game.getPlayerByID(player->getID()) != player) {
				return;
			}
			updateLoginPosition(player);
			try {
				doSavePlayer(player);
			} catch (const std::exception &e) {
				logger.error("Failed to save player {}: {}", player->getName(), e.what());
			}
		});
	}
	m_steps.emplace_back([this] {
		for (const auto &[_, guild] : game.getGuilds()) {
			saveGuild(guild);
		}
	});
	m_steps.emplace_back([this] { saveMap(); });
	m_steps.emplace_back([this] { saveKV(); });

	logger.info("Saving {} players and the world in steps...", game.getPlayers().size());
	m_longestStep = m_allSteps = 0;
	saveNextStep();
}

void SaveManager::saveNextStep() {
	if (m_dropSteps) {
		m_steps.clear();
	}
	if (m_steps.empty()) {
		return;
	}

	const auto step = std::move(m_steps.front());
	m_steps.pop_front();
	Benchmark bm_step;
	try {
		step();
	} catch (const std::exception &e) {
		logger.error("Failed to save a part of the world: {}", e.what());
	}
	const double duration = bm_step.duration();
	m_longestStep = std::max(m_longestStep, duration);
	m_allSteps += duration;

	if (m_steps.empty()) {
		logger.info("Server saved in {:.1f} milliseconds at most without a break, {:.1f} in all.", m_longestStep, m_allSteps);
		return;
	}
	if (g_dispatcher().scheduleEvent(20, [this] { saveNextStep(); }, "SaveManager::saveNextStep") == 0) {
		logger.warn("The next step of the save could not be planned, so everything is saved at once.");
		saveAll();
	}
}

void SaveManager::scheduleAll() {
	auto scheduledAt = std::chrono::steady_clock::now();
	m_scheduledAt = scheduledAt;

	// Disable save async if the config is set to false
	if (!g_configManager().getBoolean(TOGGLE_SAVE_ASYNC)) {
		saveAll();
		return;
	}

	threadPool.detach_task([this, scheduledAt]() {
		if (m_scheduledAt.load() != scheduledAt) {
			logger.warn("Skipping save for server because another save has been scheduled.");
			return;
		}
		saveAll();
	});
}

void SaveManager::schedulePlayer(std::weak_ptr<Player> playerPtr) {
	auto playerToSave = playerPtr.lock();
	if (!playerToSave) {
		logger.debug("Skipping save for player because player is no longer online.");
		return;
	}

	// Disable save async if the config is set to false
	if (!g_configManager().getBoolean(TOGGLE_SAVE_ASYNC)) {
		if (g_game().getGameState() == GAME_STATE_NORMAL) {
			logger.debug("Saving player {}.", playerToSave->getName());
		}
		doSavePlayer(playerToSave);
		return;
	}

	logger.debug("Scheduling player {} for saving.", playerToSave->getName());
	auto scheduledAt = std::chrono::steady_clock::now();
	m_playerMap[playerToSave->getGUID()] = scheduledAt;
	threadPool.detach_task([this, playerPtr, scheduledAt]() {
		auto player = playerPtr.lock();
		if (!player) {
			logger.debug("Skipping save for player because player is no longer online.");
			return;
		}
		if (m_playerMap[player->getGUID()] != scheduledAt) {
			logger.warn("Skipping save for player because another save has been scheduled.");
			return;
		}
		doSavePlayer(player);
	});
}

bool SaveManager::doSavePlayer(std::shared_ptr<Player> player) {
	if (!player) {
		logger.debug("Failed to save player because player is null.");
		return false;
	}

	Benchmark bm_savePlayer;
	Player::PlayerLock lock(player);
	m_playerMap.erase(player->getGUID());
	if (g_game().getGameState() == GAME_STATE_NORMAL) {
		logger.debug("Saving player {}.", player->getName());
	}

	bool saveSuccess = IOLoginData::savePlayer(player);
	if (!saveSuccess) {
		logger.error("Failed to save player {}.", player->getName());
	}

	auto duration = bm_savePlayer.duration();
	logger.debug("Saving player {} took {} milliseconds.", player->getName(), duration);
	return saveSuccess;
}

bool SaveManager::savePlayer(std::shared_ptr<Player> player) {
	if (player->isOnline() && g_game().getGameState() != GAME_STATE_SHUTDOWN) {
		schedulePlayer(player);
		return true;
	}
	return doSavePlayer(player);
}

void SaveManager::saveGuild(std::shared_ptr<Guild> guild) {
	if (!guild) {
		logger.debug("Failed to save guild because guild is null.");
		return;
	}

	Benchmark bm_saveGuild;
	logger.debug("Saving guild {}...", guild->getName());
	IOGuild::saveGuild(guild);

	auto duration = bm_saveGuild.duration();
	logger.debug("Saving guild {} took {} milliseconds.", guild->getName(), duration);
}

void SaveManager::saveMap() {
	Benchmark bm_saveMap;
	logger.debug("Saving map...");
	bool saveSuccess = Map::save();
	if (!saveSuccess) {
		logger.error("Failed to save map.");
	}

	auto duration = bm_saveMap.duration();
	logger.debug("Map saved in {} milliseconds.", duration);
}

void SaveManager::saveKV() {
	Benchmark bm_saveKV;
	logger.debug("Saving key-value store...");
	bool saveSuccess = kv.saveAll();
	if (!saveSuccess) {
		logger.error("Failed to save key-value store.");
	}

	auto duration = bm_saveKV.duration();
	logger.debug("Key-value store saved in {} milliseconds.", duration);
}
