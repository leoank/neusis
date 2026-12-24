#!/usr/bin/env bash
# probe.sh on every machine that would run CI jobs (EXP-20261224-g96vxj), from rogue over ssh.
# On a spark it runs in the home's own shell, behind the swapped $HOME.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
rev=$(jq -r '.nodes[.nodes.root.inputs.nixpkgs].locked.rev' "$here/../../../flake.lock")
probe=$(base64 <"$here/probe.sh" | tr -d '\n')
on() {
  local h=$1 cmd="echo $probe | base64 -d | bash -s $rev"
  case $h in
    rogue) bash "$here/probe.sh" "$rev" ;;
    lgspark*) ssh -o BatchMode=yes -o ConnectTimeout=10 "$h" "~/.neusis/hosts/$h/bin/launcher -c '$cmd'" ;;
    *) ssh -o BatchMode=yes -o ConnectTimeout=10 "$h" "$cmd" ;;
  esac 2>&1 | sed "s/^/$h: /"
}
for h in ${HOSTS:-spirit curiosity lgspark1 lgspark4 lgspark5 rogue}; do on "$h" & done
wait
