{ self, ... }:
{
  flake.neusis.features.agnostic.nix-settings =
    {
      pkgs,
      lib,
      config,
      _class,
      inputs,
      ...
    }:
    let
      # Daily at noon on darwin: a Mac is often asleep or off at midnight, and rogue builds
      # enough to fill its disk in a week (2026-11-27). launchd runs a missed calendar job
      # on wake.
      gc_freq =
        if pkgs.stdenv.hostPlatform.isDarwin then
          {
            interval = {
              Hour = 12;
              Minute = 0;
            };
          }
        else
          {
            dates = "weekly";
          };
    in
    {
      config = lib.mkMerge [
        {
          nix = {
            package = pkgs.nix;
            gc = {
              automatic = true;
              options = "--delete-older-than 15d";
            }
            // gc_freq;

            # Deduplicate and optimize nix store
            optimise.automatic = true;

            # Turn this on to make command line easier
            extraOptions = ''
              experimental-features = nix-command flakes
            '';
          };

          # This will add each flake input as a registry
          # To make nix3 commands consistent with your flake
          nix.registry = (lib.mapAttrs (_: flake: { inherit flake; })) (
            (lib.filterAttrs (_: lib.isType "flake")) inputs
          );

          # This will additionally add your inputs to the system's legacy channels
          # Making legacy nix commands consistent as well, awesome!
          nix.nixPath = [ "/etc/nix/path" ];
          environment.etc = lib.mapAttrs' (name: value: {
            name = "nix/path/${name}";
            value.source = value.flake;
          }) config.nix.registry;

          # Add nix substituters
          nix.settings = {
            trusted-users = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin [
              "@admin"
              config.system.primaryUser
            ];
            substituters = [
              "https://cache.flox.dev"
              "https://nix-community.cachix.org"
              "https://devenv.cachix.org"
              "https://nix-gaming.cachix.org"
              "https://ai.cachix.org"
              "https://numtide.cachix.org"
              "https://cache.numtide.com"

            ];
            trusted-public-keys = [
              "flox-cache-public-1:7F4OyH7ZCnFhcze3fJdfyXYLQw/aV7GEed86nQ7IsOs="
              "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
              "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
              "nix-gaming.cachix.org-1:nbjlureqMbRAxR1gJ/f3hxemL9svXaZF/Ees8vCUUs4="
              "ai.cachix.org-1:N9dzRK+alWwoKXQlnn0H6aUx0lU/mspIoz8hMvGvbbc="
              "numtide.cachix.org-1:2ps1kLBUWjxIneOy1Ik6cQjb41X0iXVXeHigGmycPPE="
              "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
            ];
          };

        }
        # nix-darwin's gc daemon keeps no output, so a failed run left only `last exit code = 1`
        # in launchctl (rogue, 2026-11-22). systemd's journal already keeps it on NixOS.
        (lib.optionalAttrs (_class == "darwin") {
          launchd.daemons.nix-gc.serviceConfig = {
            StandardOutPath = "/var/log/nix-gc.log";
            StandardErrorPath = "/var/log/nix-gc.log";
          };
          # macOS App Management locks a store app bundle once it has run (com.apple.macl);
          # this job can never delete it, and nix aborts the whole collection at the first
          # path it cannot delete (rogue, 2026-11-22 and 2026-11-27). So before collecting,
          # root every valid store path holding a locked bundle and name it in the log, for
          # ank to remove by hand (docs/darwin-locked-store-apps.md). A locked path that is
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
      ];
    };
}
