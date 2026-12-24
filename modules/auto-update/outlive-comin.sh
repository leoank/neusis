# Part of the activation on a Mac. comin runs it as a child and reads its output through a pipe; when
# the activation restarts comin the pipe is gone, and the next thing it prints would end it there, with
# the user services, Homebrew and home-manager still to come (a Mac, 2026-12-24). So below comin it
# writes to comin's log itself. NEUSIS_COMIN_LOG is that file (and NEUSIS_PS another ps, for a test).
neusisPid=$PPID
while [ "$neusisPid" -gt 1 ]; do
  case $("${NEUSIS_PS:-/bin/ps}" -o command= -p "$neusisPid") in
    *comin\ run\ *)
      echo "the rest of the activation is in $NEUSIS_COMIN_LOG alone, since it may restart comin"
      exec >>"$NEUSIS_COMIN_LOG" 2>&1
      break
      ;;
  esac
  # without an answer, as it was before
  neusisPid=$("${NEUSIS_PS:-/bin/ps}" -o ppid= -p "$neusisPid" | tr -d ' ') || break
  [ -n "$neusisPid" ] || break
done
