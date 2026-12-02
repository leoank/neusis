#!/usr/bin/env bash
# Runs ON lgspark1 (copied there by run.sh). For each proot variant: a fresh store under
# /ssd/kumar/proot-exp/store-<variant> bound to /nix, the static nix inside proot, and the
# tests of EXP-20261202-jvnbjz. Writes results.tsv and one log per test into $E/out.
set -uo pipefail
E=/ssd/kumar/proot-exp
NIX=$E/bin/nix
NP=github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010   # the test flakes' nixpkgs
variants=("$@"); [ ${#variants[@]} -eq 0 ] && variants=(5_4 5_4-noseccomp 5_5 termux)
out=$E/out; mkdir -p "$out"
tsv=$out/results.tsv; [ -f "$tsv" ] || printf 'variant\ttest\tstatus\tseconds\n' >"$tsv"

proot_of() { case "$1" in 5_4*) echo "$E/bin/5_4/proot";; *) echo "$E/bin/$1/bin/proot";; esac; }

for v in "${variants[@]}"; do
  R=$E/store-$v; chmod -R u+w "$R" 2>/dev/null; rm -rf "$R"; mkdir -p "$R/cache" "$R/etc" "$R/store" "$R/var/nix"
  P=$(proot_of "$v")
  [ "${v#*-}" = noseccomp ] && export PROOT_NO_SECCOMP=1 || unset PROOT_NO_SECCOMP
  export XDG_CACHE_HOME=$R/cache NIX_USER_CONF_FILES=$R/etc/nix.conf
  export NIX_CONFIG=$'experimental-features = nix-command flakes\nsandbox = false\nmax-jobs = auto\naccept-flake-config = false\nstore = local'
  # store = local and a store dir that exists: otherwise nix (2.35) sees no writable /nix and
  # silently falls back to a chroot store in ~/.local/share/nix/root, i.e. on NFS
  export PROOT_TMP_DIR=$R
  # every command runs inside proot with the variant's store at /nix
  in_proot=("$P" -b "$R:/nix")   # an array, not a function: timeout runs only real commands
  t() { # t <name> <cmd...>: run, time, record
    local name=$1; shift; local log=$out/$v.$name.log s=$SECONDS
    if timeout 3600 "$@" >"$log" 2>&1; then st=ok; else st="fail($?)"; fi
    printf '%s\t%s\t%s\t%s\n' "$v" "$name" "$st" $((SECONDS - s)) | tee -a "$tsv"
  }
  echo "== $v: $("$P" --version 2>&1 | grep -m1 -E '[0-9]+\.[0-9]+')" | tee "$out/$v.version.log"

  t hello        "${in_proot[@]}" "$NIX" shell "$NP#hello" -c hello
  t test-x       "${in_proot[@]}" "$NIX" shell "$NP#bash" "$NP#coreutils" -c bash -c \
                   'p=$(readlink -f "$(command -v ls)"); stat -c "%A %n" "$p"; test -x "$p" && [ -x "$p" ] && echo "test -x: OK"'
  t file-magic   "${in_proot[@]}" "$NIX" shell "$NP#file" -c sh -c 'file /bin/sh | tee /dev/stderr | grep -qv "cannot open"'
  t pydev        "${in_proot[@]}" "$NIX" develop "path:$E/flakes/pydev-test" -c python -c \
                   'import numpy, scipy, pandas, matplotlib; print("numpy", numpy.__version__)'
  t hm-build     "${in_proot[@]}" "$NIX" build --no-link --print-out-paths \
                   "path:$E/flakes/hm-test#homeConfigurations.test.activationPackage"
  t hello-rebuild "${in_proot[@]}" "$NIX" build --no-link --rebuild "$NP#hello"
  printf '%s\tstore-size\t%s\t-\n' "$v" "$(du -sh "$R/store" 2>/dev/null | cut -f1)" | tee -a "$tsv"
done
touch "$out/DONE"
