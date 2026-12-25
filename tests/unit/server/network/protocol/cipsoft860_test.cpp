/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include <gtest/gtest.h>

#include "creatures/npcs/npc.hpp"
#include "creatures/npcs/npcs.hpp"
#include "creatures/players/grouping/groups.hpp"
#include "creatures/players/player.hpp"
#include "injection_fixture.hpp"
#include "items/containers/container.hpp"
#include "items/item.hpp"
#include "items/tile.hpp"
#include "server/network/message/networkmessage.hpp"
#include "server/network/message/outputmessage.hpp"
#include "server/network/protocol/cipsoft860.hpp"
#include "server/network/protocol/protocolgame.hpp"
#include "test_items.hpp"

#ifndef USE_PRECOMPILED_HEADERS
	#include <memory>
	#include <vector>
#endif

/** Sends real packets through ProtocolGame and compares the bytes an 8.60 client gets. */
class Cipsoft860WireTest : public ::testing::Test {
protected:
	static constexpr uint16_t itemId = 100;

	void SetUp() override {
		previousInjector = DI::getTestContainer();
		injection = std::make_unique<InjectionFixture>();
		originalItemCount = Item::items.getItems().size();
		test_items::ensureTestItemTypes();
		protocol = std::make_shared<ProtocolGame>(nullptr);
		player = std::make_shared<Player>(protocol);
		player->setGroup(std::make_shared<Group>());
		protocol->player = player;
		use(ProtocolProfileId::Cipsoft860CanaryExtended);
	}

	void TearDown() override {
		protocol->player.reset();
		player.reset();
		protocol.reset();
		Item::items.getItems().resize(originalItemCount);
		const bool previousShutdown = LuaEnvironment::shuttingDown;
		LuaEnvironment::shuttingDown = true;
		DI::setTestContainer(previousInjector);
		injection.reset();
		LuaEnvironment::shuttingDown = previousShutdown;
	}

	void use(ProtocolProfileId id) {
		protocol->protocolProfile = ProtocolProfileRegistry::getProfile(id);
		protocol->oldProtocol = protocol->protocolProfile->hasFeature(ProtocolFeature::OldProtocolCompat);
		protocol->version = protocol->protocolProfile->clientVersion;
	}

	/** Everything sent since the last call. */
	std::vector<uint8_t> sent() {
		std::vector<uint8_t> bytes;
		if (const auto &output = protocol->getCurrentBuffer()) {
			output->setBufferPosition(NetworkMessage::INITIAL_BUFFER_POSITION);
			while (output->getUnreadBytes() > 0) {
				bytes.push_back(output->getByte());
			}
		}
		protocol->getCurrentBuffer().reset();
		return bytes;
	}

	void sendRaw(uint8_t opcode) {
		NetworkMessage msg;
		msg.addByte(opcode);
		protocol->writeToOutputBuffer(msg);
	}
	void addContainerItem(uint16_t slot, const std::shared_ptr<Item> &item) {
		protocol->sendAddContainerItem(3, slot, item);
	}
	void updateContainerItem(uint16_t slot, const std::shared_ptr<Item> &item) {
		protocol->sendUpdateContainerItem(3, slot, item);
	}
	void removeContainerItem(uint16_t slot, const std::shared_ptr<Item> &item) {
		protocol->sendRemoveContainerItem(3, slot, item);
	}
	void changeSpeed(uint16_t speed) {
		protocol->sendChangeSpeed(player, speed);
	}
	void addFriend(VipStatus_t status, bool notify) {
		protocol->sendVIP(9, "Al", "", 0, notify, status);
	}
	void createPrivateChannel() {
		protocol->sendCreatePrivateChannel(100, "Al");
	}
	void removeEffect() {
		protocol->removeMagicEffect(Position(1, 2, 7), 5);
	}
	/** The client has the map, so other messages may follow. */
	void afterTheMap() {
		protocol->loggedIn = true;
	}
	/** The item ids of a tile in the order the client gets them. */
	std::vector<uint8_t> describe(const std::shared_ptr<Tile> &tile) {
		NetworkMessage msg;
		protocol->GetTileDescription(tile, msg);
		protocol->writeToOutputBuffer(msg);
		std::vector<uint8_t> ids;
		const auto bytes = sent();
		for (size_t i = 0; i + 1 < bytes.size(); i += 2) {
			ids.push_back(bytes[i]);
		}
		return ids;
	}
	void openShop(const std::shared_ptr<Npc> &npc) {
		protocol->sendShop(npc);
	}

