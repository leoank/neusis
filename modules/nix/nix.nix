# nix itself on a neusis machine: flakes, garbage collection, store optimisation, the flake's
# inputs as the registry and NIX_PATH, and nixpkgs with neusis's overlays (`pkgs.unstable`,
# `pkgs.inputs.<flake>`) and unfree packages allowed. A home has the nixpkgs part, for a home
# that makes its own package set.
{ self, ... }:
let
  nixpkgs = {
    overlays = builtins.attrValues self.overlays;
    config.allowUnfree = true;
  };
in
{
  flake.homeModules.nix =
    { config, lib, ... }:
    {
      options.neusis.nix.enable = lib.mkEnableOption "neusis's overlays and unfree packages in this home's nixpkgs";
      config = lib.mkIf config.neusis.nix.enable { inherit nixpkgs; };
    };

  flake.systemModules.nix =
    {
      _class,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      cfg = config.neusis.nix;
    in
    {
      imports = [ self.systemModules.accounts ];

      options.neusis.nix = {
        enable = lib.mkEnableOption "neusis's settings for nix and nixpkgs";

        flakeInputs = lib.mkOption {
          type = lib.types.lazyAttrsOf lib.types.raw;
          default = { };
          description = ''
            The inputs of the flake that builds this machine, each pinned in the registry and
            in NIX_PATH. The builders set it.
          '';
        };
      };

      config = lib.mkMerge [
        {
          neusis.access.permissions.nix-trusted.description =
            "be trusted by the nix daemon: substituters, unsigned paths, settings (as good as root)";
        }
        (lib.mkIf cfg.enable (
          lib.mkMerge [
            {
              nix.settings.trusted-users = map (a: a.user.username) (
                lib.filter (a: lib.elem "nix-trusted" a.permissions) (
                  if config.neusis.lab == null then [ ] else config.neusis.lab.accounts
                )
              );
            }
            {
              nix = {
                package = pkgs.nix;
                gc = {
                  automatic = true;
                  options = "--delete-older-than 15d";
                }
                // (
                  # Daily at noon on darwin: a Mac is often asleep or off at midnight, and one that builds a lot
                  # enough to fill its disk in a week (2026-11-27). launchd runs a missed calendar job
                  # on wake.
                  if _class == "darwin" then
                    {
                      interval = {
                        Hour = 12;
                        Minute = 0;
                      };
                    }
                  else
                    { dates = "weekly"; }
                );

                # Deduplicate and optimize nix store
                optimise.automatic = true;

                # Turn this on to make command line easier
                extraOptions = ''
                  experimental-features = nix-command flakes
                '';
              };

              # This will add each flake input as a registry
              # To make nix3 commands consistent with your flake
              nix.registry = lib.mapAttrs (_: flake: { inherit flake; }) (
                lib.filterAttrs (_: lib.isType "flake") cfg.flakeInputs
              );

              # This will additionally add your inputs to the system's legacy channels
              # Making legacy nix commands consistent as well, awesome!
              nix.nixPath = [ "/etc/nix/path" ];
              environment.etc = lib.mapAttrs' (name: value: {
                name = "nix/path/${name}";
                value.source = value.flake;
              }) config.nix.registry;

              nix.settings = {
                trusted-users = lib.mkIf (_class == "darwin") [
                  "@admin"
                  config.system.primaryUser
                ];
              };

              inherit nixpkgs;
            }
            # nix-darwin's gc daemon keeps no output, so a failed run left only `last exit code = 1`
            # in launchctl (2026-11-22). systemd's journal already keeps it on NixOS.
            (lib.optionalAttrs (_class == "darwin") {
              launchd.daemons.nix-gc.serviceConfig = {
                StandardOutPath = "/var/log/nix-gc.log";
                StandardErrorPath = "/var/log/nix-gc.log";
              };
              # macOS App Management locks a store app bundle once it has run (com.apple.macl);
              # this job can never delete it, and nix aborts the whole collection at the first
              # path it cannot delete (seen on 2026-11-22 and 2026-11-27). So before collecting,
              # root every valid store path holding a locked bundle and name it in the log, for
              # someone to remove by hand (docs/darwin-locked-store-apps.md). A locked path that is
              # no longer valid (a collection already failed on it) cannot be rooted: the job
              # names it and skips the collection, which would only fail on it again.
              launchd.daemons.nix-gc.command = lib.mkForce (
                pkgs.writeShellScript "neusis-nix-gc" ''
                  set -u
                  PATH=${config.nix.package}/bin:/usr/bin:/bin
                  roots=/nix/var/nix/gcroots/neusis-app-locked
                  rm -rf "$roots"
                  mkdir -p "$roots"
                  stuck=0
                  shopt -s nullglob
                  for app in /nix/store/*/Applications/*.app /nix/store/*/Applications/.*.app \
                    "/nix/store/"*"/Library/Application Support/"*/*/Applications/*.app; do
                    xattr "$app" 2>/dev/null | grep -qx com.apple.macl || continue
                    p=$(echo "$app" | cut -d/ -f1-4)
                    if nix-store --check-validity "$p" 2>/dev/null; then
                      ln -sfn "$p" "$roots/''${p#/nix/store/}"
                      echo "nix-gc: keeping $p (App Management locked $app); once nothing uses it, remove it by hand"
                    else
                      echo "nix-gc: $p is garbage but App Management locked $app; remove it by hand"
                      stuck=1
                    fi
                  done
                  if [ "$stuck" = 1 ]; then
                    echo "nix-gc: skipping the collection until the paths above are removed"
                    exit 1
                  fi
                  exec nix-collect-garbage ${config.nix.gc.options}
                ''
              );
            })
          ]
        ))
      ];
    };
}
