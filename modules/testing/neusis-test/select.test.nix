# T2: which groups `neusis test --changed` picks (select.py), on a small tree in a git repository.
{ ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      checks.run-neusis-test-select =
        pkgs.runCommand "run-neusis-test-select"
          {
            nativeBuildInputs = [
              pkgs.git
              (pkgs.writers.writePython3Bin "neusis-test-select" { } (builtins.readFile ./select.py))
            ];
          }
          ''
            export HOME=$TMPDIR
            git config --global init.defaultBranch main
            git config --global user.name ci
            git config --global user.email ci@example.com
            mkdir repo && cd repo && git init -q
            put() { mkdir -p "$(dirname "$1")"; echo "''${2:-x}" > "$1"; }
            put flake.lock; put README.md; put docs/a.nix; put cli/main.go; put odd.toml
            put modules/mesh/mesh.nix; put modules/mesh/mesh.test.nix; put modules/mesh/admin.test.nix
            put modules/mesh-extra/mesh-extra.nix; put modules/mesh-extra/mesh-extra.test.nix
            put modules/uses/uses.nix "imports = [ self.systemModules.mesh ];"; put modules/uses/uses.test.nix
            put modules/near/near.nix "neusis.mesh-extra.enable"; put modules/near/near.test.nix
            put modules/testy/testy.nix; put modules/testy/testy.test.nix
            put modules/cli/cli.test.nix
            put modules/core/core.nix; put modules/core/rules.test.nix; put modules/core/other.test.nix
            put fleet/labs/one/box.nix "neusis.mesh.enable = true;"; put fleet/labs/one/box.test.nix
            put fleet/labs/two/far.nix; put fleet/labs/two/far.test.nix
            put fleet/users/al/al.nix; put fleet/users/al/al.test.nix
            put modules/desk/desk.nix; put modules/desk/desk.test.nix; put fleet/users/al/desk/desktop.nix "neusis.desk.enable = true;"
            git add . && git commit -q -m base

            expect() { # what, the groups in order
              neusis-test-select main > ../out
              got=$(cut -f1 ../out | paste -sd' ' -)
              [ "$got" = "$2" ] || { echo "FAIL: $1: got '$got', want '$2'"; cat ../out; exit 1; }
              echo "ok: $1"
              git reset -q --hard main; git clean -qfd
            }
            all="./testy/testy cli/cli core/other core/rules desk/desk labs/one/box labs/two/far mesh-extra/mesh-extra mesh/admin mesh/mesh near/near neusis-modules users/al/al uses/uses"

            expect "no change" ""
            put README.md y; put docs/a.nix y; expect "prose" ""
            put modules/mesh/admin.test.nix y; expect "a test file is its group" "core/rules mesh/admin neusis-modules"
            put modules/mesh/mesh.nix y
            expect "a capability: its groups and those that mention it" "core/rules labs/one/box mesh/admin mesh/mesh neusis-modules uses/uses"
            put modules/mesh-extra/mesh-extra.nix y
            expect "a longer name is another capability" "core/rules mesh-extra/mesh-extra near/near neusis-modules"
            put modules/desk/desk.nix y
            expect "a user's file without tests mentions it" "core/rules desk/desk labs/one/box labs/two/far neusis-modules users/al/al"
            put modules/mesh/README.md y
            expect "a capability's prose may be installed" "core/rules labs/one/box mesh/admin mesh/mesh neusis-modules uses/uses"
            put modules/mesh/_new.nix y; expect "an untracked file counts" "core/rules labs/one/box mesh/admin mesh/mesh neusis-modules uses/uses"
            put modules/testy/testy.nix y; expect "a group whose name starts with test" "./testy/testy core/rules neusis-modules"
            put fleet/labs/two/far.nix y; expect "the fleet's files reach the fleet" "core/rules labs/one/box labs/two/far neusis-modules users/al/al"
            put cli/main.go y; expect "the CLI's sources" "cli/cli core/rules neusis-modules"
            put modules/core/core.nix y; expect "core" "$all"
            put flake.lock y; expect "the lock" "$all"
            put odd.toml y; expect "a file no rule knows" "$all"
            git rm -q modules/uses/uses.nix modules/uses/uses.test.nix; put modules/mesh/mesh.nix y
            expect "a deleted test is not picked" "core/rules labs/one/box mesh/admin mesh/mesh neusis-modules"
            git checkout -q -b topic; put modules/near/near.nix y; git commit -qam topic
            expect "commits since the base" "core/rules near/near neusis-modules"
            touch $out
          '';
    };
}
