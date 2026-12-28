/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include <gtest/gtest.h>

#include "config/configmanager.hpp"
#include "creatures/players/grouping/groups.hpp"
#include "creatures/players/player.hpp"
#include "injection_fixture.hpp"
#include "items/containers/inbox/inbox.hpp"
#include "map/house/house.hpp"
#include "map/house/housetile.hpp"
#include "test_items.hpp"

class HouseTileTest : public ::testing::Test {
protected:
	static constexpr uint16_t groundId = 101;
	static constexpr uint16_t wallId = 102;
	static constexpr uint16_t closedDoorId = 103;
	static constexpr uint16_t coinId = 104;

	void SetUp() override {
		previousInjector = DI::getTestContainer();
		injection = std::make_unique<InjectionFixture>();
		Item::items.getItems().swap(originalItems);
		test_items::ensureTestItemTypes();
		Item::items.getItemType(groundId).group = ITEM_GROUP_GROUND;
		Item::items.getItemType(wallId).blockSolid = true;
		auto &door = Item::items.getItemType(closedDoorId);
		door.type = ITEM_TYPE_DOOR;
		door.blockSolid = true;

		player = std::make_shared<Player>();
		player->setGroup(std::make_shared<Group>());
		player->setGUID(7);
		house = std::make_shared<House>(1);
		tile = std::make_shared<HouseTile>(1000, 1000, 7, house);
		tile->internalAddThing(0, std::make_shared<Item>(groundId));
	}

	void TearDown() override {
		tile.reset();
		player.reset();
		house.reset();
		Item::items.getItems().swap(originalItems);
		const bool previousShutdown = LuaEnvironment::shuttingDown;
		LuaEnvironment::shuttingDown = true;
		DI::setTestContainer(previousInjector);
		injection.reset();
		LuaEnvironment::shuttingDown = previousShutdown;
	}

	ReturnValue enter(uint32_t flags = 0) const {
		return tile->queryAdd(0, player, 1, flags);
	}

	std::shared_ptr<Player> player;
	std::shared_ptr<House> house;
	std::shared_ptr<HouseTile> tile;

private:
	di::extension::injector<>* previousInjector = nullptr;
	std::unique_ptr<InjectionFixture> injection;
	std::vector<ItemType> originalItems;
};

TEST_F(HouseTileTest, AWallIsJustAWall) {
	tile->internalAddThing(0, std::make_shared<Item>(wallId));
	EXPECT_EQ(RETURNVALUE_NOTPOSSIBLE, enter());
}

TEST_F(HouseTileTest, ThingsReachTheInboxOfSomebodyWhoIsNoLongerTheOwner) {
	const std::string configBefore = g_configManager().getConfigFileLua();
	(void)g_configManager().setConfigFileLua("tests/fixture/config/imbuements_test.lua"); // any file: the setting is on by default
	const bool loaded = g_configManager().reload();
	const bool onlyInvited = g_configManager().getBoolean(ONLY_INVITED_CAN_MOVE_HOUSE_ITEMS);
	auto &type = Item::items.getItemType(coinId);
	type.id = coinId;
	type.pickupable = true;
	type.movable = true;
	const auto coin = std::make_shared<Item>(coinId);
	tile->internalAddThing(0, coin);
	house->setTownId(1);
	const auto formerOwner = std::make_shared<Player>(nullptr); // as the game loads somebody who is offline: with an inbox
	formerOwner->setGroup(std::make_shared<Group>());
	formerOwner->setGUID(8);
	ASSERT_NE(nullptr, formerOwner->getInbox());
	ASSERT_EQ(HOUSE_NOT_INVITED, house->getHouseAccessLevel(formerOwner));

	EXPECT_TRUE(house->transferToDepot(formerOwner, tile));
	EXPECT_EQ(1, formerOwner->getInbox()->getItemHoldingCount());
	EXPECT_FALSE(house->hasItemOnTile());

	(void)g_configManager().setConfigFileLua(configBefore);
	(void)g_configManager().reload();
	EXPECT_TRUE(loaded);
	EXPECT_TRUE(onlyInvited); // otherwise this test proves nothing
}

TEST_F(HouseTileTest, AnOpenPlaceNeedsAnInvitation) {
	EXPECT_EQ(RETURNVALUE_PLAYERISNOTINVITED, enter());
}

TEST_F(HouseTileTest, AClosedDoorNeedsAnInvitation) {
	tile->internalAddThing(0, std::make_shared<Door>(closedDoorId));
	EXPECT_EQ(RETURNVALUE_PLAYERISNOTINVITED, enter());
}

// The login asks with this flag and sends whoever gets this answer to the entry of the house.
TEST_F(HouseTileTest, ALoginInsideStillLeadsToTheEntry) {
	tile->internalAddThing(0, std::make_shared<Item>(wallId));
	EXPECT_EQ(RETURNVALUE_PLAYERISNOTINVITED, enter(FLAG_IGNOREBLOCKITEM | FLAG_IGNOREFIELDDAMAGE));
}
