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
#include "game/game.hpp"
#include "items/containers/container.hpp"
#include "items/tile.hpp"

// Ardora: what is sent to the backpack slot goes into the bags in the worn backpack when that has no free place itself (#104).
// Tests with "AsToday" in their name pass without that change too: they guard what must stay.
class LootFreeSpaceTest : public ::testing::Test {
protected:
	using Things = std::vector<std::shared_ptr<Item>>;

	static constexpr uint16_t coinId = 101;
	static constexpr uint16_t swordId = 102;
	static constexpr uint16_t stoneId = 103; // only fills places
	static constexpr uint16_t anvilId = 104; // nobody here can carry it
	static constexpr uint16_t arrowId = 105;
	static constexpr uint16_t bagId = 106; // the backpack is one too
	static constexpr uint16_t quiverId = 107;
	static constexpr uint16_t places = 3; // in every container

	static void SetUpTestSuite() {
		// An empty file gives every setting its default. Without them a container takes nothing.
		const auto now = std::chrono::steady_clock::now().time_since_epoch().count();
		const auto file = std::filesystem::temp_directory_path() / ("canary-loot-free-space-" + std::to_string(now) + ".lua");
		std::ofstream(file) << "";
		const std::string before = g_configManager().getConfigFileLua();
		(void)g_configManager().setConfigFileLua(file.string());
		EXPECT_TRUE(g_configManager().reload());
		(void)g_configManager().setConfigFileLua(before);
		std::filesystem::remove(file);
	}

	void SetUp() override {
		Item::items.getItems().swap(originalItems);
		describe(coinId).stackable = true;
		describe(swordId).weaponType = WEAPON_SWORD;
		describe(stoneId);
		describe(anvilId).weight = 1000000;
		auto &arrow = describe(arrowId);
		arrow.stackable = true;
		arrow.type = ITEM_TYPE_AMMO;
		arrow.weaponType = WEAPON_AMMO;
		describeContainer(bagId, ITEM_TYPE_CONTAINER);
		describeContainer(quiverId, ITEM_TYPE_QUIVER);

		body = Container::create(bagId);
		player = makePlayer();
		partner = makePlayer();
		// Only with a tile below is the player the top parent of what they carry.
		tile = std::make_shared<DynamicTile>(Position { 100, 100, 7 });
		tile->addThing(player);
	}

	void TearDown() override {
		g_game().internalCloseTrade(player);
		body.reset();
		backpack.reset();
		tile.reset();
		player.reset();
		partner.reset();
		Item::items.getItems().swap(originalItems);
	}

	static ItemType &describe(uint16_t id) {
		auto &items = Item::items.getItems();
		if (items.size() <= id) {
			items.resize(id + 1);
		}
		auto &type = items[id];
		type.id = id;
		type.pickupable = true;
		type.movable = true;
		type.weight = 1;
		return type;
	}

	static void describeContainer(uint16_t id, ItemTypes_t itemType) {
		auto &type = describe(id);
		type.group = ITEM_GROUP_CONTAINER;
		type.type = itemType;
		type.maxItems = places;
	}

	static std::shared_ptr<Player> makePlayer() {
		auto somebody = std::make_shared<Player>();
		somebody->setGroup(std::make_shared<Group>());
		return somebody;
	}

	static std::shared_ptr<Item> make(uint16_t id, uint16_t count = 1) {
		return Item::CreateItem(id, count);
	}

	// A container with these things in this order. The rest of its places is free.
	static std::shared_ptr<Container> bag(const Things &content = {}, uint16_t id = bagId) {
		const auto container = Container::create(id);
		for (const auto &item : content) {
			container->addItem(item);
		}
		return container;
	}

	// The same without a free place: stones take the rest.
	static std::shared_ptr<Container> fullBag(const Things &content = {}) {
		const auto container = bag(content);
		while (container->size() < places) {
			container->addItem(make(stoneId));
		}
		return container;
	}

	void wear(const std::shared_ptr<Container> &container) {
		backpack = container;
		putOn(CONST_SLOT_BACKPACK, backpack);
	}

