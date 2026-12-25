/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#pragma once

#include "utils/utils_definitions.hpp"

// Ardora: attack and walking speed from config.lua. A setting of 0 keeps the value of data/XML/vocations.xml.
namespace PlayerSpeeds {
	struct AttackSettings {
		int32_t magic = 0; // wands and rods
		int32_t distance = 0; // bows, crossbows and thrown weapons
		int32_t melee = 0; // swords, axes and clubs
		int32_t fist = 0; // bare hands
	};

	/** Milliseconds between two attacks. */
	[[nodiscard]] constexpr uint32_t attackInterval(WeaponType_t weapon, const AttackSettings &settings, uint32_t fromVocation) {
		int32_t chosen = settings.melee;
		if (weapon == WEAPON_NONE) {
			chosen = settings.fist;
		} else if (weapon == WEAPON_WAND) {
			chosen = settings.magic;
		} else if (weapon == WEAPON_DISTANCE || weapon == WEAPON_AMMO || weapon == WEAPON_MISSILE) {
			chosen = settings.distance;
		}
		return chosen > 0 ? static_cast<uint32_t>(chosen) : fromVocation;
	}

	[[nodiscard]] constexpr uint32_t walkSpeed(uint32_t level, int32_t base, float perLevel, uint32_t fromVocation) {
		const uint32_t levels = level > 0 ? level - 1 : 0;
		return (base > 0 ? static_cast<uint32_t>(base) : fromVocation) + static_cast<uint32_t>(std::max(0.F, perLevel) * static_cast<float>(levels));
	}
}
