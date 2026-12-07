#!/bin/bash
# neusis proot home launcher for @host@ (ADR-0028), written here by home-manager's activation
# (homeModules/proot-home.nix); edit it there, not here. It runs outside proot, so it is a
# plain file, not a store link.
#   launcher [zsh args]       a login zsh of this machine's home-manager home, inside proot
#                             with the store bound to /nix and $HOME swapped for
#                             @root@/hosts/@host@/home; the real home's non-dot entries and
#                             @bindBackText@ are bound back in
#   launcher switch [flake]   build homeConfigurations."@configName@" of the flake (default
#                             @flake@) and activate it inside the swap
# Anything missing gives plain bash with one warning line (switch fails instead).
set -u
H=@root@/hosts/@host@ R=@storeDir@ P=@proot@ N=@nix@ C=@nixCommandsDir@
fallback() {
  echo "neusis: $*; plain bash" >&2
  NEUSIS_ENV=fallback exec bash -i
}
if [ "${1-}" = switch ]; then
  fail() { echo "neusis: $*" >&2; exit 1; }
else
  fail() { fallback "$@"; }
fi
[ -x "$P" ] || fail "no proot at $P"
[ -x "$N" ] || fail "no nix at $N"
mkdir -p "$H/home" "$R/store" "$R/var/nix" "$R/etc" "$C" || fail "cannot make $H/home or $C"
# home-manager's activate looks for nix-env, nix-build and nix-store only beside the file
# nix-env resolves to, so they are symlinks to a hard link of nix (EXP-20261204-ez0kmz).
[ "$C/nix" -ef "$N" ] || ln -f "$N" "$C/nix" || fail "cannot link $N into $C (not the same filesystem?)"
for c in nix-env nix-build nix-store nix-instantiate nix-collect-garbage nix-channel; do
  [ -L "$C/$c" ] || ln -sfn nix "$C/$c"
done

b=(-b "$R:/nix" -b "$H/home:$HOME")
for x in "$HOME"/* @bindBack@ "@root@"; do
  [ -e "$x" ] && b+=(-b "$x:$x")
done

export PROOT_TMP_DIR=$R NEUSIS_ENV=@host@ NEUSIS_PROOT_HOME=$H NIX_USER_CONF_FILES=$R/etc/nix.conf
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ZDOTDIR
export PATH=$HOME/.nix-profile/bin:$C:$PATH
NIX_CONFIG="experimental-features = nix-command flakes
sandbox = false
store = local
@nixConfig@"
k=$(cat @trustedPublicKeyFiles@ /dev/null 2>/dev/null | tr '\n' ' ')
[ -n "$k" ] && NIX_CONFIG="$NIX_CONFIG
extra-trusted-public-keys = $k"
export NIX_CONFIG

if [ "${1-}" = switch ]; then
  exec "$P" "${b[@]}" /bin/sh -c '
    g=$(nix build --no-link --print-out-paths "$1#homeConfigurations.\"$2\".activationPackage") &&
      exec "$g/activate"' sh "${2:-@flake@}" "@configName@"
fi

z=$HOME/.nix-profile/bin/zsh
"$P" "${b[@]}" /bin/sh -c "test -x '$z'" 2>/dev/null ||
  fallback "no home-manager zsh in this machine's home yet; run $H/bin/launcher switch"
export SHELL=$z
[ $# -eq 0 ] && echo "neusis: @host@'s own home; new directories at the top of ~ stay on @host@" >&2
# no systemd inside proot: mount the home's agenix secrets as its user unit would
exec "$P" "${b[@]}" /bin/sh -c '
  u=$HOME/.config/systemd/user/agenix.service
  if [ -e "$u" ] && [ -n "${XDG_RUNTIME_DIR-}" ] && [ ! -e "$XDG_RUNTIME_DIR/agenix" ]; then
    m=$(sed -n "s/^ExecStart=//p" "$u")
    [ -n "$m" ] && "$m" >/dev/null 2>&1 || echo "neusis: agenix could not mount the secrets" >&2
  fi
  z=$1; shift; exec "$z" -l "$@"' sh "$z" "$@"