	std::shared_ptr<ProtocolGame> protocol;
	std::shared_ptr<Player> player;

private:
	di::extension::injector<>* previousInjector = nullptr;
	std::unique_ptr<InjectionFixture> injection;
	std::size_t originalItemCount = 0;
};

using Bytes = std::vector<uint8_t>;

TEST(Cipsoft860Test, EveryClientGetsThe16BitVariant) {
	using enum ProtocolProfileId;
	const auto get = [](ProtocolProfileId id) { return ProtocolProfileRegistry::getProfile(id); };
	EXPECT_EQ(Cipsoft860CanaryExtended, Cipsoft860::servedProfile(get(Cipsoft860Vanilla))->id);
	EXPECT_EQ(Cipsoft860CanaryExtended, Cipsoft860::servedProfile(get(Cipsoft860CanaryExtended))->id);
	EXPECT_EQ(Current, Cipsoft860::servedProfile(get(Current))->id);
	EXPECT_EQ(Tibia1100, Cipsoft860::servedProfile(get(Tibia1100))->id);
	EXPECT_EQ(nullptr, Cipsoft860::servedProfile(nullptr));
}

TEST(Cipsoft860Test, TranslatesSpeechNumbers) {
	EXPECT_EQ(TALKTYPE_SAY, Cipsoft860::speakClassFromClient(0x01));
	EXPECT_EQ(TALKTYPE_WHISPER, Cipsoft860::speakClassFromClient(0x02));
	EXPECT_EQ(TALKTYPE_YELL, Cipsoft860::speakClassFromClient(0x03));
	EXPECT_EQ(TALKTYPE_PRIVATE_PN, Cipsoft860::speakClassFromClient(0x04));
	EXPECT_EQ(TALKTYPE_PRIVATE_TO, Cipsoft860::speakClassFromClient(0x06));
	EXPECT_EQ(TALKTYPE_CHANNEL_Y, Cipsoft860::speakClassFromClient(0x07));
	EXPECT_EQ(TALKTYPE_BROADCAST, Cipsoft860::speakClassFromClient(0x0C));
	EXPECT_EQ(TALKTYPE_CHANNEL_R1, Cipsoft860::speakClassFromClient(0x0D));
	EXPECT_EQ(TALKTYPE_PRIVATE_RED_TO, Cipsoft860::speakClassFromClient(0x0E));
}

TEST(Cipsoft860Test, SpeedIsTheOneTheServerWalksWith) {
	EXPECT_EQ(278, Cipsoft860::clientSpeed(110)); // Canary's own level 1
	EXPECT_EQ(481, Cipsoft860::clientSpeed(209)); // level 100
	EXPECT_EQ(1, Cipsoft860::clientSpeed(0)); // never 0: clients divide by it
}

TEST_F(Cipsoft860WireTest, DropsPacketsThat860DoesNotKnow) {
	for (const uint8_t opcode : { 0x1C, 0x87, 0x89, 0x94, 0x95, 0xE8, 0xEC, 0xED, 0xF3 }) {
		sendRaw(opcode);
		EXPECT_TRUE(sent().empty()) << "opcode " << static_cast<int>(opcode);
	}
	sendRaw(0x1E); // ping
	EXPECT_EQ(Bytes({ 0x1E }), sent());
}

TEST_F(Cipsoft860WireTest, ModernClientsStillGetThosePackets) {
	use(ProtocolProfileId::Current);
	sendRaw(0x94);
	EXPECT_EQ(Bytes({ 0x94 }), sent());
}

TEST_F(Cipsoft860WireTest, ChangeSpeedCarriesTheRealStepSpeed) {
	changeSpeed(209);
	const auto bytes = sent();
	ASSERT_EQ(7U, bytes.size());
	EXPECT_EQ(0x8F, bytes[0]);
	EXPECT_EQ(481, bytes[5] | bytes[6] << 8);
}

TEST_F(Cipsoft860WireTest, AReconnectShowsWhatIsStillOpen) {
	afterTheMap();
	player->addContainer(3, std::make_shared<Container>(ITEM_REWARD_CONTAINER));
	player->openPlayerContainers();
	const auto bytes = sent();
	ASSERT_LE(2U, bytes.size()) << "nothing was sent";
	EXPECT_EQ(0x6E, bytes[0]);
	EXPECT_EQ(3, bytes[1]);
	EXPECT_NE(nullptr, player->getContainerByID(3));
}

