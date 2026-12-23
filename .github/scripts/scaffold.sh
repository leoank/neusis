#!/usr/bin/env bash
# What `neusis repo` writes, evaluated against the library in this checkout (its last commit, or
# the commit or tree given): a fleet of the style given with every `add`, its tests run and
# doctor's verdict read.
#
#   scaffold.sh dendritic|plain [<commit or tree>]
set -euo pipefail

style=${1:?usage: scaffold.sh dendritic|plain [<commit or tree>]}
root=$(git rev-parse --show-toplevel)
work=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$work"' EXIT

mkdir "$work/neusis"
git -C "$root" archive "${2:-HEAD}" | tar -x -C "$work/neusis"
neusis=$(nix build --no-link --print-out-paths "path:$work/neusis#neusis")/bin/neusis
export NEUSIS_OFFLINE=1 NEUSIS_CACHE_DIR=$work/cache NO_COLOR=1 # the templates of this commit
ssh-keygen -q -t ed25519 -N "" -C "" -f "$work/key"
key=$(cut -d' ' -f1,2 "$work/key.pub")

"$neusis" repo init "$work/fleet" --yes --style "$style" --darwin --lab home
cd "$work/fleet"
"$neusis" repo add user alice --yes --full-name "Alice Example" --ssh-key "$work/key.pub"
"$neusis" repo add machine box --yes --system x86_64-linux --host-pubkey "$key"
"$neusis" repo add machine mac --yes --system aarch64-darwin --primary-user alice --host-pubkey "$key"
"$neusis" repo add secrets --yes --master-identity "$work/key" --master-pubkey "$key"
"$neusis" repo add lab work --yes
"$neusis" repo add machine desk --yes --lab work --system aarch64-linux --host-pubkey "$key"
"$neusis" repo add user bob --yes --lab work --shell bash --ssh-key "$work/key.pub"
for type in system nixos darwin home; do
  "$neusis" repo add module "my-$type" --yes --type "$type" --description "the $type one"
done
"$neusis" repo add package greet --yes
# alice's home, as the comment in her file says
sed -i.bak 's|homes = { };|homes.box = [ { neusis.my-home.enable = true; } ];|' modules/users/alice/alice.nix
rm modules/users/alice/alice.nix.bak
git add .

"$root/.github/scripts/consumer.sh" "$PWD" "$work/neusis"
git add flake.lock
if [ "$style" = dendritic ]; then
  # flake.nix is what `nix run .#write-flake` would write
  system=$(nix eval --raw --impure --expr builtins.currentSystem)
  nix build --no-link "path:$PWD#checks.$system.check-flake-file"
fi
nix develop --command true
# nothing to say but the age of nixpkgs, which is this repository's own
"$neusis" repo doctor
"$neusis" repo doctor --json | jq -e '
  [.categories[].items[] | select(.status == "WARN" or .status == "FAIL")
    | select(.title | test("^nixpkgs is [0-9]+ days old$") | not)] == []' >/dev/null
