# Holds the game thread for 5 seconds inside Game::shutdown, so the main thread closes the thread pool first (issue #2).
# gdb -q -batch -x force-stop-order.gdb --args ./canary    with players among monsters, then SIGTERM to canary.
set pagination off
set confirm off
set non-stop on
set print thread-events off
set startup-with-shell off
set disable-randomization off
handle SIGTERM SIGPIPE SIGUSR1 nostop noprint pass
python
import gdb, time
class Hold(gdb.Breakpoint):
    armed = False
    def stop(self):
        if Hold.armed:
            Hold.armed = False
            print("\n[test] game thread held for 5 seconds", flush=True); time.sleep(5); print("[test] game thread goes on", flush=True)
        return False
class Arm(gdb.Breakpoint):
    def stop(self):
        Hold.armed = True
        return False
Arm("Game::shutdown", internal=True)
Hold("LuaEnvironment::collectGarbage", internal=True)
end
run
if $_isvoid($_exitcode)
  echo \nARDORA CRASH REPORT\n
  thread apply 2 bt 14
  kill
  quit 139
end
quit $_exitcode
