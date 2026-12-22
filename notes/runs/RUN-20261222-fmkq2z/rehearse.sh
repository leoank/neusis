#!/usr/bin/env bash
# Rehearse move-pins-branch.sh against a throwaway local remote: first move, a human fix
# pushed to the branch, a lock bump on main, the retry, the landing. Pushes nothing upstream.
# Usage: WORK=scratch rehearse.sh     (from the repo root)
set -euo pipefail
base=9f05aca   # the last commit on 26.05
scripts=$PWD/.github/scripts
rm -rf "$WORK/remote.git" "$WORK/sim" "$WORK/o1" "$WORK/o2"
git clone -q --bare --shared . "$WORK/remote.git"
git -C "$WORK/remote.git" update-ref refs/heads/main "$base"
git clone -q -b main "$WORK/remote.git" "$WORK/sim"
cd "$WORK/sim"
git config user.name t; git config user.email t@example.org; git config commit.gpgsign false
cp "$scripts"/move-pins*.sh .github/scripts/
git add .github; git diff --cached --quiet || git commit -qm scripts
git push -q origin HEAD:main
move() { GITHUB_OUTPUT=$1 .github/scripts/move-pins-branch.sh releases 2>"$1.err" || { tail "$1.err"; exit 1; }; }
echo "1. first move"; move "$WORK/o1"; one=$(cut -d= -f2 "$WORK/o1")
echo "2. a human fix on the branch"
git fetch -q; git checkout -q -B fix "$one"
sed -i '/boot.initrd.systemd.enable = true;/d' modules/machines/curiosity.nix
git commit -qam "human fix"; git push -q origin HEAD:auto/pins-releases
echo "3. main gets a lock bump"
git checkout -q main; nix flake update brew-api homebrew-cask 2>/dev/null
git diff --quiet || git commit -qam "lock bump"; git push -q origin HEAD:main
echo "4. retry"; move "$WORK/o2" >/dev/null; two=$(cut -d= -f2 "$WORK/o2")
git log --oneline --graph -6 "$two" | cut -c1-90
fix=$(git show "$two:modules/machines/curiosity.nix" | grep -c 'initrd.systemd.enable' || true)
old=$(git show "$two:flake.lock" | grep -c '"ref": ".*26\.05"' || true)
lock() { git show "$1:flake.lock" | jq -r '.nodes."homebrew-cask".locked.rev'; }
[ "$(lock main)" = "$(lock "$two")" ] && bump=true || bump=false
echo "5. land"; git checkout -q main; git merge -q --no-edit "$two"
left=$(.github/scripts/move-pins.sh releases)
again=$(move "$WORK/o3")
echo "===RESULT=== {\"fix_kept\": $([ "$fix" = 0 ] && echo true || echo false), \"old_refs_in_lock\": $old, \"main_bump_kept\": $bump, \"nothing_left\": $([ -z "$left" ] && echo true || echo false), \"after_landing\": \"$again\"}"