	void putOn(Slots_t slot, const std::shared_ptr<Item> &item) const {
		static_cast<Cylinder &>(*player).addThing(slot, item); // private in Player
	}

	ReturnValue sendToBackpack(const std::shared_ptr<Item> &item, const std::shared_ptr<Cylinder> &from) const {
		return g_game().internalMoveItem(from, player, CONST_SLOT_BACKPACK, item, item->getItemCount(), nullptr, 0, player);
	}

	// From the body of a monster, the way every client does it.
	ReturnValue loot(const std::shared_ptr<Item> &item) const {
		body->addItem(item);
		return sendToBackpack(item, body);
	}

	static bool isIn(const std::shared_ptr<Item> &item, const std::shared_ptr<Cylinder> &place) {
		return item->getParent() == place;
	}

	bool wearsOnlyTheBackpack() const {
		for (int32_t slot = CONST_SLOT_FIRST; slot <= CONST_SLOT_LAST; ++slot) {
			const auto &worn = player->getInventoryItem(static_cast<Slots_t>(slot));
			if (slot == CONST_SLOT_BACKPACK ? worn != backpack : worn != nullptr) {
				return false;
			}
		}
		return true;
	}

	void trade(const std::shared_ptr<Item> &item) const {
		ASSERT_TRUE(g_game().internalStartTrade(player, partner, item));
	}

	bool isTraded(const std::shared_ptr<Item> &item) const {
		return player->getTradeItem() == item;
	}

	std::shared_ptr<Container> body;
	std::shared_ptr<Container> backpack;
	std::shared_ptr<Player> player;
	std::shared_ptr<Player> partner;

private:
	std::shared_ptr<Tile> tile;
	std::vector<ItemType> originalItems;
};

// --- a free place ---

TEST_F(LootFreeSpaceTest, AFreePlaceInTheBackpackIsTakenAsToday) {
	const auto inner = bag();
	wear(bag({ inner }));
	const auto sword = make(swordId);

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(sword));
	EXPECT_TRUE(isIn(sword, backpack));
	EXPECT_EQ(RETURNVALUE_NOERROR, loot(make(coinId, 7)));
	EXPECT_EQ(7U, backpack->getItemTypeCount(coinId));
	EXPECT_TRUE(inner->empty());
	EXPECT_TRUE(body->empty());
}

TEST_F(LootFreeSpaceTest, ABagInAFullBackpackTakesEveryKindOfThing) {
	const auto inner = bag();
	wear(fullBag({ inner }));
	const auto sword = make(swordId);
	const auto lootedBag = bag();

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(make(coinId, 7)));
	EXPECT_EQ(7U, inner->getItemTypeCount(coinId));
	EXPECT_EQ(RETURNVALUE_NOERROR, loot(sword));
	EXPECT_TRUE(isIn(sword, inner));
	EXPECT_EQ(RETURNVALUE_NOERROR, loot(lootedBag));
	EXPECT_TRUE(isIn(lootedBag, inner));
	EXPECT_TRUE(body->empty());
	EXPECT_TRUE(wearsOnlyTheBackpack());
}

TEST_F(LootFreeSpaceTest, AFreePlaceTwoBagsDeepIsFound) {
	const auto deep = bag();
	wear(fullBag({ fullBag({ deep }) }));
	const auto sword = make(swordId);

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(sword));
	EXPECT_TRUE(isIn(sword, deep));
}

TEST_F(LootFreeSpaceTest, TheNearerOfTwoBagsIsTaken) {
	const auto deep = bag();
	const auto nearer = bag();
	wear(fullBag({ fullBag({ deep }), nearer }));
	const auto sword = make(swordId);

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(sword));
	EXPECT_TRUE(isIn(sword, nearer));
	EXPECT_TRUE(deep->empty());
}

