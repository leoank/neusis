# Tests for flake.systemModules.tailscale on both platforms. Guards the
# choice of platform from `_class`: each platform gets
# its own autoconnect unit and never sees the other's option tree.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let

      profiles = {
        work = {
          authKeyFile = "/run/agenix/tsAuthKeyWork";
          hostName = "fixture";
          extraUpFlags = [ "--ssh" ];
        };
        lab = {
          authKeyFile = "/run/agenix/tsAuthKeyLab";
        };
      };

      enabled = {
        neusis.tailscale = {
          enable = true;
          defaultProfile = "work";
          inherit profiles;
        };
      };

      darwin = t.eval.darwin {
        modules = [
          self.darwinModules.tailscale
          enabled
          { neusis.tailscale.overrideLocalDns = true; }
        ];
      };

      nixos = t.eval.nixos {
        modules = [
          self.nixosModules.tailscale
          enabled
          {
            neusis.tailscale.openFirewall = false;
            neusis.tailscale.useRoutingFeatures = "both";
          }
        ];
      };

      darwinNoAuto = t.eval.darwin {
        modules = [
          self.darwinModules.tailscale
          enabled
          { neusis.tailscale.autoConnect = false; }
        ];
      };

      nixosNoAuto = t.eval.nixos {
        modules = [
          self.nixosModules.tailscale
          enabled
          { neusis.tailscale.autoConnect = false; }
        ];
      };

      disabled = t.eval.darwin {
        modules = [
          self.darwinModules.tailscale
          { neusis.tailscale.defaultProfile = "work"; }
        ];
      };

      badDefault = t.eval.nixos {
        modules = [
          self.nixosModules.tailscale
          {
            neusis.tailscale = {
              enable = true;
              defaultProfile = "missing";
              inherit profiles;
            };
          }
        ];
      };

      # What `neusis ts switch` finds, once `neusis ts` is there: none of it on PATH itself.
      scriptNames =
        cfg:
        assert t.hasPkg "neusis-ts" cfg.environment.systemPackages;
        assert !(lib.any (lib.hasPrefix "neusis-ts-") (t.pkgNames cfg.environment.systemPackages));
        map (n: cfg.environment.etc.${n}.source.name) (
          lib.filter (lib.hasPrefix "neusis/ts/") (lib.attrNames cfg.environment.etc)
        );
    in
    {
      test-darwin-enables-daemon-and-launchd-autoconnect = {
        expr = {
          service = darwin.services.tailscale.enable;
          overrideLocalDns = darwin.services.tailscale.overrideLocalDns;
          label = darwin.launchd.daemons.neusis-tailscale-autoconnect.serviceConfig.Label;
          retryUntilSuccess =
            darwin.launchd.daemons.neusis-tailscale-autoconnect.serviceConfig.KeepAlive.SuccessfulExit;
          runAtLoad = darwin.launchd.daemons.neusis-tailscale-autoconnect.serviceConfig.RunAtLoad;
          # at boot launchd starts it before the store is mounted
          wrapper = lib.take 3 darwin.launchd.daemons.neusis-tailscale-autoconnect.serviceConfig.ProgramArguments;
          noSystemd = !(darwin ? systemd);
          cli = t.hasPkg "tailscale" darwin.environment.systemPackages;
          scripts = scriptNames darwin;
          failed = t.failedAssertions darwin;
        };
        expected = {
          service = true;
          overrideLocalDns = true;
          label = "org.neusis.tailscale-autoconnect";
          retryUntilSuccess = false;
          runAtLoad = true;
          wrapper = [
            "/bin/sh"
            "-c"
            ''/bin/wait4path /nix/store && exec "$0"''
          ];
          noSystemd = true;
          cli = true;
          scripts = [
            "neusis-ts-lab"
            "neusis-ts-work"
          ];
          failed = [ ];
        };
      };

      test-nixos-enables-daemon-and-systemd-autoconnect = {
        expr =
          let
            unit = nixos.systemd.services.neusis-tailscale-autoconnect;
          in
          {
            service = nixos.services.tailscale.enable;
            openFirewall = nixos.services.tailscale.openFirewall;
            routing = nixos.services.tailscale.useRoutingFeatures;
            type = unit.serviceConfig.Type;
            remain = unit.serviceConfig.RemainAfterExit;
            afterTailscaled = builtins.elem "tailscaled.service" unit.after;
            wantedBy = unit.wantedBy;
            noLaunchd = !(nixos ? launchd);
            scripts = scriptNames nixos;
            failed = t.failedAssertions nixos;
          };
        expected = {
          service = true;
          openFirewall = false;
          routing = "both";
          type = "exec";
          remain = true;
          afterTailscaled = true;
          wantedBy = [ "multi-user.target" ];
          noLaunchd = true;
          scripts = [
            "neusis-ts-lab"
            "neusis-ts-work"
          ];
          failed = [ ];
        };
      };

      # tailscaled's own /etc/resolver/ts.net, with its IPv6 line, is one nix-darwin may
      # replace, or activation stops on "Unexpected files in /etc".
      test-darwin-takes-over-tailscaleds-resolver-file = {
        expr =
          builtins.elem "57960503f4bd6e8afe1c6543597386a5af61efdec1bb5b8b0f42960670c1b352"
            darwin.environment.etc."resolver/ts.net".knownSha256Hashes;
        expected = true;
      };

      test-autoconnect-off-defines-no-unit = {
        expr = {
          darwin = darwinNoAuto.launchd.daemons ? neusis-tailscale-autoconnect;
          nixos = nixosNoAuto.systemd.services ? neusis-tailscale-autoconnect;
          stillHasScripts = scriptNames darwinNoAuto;
        };
        expected = {
          darwin = false;
          nixos = false;
          stillHasScripts = [
            "neusis-ts-lab"
            "neusis-ts-work"
          ];
        };
      };

      test-disabled-leaves-system-untouched = {
        expr = {
          service = disabled.services.tailscale.enable;
          daemon = disabled.launchd.daemons ? neusis-tailscale-autoconnect;
          cli = t.hasPkg "tailscale" disabled.environment.systemPackages;
        };
        expected = {
          service = false;
          daemon = false;
          cli = false;
        };
      };

      # Imported and not enabled, the darwin system is the bare one's derivation: the
      # resolver file's entry used to exist either way.
      test-disabled-is-the-bare-darwin-system = {
        expr =
          (t.eval.darwin { modules = [ self.darwinModules.tailscale ]; }).system.build.toplevel.drvPath;
        expected = (t.eval.darwin { modules = [ ]; }).system.build.toplevel.drvPath;
      };

      test-default-profile-must-exist = {
        expr = t.failedAssertions badDefault;
        expected = [
          "neusis.tailscale.defaultProfile 'missing' is not defined in profiles."
        ];
      };

      # force-claim renames a conflicting device unless the profile asks it to delete
      # an offline one (a live disk's previous boot).
      test-force-claim-deletes-offline-conflicts-on-request = {
        expr =
          let
            claim =
              extra:
              let
                cfg = t.eval.nixos {
                  modules = [
                    self.nixosModules.tailscale
                    enabled
                    {
                      neusis.tailscale.profiles.work = {
                        forceHostName = true;
                        tailnetOrg = "-";
                        clientIdFile = "/run/agenix/id";
                        clientSecretFile = "/run/agenix/secret";
                      }
                      // extra;
                    }
                  ];
                };
                script = cfg.environment.etc."neusis/ts/work".source;
              in
              builtins.unsafeDiscardStringContext script.text;
          in
          {
            renames = lib.hasInfix "DELETE_OFFLINE_CONFLICTS=0" (claim { });
            deletes = lib.hasInfix "DELETE_OFFLINE_CONFLICTS=1" (claim {
              deleteOfflineConflicts = true;
            });
            # the OAuth steps read root-only secrets, so the script re-runs itself as root;
            # a profile without them stays a plain user command
            asRoot = lib.hasInfix ''exec sudo "$0"'' (claim { });
            plainWithoutOAuth = lib.hasInfix "exec sudo" (claim {
              forceHostName = false;
            });
          };
        expected = {
          renames = true;
          deletes = true;
          asRoot = true;
          plainWithoutOAuth = false;
        };
      };

      # The profile's `tailscale up` states route and DNS acceptance every time, so
      # a profile switch never inherits the previous profile's choice.
      test-up-states-accept-routes-and-dns = {
        expr =
          let
            upLine =
              extra:
              let
                cfg = t.eval.nixos {
                  modules = [
                    self.nixosModules.tailscale
                    enabled
                    { neusis.tailscale.profiles.work = extra; }
                  ];
                };
                script = cfg.environment.etc."neusis/ts/work".source;
              in
              lib.findFirst (lib.hasPrefix "tailscale up ") null (
                lib.splitString "\n" (builtins.unsafeDiscardStringContext script.text)
              );
          in
          {
            defaults = upLine { };
            set = upLine {
              acceptRoutes = true;
              acceptDns = false;
            };
          };
        expected = {
          defaults = "tailscale up '--accept-routes=false' '--accept-dns=true' --ssh --hostname fixture";
          set = "tailscale up '--accept-routes=true' '--accept-dns=false' --ssh --hostname fixture";
        };
      };

      test-profile-option-defaults = {
        expr = {
          inherit (darwin.neusis.tailscale.profiles.lab)
            hostName
            acceptRoutes
            acceptDns
            extraUpFlags
            ephemeral
            forceHostName
            deleteOfflineConflicts
            disableKeyExpiry
            tailnetOrg
            ;
        };
        expected = {
          hostName = null;
          acceptRoutes = false;
          acceptDns = true;
          extraUpFlags = [ ];
          ephemeral = false;
          forceHostName = false;
          deleteOfflineConflicts = false;
          disableKeyExpiry = false;
          tailnetOrg = null;
        };
      };
    };
}
