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
#include "creatures/players/grouping/party.hpp"
#include "creatures/players/player.hpp"
#include "game/game.hpp"
#include "injection_fixture.hpp"
#include "items/containers/container.hpp"
#include "items/containers/rewards/reward.hpp"
#include "items/tile.hpp"
#include "map/house/house.hpp"
#include "map/house/housetile.hpp"
#include "map/utils/mapsector.hpp"
#include "server/network/message/networkmessage.hpp"
#include "server/network/message/outputmessage.hpp"
#include "server/network/protocol/protocolgame.hpp"

// Ardora: one press of an 8.60 client loots all bodies on its own tile and the eight around it (#105).
// The texts are read from the bytes that the client gets.
class LootNearbyTest : public ::testing::Test {
protected:
	using Things = std::vector<std::shared_ptr<Item>>;
	using Lines = std::vector<std::pair<int, std::string>>;

	static constexpr uint16_t swordId = 102;
	static constexpr uint16_t stoneId = 103; // only fills places
	static constexpr uint16_t anvilId = 104; // nobody here can carry it
	static constexpr uint16_t arrowId = 105;
	static constexpr uint16_t bagId = 106; // the backpack is one too
	static constexpr uint16_t bodyId = 107;
	static constexpr uint16_t places = 3; // in every container

	// The kinds of text as 8.60 numbers them
	static constexpr int looted = 0x19;
	static constexpr int attention = 0x16;
	static constexpr int refused = 0x1A;

	void SetUp() override {
		previousInjector = DI::getTestContainer();
		injection = std::make_unique<InjectionFixture>();
		const auto now = std::chrono::steady_clock::now().time_since_epoch().count();
		file = std::filesystem::temp_directory_path() / ("canary-loot-nearby-" + std::to_string(now) + ".lua");
		before = g_configManager().getConfigFileLua();
		useSettings("partyAutoShareExperience = false\n");

		Item::items.getItems().swap(originalItems);
		describe(ITEM_GOLD_COIN).stackable = true;
		describe(swordId).weaponType = WEAPON_SWORD;
		describe(stoneId);
		describe(anvilId).weight = 1000000;
		describe(arrowId).stackable = true;
		for (const uint16_t id : { bagId, bodyId, static_cast<uint16_t>(ITEM_REWARD_CONTAINER), static_cast<uint16_t>(ITEM_REWARD_CHEST) }) {
			auto &type = describe(id);
			type.group = ITEM_GROUP_CONTAINER;
			type.type = ITEM_TYPE_CONTAINER;
			type.maxItems = places;
		}
		Item::items.getItems()[bodyId].isCorpse = true;

		protocol = std::make_shared<ProtocolGame>(nullptr);
		player = enter(std::make_shared<Player>(protocol), 1);
		protocol->player = player;
		use(ProtocolProfileId::Cipsoft860CanaryExtended);
		stranger = enter(std::make_shared<Player>(), 2);
		tile(0, 0)->addThing(player);
	}

	void TearDown() override {
		player->setNextActionTask(nullptr);
		for (const auto &somebody : { player, stranger }) {
			somebody->setParty(nullptr);
			g_game().removePlayer(somebody);
		}
		for (const auto &used : usedTiles) { // the map outlives the test
			used->removeThing(player, 0);
			while (used->getItemList() && !used->getItemList()->empty()) {
				used->removeThing(*used->getItemList()->begin(), 1);
			}
		}
		usedTiles.clear();
		protocol->player.reset();
		player.reset();
		stranger.reset();
		protocol.reset();
		Item::items.getItems().swap(originalItems);

		useSettings(""); // every setting back to its default
		(void)g_configManager().setConfigFileLua(before);
		std::filesystem::remove(file);

		const bool previousShutdown = LuaEnvironment::shuttingDown;
		LuaEnvironment::shuttingDown = true;
		DI::setTestContainer(previousInjector);
		injection.reset();
		LuaEnvironment::shuttingDown = previousShutdown;
	}