TEST_F(LootFreeSpaceTest, ABagWithTooManyBagsInItIsPassedBy) {
	const auto manyBags = [](int howMany) {
		auto outer = bag();
		for (int i = 0; i < howMany; ++i) {
			outer = bag({ outer });
		}
		return outer;
	};
	const auto crowded = manyBags(300);
	const auto other = bag();
	wear(fullBag({ crowded, other }));
	const auto found = manyBags(250); // at most 500 in one bag

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(found));
	EXPECT_TRUE(isIn(found, other));
}

// --- piles ---

TEST_F(LootFreeSpaceTest, CoinsStayInABackpackWithAFreePlaceAsToday) {
	const auto pile = make(coinId, 60);
	wear(bag({ fullBag({ make(stoneId), pile }) }));

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(make(coinId, 40)));
	EXPECT_EQ(60, pile->getItemCount());
	EXPECT_EQ(40U, backpack->getItemTypeCount(coinId));
	EXPECT_TRUE(body->empty());
}

TEST_F(LootFreeSpaceTest, CoinsJoinAPileInABagOfAFullBackpackBeforeTheyTakeAFreePlace) {
	const auto pile = make(coinId, 60);
	const auto nearer = bag();
	wear(fullBag({ nearer, fullBag({ make(stoneId), pile }) }));

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(make(coinId, 40)));
	EXPECT_EQ(100, pile->getItemCount());
	EXPECT_TRUE(nearer->empty());
	EXPECT_TRUE(body->empty());
}

TEST_F(LootFreeSpaceTest, APileInTheFullBackpackItselfComesFirstAsToday) {
	const auto pile = make(coinId, 60);
	const auto innerPile = make(coinId, 60);
	wear(fullBag({ bag({ innerPile }), pile }));

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(make(coinId, 40)));
	EXPECT_EQ(100, pile->getItemCount());
	EXPECT_EQ(60, innerPile->getItemCount());
	EXPECT_TRUE(body->empty());
}

TEST_F(LootFreeSpaceTest, TheRestOfAPileGoesToAFreePlaceInTheSameBag) {
	const auto pile = make(coinId, 60);
	const auto inner = bag({ make(stoneId), pile });
	wear(fullBag({ bag(), inner }));

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(make(coinId, 60)));
	EXPECT_EQ(100, pile->getItemCount());
	EXPECT_EQ(3U, inner->size());
	EXPECT_EQ(120U, inner->getItemTypeCount(coinId));
	EXPECT_TRUE(body->empty());
}

TEST_F(LootFreeSpaceTest, AFreePlaceInAnotherBagComesBeforeAPileThatTakesAPart) {
	const auto pile = make(coinId, 60);
	const auto other = bag();
	wear(fullBag({ fullBag({ make(stoneId), pile }), other }));

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(make(coinId, 60)));
	EXPECT_EQ(60, pile->getItemCount());
	EXPECT_EQ(60U, other->getItemTypeCount(coinId));
	EXPECT_TRUE(body->empty());
}

TEST_F(LootFreeSpaceTest, WithoutAFreePlaceAPileTakesAPartAndTheRestStays) {
	const auto pile = make(coinId, 60);
	wear(fullBag({ fullBag({ make(stoneId), pile }) }));
	const auto coins = make(coinId, 60);

	EXPECT_EQ(RETURNVALUE_CONTAINERNOTENOUGHROOM, loot(coins));
	EXPECT_EQ(100, pile->getItemCount());
	EXPECT_EQ(20, coins->getItemCount());
	EXPECT_TRUE(isIn(coins, body));
	EXPECT_TRUE(wearsOnlyTheBackpack());
}

// --- no room, too heavy ---

TEST_F(LootFreeSpaceTest, WithoutAnyRoomItStaysWhereItWasAsToday) {
	wear(fullBag({ fullBag() }));
	const auto sword = make(swordId);
	const auto coins = make(coinId, 7);

	EXPECT_EQ(RETURNVALUE_CONTAINERNOTENOUGHROOM, loot(sword));
	EXPECT_EQ(RETURNVALUE_CONTAINERNOTENOUGHROOM, loot(coins));
	EXPECT_TRUE(isIn(sword, body));
	EXPECT_TRUE(isIn(coins, body));
	EXPECT_EQ(7, coins->getItemCount());
	EXPECT_TRUE(wearsOnlyTheBackpack());
}

