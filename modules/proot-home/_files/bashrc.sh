# neusis: the ~/.bashrc stub for machines with a proot home (ADR-0028), written by
# home-manager's activation (homeModules/proot-home.nix); edit it there. ~/.bashrc sources it:
#   [ -r @root@/bashrc ] && . @root@/bashrc
# On a machine with a launcher (@root@/hosts/<host>/bin/launcher), an interactive bash becomes
# that machine's home-manager zsh inside proot. Everywhere else, in non-interactive shells,
# inside the launcher's own shells, or with @root@/hosts/<host>/disable, it does nothing.
# The launcher runs as a child: when its zsh ends, so does this shell (a logout), unless
# `launcher exit` asked for this bash, outside the home, by leaving exit.<this shell's pid>.
case $- in *i*) ;; *) return 0 ;; esac
[ -z "${NEUSIS_ENV-}" ] || return 0
__nh=$(hostname -s)
__nl=@root@/hosts/$__nh/bin/launcher
if [ -x "$__nl" ] && [ ! -e "@root@/hosts/$__nh/disable" ]; then
  export NEUSIS_STUB_PID=$$
  "$__nl"
  __nr=$?
  if [ -e "@root@/hosts/$__nh/exit.$$" ]; then
    rm -f "@root@/hosts/$__nh/exit.$$"
    unset __nh __nl __nr NEUSIS_STUB_PID
    echo "neusis: plain bash, outside the home; exit logs out" >&2
    return 0
  fi
  exit $__nr
fi
unset __nh __nl
