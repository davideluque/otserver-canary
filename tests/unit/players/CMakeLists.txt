target_sources(
    canary_ut
    PRIVATE click_walk_test.cpp
            item_counts_test.cpp
            loot_free_space_test.cpp
            loot_nearby_test.cpp
            player_depot_test.cpp
            player_item_batch_test.cpp
            player_speeds_test.cpp
            reward_iteration_test.cpp
            skull_day_test.cpp
            waiting_list_test.cpp
)

add_subdirectory(components)
add_subdirectory(condition)
add_subdirectory(imbuements)

target_sources(
    canary_ut
    PRIVATE forge_test.cpp
            party_test.cpp
            ip_throttle_prune_test.cpp
)
