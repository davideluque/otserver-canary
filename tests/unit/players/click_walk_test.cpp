/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include <gtest/gtest.h>

#include "game/scheduling/task.hpp"
#include "lib/thread/thread_pool.hpp"
#include "server/network/protocol/protocol.hpp"
#include "server/network/protocol/protocol_session_hint.hpp"

// Read the walk queue and feed the client message directly.
#define private public
#include "game/scheduling/dispatcher.hpp"
#include "server/network/protocol/protocolgame.hpp"
#undef private

#include "creatures/players/grouping/groups.hpp"
#include "creatures/players/player.hpp"
#include "game/game.hpp"
#include "injection_fixture.hpp"
#include "items/item.hpp"
#include "items/tile.hpp"
#include "map/utils/mapsector.hpp"
#include "server/network/message/networkmessage.hpp"

extern int64_t OTSYSTIME;

class ClickWalkTest : public ::testing::Test {
protected:
	static constexpr uint16_t groundId = 100;
	const std::vector<Direction> east { DIRECTION_EAST, DIRECTION_EAST, DIRECTION_EAST };
	std::array<std::shared_ptr<Tile>, 4> tiles;
	std::shared_ptr<ProtocolGame> protocol;
	std::shared_ptr<Player> player;

	void SetUp() override {
		OTSYSTIME = 10000;
		auto &items = Item::items.getItems();
		items.swap(originalItems);
		items.resize(groundId + 1);
		items[groundId].id = groundId;
		items[groundId].group = ITEM_GROUP_GROUND;

		uint16_t x = 4200;
		for (auto &tile : tiles) {
			tile = g_game().map.getOrCreateTile(x++, 4200, 7, true);
			tile->internalAddThing(Item::CreateItem(groundId));
		}

		protocol = std::make_shared<ProtocolGame>(nullptr);
		protocol->protocolProfile = ProtocolProfileRegistry::getProfile(ProtocolProfileId::Cipsoft860CanaryExtended);
		player = std::make_shared<Player>(protocol);
		protocol->player = player;
		player->setGroup(std::make_shared<Group>());
		player->setName("Walker");
		player->setGUID(1);
		player->setID();
		player->setSpeed(0); // Calculate step speed with no bonus.
		g_game().addPlayer(player);
		ASSERT_TRUE(g_game().map.placeCreature(tiles.front()->getPosition(), player));
	}

	void TearDown() override {
		player->stopEventWalk();
		if (const auto tile = player->getTile()) {
			tile->removeCreature(player);
		}
		g_game().removePlayer(player);
		protocol->player.reset();
		player.reset();
		protocol.reset();
		for (const auto &tile : tiles) {
			tile->removeThing(tile->getGround(), 1);
		}
		Item::items.getItems().swap(originalItems);
		OTSYSTIME = previousTime;

		const bool previousShutdown = LuaEnvironment::shuttingDown;
		LuaEnvironment::shuttingDown = true;
		DI::setTestContainer(previousInjector);
		injection.reset();
		LuaEnvironment::shuttingDown = previousShutdown;
	}

	// Run due timers, then drain the walk queue without starting the dispatcher.
	static size_t runWalks() {
		auto &dispatcher = g_dispatcher();
		const auto &thread = dispatcher.getThreadTask();
		for (const auto &timer : thread->scheduledTasks) {
			if (timer->getMeta().lane == DispatcherLane::PlayerWalk && !timer->isCanceled() && timer->getTime() <= OTSYSTIME) {
				EXPECT_TRUE(timer->execute());
				dispatcher.stopEvent(timer->getId());
			}
		}
		auto &walks = thread->tasks[static_cast<size_t>(DispatcherLane::PlayerWalk)];
		size_t count = 0;
		// At most one path request and one step are ready here.
		while (!walks.empty() && count < 2) {
			auto task = std::move(walks.front());
			walks.pop_front();
			dispatcher.releaseDispatcherSlot(task);
			EXPECT_TRUE(task.execute());
			++count;
		}
		EXPECT_TRUE(walks.empty());
		return count;
	}

private:
	const int64_t previousTime = OTSYSTIME;
	di::extension::injector<>* previousInjector = DI::getTestContainer();
	std::unique_ptr<InjectionFixture> injection = std::make_unique<InjectionFixture>();
	std::vector<ItemType> originalItems;
};

TEST_F(ClickWalkTest, ThreeTileWalkStartsAtOnceAndWaitsForStepTwo) {
	g_game().playerAutoWalk(player->getID(), east);
	runWalks();
	ASSERT_EQ(player->getTile(), tiles[1]);
	EXPECT_EQ(player->getWalkSize(), 2);

	OTSYSTIME += player->getStepDuration() - 1;
	runWalks();
	EXPECT_EQ(player->getTile(), tiles[1]);
	++OTSYSTIME;
	runWalks();
	EXPECT_EQ(player->getTile(), tiles[2]);
}

TEST_F(ClickWalkTest, MoreClicksCannotHurryTheSecondStep) {
	g_game().playerAutoWalk(player->getID(), east);
	runWalks();
	ASSERT_EQ(player->getTile(), tiles[1]);
	const auto start = OTSYSTIME;
	const int duration = player->getStepDuration();
	ASSERT_GT(duration, 1);
	for (const int elapsed : { 1, duration / 2, duration - 1 }) {
		OTSYSTIME = start + elapsed;
		g_game().playerAutoWalk(player->getID(), { DIRECTION_EAST, DIRECTION_EAST });
		EXPECT_EQ(runWalks(), 0U);
		EXPECT_EQ(player->getTile(), tiles[1]);
	}
	OTSYSTIME = start + duration;
	runWalks();
	EXPECT_EQ(player->getTile(), tiles[2]);
}

TEST_F(ClickWalkTest, OnlyOneWalkTimerSurvivesTheFirstStep) {
	g_game().playerAutoWalk(player->getID(), east);
	runWalks();
	ASSERT_EQ(player->getTile(), tiles[1]);
	const auto &timers = g_dispatcher().getThreadTask()->scheduledTasks;
	EXPECT_EQ(std::ranges::count_if(timers, [](const auto &timer) {
		return !timer->isCanceled() && timer->getMeta().lane == DispatcherLane::PlayerWalk;
	}), 1);
}

TEST_F(ClickWalkTest, DistantUseKeepsItsActionUntilTheClientClicksAgain) {
	g_game().playerUseItem(player->getID(), tiles[2]->getPosition(), 0, 0, groundId);
	ASSERT_TRUE(player->hasWalkActionTask());
	runWalks();
	ASSERT_EQ(player->getTile(), tiles[1]);
	ASSERT_TRUE(player->hasWalkActionTask());

	NetworkMessage msg;
	msg.addByte(1);
	msg.addByte(5); // One step west.
	msg.setLength(msg.getBufferPosition());
	msg.setBufferPosition(NetworkMessage::INITIAL_BUFFER_POSITION);
	protocol->parseAutoWalk(msg);
	EXPECT_FALSE(player->hasWalkActionTask());
	EXPECT_EQ(player->getWalkSize(), 1);
}
