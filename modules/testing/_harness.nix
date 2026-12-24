# The test harness (ADR-0051, docs/testing.md).
#
#   * `tests`: a test file is a flake-parts module that sets this option to its cases, an
#     attrset or a function of the test context:
#
#       # modules/tailscale/tailscale.test.nix, the group "tailscale/tailscale"
#       { self, ... }:
#       {
#         tests = { t, pkgs, lib, ... }: {
#           test-enabled-runs-the-daemon = {
#             expr = (t.eval.nixos { modules = [ … ]; }).services.tailscale.enable;
#             expected = true;
#           };
#         };
#       }
#
#     The group is the file's path under its import root, without `.test.nix`: the option keeps
#     each definition with its file. Published as `flake.tests.<system>`, which nix-unit reads.
#   * the group `neusis-modules`, with no case written: what the flake lists in
#     `flake.neusis.modules` changes nothing until it is enabled.
#   * the context: `t` (the helpers below), one `pkgs` with the flake's overlays, `lib`,
#     `system`, and the perSystem `config`.
#   * `packages.neusis-test`: `neusis test`, or `nix run .#neusis-test`: nix-unit over the groups in
#     parallel shards, all or those a path or a change selects, and the checks (neusis-test/).
#
# `neusis` is the library's flake, `self` and `inputs` those of the flake under test: a consumer
# that imports `flakeModules.testing` has its own cases run on its own pins, with the library's
# fixtures and helpers.
{ neusis }:
{
  self,
  inputs,
  lib,
  config,
  flake-parts-lib,
  ...
}:
let
  # A consumer's flake with `flake.neusis` as given, evaluated through `flakeModules.default`
  # with this flake's pins: its outputs, `neusis` among them. Its `self` is itself, as a real
  # flake's is.
  evalFleet =
    data:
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
            imports = [ neusis.flakeModules.default ];
            systems = [
              "x86_64-linux"
              "aarch64-linux"
              "aarch64-darwin"
            ];
            flake.neusis = data;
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

  fixtures = import ./_fixtures { inherit lib neusis evalFleet; };

  # A home needs a package set: one per platform, with neusis's overlays, as real homes have.
  pkgsFor = lib.genAttrs config.systems (
    system:
    import inputs.nixpkgs {
      inherit system;
      config.allowUnfree = true;
      overlays = lib.attrValues neusis.overlays;
    }
  );

  # "/nix/store/…-source/modules/nix/nix.test.nix, via option …" -> "nix/nix"
  groupOf =
    file:
    let
      path = lib.head (lib.splitString ", via option" (toString file));
      inTree = lib.removePrefix "${self}/" path;
      group = lib.removeSuffix ".test.nix" (
        lib.concatStringsSep "/" (lib.tail (lib.splitString "/" inTree))
      );
    in
    # nix-unit takes any name that starts with `test` for a case, a group's too
    lib.optionalString (lib.hasPrefix "test" group) "./" + group;

  # A group from two files would lose the cases of one of them.
  cases =
    let
      twice = lib.attrNames (
        lib.filterAttrs (_: l: lib.length l > 1) (lib.groupBy (d: d.group) config.tests)
      );
    in
    if twice == [ ] then
      config.tests
    else
      throw "tests: the group `${lib.head twice}` is written twice: two files of one path under different roots, or two `tests` in one file";

  # The flake's own modules by class, and the library's beside them.
  listed = lib.filterAttrs (_: modules: modules != { }) (config.flake.neusis.modules or { });
  libraryOf = {
    nixos = neusis.nixosModules.default;
    darwin = neusis.darwinModules.default;
    home = neusis.homeModules.default;
  };

  # nix-unit runs only attributes whose name starts with `test` and ignores the rest silently.
  checkNames =
    group:
    lib.mapAttrs (
      name: case:
      if lib.hasPrefix "test" name then
        case
      else
        throw "tests: ${group}: `${name}`: the name of a case must start with `test`"
    );
