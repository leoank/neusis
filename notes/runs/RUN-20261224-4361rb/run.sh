#!/usr/bin/env bash
# The lab's oppy beside examples/lab-server with oppy's site data: a fixed list of values
# (values.nix), equal or not. Evaluates only. Nothing of the site is printed: see `redact`.
#
#   run.sh [<directory with an earlier lab.json>]     from the repo's root; writes result.md here
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(git rev-parse --show-toplevel)
work=$(cd "${1:-$(mktemp -d)}" && pwd -P)

if [ ! -e "$work/lab.json" ]; then
  gh repo clone carpenter-shen-lab/neusis "$work/lab" -- -q
  git -C "$work/lab" checkout -q ea49d15
  nix eval --json "$work/lab#nixosConfigurations.oppy.config" --apply "$(cat "$here/values.nix")" >"$work/lab.json.part"
  mv -f "$work/lab.json.part" "$work/lab.json"
fi

rm -rf "$work/neusis" "$work/example"
mkdir "$work/neusis"
git -C "$root" archive "$(git -C "$root" write-tree)" | tar -x -C "$work/neusis"
cp -R "$work/neusis/examples/lab-server" "$work/example"
python3 "$here/site.py" "$work/lab.json" >"$work/example/modules/site.nix"

cd "$work/example"
overrides=(--override-input neusis "path:$work/neusis")
for input in nixpkgs home-manager flake-parts; do
  overrides+=(--override-input "$input" "$(jq -r --arg i "$input" \
    '.nodes[.nodes.root.inputs[$i]].locked | "github:\(.owner)/\(.repo)/\(.rev)"' "$work/neusis/flake.lock")")
done
nix flake lock "${overrides[@]}" 2>/dev/null
nix eval --json .#nixosConfigurations.oppy.config --apply "$(cat "$here/values.nix")" >"$work/ours.json"

python3 "$here/compare.py" "$work/lab.json" "$work/ours.json" | tee "$here/result.md"
