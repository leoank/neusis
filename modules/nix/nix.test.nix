# Tests for systemModules.nix on both platforms.
{ self, inputs, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      enabled.neusis.nix = {
        enable = true;
        flakeInputs = inputs;
      };
      darwin = t.evalDarwin {
        modules = [
          self.darwinModules.nix
          enabled
        ];
      };
      nixos = t.evalNixos {
        modules = [
          self.nixosModules.nix
          enabled
        ];
      };

      common = cfg: {
        gcAutomatic = cfg.nix.gc.automatic;
        gcOptions = cfg.nix.gc.options;
        optimise = cfg.nix.optimise.automatic;
        flakes = lib.hasInfix "experimental-features = nix-command flakes" cfg.nix.extraOptions;
        nixPath = cfg.nix.nixPath;
        registryHasInputs = lib.all (n: cfg.nix.registry ? ${n}) [
          "nixpkgs"
          "home-manager"
          "darwin"
        ];
        etcNixpkgs = cfg.environment.etc ? "nix/path/nixpkgs";
        failed = t.failedAssertions cfg;
      };
      expectedCommon = {
        gcAutomatic = true;
        gcOptions = "--delete-older-than 15d";
        optimise = true;
        flakes = true;
        nixPath = [ "/etc/nix/path" ];
        registryHasInputs = true;
        etcNixpkgs = true;
        failed = [ ];
      };
    in
    {
      tests.nix = {
        # daily at noon (a Mac is often asleep at midnight), through neusis's script, which
        # roots store paths holding App-Management-locked apps before collecting
        test-darwin-daily-gc-and-trusted-admins = {
          expr = common darwin // {
            gcInterval = {
              inherit (darwin.nix.gc.interval) Weekday Hour Minute;
            };
            gcScript = lib.hasSuffix "-neusis-nix-gc" (
              lib.last darwin.launchd.daemons.nix-gc.serviceConfig.ProgramArguments
            );
            # nix-darwin adds root itself
            trusted = darwin.nix.settings.trusted-users;
            # a failed run's error lands in a file, not nowhere
            gcLog = {
              inherit (darwin.launchd.daemons.nix-gc.serviceConfig) StandardOutPath StandardErrorPath;
            };
          };
          expected = expectedCommon // {
            gcInterval = {
              Weekday = null;
              Hour = 12;
              Minute = 0;
            };
            gcScript = true;
            trusted = [
              "root"
              "@admin"
              "alice"
            ];
            gcLog = {
              StandardOutPath = "/var/log/nix-gc.log";
              StandardErrorPath = "/var/log/nix-gc.log";
            };
          };
        };

        test-nixos-weekly-gc = {
          expr = common nixos // {
            gcDates = nixos.nix.gc.dates;
            # trusted-users is Darwin-only here; NixOS keeps its default
            trustedDefault = nixos.nix.settings.trusted-users;
          };
          expected = expectedCommon // {
            gcDates = [ "weekly" ];
            trustedDefault = [ "root" ];
          };
        };

        test-registry-pins-every-flake-input = {
          expr =
            let
              flakeInputs = builtins.attrNames (lib.filterAttrs (_: lib.isType "flake") inputs);
            in
            lib.sort lib.lessThan (builtins.attrNames nixos.nix.registry) == lib.sort lib.lessThan flakeInputs;
          expected = true;
        };
      };
    };
}
