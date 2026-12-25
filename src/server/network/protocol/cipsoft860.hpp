/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#pragma once

#include "creatures/creature.hpp"
#include "server/network/protocol/protocol_profile.hpp"
#include "utils/utils_definitions.hpp"

// Ardora: what 8.60 clients need and Canary does not send by itself. Kept out of protocolgame.cpp so updates stay easy.
namespace Cipsoft860 {
	// Only the 16-bit variant is served, whatever file signatures the client reports.
	[[nodiscard]] inline const ProtocolProfile* servedProfile(const ProtocolProfile* profile) {
		if (profile && profile->id == ProtocolProfileId::Cipsoft860Vanilla) {
			return ProtocolProfileRegistry::getProfile(ProtocolProfileId::Cipsoft860CanaryExtended);
		}
		return profile;
	}

	// 8.60 has no such packets, and one unknown opcode costs the client the rest of its frame.
	[[nodiscard]] constexpr bool isUnknownOpcode(uint8_t opcode) {
		switch (opcode) {
			case 0x1C: // NPC dialog buttons
			case 0x87: // open forge
			case 0x89: // close forge
			case 0x94: // creature helpers
			case 0x95: // creature type
			case 0xE8: // prey slot
			case 0xEC: // close imbuement
			case 0xED: // imbuement and daily reward messages
			case 0xF3: // channel event
				return true;
			default:
				return false;
		}
	}

	// 8.60 numbers its speech classes differently from TALKTYPE_*.
	[[nodiscard]] constexpr SpeakClasses speakClassFromClient(uint8_t type) {
		switch (type) {
			case 0x04:
				return TALKTYPE_PRIVATE_PN;
			case 0x06:
				return TALKTYPE_PRIVATE_TO;
			case 0x0C:
				return TALKTYPE_BROADCAST;
			case 0x0D:
				return TALKTYPE_CHANNEL_R1;
			case 0x0E:
				return TALKTYPE_PRIVATE_RED_TO;
			default:
				return static_cast<SpeakClasses>(type);
		}
	}

	// 8.60 has no PvP modes, only the secure mode switch. On: only fight back. Off: everybody except party and guild.
	[[nodiscard]] constexpr PvpMode_t pvpMode(bool secureMode) {
		return secureMode ? PVP_MODE_DOVE : PVP_MODE_RED_FIST;
	}

	// 8.60 clients take 1000 * ground / speed as the step time, so they need the speed after the formula.
	[[nodiscard]] inline uint16_t clientSpeed(uint16_t speed) {
		const auto step = std::floor(Creature::speedA * std::log(speed + Creature::speedB) + Creature::speedC + .5);
		return static_cast<uint16_t>(std::clamp(step, 1., 65535.));
	}
}
