#include <gtest/gtest.h>

#include "config/configmanager.hpp"
#include "creatures/combat/combat.hpp"
#include "creatures/combat/condition.hpp"
#include "creatures/creature.hpp"
#include "creatures/monsters/monster.hpp"
#include "creatures/monsters/monsters.hpp"
#include "game/game.hpp"
#include "injection_fixture.hpp"
#include "items/tile.hpp"

class FieldUnderCreatureTest : public ::testing::Test {
protected:
	class FieldTarget : public Creature {
	public:
		const std::string &getName() const override {
			return name;
		}
		const std::string &getTypeName() const override {
			return name;
		}
		const std::string &getNameDescription() const override {
			return name;
		}
		std::string getDescription(int32_t) override {
			return name;
		}
		CreatureType_t getType() const override {
			return CREATURETYPE_MONSTER;
		}
		void setID() override { }
		void addList() override { }
		void removeList() override { }

	private:
		std::string name;
	};

	void SetUp() override {
		previousInjector = DI::getTestContainer();
		injection = std::make_unique<InjectionFixture>();
		auto &items = Item::items.getItems();
		items.swap(originalItems);
		items.resize(ITEM_WILDGROWTH_SAFE + 1);
		constexpr uint16_t groundId = 101;
		items[groundId].id = groundId;
		items[groundId].group = ITEM_GROUP_GROUND;
		for (const auto id : { ITEM_FIREFIELD_PVP_FULL, ITEM_WILDGROWTH_SAFE }) {
			items[id].id = id;
			items[id].type = ITEM_TYPE_MAGICFIELD;
		}
		auto &damage = items[ITEM_FIREFIELD_PVP_FULL].conditionDamage;
		damage = std::make_shared<ConditionDamage>(CONDITIONID_COMBAT, CONDITION_FIRE);
		damage->setParam(CONDITION_PARAM_FIELD, 1);
		damage->setParam(CONDITION_PARAM_FORCEUPDATE, 1);
		damage->addDamage(2, 1000, -10);

		tile = std::make_shared<DynamicTile>(100, 100, 7);
		tile->internalAddThing(Item::CreateItem(groundId));
		target = std::make_shared<FieldTarget>();
		tile->addThing(target);
	}

	void TearDown() override {
		tile.reset();
		target.reset();
		Item::items.getItems().swap(originalItems);
		const bool previousShutdown = LuaEnvironment::shuttingDown;
		LuaEnvironment::shuttingDown = true;
		DI::setTestContainer(previousInjector);
		injection.reset();
		LuaEnvironment::shuttingDown = previousShutdown;
	}

	void cast(uint16_t id) const {
		Combat combat;
		ASSERT_TRUE(combat.setParam(COMBAT_PARAM_CREATEITEM, id));
		ASSERT_TRUE(combat.doCombat(nullptr, target));
	}

	std::shared_ptr<Tile> tile;
	std::shared_ptr<FieldTarget> target;

private:
	di::extension::injector<>* previousInjector = nullptr;
	std::unique_ptr<InjectionFixture> injection;
	std::vector<ItemType> originalItems;
};

TEST_F(FieldUnderCreatureTest, FireHitsAStationaryCreatureImmediately) {
	const auto health = target->getHealth();
	cast(ITEM_FIREFIELD_PVP_FULL);

	ASSERT_TRUE(tile->getFieldItem());
	EXPECT_TRUE(target->hasCondition(CONDITION_FIRE));
	EXPECT_EQ(health - 10, target->getHealth());
}

TEST_F(FieldUnderCreatureTest, SafeWildGrowthStaysOnTheTile) {
	const auto health = target->getHealth();
	cast(ITEM_WILDGROWTH_SAFE);

	ASSERT_TRUE(tile->getFieldItem());
	EXPECT_EQ(ITEM_WILDGROWTH_SAFE, tile->getFieldItem()->getID());
	EXPECT_FALSE(target->hasCondition(CONDITION_FIRE));
	EXPECT_EQ(health, target->getHealth());
}

TEST_F(FieldUnderCreatureTest, BothCreaturesAreHitOnceEvenIfTheFirstLeaves) {
	struct LeavingTarget final : FieldTarget {
		void onTakeDamage(const std::shared_ptr<Creature> &, int32_t) override {
			getTile()->removeThing(getCreature(), 0);
		}
	};
	const auto first = std::make_shared<LeavingTarget>();
	tile->addThing(first);
	const auto health = target->getHealth();
	cast(ITEM_FIREFIELD_PVP_FULL);

	EXPECT_EQ(1U, tile->getCreatureCount());
	EXPECT_EQ(health - 10, first->getHealth());
	EXPECT_EQ(health - 10, target->getHealth());
}

TEST_F(FieldUnderCreatureTest, ARejectedFieldDoesNotHit) {
	Item::items.getItems()[ITEM_WILDGROWTH_SAFE].replaceable = false;
	cast(ITEM_WILDGROWTH_SAFE);
	const auto wall = tile->getFieldItem();
	ASSERT_TRUE(wall);
	const auto health = target->getHealth();
	cast(ITEM_FIREFIELD_PVP_FULL);

	EXPECT_EQ(wall, tile->getFieldItem());
	EXPECT_FALSE(target->hasCondition(CONDITION_FIRE));
	EXPECT_EQ(health, target->getHealth());
}

TEST_F(FieldUnderCreatureTest, AMonstersFieldLeavesTheBurnOfAnotherMonsterAlone) {
	// Without a settings file every monster has health 0
	const auto settings = g_configManager().getConfigFileLua();
	g_configManager().setConfigFileLua("tests/fixture/config/imbuements_test.lua");
	ASSERT_TRUE(g_configManager().reload());
	g_configManager().setConfigFileLua(settings);
	const auto dragon = std::make_shared<Monster>(std::make_shared<MonsterType>("dragon"));
	const auto victim = std::make_shared<Monster>(std::make_shared<MonsterType>("victim"));
	tile->addThing(victim);
	const auto otherTile = std::make_shared<DynamicTile>(101, 100, 7);
	otherTile->addThing(dragon);
	ASSERT_TRUE(victim->isAlive());

	const auto burn = std::make_shared<ConditionDamage>(CONDITIONID_COMBAT, CONDITION_FIRE); // as if a player had set it on fire
	burn->addDamage(5, 9000, -1);
	ASSERT_TRUE(victim->addCondition(burn));
	Combat combat;
	ASSERT_TRUE(combat.setParam(COMBAT_PARAM_CREATEITEM, ITEM_FIREFIELD_PVP_FULL));
	combat.setParam(COMBAT_PARAM_AGGRESSIVE, 0); // the test aims at the monster itself; in the game the field covers it as part of an area
	ASSERT_TRUE(combat.doCombat(dragon, victim));

	ASSERT_TRUE(tile->getFieldItem());
	const auto still = std::dynamic_pointer_cast<ConditionDamage>(victim->getCondition(CONDITION_FIRE));
	ASSERT_TRUE(still);
	EXPECT_LE(still->getTotalDamage(), 5); // the field's own burn would be 10 or more
	EXPECT_TRUE(target->hasCondition(CONDITION_FIRE)) << "who may be hurt is still hit";
}
