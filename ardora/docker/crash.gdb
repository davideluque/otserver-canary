set pagination off
set confirm off
set print thread-events off
set print frame-arguments scalars
set startup-with-shell off
set disable-randomization off
handle SIGTERM SIGINT SIGHUP SIGUSR1 SIGPIPE nostop noprint pass
run
if $_isvoid($_exitcode)
  echo \nARDORA CRASH REPORT\n
  info threads
  echo \n--- crashed thread ---\n
  bt full 40
  echo \n--- all threads ---\n
  thread apply all bt 40
  kill
  quit 139
end
quit $_exitcode
