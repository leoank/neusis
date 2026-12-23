# Test harness for neusis (see docs/testing.md).
#
# Provides three things:
#
#   * `perSystem.tests` — an attrset of nix-unit test cases, transposed
#     to `flake.tests.<system>` so `nix-unit --flake .#tests.<system>`
#     finds it. Test files under modules/tests/ write into it.
#   * `flake.neusis.lib.tests` — eval helpers (`evalHm`, `evalDarwin`,
#     `evalNixos`, …) and the shared fixtures under ./_fixtures.
#   * `packages.neusis-test` — `nix run .#neusis-test [args]` runs
#     nix-unit against the current system's tests, in $NEUSIS_TEST_JOBS
#     parallel shards (default 3).
#
# Tests receive `testPkgs`: the perSystem `pkgs` with neusis's overlays
# applied once per system, so `pkgs.unstable` / `pkgs.inputs.*` resolve
# the way they do on real hosts.
{
  self,
  inputs,
  lib,
  flake-parts-lib,
  ...
}:
let
  fixtures = import ./_fixtures {
    inherit
      self
      lib
      inputs
      evalFleet
      ;
  };

  # A consumer's flake, `flake.neusis` as given, evaluated through `flakeModules.default` with
  # neusis's own pins: its outputs, `neusis` among them. Its `self` is itself, as a real
  # flake's is.
  evalFleet =
    neusis:
    let
      flake =
        (inputs.flake-parts.lib.evalFlakeModule
          {
            self = me;
            inputs = inputs // {
              self = me;
            };
          }
          {
            imports = [ self.flakeModules.default ];
            systems = [
              "x86_64-linux"
              "aarch64-linux"
              "aarch64-darwin"
            ];
            flake = { inherit neusis; };
          }
        ).config.flake;
      me = flake // {
        inherit inputs;
        outPath = "/consumer";
        rev = "the-consumers-commit";
        _type = "flake";
      };
    in
    me;
