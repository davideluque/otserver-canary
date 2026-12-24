/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include <gtest/gtest.h>

#include "creatures/players/grouping/groups.hpp"
#include "creatures/players/player.hpp"
#include "game/game.hpp"
#include "injection_fixture.hpp"
#include "items/bed.hpp"
#include "items/tile.hpp"
#include "map/house/house.hpp"
#include "test_items.hpp"

class BedTest : public ::testing::Test {
protected:
	static constexpr uint16_t headId = 101;
	static constexpr uint16_t footId = 102;
	// Tiles stay on the shared map, so every test gets its own.
	inline static uint16_t nextX = 1000;
	const Position headPosition { nextX++, 1000, 7 };
	const Position footPosition { headPosition.x, 1001, 7 };

	void SetUp() override {
		previousInjector = DI::getTestContainer();
		injection = std::make_unique<InjectionFixture>();
		Item::items.getItems().swap(originalItems);
		test_items::ensureTestItemTypes();
		// As in the game files: a head and a foot to the south, neither of them movable.
		describe(headId, BED_PILLOW_PART, DIRECTION_SOUTH, footId);
		describe(footId, BED_BLANKET_PART, DIRECTION_NORTH, headId);

		player = std::make_shared<Player>();
		const auto group = std::make_shared<Group>();
		group->flags[static_cast<std::size_t>(PlayerFlags_t::IsAlwaysPremium)] = true;
		player->setGroup(group);
		house = std::make_shared<House>(1);
		head = place(headId, headPosition);
	}

	void TearDown() override {
		head.reset();
		player.reset();
		house.reset();
		Item::items.getItems().swap(originalItems);
		const bool previousShutdown = LuaEnvironment::shuttingDown;
		LuaEnvironment::shuttingDown = true;
		DI::setTestContainer(previousInjector);
		injection.reset();
		LuaEnvironment::shuttingDown = previousShutdown;
	}

	std::shared_ptr<BedItem> place(uint16_t id, const Position &position) {
		const auto bed = std::make_shared<BedItem>(id);
		bed->setHouse(house);
		g_game().map.getOrCreateTile(position, true)->internalAddThing(bed);
		return bed;
	}

	std::shared_ptr<Player> player;
	std::shared_ptr<House> house;
	std::shared_ptr<BedItem> head;

private:
	static void describe(uint16_t id, BedItemPart_t part, Direction partner, uint16_t partnerId) {
		auto &type = Item::items.getItemType(id);
		type.type = ITEM_TYPE_BED;
		type.movable = false;
		type.bedPart = part;
		type.bedPartnerDir = partner;
		type.bedPartOf = partnerId;
	}

	di::extension::injector<>* previousInjector = nullptr;
	std::unique_ptr<InjectionFixture> injection;
	std::vector<ItemType> originalItems;
};

TEST_F(BedTest, ACompleteBedCanBeUsed) {
	const auto foot = place(footId, footPosition);
	EXPECT_TRUE(head->canUse(player));
	EXPECT_FALSE(foot->canUse(player)) << "only the head is used";
}

TEST_F(BedTest, HalfABedCannotBeUsed) {
	EXPECT_FALSE(head->canUse(player));
}
