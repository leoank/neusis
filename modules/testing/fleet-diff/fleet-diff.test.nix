# T2: fleet-diff (modules/testing/fleet-diff/) on a made-up fleet of bare derivations, in a
# store of its own inside the build sandbox. The first three cases are those of
# RUN-20261222-qn161j (a docs-only change, a moved module file, a real change); the rest are
# the promoted tool's own: a root in one tree only, --expect, WORKTREE.
{ ... }:
{
  perSystem =
    {
      pkgs,
      config,
      system,
      ...
    }:
    {
      checks.fleet-diff-cases =
        pkgs.runCommand "fleet-diff-cases"
          {
            nativeBuildInputs = [
              config.packages.fleet-diff
              pkgs.git
              pkgs.nix
            ];
            # `tool` is inside `packages`, `packages` inside host's system. `a` and `b` each have a
            # `cfg` of their own, which holds the tool too.
            fleet = ''
              { outputs = { self }: let
                  drv = name: script: derivation {
                    inherit name script; system = "${system}"; builder = "/bin/sh"; args = [ "-c" script ];
                  };
                  value = import ./modules/value.nix;
                  tool = drv "tool" "echo ''${value} > $out";
                  packages = drv "system-path" "echo ''${tool} > $out";
                  cfg = text: drv "cfg" "echo ''${tool} ''${text} > $out";
                  host = drv "host" "echo ''${packages} ''${cfg "a"} > $out";
                  # what a buildEnv's derivation looks like, down to the lists that have an order
                  env = derivation {
                    __structuredAttrs = true;
                    name = "env"; system = "${system}"; builder = "/bin/sh"; args = [ "-c" "exit 1" ];
                    pathsToLink = [ "/" ];
                    chosenOutputs = map (p: { paths = [ p ]; priority = 5; }) (import ./modules/env.nix);
                  };
                in {
                  packages.${system}.env = env;
                  nixosConfigurations.a.config.system.build.toplevel = host;
                  nixosConfigurations.b.config.system.build.toplevel = drv "other" "echo b ''${cfg "b"} > $out";
                  homeConfigurations."u@a".activationPackage = drv "home" "echo ''${tool} > $out";
                  packages.${system}.tool = tool;
                  checks.${system}.unit = drv "unit" "echo ''${value} > $out";
                };
              }
            '';
            passAsFile = [ "fleet" ];
          }
          ''
            set -euo pipefail
            export HOME=$TMPDIR/home NIX_REMOTE="local?root=$TMPDIR/nix" FLEET_DIFF_STORE_ROOT=$TMPDIR/nix NIX_CONFIG="substituters ="
            mkdir -p "$HOME"
            git config --global user.name "Test User"
            git config --global user.email "test@example.com"
            git config --global init.defaultBranch main

            # run <expected exit status> <args…>: its output is in $TMPDIR/log
            # (one evaluation at a time: two would race to set up the store of their own)
            run() {
              local want=$1 got=0; shift
              fleet-diff --cache "$TMPDIR/cache" --jobs 1 "$@" > "$TMPDIR/log" 2>&1 || got=$?
              echo "== fleet-diff $* -> $got"; cat "$TMPDIR/log"
              test "$got" = "$want"
            }
            has() { grep -qF -- "$1" "$TMPDIR/log" || { echo "missing: $1"; exit 1; }; }
            hasnt() { ! grep -qF -- "$1" "$TMPDIR/log" || { echo "unwanted: $1"; exit 1; }; }
            variant() { rm -rf "$TMPDIR/$1"; cp -r "$TMPDIR/base" "$TMPDIR/$1"; }

            mkdir -p "$TMPDIR/base/modules" "$TMPDIR/base/docs"
            cp "$fleetPath" "$TMPDIR/base/flake.nix"
            echo '"one"' > "$TMPDIR/base/modules/value.nix"
            echo data > "$TMPDIR/base/modules/data"
            # each with a nix-support/, which a buildEnv leaves out
            for p in one/one two/two clash/two; do
              d=$TMPDIR/base/pkgs/''${p%/*}; mkdir -p "$d/bin" "$d/nix-support"
              echo "$p" > "$d/bin/''${p#*/}"; echo "$p" > "$d/nix-support/propagated-build-inputs"
            done
            echo '[ "''${../pkgs/one}" "''${../pkgs/two}" "''${../pkgs/one}" "''${../pkgs/clash}" ]' > "$TMPDIR/base/modules/env.nix"
            cd "$TMPDIR"

            # 1. A docs-only change: every root equal.
            variant docs; echo "A line that changes nothing." > docs/docs/overview.md
            run 0 base docs
            has "OK: 5 of 5 roots equal"

            # 2. A moved module file: every root equal.
            variant move; mkdir move/modules/sub; mv move/modules/value.nix move/modules/sub/
            sed -i 's,modules/value.nix,modules/sub/value.nix,' move/flake.nix
            run 0 base move
            has "OK: 5 of 5 roots equal"

            # 3. A real change is caught, and named where it is, not in what depends on it.
            variant real; echo '"two"' > real/modules/value.nix
            run 1 base real
            has "DIFFERENT  nixos-a"
            has "DIFFERENT  home-u@a"
            has "DIFFERENT  pkg-${system}-tool"
            has "changed in themselves: 1 derivation(s), 1 not expected"
            has "--- tool"

            # 3b. What holds the source path differs with the tree, whatever changed in it: a file
            #     read through it is never compared by name only.
            sed 's,echo ''${packages},cat ''${self}/modules/data ''${packages},' base/flake.nix > flake.self
            variant self1; cp flake.self self1/flake.nix
            variant self2; cp flake.self self2/flake.nix; echo other > self2/modules/data
            run 0 self1 self1
            run 1 self1 self2
            has "DIFFERENT  nixos-a"

            # 4. A root in one tree only is a failure unless it is named.
            variant gone; sed -i '/nixosConfigurations.b/d' gone/flake.nix
            run 1 base gone
            has "ONLY IN A  nixos-b"
            run 0 base gone --allow-missing nixos-b
            run 1 gone base
            has "ONLY IN B  nixos-b"

            # 5. --expect: the named derivation may differ, nothing else may.
            echo "tool  # renamed on purpose" > expected
            run 0 base real --expect expected
            sed -i 's/echo b/echo c/' real/flake.nix
            run 1 base real --expect expected
            has "changed in themselves: 2 derivation(s), 1 not expected"
            has "--- other"
            has "--- tool"
            printf 'tool\noth*\nnothing\n' > expected
            run 0 base real --expect expected
            has "expected, but did not change: nothing"

            # 5b. Two systems that swap a part of one name, beside an expected change that makes
            #     every such part differ: the swap is not lost among them.
            variant swap; echo '"two"' > swap/modules/value.nix
            sed -i 's/cfg "a"/cfg "X"/; s/cfg "b"/cfg "a"/; s/cfg "X"/cfg "b"/' swap/flake.nix
            echo tool > expected
            run 1 base swap --expect expected
            has "--- cfg"

            # 5c. --allow-reorder: packages that share no file may change places, two that both have
            #     bin/two may not, and a changed list is no reorder.
            variant order
            echo '[ "''${../pkgs/two}" "''${../pkgs/one}" "''${../pkgs/one}" "''${../pkgs/clash}" ]' > order/modules/env.nix
            run 1 base order
            run 0 base order --allow-reorder
            has "REORDERED env"
            echo '[ "''${../pkgs/one}" "''${../pkgs/clash}" "''${../pkgs/two}" "''${../pkgs/one}" ]' > order/modules/env.nix
            run 1 base order --allow-reorder
            has "changed places and both have /bin/two"
            echo '[ "''${../pkgs/two}" "''${../pkgs/one}" ]' > order/modules/env.nix
            run 1 base order --allow-reorder

            # 6. --checks adds the checks.
            run 1 base real --checks --only check
            has "DIFFERENT  check-${system}-unit"

            # 7. WORKTREE: uncommitted edits count, a file git does not know is refused, and a
            #    submodule's entry is an empty directory.
            git init -q sub; git -C sub commit -q --allow-empty -m sub
            cp -r base repo; cd repo; git init -q
            git -c protocol.file.allow=always submodule --quiet add "$TMPDIR/sub" vendored
            git add . ; git commit -q -m base
            run 0 HEAD WORKTREE
            mkdir cli; touch modules/new.nix cli/new.go docs/new.md
            run 2 HEAD WORKTREE
            has "modules/new.nix"
            has "cli/new.go"
            hasnt "docs/new.md"
            git add -N modules/new.nix cli/new.go
            echo '"three"' > modules/value.nix
            run 1 HEAD WORKTREE
            has "--- tool"

            touch "$out"
          '';
    };
}