TEST_F(Cipsoft860WireTest, BagChangesUseThe860Layout) {
	const auto item = std::make_shared<Item>(itemId, 1);
	addContainerItem(0, item);
	EXPECT_EQ(Bytes({ 0x70, 3, itemId, 0 }), sent());
	updateContainerItem(5, item);
	EXPECT_EQ(Bytes({ 0x71, 3, 5, itemId, 0 }), sent());
	removeContainerItem(5, item);
	EXPECT_EQ(Bytes({ 0x72, 3, 5 }), sent());
}

TEST_F(Cipsoft860WireTest, ModernBagChangesStayAsTheyWere) {
	use(ProtocolProfileId::Current);
	removeContainerItem(5, nullptr);
	EXPECT_EQ(Bytes({ 0x72, 3, 5, 0, 0, 0 }), sent());
}

TEST_F(Cipsoft860WireTest, ShopStartsWithTheItemCount) {
	const auto npcType = std::make_shared<NpcType>("Shop Tester");
	npcType->name = "Shop Tester";
	auto &offer = npcType->info.shopItemVector.emplace_back();
	offer.itemId = itemId;
	offer.itemName = "thing";
	offer.itemBuyPrice = 7;
	const auto npc = std::make_shared<Npc>(npcType);
	openShop(npc);
	const auto bytes = sent();
	ASSERT_GE(bytes.size(), 4U);
	EXPECT_EQ(Bytes({ 0x7A, 1, itemId, 0 }), Bytes(bytes.begin(), bytes.begin() + 4));
}

TEST_F(Cipsoft860WireTest, AFriendOnTheListIsShownOnlineOrOffline) {
	addFriend(VipStatus_t::Online, false);
	EXPECT_EQ(Bytes({ 0xD2, 9, 0, 0, 0, 2, 0, 'A', 'l', 1 }), sent());
	addFriend(VipStatus_t::Offline, true);
	EXPECT_EQ(Bytes({ 0xD2, 9, 0, 0, 0, 2, 0, 'A', 'l', 0 }), sent());
}

TEST_F(Cipsoft860WireTest, APrivateChannelIsOnlyNumberAndName) {
	createPrivateChannel();
	EXPECT_EQ(Bytes({ 0xB2, 100, 0, 2, 0, 'A', 'l' }), sent());
}

TEST_F(Cipsoft860WireTest, RemovingAnEffectIsNotSentAsText) {
	removeEffect();
	EXPECT_TRUE(sent().empty());
}

TEST_F(Cipsoft860WireTest, ItemsOfATileComeInTheOrderTheServerCounts) {
	const auto tile = std::make_shared<DynamicTile>(20, 20, 7);
	for (const uint16_t id : { 100, 101, 102 }) {
		tile->internalAddThing(std::make_shared<Item>(id, 1));
	}
	const auto shown = describe(tile);
	EXPECT_EQ(Bytes({ 102, 101, 100 }), shown) << "newest first";
	for (size_t position = 0; position < shown.size(); ++position) {
		const auto &thing = tile->getThing(position);
		ASSERT_TRUE(thing && thing->getItem());
		EXPECT_EQ(shown[position], thing->getItem()->getID()) << "position " << position;
		EXPECT_EQ(static_cast<int32_t>(position), tile->getStackposOfItem(player, thing->getItem()));
	}
}

TEST_F(Cipsoft860WireTest, AFullTileShowsTheNewestItems) {
	const auto tile = std::make_shared<DynamicTile>(20, 20, 7);
	for (int i = 0; i < 12; ++i) {
		tile->internalAddThing(std::make_shared<Item>(i == 11 ? 105 : 100, 1));
	}
	const auto shown = describe(tile);
	ASSERT_EQ(10U, shown.size());
	EXPECT_EQ(105, shown.front());
}

TEST(Cipsoft860PvpTest, SecureModeChoosesThePvpMode) {
	EXPECT_EQ(PVP_MODE_DOVE, Cipsoft860::pvpMode(true)) << "only fight back";
	EXPECT_EQ(PVP_MODE_RED_FIST, Cipsoft860::pvpMode(false)) << "everybody except party and guild";
}