TEST_F(LootFreeSpaceTest, TooHeavyForABackpackWithRoomAsToday) {
	const auto inner = bag();
	wear(bag({ inner }));
	const auto anvil = make(anvilId);

	EXPECT_EQ(RETURNVALUE_NOTENOUGHCAPACITY, loot(anvil));
	EXPECT_TRUE(isIn(anvil, body));
	EXPECT_TRUE(inner->empty());
}

TEST_F(LootFreeSpaceTest, TooHeavyStaysTooHeavyWhenOnlyABagInsideHasRoom) {
	wear(fullBag({ bag() }));
	const auto anvil = make(anvilId);

	EXPECT_EQ(RETURNVALUE_NOTENOUGHCAPACITY, loot(anvil));
	EXPECT_TRUE(isIn(anvil, body));
}

// --- special containers ---

TEST_F(LootFreeSpaceTest, AQuiverInAFullBackpackTakesAmmunition) {
	const auto quiver = bag({}, quiverId);
	wear(fullBag({ quiver }));

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(make(arrowId, 50)));
	EXPECT_EQ(50U, quiver->getItemTypeCount(arrowId));
}

TEST_F(LootFreeSpaceTest, AQuiverTakesNoCoinsAsToday) {
	const auto quiver = bag({}, quiverId);
	wear(fullBag({ quiver }));
	const auto coins = make(coinId, 7);

	EXPECT_EQ(RETURNVALUE_CONTAINERNOTENOUGHROOM, loot(coins));
	EXPECT_TRUE(isIn(coins, body));
	EXPECT_TRUE(quiver->empty());
}

TEST_F(LootFreeSpaceTest, AGoldPouchIsLeftAloneAsToday) {
	describeContainer(ITEM_GOLD_POUCH, ITEM_TYPE_CONTAINER);
	const auto pouch = bag({}, ITEM_GOLD_POUCH);
	ASSERT_TRUE(pouch->hasPagination());
	wear(fullBag({ pouch }));
	const auto sword = make(swordId);

	EXPECT_EQ(RETURNVALUE_CONTAINERNOTENOUGHROOM, loot(sword));
	EXPECT_TRUE(isIn(sword, body));
	EXPECT_TRUE(pouch->empty());
}

TEST_F(LootFreeSpaceTest, StoreItemsStayOutOfTheBagsAsToday) {
	const auto inner = bag();
	wear(fullBag({ inner }));
	const auto storeItem = make(swordId);
	storeItem->setAttribute(ItemAttribute_t::STORE, 1);
	const auto hidden = make(swordId);
	hidden->setAttribute(ItemAttribute_t::STORE, 1);

	EXPECT_EQ(RETURNVALUE_CONTAINERNOTENOUGHROOM, loot(storeItem));
	EXPECT_EQ(RETURNVALUE_CONTAINERNOTENOUGHROOM, loot(bag({ hidden })));
	EXPECT_TRUE(inner->empty());
}

// --- trade ---

TEST_F(LootFreeSpaceTest, ATradedBagAndTheBagsInItAreSkipped) {
	const auto inTheTradedBag = bag();
	const auto traded = bag({ inTheTradedBag });
	const auto other = bag();
	// The free one is the deepest, so only the trade keeps the others from being first.
	wear(fullBag({ traded, fullBag({ fullBag({ other }) }) }));
	trade(traded);
	const auto sword = make(swordId);

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(sword));
	EXPECT_TRUE(isIn(sword, other));
	EXPECT_EQ(1U, traded->size());
	EXPECT_TRUE(inTheTradedBag->empty());
	EXPECT_TRUE(isTraded(traded));
}

TEST_F(LootFreeSpaceTest, ATradedPileStaysAsItIs) {
	const auto traded = make(coinId, 60);
	const auto other = bag();
	wear(fullBag({ bag({ traded }), other }));
	trade(traded);

	EXPECT_EQ(RETURNVALUE_NOERROR, loot(make(coinId, 7)));
	EXPECT_EQ(60, traded->getItemCount());
	EXPECT_EQ(7U, other->getItemTypeCount(coinId));
	EXPECT_TRUE(isTraded(traded));
}