in
{
  options = {
    tests = lib.mkOption {
      default = [ ];
      description = ''
        nix-unit cases of a test file: `test-<what> = { expr; expected; }` or
        `{ expr; expectedError = { type; msg; }; }`, as an attrset or a function of the test
        context (`t`, `pkgs`, `lib`, `system`, `config`).
      '';
      type = lib.mkOptionType {
        name = "tests";
        description = "cases, or a function from the test context to cases";
        check = v: lib.isAttrs v || lib.isFunction v;
        merge =
          _: defs:
          map (d: {
            inherit (d) value;
            group = groupOf d.file;
          }) defs;
      };
    };

    # The cases of every file for one system, by group: what nix-unit reads.
    perSystem = flake-parts-lib.mkPerSystemOption {
      options.tests = lib.mkOption {
        type = lib.types.lazyAttrsOf (lib.types.lazyAttrsOf lib.types.raw);
        internal = true;
        apply = lib.mapAttrs checkNames;
      };
    };
  };

  config = {
    transposition.tests = { };

    # Helpers that need no platform. A capability adds its own under its name, from its own
    # directory (`flake.neusis.lib.tests.builds.seeded`), and reaches it as `t.builds.seeded`.
    flake.neusis.lib.tests = {
      inherit fixtures evalFleet;

      eval = {
        # The config of a bare machine of the platform with `modules` beside it. Pure
        # evaluation, so either works from any host.
        nixos =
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

        darwin =
          {
            modules,
            system ? "aarch64-darwin",
          }:
          (inputs.darwin.lib.darwinSystem {
            inherit system;
            modules = [ fixtures.darwinBase ] ++ modules;
          }).config;

        # The config of alice's home. In a test file `system` is the platform the test runs for.
        home =
          { modules, system }:
          (inputs.home-manager.lib.homeManagerConfiguration {
            pkgs = pkgsFor.${system};
            modules = [ fixtures.hmBase ] ++ modules;
          }).config;

        # The config of a machine of the fixture fleet, built as the builders do.
        machine =
          name: (fixtures.fleet.nixosConfigurations // fixtures.fleet.darwinConfigurations).${name}.config;

        # The config of a NixOS machine, `fixture`, that is all its lab has, with this `access`
        # and with `module` beside its own: for what a capability makes of the permissions.
        inLab =
          {
            module,
            access ? fixtures.lab.access,
            users ? fixtures.users,
          }:
          let
            fixture = fixtures.lab.machines.fixture;
          in
          (evalFleet {
            # their homes are on the other fleet's machines
            users = lib.mapAttrs (_: u: removeAttrs u [ "homes" ]) users;
            labs.lab = fixtures.lab // {
              inherit access;
              machines.fixture = fixture // {
                module.imports = [
                  fixture.module
                  module
                ];
              };
            };
          }).nixosConfigurations.fixture.config;

        # { labs; users; } through the schema: a consumer's whole flake.
        fleet = evalFleet;
      };

      # A case: the modules change nothing until something is enabled. `class` is `nixos`,
      # `darwin` or `home`.
      inert =
        {
          class,
          modules,
          system ?
            {
              nixos = "x86_64-linux";
              darwin = "aarch64-darwin";
            }
            .${class},
        }:
        let
          root =
            modules:
            let
              cfg = self.neusis.lib.tests.eval.${class} { inherit modules system; };
            in
            if class == "home" then cfg.home.activationPackage.drvPath else cfg.system.build.toplevel.drvPath;
        in
        {
          expr = root modules;
          expected = root [ ];
        };

      # Messages of every failing `assertions` entry; `[ ]` when all hold.
      failedAssertions = cfg: map (a: a.message) (lib.filter (a: !a.assertion) cfg.assertions);

      # Sorted unique package names of a package list.
      pkgNames = pkgs: lib.sort lib.lessThan (lib.unique (map lib.getName pkgs));

      hasPkg = name: pkgs: lib.any (p: lib.getName p == name) pkgs;
    };

    perSystem =
      {
        config,
        pkgs,
        system,
        ...
      }:
      let
        # with what the library's capabilities add to `t` (`t.builds.seeded`), which only its own
        # flake has
        tests = neusis.neusis.lib.tests // self.neusis.lib.tests;
        context = {
          inherit lib system config;
          pkgs = pkgsFor.${system};
          t = tests // {
            eval = tests.eval // {
              home = args: tests.eval.home ({ inherit system; } // args);
            };
            inert = args: tests.inert (lib.optionalAttrs (args.class == "home") { inherit system; } // args);
          };
        };
      in
      {
        tests =
          lib.listToAttrs (
            map (
              d: lib.nameValuePair d.group (if lib.isFunction d.value then d.value context else d.value)
            ) cases
          )
          // lib.optionalAttrs (listed != { }) {
            neusis-modules = lib.mapAttrs' (
              class: modules:
              lib.nameValuePair "test-${class}-modules-change-nothing-until-enabled" (
                context.t.inert {
                  inherit class;
                  # with the library's, as the builders import them
                  modules = [ libraryOf.${class} ] ++ lib.attrValues modules;
                }
              )
            ) listed;
          };

        _module.args = {
          # a NixOS VM test in a check (T3, Linux only): everything goes to `runNixOSTest`
          vmTest = args: pkgs.testers.runNixOSTest (args // { name = "neusis-${args.name}"; });
        };

        packages.neusis-test = pkgs.writeShellApplication {
          name = "neusis-test";
          runtimeInputs = [
            pkgs.nix-unit
            pkgs.coreutils
            pkgs.git
            pkgs.gawk
            pkgs.gnugrep
            pkgs.gnused
            neusis.packages.${system}.fleet-diff
            (pkgs.writers.writePython3Bin "neusis-test-select" { } (lib.readFile ./neusis-test/select.py))
          ];
          runtimeEnv.NEUSIS_HOST_SYSTEM = system;
          text = lib.readFile ./neusis-test/neusis-test.sh;
        };
      };
  };
}
