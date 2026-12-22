#!/usr/bin/env bash
# RUN-20261222-s1wbbv: the sample access model of model.nix, resolved in pure Nix and by the
# cedar CLI from the same model exported, compared over every (user, action, machine).
# Run from the repo root: nix develop -c notes/runs/RUN-20261222-s1wbbv/run.sh
set -euo pipefail
root=$(git rev-parse --show-toplevel)
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}
work=$(mktemp -d "${TMPDIR:-/tmp}/cedar-exp.XXXXXX")
trap 'rm -rf "$work"' EXIT
flake="(builtins.getFlake \"git+file://$root\")"
cedar=$(nix build --no-link --print-out-paths --impure --expr "$flake.inputs.nixpkgs.legacyPackages.\${builtins.currentSystem}.cedar")/bin/cedar
model="(import $here/model.nix { lib = $flake.inputs.nixpkgs.lib; })"
nix eval --impure --json --expr "$model.matrix" > "$work/matrix.json"
nix eval --impure --json --expr "$model.entities" > "$work/entities.json"
nix eval --impure --raw --expr "$model.policies" > "$work/policies.cedar"
nix eval --impure --raw --expr "$model.schema" > "$work/schema.cedarschema"
{
  echo "$("$cedar" --version) on $(uname -sm)"
  echo "--- policies exported from the Nix model"
  cat "$work/policies.cedar"
  echo "--- cedar validate"
  "$cedar" validate --schema "$work/schema.cedarschema" --policies "$work/policies.cedar" 2>&1 | tail -3
  echo "--- decisions"
  CEDAR=$cedar WORK=$work python3 - <<'PY'
import json, os, subprocess
w, cedar = os.environ["WORK"], os.environ["CEDAR"]
rows = json.load(open(f"{w}/matrix.json"))
bad, allow_nix, allow_cedar = [], 0, 0
for r in rows:
    p = subprocess.run([cedar, "authorize", "-p", f"{w}/policies.cedar", "--entities", f"{w}/entities.json",
                        "-s", f"{w}/schema.cedarschema", "-l", f'User::"{r["user"]}"',
                        "-a", f'Action::"{r["action"]}"', "-r", f'Machine::"{r["machine"]}"'],
                       capture_output=True, text=True)
    word = p.stdout.strip().split()[0] if p.stdout.strip() else "ERROR " + p.stderr.strip()[:120]
    c = word == "ALLOW"
    allow_nix += r["allow"]; allow_cedar += c
    if word not in ("ALLOW", "DENY") or c != r["allow"]:
        bad.append((r, word))
print(f"compared {len(rows)}  allowed by Nix {allow_nix}  allowed by cedar {allow_cedar}  mismatches {len(bad)}")
for r, word in bad:
    print("  MISMATCH", r, "cedar:", word)
only_forbid = [r for r in rows if r["user"] == "ngogober" and r["action"] == "login" and r["machine"] == "oppy"]
print("the forbid: ngogober login on oppy ->", "allow" if only_forbid[0]["allow"] else "deny", "(a member binding would permit it)")
print("ngogober containers on oppy ->", "allow" if [r for r in rows if r["user"] == "ngogober" and r["action"] == "containers" and r["machine"] == "oppy"][0]["allow"] else "deny")
PY
} 2>&1 | grep -v "^warning: Git tree" | tee "$out/result.txt"
