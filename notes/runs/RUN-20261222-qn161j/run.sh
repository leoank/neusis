#!/usr/bin/env bash
# RUN-20261222-qn161j: three changes to HEAD (docs only, a module file moved, a real one) compared
# with HEAD by oracle.py. Eval and instantiation only, no build.
# Run from the repo root: nix develop -c notes/runs/RUN-20261222-qn161j/run.sh
set -euo pipefail
root=$(git rev-parse --show-toplevel)
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}
work=$(mktemp -d "${TMPDIR:-/tmp}/oracle-exp.XXXXXX")
trap 'rm -rf "$work"' EXIT
export_head() { mkdir -p "$1" && git -C "$root" archive HEAD | tar -x -C "$1"; }

export_head "$work/base"

export_head "$work/docs"
echo "A line that changes nothing." >> "$work/docs/docs/overview.md"

export_head "$work/move"
mv -f "$work/move/modules/features/agnostic/remote-access.nix" "$work/move/modules/features/remote-access.nix"

export_head "$work/real"
python3 - "$work/real/modules/machines/ghost001.nix" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
new = s.replace('system.stateVersion = "26.05";', 'environment.systemPackages = [ pkgs.hello ];\n        system.stateVersion = "26.05";')
assert new != s
open(p, "w").write(new)
PY

{
  echo "commit $(git -C "$root" rev-parse HEAD)  nix $(nix --version)  host $(hostname -s)"
  for v in docs move real; do
    echo; echo "===== base vs $v"
    s=$(date +%s)
    python3 "$here/oracle.py" "$work/base" "$work/$v" --cache "$work/cache" "$@" || echo "(oracle exit $?)"
    echo "wall $(( $(date +%s) - s )) s"
  done
} 2>&1 | tee "$out/result.txt"
