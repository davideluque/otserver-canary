/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include <gtest/gtest.h>

#include "creatures/players/player_speeds.hpp"

TEST(PlayerSpeedsTest, EachKindOfWeaponHasItsOwnInterval) {
	constexpr PlayerSpeeds::AttackSettings settings { 1500, 1800, 2100, 900 };
	EXPECT_EQ(1500U, PlayerSpeeds::attackInterval(WEAPON_WAND, settings, 2000));
	for (const auto weapon : { WEAPON_DISTANCE, WEAPON_AMMO, WEAPON_MISSILE }) {
		EXPECT_EQ(1800U, PlayerSpeeds::attackInterval(weapon, settings, 2000));
	}
	EXPECT_EQ(900U, PlayerSpeeds::attackInterval(WEAPON_NONE, settings, 2000));
	for (const auto weapon : { WEAPON_SWORD, WEAPON_CLUB, WEAPON_AXE, WEAPON_FIST }) {
		EXPECT_EQ(2100U, PlayerSpeeds::attackInterval(weapon, settings, 2000));
	}
}

TEST(PlayerSpeedsTest, WithoutSettingsTheVocationDecides) {
	EXPECT_EQ(2000U, PlayerSpeeds::attackInterval(WEAPON_WAND, {}, 2000));
	EXPECT_EQ(110U + 99, PlayerSpeeds::walkSpeed(100, 0, 1, 110));
}

TEST(PlayerSpeedsTest, WalkingSpeedHasABaseAndAPartPerLevel) {
	EXPECT_EQ(209U, PlayerSpeeds::walkSpeed(1, 209, 1, 110));
	EXPECT_EQ(228U, PlayerSpeeds::walkSpeed(20, 209, 1, 110));
	EXPECT_EQ(218U, PlayerSpeeds::walkSpeed(20, 209, 0.5F, 110));
	EXPECT_EQ(209U, PlayerSpeeds::walkSpeed(20, 209, 0, 110));
}