	void useSettings(const std::string &lines) const {
		std::ofstream(file) << lines;
		(void)g_configManager().setConfigFileLua(file.string());
		ASSERT_TRUE(g_configManager().reload());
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

	static std::shared_ptr<Player> enter(const std::shared_ptr<Player> &somebody, uint32_t guid) {
		somebody->setGroup(std::make_shared<Group>());
		somebody->setName("Looter" + std::to_string(guid));
		somebody->setGUID(guid);
		somebody->setID();
		g_game().addPlayer(somebody);
		return somebody;
	}

	void use(ProtocolProfileId id) const {
		protocol->protocolProfile = ProtocolProfileRegistry::getProfile(id);
		protocol->oldProtocol = protocol->protocolProfile->hasFeature(ProtocolFeature::OldProtocolCompat);
		protocol->version = protocol->protocolProfile->clientVersion;
	}

	static std::shared_ptr<Item> make(uint16_t id, uint16_t count = 1) {
		return Item::CreateItem(id, count);
	}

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

	std::shared_ptr<Container> wear(const std::shared_ptr<Container> &container) const {
		static_cast<Cylinder &>(*player).addThing(CONST_SLOT_BACKPACK, container); // private in Player
		return container;
	}

	// Counted from the player's tile
	std::shared_ptr<Tile> tile(int x, int y, int floor = 0) {
		const Position position(static_cast<uint16_t>(middle.x + x), static_cast<uint16_t>(middle.y + y), static_cast<uint8_t>(middle.z + floor));
		return usedTiles.emplace_back(g_game().map.getOrCreateTile(position, true));
	}

	// The body of a monster. Without an owner everybody may open it.
	static std::shared_ptr<Container> body(const std::shared_ptr<Tile> &place, const Things &content, const std::shared_ptr<Player> &owner = nullptr) {
		const auto container = bag(content, bodyId);
		if (owner) {
			container->setAttribute(ItemAttribute_t::CORPSEOWNER, static_cast<int64_t>(owner->getID()));
		}
		place->internalAddThing(container);
		return container;
	}

	// What the client is told by one press
	Lines press() const {
		const auto worn = std::to_array(player->inventory);
		protocol->getCurrentBuffer().reset();
		g_game().playerLootNearby(player->getID());
		EXPECT_EQ(worn, std::to_array(player->inventory));
		return texts();
	}

	// A message as it arrives, after its first byte 0x8F. Returns how many bytes of it were read.
	int arrives(std::initializer_list<uint8_t> bytes) const {
		NetworkMessage msg;
		for (const uint8_t byte : bytes) {
			msg.addByte(byte);
		}
		msg.setBufferPosition(NetworkMessage::INITIAL_BUFFER_POSITION);
		protocol->getCurrentBuffer().reset();
		protocol->parseQuickLoot(msg);
		return msg.getBufferPosition() - NetworkMessage::INITIAL_BUFFER_POSITION;
	}

	Lines texts() const {
		Lines lines;
		const auto &output = protocol->getCurrentBuffer();
		if (!output) {
			return lines;
		}
		output->setBufferPosition(NetworkMessage::INITIAL_BUFFER_POSITION);
		while (output->getUnreadBytes() > 0) {
			const int opcode = output->getByte();
			if (opcode != 0xB4) {
				ADD_FAILURE() << "another message than a text: " << opcode;
				break;
			}
			const int kind = output->getByte();
			lines.emplace_back(kind, output->getString());
		}
		return lines;
	}

	void pauseIsOver() const {
		player->nextAction = 0;
	}

	uint32_t waitingRun() const {
		return player->actionTaskEvent;
	}

	static bool isIn(const std::shared_ptr<Item> &item, const std::shared_ptr<Cylinder> &place) {
		return item->getParent() == place;
	}

	bool wearsNothing() const {
		for (int32_t slot = CONST_SLOT_FIRST; slot <= CONST_SLOT_LAST; ++slot) {
			if (player->getInventoryItem(static_cast<Slots_t>(slot))) {
				return false;
			}
		}
		return true;
	}

	std::shared_ptr<ProtocolGame> protocol;
	std::shared_ptr<Player> player;
	std::shared_ptr<Player> stranger;

private:
	// The map is shared by all tests, so every test gets a place of its own.
	inline static uint16_t nextX = 3000;
	const Position middle { nextX += 10, 3000, 7 };
	std::vector<std::shared_ptr<Tile>> usedTiles;
	std::filesystem::path file;
	std::string before;
	di::extension::injector<>* previousInjector = nullptr;
	std::unique_ptr<InjectionFixture> injection;
	std::vector<ItemType> originalItems;
};

// --- which bodies ---

TEST_F(LootNearbyTest, AllBodiesOnTheNineTilesAreLooted) {
	Item::items.getItems()[bagId].maxItems = 20;
	const auto backpack = wear(bag());
	std::vector<std::shared_ptr<Container>> bodies;
	for (int x = -1; x <= 1; ++x) {
		for (int y = -1; y <= 1; ++y) {
			bodies.push_back(body(tile(x, y), { make(swordId) }, player));
		}
	}
	bodies.push_back(body(tile(1, 1), { make(swordId) })); // a second one on the same tile, for everybody

	EXPECT_EQ(Lines({ { looted, "You looted 10 items." } }), press());
	EXPECT_EQ(10U, backpack->getItemTypeCount(swordId));
	for (const auto &monster : bodies) {
		EXPECT_TRUE(monster->empty());
	}
}

TEST_F(LootNearbyTest, ABodyFartherAwayOrOnAnotherFloorStays) {
	wear(bag());
	const auto far = body(tile(2, 0), { make(swordId) });
	const auto above = body(tile(0, 0, -1), { make(swordId) });
	const auto below = body(tile(0, 0, 1), { make(swordId) });

	EXPECT_EQ(Lines({ { refused, "No lootable corpses nearby." } }), press());
	EXPECT_EQ(1U, far->size());
	EXPECT_EQ(1U, above->size());
	EXPECT_EQ(1U, below->size());
}

TEST_F(LootNearbyTest, ABodyOfSomebodyElseStaysSilently) {
	const auto backpack = wear(bag());
	const auto theirs = body(tile(1, 0), { make(swordId) }, stranger);
	EXPECT_EQ(Lines({ { refused, "No lootable corpses nearby." } }), press());

	pauseIsOver();
	body(tile(0, 1), { make(swordId) }, player);
	EXPECT_EQ(Lines({ { looted, "You looted 1 item." } }), press());
	EXPECT_EQ(1U, theirs->size());
	EXPECT_EQ(1U, backpack->getItemTypeCount(swordId));
}

TEST_F(LootNearbyTest, ABodyOfAPartyMemberIsLooted) {
	const auto backpack = wear(bag());
	player->setParty(Party::create(stranger));
	const auto theirs = body(tile(1, 0), { make(swordId) }, stranger);

	EXPECT_EQ(Lines({ { looted, "You looted 1 item." } }), press());
	EXPECT_TRUE(theirs->empty());
	EXPECT_EQ(1U, backpack->getItemTypeCount(swordId));
}

TEST_F(LootNearbyTest, ABodyInAHouseNeedsPermissionToOpenIt) {
	const auto backpack = wear(bag());
	const auto house = std::make_shared<House>(1);
	const auto outside = tile(1, 0);
	const auto pos = outside->getPosition();
	const auto floor = g_game().map.getMapSector(pos.x, pos.y)->getFloor(pos.z);
	const auto inside = std::make_shared<HouseTile>(pos, house);
	floor->setTile(pos.x, pos.y, inside);
	const auto monster = body(inside, { make(swordId) });

	EXPECT_EQ(HOUSE_NOT_INVITED, house->getHouseAccessLevel(player));
	EXPECT_EQ(Lines({ { refused, "No lootable corpses nearby." } }), press());
	EXPECT_EQ(1U, monster->getItemTypeCount(swordId));
	EXPECT_TRUE(backpack->empty());

	pauseIsOver();
	player->setFlag(PlayerFlags_t::CanEditHouses);
	EXPECT_EQ(HOUSE_OWNER, house->getHouseAccessLevel(player));
	EXPECT_EQ(Lines({ { looted, "You looted 1 item." } }), press());
	EXPECT_TRUE(monster->empty());
	EXPECT_EQ(1U, backpack->getItemTypeCount(swordId));
	floor->setTile(pos.x, pos.y, outside);
}

TEST_F(LootNearbyTest, OrdinaryBagsAndQuestBodiesOnTheFloorStay) {
	wear(bag());
	const auto onTheFloor = bag({ make(swordId) });
	tile(1, 0)->internalAddThing(onTheFloor);
	const auto quest = body(tile(0, 1), { make(swordId) });
	quest->setAttribute(ItemAttribute_t::ACTIONID, static_cast<int64_t>(2000));

	EXPECT_EQ(Lines({ { refused, "No lootable corpses nearby." } }), press());
	EXPECT_EQ(1U, onTheFloor->size());
	EXPECT_EQ(1U, quest->size());
}

TEST_F(LootNearbyTest, TheBodyOfABossGivesThePlayersOwnReward) {
	const auto backpack = wear(bag());
	constexpr int64_t rewardId = 77;
	const auto reward = player->getReward(rewardId, true);
	const auto sword = make(swordId);
	reward->addItem(sword);
	const auto boss = body(tile(1, 0), {});
	boss->setRewardCorpse();
	boss->setAttribute(ItemAttribute_t::DATE, rewardId);

	EXPECT_EQ(Lines({ { looted, "You looted 1 item." } }), press());
	EXPECT_TRUE(reward->empty());
	EXPECT_TRUE(isIn(sword, backpack));
	EXPECT_EQ(1U, backpack->getItemTypeCount(swordId));
}

TEST_F(LootNearbyTest, NoMoreBodiesThanTheLimitAndEmptyOnesDontCount) {
	useSettings("quickLootMaxCorpses = 2\n");
	const auto backpack = wear(bag());
	body(tile(-1, -1), {}); // this tile comes first
	body(tile(-1, -1), {});
	const std::array bodies { body(tile(0, 0), { make(swordId) }), body(tile(1, 0), { make(swordId) }), body(tile(1, 1), { make(swordId) }) };
	const auto left = [&] { return bodies[0]->size() + bodies[1]->size() + bodies[2]->size(); };

	EXPECT_EQ(Lines({ { looted, "You looted 2 items." } }), press());
	EXPECT_EQ(1U, left());
	EXPECT_EQ(2U, backpack->getItemTypeCount(swordId));
	pauseIsOver();
	EXPECT_EQ(Lines({ { looted, "You looted 1 item." } }), press());
	EXPECT_EQ(0U, left());
	EXPECT_EQ(3U, backpack->getItemTypeCount(swordId));
}

TEST_F(LootNearbyTest, AtMostEightyThingsWithOnePress) {
	Item::items.getItems()[bagId].maxItems = 100;
	const auto backpack = wear(bag());
	const auto swords = [](int howMany) {
		std::vector<std::shared_ptr<Item>> things;
		for (int i = 0; i < howMany; ++i) {
			things.push_back(make(swordId));
		}
		return things;
	};
	body(tile(0, 0), swords(50));
	body(tile(1, 0), swords(35));

	EXPECT_EQ(Lines({ { looted, "You looted 80 items." }, { attention, "There is more loot here." } }), press());
	EXPECT_EQ(80U, backpack->getItemTypeCount(swordId));
	pauseIsOver();
	EXPECT_EQ(Lines({ { looted, "You looted 5 items." } }), press());
	EXPECT_EQ(85U, backpack->getItemTypeCount(swordId));
}

// --- where it goes, and what is said ---

TEST_F(LootNearbyTest, GoldAndThingsAreCountedOnceForAllBodies) {
	Item::items.getItems()[bagId].maxItems = 20;
	const auto backpack = wear(bag());
	const auto inTheBag = make(swordId);
	const auto lootedBag = bag({ inTheBag });
	body(tile(0, 0), { make(ITEM_GOLD_COIN, 50), make(arrowId, 10) });
	body(tile(1, 0), { make(ITEM_GOLD_COIN, 7), make(swordId), lootedBag });

	EXPECT_EQ(Lines({ { looted, "You looted 57 gold and 3 items." } }), press());
	EXPECT_EQ(57U, backpack->getItemTypeCount(ITEM_GOLD_COIN));
	EXPECT_EQ(10U, backpack->getItemTypeCount(arrowId));
	EXPECT_EQ(1U, backpack->getItemTypeCount(swordId));
	EXPECT_TRUE(isIn(lootedBag, backpack));
	EXPECT_TRUE(isIn(inTheBag, lootedBag)) << "a bag moves as a whole";
}

TEST_F(LootNearbyTest, OnlyGoldIsOnlyGold) {
	const auto backpack = wear(bag());
	body(tile(0, 0), { make(ITEM_GOLD_COIN, 1) });
	EXPECT_EQ(Lines({ { looted, "You looted 1 gold." } }), press());
	EXPECT_EQ(1U, backpack->getItemTypeCount(ITEM_GOLD_COIN));
}

TEST_F(LootNearbyTest, AFullBackpackWithABagWithRoom) {
	const auto inner = bag();
	const auto backpack = wear(fullBag({ inner }));
	const auto sword = make(swordId);
	body(tile(1, 0), { sword });

	EXPECT_EQ(Lines({ { looted, "You looted 1 item." } }), press());
	EXPECT_TRUE(isIn(sword, inner));
	EXPECT_EQ(places, backpack->size());
}

TEST_F(LootNearbyTest, EverythingFullIsSaidOnce) {
	wear(fullBag({ fullBag() }));
	const auto one = body(tile(1, 0), { make(swordId), make(swordId) });
	const auto other = body(tile(0, 1), { make(ITEM_GOLD_COIN, 7) });

	EXPECT_EQ(Lines({ { attention, "Attention! Your backpack is full." } }), press());
	EXPECT_EQ(2U, one->size());
	EXPECT_EQ(7U, other->getItemTypeCount(ITEM_GOLD_COIN));
}

TEST_F(LootNearbyTest, OnlyTheGoldThatReallyMovedIsCounted) {
	const auto pile = make(ITEM_GOLD_COIN, 60);
	wear(fullBag({ pile }));
	const auto rest = body(tile(1, 0), { make(ITEM_GOLD_COIN, 60) });

	EXPECT_EQ(Lines({ { looted, "You looted 40 gold." }, { attention, "Attention! Your backpack is full." } }), press());
	EXPECT_EQ(100, pile->getItemCount());
	EXPECT_EQ(20U, rest->getItemTypeCount(ITEM_GOLD_COIN));
}

TEST_F(LootNearbyTest, OnePileFitsAcrossTwoPilesInAFullBackpack) {
	const auto backpack = wear(fullBag({ make(arrowId, 70), make(arrowId, 70) }));
	const auto monster = body(tile(1, 0), { make(arrowId, 60) });

	EXPECT_EQ(Lines({ { looted, "You looted 1 item." } }), press());
	EXPECT_TRUE(monster->empty());
	EXPECT_EQ(200U, backpack->getItemTypeCount(arrowId));
}

TEST_F(LootNearbyTest, AnItemWithAUniqueIdStays) {
	const auto backpack = wear(bag());
	const auto unique = make(swordId);
	unique->setAttribute(ItemAttribute_t::UNIQUEID, static_cast<int64_t>(2000));
	const auto monster = body(tile(1, 0), { unique, make(swordId) });

	EXPECT_EQ(Lines({ { looted, "You looted 1 item." }, { attention, "Attention! Some of the loot cannot be taken." } }), press());
	EXPECT_TRUE(isIn(unique, monster));
	EXPECT_EQ(1U, backpack->getItemTypeCount(swordId));
}

TEST_F(LootNearbyTest, RefusedItemsDoNotMeanTheBackpackIsFull) {
	const auto backpack = wear(bag());
	Item::items.getItems()[stoneId].pickupable = false;
	const auto monster = body(tile(1, 0), { make(stoneId), make(stoneId) });

	EXPECT_EQ(Lines({ { attention, "Attention! Some of the loot cannot be taken." } }), press());
	EXPECT_EQ(2U, monster->getItemTypeCount(stoneId));
	EXPECT_TRUE(backpack->empty());
}

TEST_F(LootNearbyTest, TooHeavyIsSaidBeforeFull) {
	const auto backpack = wear(bag({ make(stoneId), make(stoneId) })); // one free place
	const auto anvil = make(anvilId);
	const auto sword = make(swordId);
	const auto second = make(swordId);
	const auto monster = body(tile(1, 0), { anvil, sword, second });

	EXPECT_EQ(Lines({ { looted, "You looted 1 item." }, { attention, "Attention! The loot you are trying to pick up is too heavy for you to carry." } }), press());
	EXPECT_TRUE(isIn(anvil, monster));
	EXPECT_TRUE(isIn(sword, backpack));
	EXPECT_TRUE(isIn(second, monster));
}

TEST_F(LootNearbyTest, WithoutABackpackNothingIsPutOn) {
	const auto lootedBackpack = bag();
	Item::items.getItems()[bagId].slotPosition = SLOTP_BACKPACK | SLOTP_HAND;
	const auto monster = body(tile(1, 0), { lootedBackpack, make(swordId) });

	EXPECT_EQ(Lines({ { attention, "Attention! You have no backpack for the loot." } }), press());
	EXPECT_EQ(2U, monster->size());
	EXPECT_TRUE(wearsNothing());
}

TEST_F(LootNearbyTest, EmptyBodiesGiveNoLoot) {
	body(tile(1, 0), {});
	body(tile(0, 1), {}, player);
	EXPECT_EQ(Lines({ { refused, "No loot." } }), press()) << "also without a backpack";
}

TEST_F(LootNearbyTest, ThePlayersLootListIsRespected) {
	const auto backpack = wear(bag());
	const auto monster = body(tile(1, 0), { make(swordId), make(ITEM_GOLD_COIN, 7) });

	g_game().playerQuickLootBlackWhitelist(player->getID(), QUICKLOOTFILTER_SKIPPEDLOOT, { swordId });
	EXPECT_EQ(Lines({ { looted, "You looted 7 gold." } }), press());
	EXPECT_EQ(7U, backpack->getItemTypeCount(ITEM_GOLD_COIN));
	EXPECT_EQ(1U, monster->size());

	pauseIsOver();
	monster->addItem(make(stoneId));
	g_game().playerQuickLootBlackWhitelist(player->getID(), QUICKLOOTFILTER_ACCEPTEDLOOT, { swordId });
	EXPECT_EQ(Lines({ { looted, "You looted 1 item." } }), press());
	EXPECT_EQ(1U, backpack->getItemTypeCount(swordId));
	EXPECT_EQ(1U, monster->getItemTypeCount(stoneId));

	pauseIsOver();
	EXPECT_EQ(Lines({ { refused, "Your loot list takes nothing here." } }), press());
	EXPECT_EQ(1U, monster->size());
}

TEST_F(LootNearbyTest, TheLootListIsOnlyForLoot) {
	const auto backpack = wear(bag());
	g_game().playerSetQuickLootFallback(player->getID(), true);
	describe(swordId).slotPosition = SLOTP_LEFT;
	static_cast<Cylinder &>(*player).addThing(CONST_SLOT_LEFT, make(swordId));
	g_game().playerQuickLootBlackWhitelist(player->getID(), QUICKLOOTFILTER_ACCEPTEDLOOT, { ITEM_GOLD_COIN });

	g_game().playerEquipItem(player->getID(), swordId); // worn, so this takes it off
	EXPECT_FALSE(player->getInventoryItem(CONST_SLOT_LEFT));
	EXPECT_EQ(1U, backpack->getItemTypeCount(swordId));
}

// --- how often ---

TEST_F(LootNearbyTest, APressEndsLoginProtectionAndResetsIdleTime) {
	player->setLoginProtection(60000);
	player->setTestIdleTime(60000);
	press();
	EXPECT_FALSE(player->isLoginProtected());
	EXPECT_EQ(0, player->getIdleTime());
}

TEST_F(LootNearbyTest, ManyPressesAreOneRunAndOneThatWaits) {
	wear(bag());
	body(tile(1, 0), { make(swordId) });
	EXPECT_EQ(Lines({ { looted, "You looted 1 item." } }), press());
	EXPECT_FALSE(player->canDoAction());
	EXPECT_EQ(0U, waitingRun());

	const auto next = body(tile(1, 0), { make(swordId) });
	uint32_t waiting = 0;
	for (int i = 0; i < 20; ++i) {
		EXPECT_EQ(Lines(), press());
		EXPECT_NE(waiting, waitingRun()) << "the new one takes the place of the one before";
		waiting = waitingRun();
	}
	EXPECT_EQ(1U, next->size());

	pauseIsOver();
	EXPECT_EQ(Lines({ { looted, "You looted 1 item." } }), press()); // as the waiting run does it
	EXPECT_EQ(0U, waitingRun());
	EXPECT_FALSE(player->canDoAction());
}

TEST_F(LootNearbyTest, APressThatFindsNothingHasItsPauseToo) {
	EXPECT_EQ(Lines({ { refused, "No lootable corpses nearby." } }), press());
	EXPECT_FALSE(player->canDoAction());
}

// --- the message ---

TEST_F(LootNearbyTest, TheOldClientMayOnlyLootNearby) {
	wear(bag());
	const auto monster = body(tile(0, 0), { make(swordId) });
	for (const uint8_t variant : { 0, 1, 3, 255 }) {
		EXPECT_EQ(1, arrives({ variant, 1, 0, 1, 0, 7, bodyId, 0, 1 })) << "no position and no item is read";
		EXPECT_EQ(Lines(), texts());
	}
	EXPECT_EQ(1U, monster->size());
	EXPECT_TRUE(player->canDoAction());

	EXPECT_EQ(1, arrives({ 2 }));
	EXPECT_EQ(Lines({ { looted, "You looted 1 item." } }), texts());
}

TEST_F(LootNearbyTest, WhoIsNotInTheGameLootsNothing) {
	wear(bag());
	const auto monster = body(tile(0, 0), { make(swordId) });
	g_game().removePlayer(player); // as after a death
	EXPECT_EQ(1, arrives({ 2 }));
	EXPECT_EQ(Lines(), texts());
	EXPECT_EQ(1U, monster->size());
	g_game().addPlayer(player);
}

TEST_F(LootNearbyTest, AModernClientLootsAsToday) {
	const auto backpack = wear(bag());
	const auto monster = body(tile(1, 0), { make(swordId) });
	use(ProtocolProfileId::Current);

	arrives({ 2 });
	const auto lines = texts();
	ASSERT_EQ(2U, lines.size());
	EXPECT_EQ("You looted none of the dropped items.", lines[0].second);
	EXPECT_EQ("You could not loot any nearby corpses.", lines[1].second);
	EXPECT_EQ(1U, monster->size()) << "it has chosen no container for loot";
	EXPECT_TRUE(backpack->empty());
	EXPECT_TRUE(player->canDoAction()) << "no pause of ours";
}