in
{
  options.perSystem = flake-parts-lib.mkPerSystemOption {
    options.tests = lib.mkOption {
      type = lib.types.lazyAttrsOf (lib.types.lazyAttrsOf lib.types.raw);
      default = { };
      description = ''
        nix-unit test cases for this system, grouped one attrset per test
        file: `tests.<group>.test-<what> = { expr; expected; }` or
        `{ expr; expectedError = { type; msg; }; }`. nix-unit only runs
        attributes whose name starts with `test` and silently ignores the
        rest, so a misnamed test throws here instead of vanishing.
        Published as `flake.tests.<system>`.
      '';
      apply = lib.mapAttrs (
        group:
        lib.mapAttrs (
          name: test:
          if lib.hasPrefix "test" name then
            test
          else
            throw "tests.${group}.${name}: nix-unit test names must start with `test`"
        )
      );
    };
  };

  config = {
    transposition.tests = { };

    flake.neusis.lib.tests = {
      inherit fixtures evalFleet;

      # The config of a machine of the fixture fleet, built as the builders do.
      evalMachine =
        name: (fixtures.fleet.nixosConfigurations // fixtures.fleet.darwinConfigurations).${name}.config;

      # home-manager config for the `alice` fixture with the given
      # modules. `pkgs` should be `testPkgs`.
      evalHm =
        { pkgs, modules }:
        (inputs.home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          modules = [ fixtures.hmBase ] ++ modules;
        }).config;

      # nix-darwin config with the minimal fixture base.
      evalDarwin =
        {
          modules,
          system ? "aarch64-darwin",
        }:
        (inputs.darwin.lib.darwinSystem {
          inherit system;
          modules = [ fixtures.darwinBase ] ++ modules;
        }).config;

      # NixOS config with the minimal fixture base. Pure eval, so this
      # works from a Darwin host too.
      evalNixos =
        {
          modules,
          system ? "x86_64-linux",
        }:
        (inputs.nixpkgs.lib.nixosSystem {
          modules = [
            fixtures.nixosBase
            { nixpkgs.hostPlatform = system; }
          ]
          ++ modules;
        }).config;

      # Messages of every failing `assertions` entry; `[ ]` when all hold.
      failedAssertions = cfg: map (a: a.message) (lib.filter (a: !a.assertion) cfg.assertions);

      # Sorted unique package names of a package list.
      pkgNames = pkgs: lib.sort lib.lessThan (lib.unique (map lib.getName pkgs));

      hasPkg = name: pkgs: lib.any (p: lib.getName p == name) pkgs;

      # The builders build-client seeds the runtime file with (`/etc/nix/builders.default`,
      # nix's machines format) as `{ hostName; sshKey; }`, in order; `[ ]` when there is none.
      seededBuilders =
        cfg:
        map
          (
            l:
            let
              f = lib.filter (x: x != "") (lib.splitString " " l);
            in
            {
              hostName = lib.last (lib.splitString "@" (builtins.head f));
              sshKey = builtins.elemAt f 2;
            }
          )
          (
            lib.filter (l: l != "") (
              lib.splitString "\n" (cfg.environment.etc."nix/builders.default".text or "")
            )
          );

      # T3: a NixOS VM test (Linux `pkgs` only).
      # Everything in `args` goes to `pkgs.testers.runNixOSTest`.
      mkVmTest =
        pkgs: { name, ... }@args: pkgs.testers.runNixOSTest (args // { name = "neusis-${name}"; });
    };

    perSystem =
      { pkgs, system, ... }:
      {
        _module.args.testPkgs = pkgs.appendOverlays (builtins.attrValues self.overlays);

        packages.neusis-test = pkgs.writeShellApplication {
          name = "neusis-test";
          runtimeInputs = [
            pkgs.nix-unit
            pkgs.git
          ];
          text = ''
            # Run neusis's nix-unit suite for this system — or for
            # $NEUSIS_TEST_SYSTEM, which lets a Linux CI runner evaluate the
            # Darwin test set (pure eval, nothing is built). Extra args go
            # to nix-unit.
            #
            # nix-unit evaluates on one core, so the groups are split over
            # $NEUSIS_TEST_JOBS processes (default 3) run in parallel, dealt
            # round-robin in attribute order: 3 ran the suite 2.9x faster on
            # rogue, 4 were slower than 3 (EXP-20261210-139qnt).
            # NEUSIS_TEST_JOBS=1 runs it as one process, streaming results.
            sys="''${NEUSIS_TEST_SYSTEM:-${system}}"
            jobs="''${NEUSIS_TEST_JOBS:-3}"

            # nix-unit evaluates on a thread with the default stack and
            # segfaults on deep derivations (texliveFull); raise the
            # stack to the hard limit like `nix` itself does.
            ulimit -s "$(ulimit -Hs)" 2>/dev/null || true

            # nix-unit wants somewhere to park GC roots; give it a scratch dir.
            roots=$(mktemp -d)
            trap 'rm -rf "$roots"' EXIT

            # nix-unit links the evaluator only, so it does not know the
            # daemon-side settings nix-darwin writes to /etc/nix/nix.conf
            # (allowed-users, trusted-users) and warns about each. Those
            # warnings are noise for a pure-eval run; drop just them.
            quiet() {
              grep -v --line-buffered -e "warning: unknown setting 'allowed-users'" \
                                      -e "warning: unknown setting 'trusted-users'" || true
            }

            if [ "$jobs" -le 1 ]; then
              status=0
              nix-unit --gc-roots-dir "$roots" --flake ".#tests.$sys" "$@" \
                2> >(quiet >&2) \
                || status=$?
              wait
              exit "$status"
            fi

            # The same flake `.#` names (a git tree with its uncommitted changes),
            # read by each shard through getFlake.
            if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
              flake="git+file://$(git rev-parse --show-toplevel)"
            else
              flake="path:$PWD"
            fi
            read -r -a groups <<< "$(nix eval --raw ".#tests.$sys" \
              --apply 'ts: builtins.concatStringsSep " " (builtins.attrNames ts)' 2> >(quiet >&2))"

            pids=()
            for ((i = 0; i < jobs; i++)); do
              mine=""
              for ((g = i; g < ''${#groups[@]}; g += jobs)); do
                mine+=" \"''${groups[g]}\""
              done
              expr="let t = (builtins.getFlake \"$flake\").tests.$sys; in
                builtins.listToAttrs (map (g: { name = g; value = t.\''${g}; }) [$mine ])"
              nix-unit --gc-roots-dir "$roots" --impure --expr "$expr" "$@" \
                > "$roots/shard-$i.log" 2>&1 &
              pids+=("$!")
            done

            status=0
            passed=0
            total=0
            for ((i = 0; i < jobs; i++)); do
              wait "''${pids[i]}" || status=1
              quiet < "$roots/shard-$i.log" | grep -v -e "successful$" -e "^$" || true
              if read -r p n < <(grep -oE "[0-9]+/[0-9]+ successful" "$roots/shard-$i.log" | tr / ' '); then
                passed=$((passed + p))
                total=$((total + ''${n% *}))
              else
                status=1
              fi
            done
            echo
            if [ "$status" -eq 0 ]; then
              echo "🎉 $passed/$total successful ($jobs shards)"
            else
              echo "😢 $passed/$total successful ($jobs shards)"
            fi
            exit "$status"
          '';
        };
      };
  };
}