TEST_F(LootFreeSpaceTest, NothingGoesIntoABagOfATradedBackpackAsToday) {
	const auto inner = bag();
	wear(fullBag({ inner }));
	trade(backpack);
	const auto sword = make(swordId);

	EXPECT_EQ(RETURNVALUE_CONTAINERNOTENOUGHROOM, loot(sword));
	EXPECT_TRUE(isIn(sword, body));
	EXPECT_TRUE(inner->empty());
	EXPECT_TRUE(isTraded(backpack));
}

// --- where it comes from ---

TEST_F(LootFreeSpaceTest, WhatLiesInABagOfThePlayerStaysThereAsToday) {
	const auto sword = make(swordId);
	const auto inner = bag({ sword });
	const auto other = bag();
	wear(fullBag({ other, inner }));

	EXPECT_EQ(RETURNVALUE_CONTAINERNOTENOUGHROOM, sendToBackpack(sword, inner));
	EXPECT_TRUE(isIn(sword, inner));
	EXPECT_TRUE(other->empty());
}

TEST_F(LootFreeSpaceTest, SomethingWornGoesIntoABagInAFullBackpack) {
	const auto inner = bag();
	wear(fullBag({ inner }));
	const auto sword = make(swordId);
	putOn(CONST_SLOT_LEFT, sword);

	EXPECT_EQ(RETURNVALUE_NOERROR, sendToBackpack(sword, player));
	EXPECT_TRUE(isIn(sword, inner));
	EXPECT_TRUE(wearsOnlyTheBackpack());
}

TEST_F(LootFreeSpaceTest, ABagInTheHandGoesIntoAnotherBagAndNotIntoItself) {
	const auto inner = bag();
	wear(fullBag({ inner }));
	const auto held = bag({ bag() });
	putOn(CONST_SLOT_LEFT, held);

	EXPECT_EQ(RETURNVALUE_NOERROR, sendToBackpack(held, player));
	EXPECT_TRUE(isIn(held, inner));
	EXPECT_EQ(1U, held->size());
	EXPECT_TRUE(wearsOnlyTheBackpack());
}

TEST_F(LootFreeSpaceTest, TheBackpackNeverGoesIntoItselfAsToday) {
	const auto inner = bag();
	wear(fullBag({ inner }));

	EXPECT_EQ(RETURNVALUE_THISISIMPOSSIBLE, sendToBackpack(backpack, player));
	EXPECT_TRUE(isIn(backpack, player));
	EXPECT_TRUE(inner->empty());
}

// --- new things from scripts: Game::internalAddItem has no source where a rest could stay ---

TEST_F(LootFreeSpaceTest, ANewPileGoesUndividedToAFreePlace) {
	const auto pile = make(coinId, 60);
	const auto other = bag();
	wear(fullBag({ fullBag({ pile }), other }));

	EXPECT_EQ(RETURNVALUE_NOERROR, g_game().internalAddItem(player, make(coinId, 60), CONST_SLOT_BACKPACK));
	EXPECT_EQ(60, pile->getItemCount());
	EXPECT_EQ(60U, other->getItemTypeCount(coinId));
	EXPECT_TRUE(wearsOnlyTheBackpack());
}

TEST_F(LootFreeSpaceTest, ANewPileIsNeverDividedWithoutAFreePlaceAsToday) {
	const auto pile = make(coinId, 60);
	wear(fullBag({ fullBag({ pile }) }));
	const auto coins = make(coinId, 60);

	EXPECT_EQ(RETURNVALUE_CONTAINERNOTENOUGHROOM, g_game().internalAddItem(player, coins, CONST_SLOT_BACKPACK));
	EXPECT_EQ(60, pile->getItemCount());
	EXPECT_EQ(60, coins->getItemCount());
	EXPECT_TRUE(wearsOnlyTheBackpack());
}
