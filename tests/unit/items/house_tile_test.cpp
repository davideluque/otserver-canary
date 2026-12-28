/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include <gtest/gtest.h>
#include <set>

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

// At a restart the house has lost its owner already when the things are moved.
class HouseThingsTest : public HouseTileTest {
protected:
	static constexpr uint16_t coinId = 104;
	static constexpr uint16_t chestId = 105;

	void SetUp() override {
		HouseTileTest::SetUp();
		configBefore = g_configManager().getConfigFileLua();
		(void)g_configManager().setConfigFileLua("tests/fixture/config/imbuements_test.lua"); // any file: the setting is on by default
		ASSERT_TRUE(g_configManager().reload());
		ASSERT_TRUE(g_configManager().getBoolean(ONLY_INVITED_CAN_MOVE_HOUSE_ITEMS)); // otherwise these tests prove nothing

		Item::items.getItems().resize(ITEM_DECORATION_KIT + 1);
		for (const uint16_t id : { coinId, static_cast<uint16_t>(ITEM_DECORATION_KIT) }) {
			auto &type = Item::items.getItemType(id);
			type.id = id;
			type.type = ITEM_TYPE_OTHER;
			type.pickupable = true;
			type.movable = true;
		}
		auto &kit = Item::items.getItemType(ITEM_DECORATION_KIT);
		kit.wrapable = true; // so says appearances.dat
		kit.wrapableTo = ITEM_DECORATION_KIT;
		auto &chest = Item::items.getItemType(chestId);
		chest.id = chestId;
		chest.group = ITEM_GROUP_CONTAINER;
		chest.type = ITEM_TYPE_CONTAINER;
		chest.maxItems = 8;
		chest.movable = true;
		chest.wrapable = true;
		chest.wrapableTo = ITEM_DECORATION_KIT;

		house->setTownId(1);
		formerOwner = std::make_shared<Player>(nullptr); // as the game loads somebody who is offline: with an inbox
		formerOwner->setGroup(std::make_shared<Group>());
		formerOwner->setGUID(8);
		ASSERT_NE(nullptr, formerOwner->getInbox());
		ASSERT_EQ(HOUSE_NOT_INVITED, house->getHouseAccessLevel(formerOwner));
	}

	void TearDown() override {
		formerOwner.reset();
		(void)g_configManager().setConfigFileLua(configBefore);
		(void)g_configManager().reload();
		HouseTileTest::TearDown();
	}

	std::shared_ptr<Player> formerOwner;

private:
	std::string configBefore;
};

TEST_F(HouseThingsTest, ACoinReachesTheInbox) {
	tile->internalAddThing(0, std::make_shared<Item>(coinId));
	EXPECT_TRUE(house->transferToDepot(formerOwner, tile));
	EXPECT_EQ(1, formerOwner->getInbox()->getItemHoldingCount());
	EXPECT_FALSE(house->hasItemOnTile());
}

TEST_F(HouseThingsTest, WhatIsInAChestReachesTheInboxBesideThePackedChest) {
	const auto chest = std::make_shared<Container>(chestId);
	chest->internalAddThing(std::make_shared<Item>(coinId));
	tile->internalAddThing(0, chest);
	EXPECT_TRUE(house->transferToDepot(formerOwner, tile));
	std::multiset<uint16_t> ids;
	for (const auto &item : formerOwner->getInbox()->getItemList()) {
		ids.insert(item->getID());
	}
	EXPECT_EQ((std::multiset<uint16_t> { coinId, ITEM_DECORATION_KIT }), ids);
	EXPECT_FALSE(house->hasItemOnTile());
}

TEST_F(HouseThingsTest, APackedKitStaysTheSameKit) {
	const auto kit = std::make_shared<Item>(ITEM_DECORATION_KIT);
	kit->setCustomAttribute("unWrapId", static_cast<int64_t>(chestId));
	tile->internalAddThing(0, kit);
	EXPECT_TRUE(house->transferToDepot(formerOwner, tile));
	ASSERT_EQ(1, formerOwner->getInbox()->getItemHoldingCount());
	EXPECT_EQ(chestId, formerOwner->getInbox()->getItemByIndex(0)->getCustomAttribute("unWrapId")->getInteger());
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
