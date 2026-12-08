# neusis: the ~/.bashrc stub for machines with a proot home (ADR-0028), written by
# home-manager's activation (homeModules/proot-home.nix); edit it there. ~/.bashrc sources it:
#   [ -r @root@/bashrc ] && . @root@/bashrc
# On a machine with a launcher (@root@/hosts/<host>/bin/launcher), an interactive bash becomes
# that machine's home-manager zsh inside proot. Everywhere else, in non-interactive shells,
# inside the launcher's own shells, or with @root@/hosts/<host>/disable, it does nothing.
case $- in *i*) ;; *) return 0 ;; esac
[ -z "${NEUSIS_ENV-}" ] || return 0
__nh=$(hostname -s)
__nl=@root@/hosts/$__nh/bin/launcher
if [ -x "$__nl" ] && [ ! -e "@root@/hosts/$__nh/disable" ]; then
  unset __nh
  exec "$__nl"
fi
unset __nh __nl
