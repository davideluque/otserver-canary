/**
 * Canary - A free and open-source MMORPG server emulator
 * Copyright (©) 2019–present OpenTibiaBR <opentibiabr@outlook.com>
 * Repository: https://github.com/opentibiabr/canary
 * License: https://github.com/opentibiabr/canary/blob/main/LICENSE
 * Contributors: https://github.com/opentibiabr/canary/graphs/contributors
 * Website: https://docs.opentibiabr.com/
 */

#include <gtest/gtest.h>

#include "lib/logging/in_memory_logger.hpp"
#include "lib/thread/thread_pool.hpp"

#ifndef USE_PRECOMPILED_HEADERS
	#include <atomic>
	#include <chrono>
	#include <thread>
#endif

class ThreadPoolShutdownTest : public ::testing::Test {
protected:
	static void joinWorkers(ThreadPool &pool) {
		pool.joinWorkers();
	}
};

// The dispatcher is a task of the pool and hands monster work to the same pool until its last pass ends.
// When the server stopped during such a pass, the pool was already gone and the server crashed.
TEST_F(ThreadPoolShutdownTest, ARunningTaskCanStillUseThePoolWhileItCloses) {
	using namespace std::chrono_literals;
	InMemoryLogger logger;
	ThreadPool pool(logger, 2);
	std::atomic_bool started = false;
	std::atomic_int done = 0;

	pool.detach_task([&] {
		started = true;
		std::this_thread::sleep_for(100ms); // the main thread is inside joinWorkers() by now
		pool.submit_loop(0, 4, [&](std::size_t) { ++done; }).wait();
	});
	while (!started) {
		std::this_thread::yield();
	}
	joinWorkers(pool);

	EXPECT_EQ(4, done);
}
