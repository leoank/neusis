#!/usr/bin/env bash
# Copy the fleet out of a commit of this repository into a checkout of rebelfleet, in that
# repository's layout (docs/cleanup-plan.md §4.8, phase 8). It replaces what it copied before, so
# it is run again for whatever has changed in fleet/ until the cutover. It goes with fleet/.
#
#   scripts/port-fleet.sh <rebelfleet checkout> [<commit or tree>]
#
# Give it a checkout of rebelfleet's branch `ported`, which holds nothing but what this script
# writes, and merge that: main changes some of these files. What rebelfleet has of its own
# (modules/*.nix, docs/, notes/, .github/) is not touched, and secrets are copied as they are,
# encrypted.
# shellcheck disable=SC2016 # what perl reads, the shell must not
set -euo pipefail

to=${1:?usage: port-fleet.sh <rebelfleet checkout> [<commit or tree>]}
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git -C "$root" archive "${2:-HEAD}" fleet infra scripts | tar -x -C "$work"
test -d "$to/modules/labs"
to=$(cd "$to" && pwd)
cd "$work"

mkdir -p out/modules out/infra out/scripts
mv fleet/labs fleet/users fleet/fleet fleet/infra out/modules/
mv fleet/flake/fresh-apps.nix fleet/flake/fresh-apps.test.nix out/modules/users/ank/
mv fleet/secrets out/secrets
mv infra/* infra/.gitignore out/infra/
mv scripts/reprovision-ghost001.sh scripts/nix-file-cache-prune.py out/scripts/
# nothing of fleet/ is left behind unseen
rmdir fleet/flake fleet

# Paths: the secrets are beside modules/ now, one directory further up from any module, and every
# path from the root has lost its fleet/ or gained modules/.
find out/modules -name '*.nix' -print0 | xargs -0 perl -pi -e '
  s{((?:\.\./)+)secrets\b}{../$1secrets}g;
'
{ find out/modules \( -name '*.nix' -o -name '*.md' -o -name '*.conf' \) -print0
  find out/scripts -type f -print0; } | xargs -0 perl -pi -e '
  s{\bfleet/secrets\b}{secrets}g;
  s{\bfleet/flake/fresh-apps}{modules/users/ank/fresh-apps}g;
  s{\bfleet/(labs|users|fleet|infra)\b}{modules/$1}g;
'

# What is the library'"'"'s is reached as an output of neusis, not of this flake.
find out/modules -name '*.nix' -print0 | xargs -0 perl -pi -e '
  s{\bself\.(packages|nixosModules|darwinModules|homeModules|terranixModules)\b}{inputs.neusis.$1}g;
  # an input that took neusis from the flake it is used in
  s{\bneusis\.follows = "";}{neusis.follows = "neusis";}g;
  s{\bself\.neusis\.lib\.(cloud|agenixGenerators)\b}{inputs.neusis.neusis.lib.$1}g;
  s{(?:\.\./)+modules/(kanata/)}{"\${inputs.neusis}/modules/$1}g and s{custom\.kbd}{custom.kbd"};
  s{(import \./_curiosity/backup\.nix \{ inherit )self( ?;)}{$1inputs$2}g;
'
# and a file that does so takes `inputs`
grep -rlE '\binputs\.' out/modules --include='*.nix' | while read -r f; do
  perl -0pi -e '
    next if /\A(?:\s*#[^\n]*\n)*\s*\{[^}]*\binputs\b[^}]*\}:/;
    s/\A((?:\s*#[^\n]*\n)*\s*)\{ self, /$1\{ self, inputs, /
      or s/\A((?:\s*#[^\n]*\n)*\s*)\{ self \}:/$1\{ inputs \}:/
      or s/\A((?:\s*#[^\n]*\n)*\s*)\{ lib, /$1\{ inputs, lib, /
      or s/\A((?:\s*#[^\n]*\n)*\s*)\{ \.\.\. \}:/$1\{ inputs, ... \}:/
      or warn "no `inputs` in the arguments of $ARGV\n";
  ' "$f"
done

# into the checkout, in place of what an earlier run put there
for d in modules/labs modules/users modules/fleet modules/infra secrets infra scripts; do
  mkdir -p "$to/$d"
  rsync -a --delete --exclude .terraform --exclude config.tf.json "out/$d/" "$to/$d/"
done
echo "fleet of $(git -C "$root" rev-parse --short "${2:-HEAD}") copied to $to"
