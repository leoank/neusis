#!/usr/bin/env bash
# Move the five release-pinned inputs of neusis to 26.11 or to unstable in a scratch clone and
# see what evaluates. Never touches this checkout. Steps after `prepare` are independent.
# Usage: run.sh <base|r2611|unstable> prepare | eval <attr> | t0 | unblock | plan <attr>        (WORK=scratch dir)
set -euo pipefail
variant=$1 step=$2
base=${BASE:-9f05aca}
work=${WORK:?a scratch directory}
dir=$work/$variant
case $step in
prepare)
  git clone -q --shared . "$dir"
  cd "$dir"
  git checkout -q --detach "$base"
  case $variant in
  base) exit 0 ;;
  r2611) sub='s#nixos-26\.05#nixos-26.11#; s#nix-darwin-26\.05#nix-darwin-26.11#; s#release-26\.05#release-26.11#' ;;
  unstable) sub='s#nixpkgs/nixos-26\.05#nixpkgs/nixos-unstable#; s#nix-darwin/nix-darwin-26\.05#nix-darwin/master#; s#home-manager/release-26\.05#home-manager/master#; s#stylix/release-26\.05#stylix/master#; s#nixvim/nixos-26\.05#nixvim/main#' ;;
  esac
  grep -rlE '(nixos|nix-darwin|release)-26\.05"' flake.nix modules --include='*.nix' | grep -v /tests/ | xargs sed -i -E "/url = |\.url = /{$sub}"
  nix flake update nixpkgs darwin home-manager stylix nixvim 2>&1 | grep -E '^•|→|error' || true
  git diff --stat
  ;;
eval)
  cd "$dir"
  s=$(date +%s)
  if nix eval --raw ".#$3.drvPath" >"$work/$variant.${3//[^a-zA-Z0-9]/_}.log" 2>&1; then ok=true; else ok=false; fi
  log=$work/$variant.${3//[^a-zA-Z0-9]/_}.log
  echo "===RESULT=== {\"variant\": \"$variant\", \"attr\": \"$3\", \"ok\": $ok, \"warnings\": $(grep -c 'warning:' "$log" || true), \"seconds\": $(($(date +%s) - s))}"
  $ok || grep -E 'error:' "$log" | tail -3
  ;;
unblock)  # clear the hard errors the evals hit, to see what is behind them
  cd "$dir"
  sed -i '/boot\.initrd\.systemd\.enable = true;/d' modules/machines/curiosity.nix
  sed -i -E 's/^( *)zotero$/\1# zotero/' modules/users/ank/_packages.nix
  sed -i -E 's/styleset-name = "terminal";/styleset-name = pkgs.lib.mkForce "terminal";/' modules/users/ank/mail/mail.nix
  # unstable only: home-manager master no longer sets socket_path
  sed -i 's/settings\.daemon\.socket_path}/(settings.daemon.socket_path or "unset")}/; s/config\.programs\.atuin\.(settings/(config.programs.atuin.settings/' modules/homeModules/supercharged-shell/atuin.nix
  git diff --stat -- modules/machines/curiosity.nix modules/users/ank modules/homeModules
  ;;
plan)  # evaluate, then count what the substituters lack
  cd "$dir"
  log=$work/$variant.plan.${3//[^a-zA-Z0-9]/_}.log
  nix build --dry-run ".#$3" >"$log" 2>&1 && ok=true || ok=false
  built=$(sed -n '/will be built/,/will be fetched/p' "$log" | grep -c '\.drv$' || true)
  echo "===RESULT=== {\"variant\": \"$variant\", \"plan\": \"$3\", \"ok\": $ok, \"to_build\": $built, \"fetch\": \"$(grep -o 'paths will be fetched.*' "$log" | head -1)\"}"
  $ok || grep -A6 -E 'error:$|error: R|Failed assertions' "$log" | tail -8
  ;;
t0)
  cd "$dir"
  nix run .#neusis-test >"$work/$variant.t0.log" 2>&1 && ok=true || ok=false
  echo "===RESULT=== {\"variant\": \"$variant\", \"attr\": \"t0\", \"ok\": $ok, \"summary\": \"$(grep -E 'successful' "$work/$variant.t0.log" | tail -1)\"}"
  grep -E '^(❌|☢)' "$work/$variant.t0.log" || true
  ;;
esac
