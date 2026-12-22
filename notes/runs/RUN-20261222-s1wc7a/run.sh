#!/usr/bin/env bash
# RUN-20261222-s1wc7a: does carpenter-shen-lab/neusis evaluate oppy from this machine at its own
# lock, without building? The repo is cloned with gh (its own credentials), so no token goes to nix.
# Run from the repo root: nix develop -c notes/runs/RUN-20261222-s1wc7a/run.sh
set -uo pipefail
out=${YAJNA_RUN_DIR:-$(cd "$(dirname "$0")" && pwd)}
work=$(mktemp -d "${TMPDIR:-/tmp}/lab-eval.XXXXXX")
trap 'rm -rf "$work"' EXIT
{
  gh repo view carpenter-shen-lab/neusis --json isPrivate,pushedAt --jq '"repo private=\(.isPrivate) pushed=\(.pushedAt)"'
  gh repo clone carpenter-shen-lab/neusis "$work/lab" -- --depth 1 -q || { echo "clone failed"; exit 0; }
  echo "commit $(git -C "$work/lab" rev-parse HEAD)  host $(hostname -s)  $(nix --version)"
  echo "hosts: $(timeout 600 nix eval --json "git+file://$work/lab#nixosConfigurations" --apply builtins.attrNames 2>"$work/err" || echo "ERROR $(grep -m1 -A3 'error:' "$work/err" | tr '\n' ' ' | cut -c1-400)")"
  s=$(date +%s)
  if drv=$(timeout 1500 nix eval --raw "git+file://$work/lab#nixosConfigurations.oppy.config.system.build.toplevel.drvPath" 2>"$work/err"); then
    echo "oppy toplevel $drv ($(( $(date +%s) - s )) s)"
    timeout 900 nix eval --json "git+file://$work/lab#nixosConfigurations.oppy.config" --apply 'c: {
      release = c.system.nixos.release;
      kernelModules = c.boot.kernelModules;
      kernelParams = c.boot.kernelParams;
      zfsPools = builtins.attrNames (c.disko.devices.zpool or { });
      groups = builtins.length (builtins.attrNames c.users.groups);
      users = builtins.length (builtins.attrNames (builtins.removeAttrs c.users.users [ "root" ]));
      firewall = c.networking.firewall.enable;
      nvidia = c.hardware.nvidia.package.version or null;
    }' 2>"$work/err" || echo "values: ERROR $(grep -m1 -A3 'error:' "$work/err" | tr '\n' ' ' | cut -c1-400)"
  else
    echo "oppy toplevel: ERROR after $(( $(date +%s) - s )) s: $(grep -m1 -A4 'error:' "$work/err" | tr '\n' ' ' | cut -c1-600)"
  fi
} 2>&1 | tee "$out/result.txt"
