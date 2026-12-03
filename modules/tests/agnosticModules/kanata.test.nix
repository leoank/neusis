# Tests for flake.agnosticModules.kanata on both platforms. Darwin gets
# the Karabiner driver daemon plus one launchd daemon per keyboard; Linux
# forwards to nixpkgs's `services.kanata`.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;

      darwinWith =
        extra:
        t.evalDarwin {
          modules = [
            self.darwinModules.kanata
            { neusis.services.kanata = { enable = true; } // extra; }
          ];
        };

      darwin = darwinWith { };

      twoBoards = darwinWith {
        keyboards = {
          laptop.config = "(defsrc caps) (deflayer base esc)";
          laptop.extraDefCfg = "danger-enable-cmd yes";
          external = {
            configFile = ../_fixtures/placeholder.age;
            extraArgs = [ "--debug" ];
            port = 6666;
          };
        };
      };

      nixos = t.evalNixos {
        modules = [
          self.nixosModules.kanata
          { neusis.services.kanata.enable = true; }
        ];
      };

      daemonArgs = cfg: name: cfg.launchd.daemons.${name}.serviceConfig.ProgramArguments;

      # nix-darwin always defines activate-system / nix-daemon; keep ours.
      ourDaemons =
        cfg:
        lib.filter (n: lib.hasPrefix "kanata-" n || lib.hasPrefix "Karabiner" n) (
          builtins.attrNames cfg.launchd.daemons
        );
    in
    {
      tests.agnostic-kanata = {
        test-darwin-default-keyboard-runs-shipped-kbd = {
          expr = {
            pkg = t.hasPkg "kanata" darwin.environment.systemPackages;
            daemons = ourDaemons darwin;
            label = darwin.launchd.daemons.kanata-default.serviceConfig.Label;
            cfgFile = lib.last (daemonArgs darwin "kanata-default");
            # the config file's own store path, not a path into the flake's source tree,
            # which would change the daemon with every commit
            cfgOutsideSource = !lib.hasInfix "-source/" (lib.last (daemonArgs darwin "kanata-default"));
            binary = builtins.head (daemonArgs darwin "kanata-default");
            activator = darwin.launchd.user.agents ? activate_karabiner_system_ext;
            stagesDriver = lib.hasInfix "/Applications/.Nix-Karabiner" darwin.system.activationScripts.preActivation.text;
            # the driver daemon runs from a staged copy, never from the store, where
            # App Management would make it undeletable and stop the GC
            driverDaemon =
              let
                # hasInfix builds a regex, which may not carry the driver's store context
                bin = builtins.unsafeDiscardStringContext (
                  builtins.head (daemonArgs darwin "Karabiner-DriverKit-VirtualHIDDevice-Daemon")
                );
              in
              {
                staged = lib.hasPrefix "/Library/Application Support/Nix-Karabiner/" bin;
                outsideStore = !lib.hasPrefix builtins.storeDir bin;
                copied = lib.hasInfix (builtins.dirOf (builtins.dirOf (builtins.dirOf bin))) darwin.system.activationScripts.preActivation.text;
              };
            failed = t.failedAssertions darwin;
          };
          expected = {
            pkg = true;
            daemons = [
              "Karabiner-DriverKit-VirtualHIDDevice-Daemon"
              "kanata-default"
              "kanata-logtrim"
            ];
            label = "org.nixos.kanata-default";
            cfgFile = "${../../agnosticModules/kanata/custom.kbd}";
            cfgOutsideSource = true;
            binary = "/run/current-system/sw/bin/kanata";
            activator = true;
            stagesDriver = true;
            driverDaemon = {
              staged = true;
              outsideStore = true;
              copied = true;
            };
            failed = [ ];
          };
        };

        test-darwin-one-daemon-per-keyboard = {
          expr = {
            daemons = ourDaemons twoBoards;
            # synthesized config is a store file; verbatim configFile passes through
            laptopCfgIsStoreFile = lib.hasPrefix builtins.storeDir (lib.last (daemonArgs twoBoards "kanata-laptop"));
            externalArgs = lib.drop 3 (daemonArgs twoBoards "kanata-external");
            externalCfg = lib.elemAt (daemonArgs twoBoards "kanata-external") 2;
          };
          expected = {
            daemons = [
              "Karabiner-DriverKit-VirtualHIDDevice-Daemon"
              "kanata-external"
              "kanata-laptop"
              "kanata-logtrim"
            ];
            laptopCfgIsStoreFile = true;
            externalArgs = [
              "--debug"
              "--port"
              "6666"
            ];
            externalCfg = "${../_fixtures/placeholder.age}";
          };
        };

        # The logs are kept under 10 MiB by copy-and-truncate (launchd opens them
        # O_APPEND), not newsyslog, which would rename a file kanata keeps writing to;
        # and the shipped config does not log every layer switch.
        test-darwin-logs-are-trimmed = {
          expr =
            let
              job = twoBoards.launchd.daemons.kanata-logtrim;
              script = builtins.unsafeDiscardStringContext job.script;
              trims = log: lib.hasInfix ": > ${log}" script && lib.hasInfix "cp -f ${log} ${log}.0" script;
            in
            {
              label = job.serviceConfig.Label;
              daily = map (i: { inherit (i) Hour Minute; }) job.serviceConfig.StartCalendarInterval;
              logs = map trims [
                "/Library/Logs/kanata-laptop.out.log"
                "/Library/Logs/kanata-laptop.err.log"
                "/Library/Logs/kanata-external.out.log"
                "/Library/Logs/kanata-external.err.log"
              ];
              limit = lib.hasInfix "-gt $((10240 * 1024))" script;
              quietLayers = lib.hasInfix "log-layer-changes no" (builtins.readFile ../../agnosticModules/kanata/custom.kbd);
              # the F row: media keys for rogue's Apple keyboard on macOS, F1-F12 elsewhere
              # (curiosity's board does media and its Fn lock in firmware, EXP-20261203-hsfh03)
              fRow =
                let
                  kbd = builtins.readFile ../../agnosticModules/kanata/custom.kbd;
                in
                {
                  macos = lib.hasInfix "(platform (macos)\n  (defalias\n    cmod-own lmet\n    cmod-other lctl\n    f1 brdn  f2 brup" kbd;
                  linux = lib.hasInfix "cmod-other lmet\n    f1 f1  f2 f2" kbd;
                };
              # Caps Lock is Esc in every layer
              capsEsc =
                let
                  kbd = builtins.readFile ../../agnosticModules/kanata/custom.kbd;
                in
                lib.hasInfix "\n  caps a   s" kbd
                && lib.length (lib.filter (lib.hasPrefix "  esc  ") (lib.splitString "\n" kbd)) == 4;
            };
          expected = {
            label = "org.neusis.kanata-logtrim";
            daily = [
              {
                Hour = 4;
                Minute = 0;
              }
            ];
            logs = [
              true
              true
              true
              true
            ];
            limit = true;
            quietLayers = true;
            fRow = {
              macos = true;
              linux = true;
            };
            capsEsc = true;
          };
        };

        test-darwin-synthesized-config-contains-defcfg-and-body = {
          # The config is a writeText derivation; its `text` attribute is the
          # content, available without building (readFile would build an
          # aarch64-darwin derivation, impossible on a Linux CI runner).
          expr =
            let
              cfgPath = lib.last (daemonArgs twoBoards "kanata-laptop");
              text = twoBoards.neusis.services.kanata.keyboards.laptop.config;
              defcfg = twoBoards.neusis.services.kanata.keyboards.laptop.extraDefCfg;
            in
            {
              name = lib.hasSuffix "kanata-laptop-config.kdb" cfgPath;
              hasDefcfg = lib.hasInfix "danger-enable-cmd yes" defcfg;
              hasBody = lib.hasInfix "(defsrc caps)" text;
            };
          expected = {
            name = true;
            hasDefcfg = true;
            hasBody = true;
          };
        };

        test-nixos-forwards-to-services-kanata = {
          expr = {
            pkg = t.hasPkg "kanata" nixos.environment.systemPackages;
            forwarded = nixos.services.kanata.enable;
            keyboards = builtins.attrNames nixos.services.kanata.keyboards;
            cfgFile = toString nixos.services.kanata.keyboards.default.configFile;
            # retries until /dev/uinput carries the uinput group
            restart = nixos.systemd.services.kanata-default.serviceConfig.Restart;
            restartSec = nixos.systemd.services.kanata-default.serviceConfig.RestartSec;
            noLaunchd = !(nixos ? launchd);
            failed = t.failedAssertions nixos;
          };
          expected = {
            pkg = true;
            forwarded = true;
            keyboards = [ "default" ];
            cfgFile = toString ../../agnosticModules/kanata/custom.kbd;
            restart = "on-failure";
            restartSec = 2;
            noLaunchd = true;
            failed = [ ];
          };
        };

        test-nixos-null-config-file-lets-nixpkgs-synthesize = {
          expr =
            let
              cfg = t.evalNixos {
                modules = [
                  self.nixosModules.kanata
                  {
                    neusis.services.kanata = {
                      enable = true;
                      keyboards.laptop = {
                        config = "(defsrc caps) (deflayer base esc)";
                        devices = [ "/dev/input/by-id/kbd" ];
                        port = 6666;
                      };
                    };
                  }
                ];
              };
              kbd = cfg.services.kanata.keyboards.laptop;
            in
            {
              synthesized = lib.hasPrefix builtins.storeDir (toString kbd.configFile);
              devices = kbd.devices;
              port = kbd.port;
            };
          expected = {
            synthesized = true;
            devices = [ "/dev/input/by-id/kbd" ];
            port = 6666;
          };
        };

        test-nixos-disabled-forwards-nothing = {
          expr =
            let
              cfg = t.evalNixos { modules = [ self.nixosModules.kanata ]; };
            in
            {
              forwarded = cfg.services.kanata.enable;
              pkg = t.hasPkg "kanata" cfg.environment.systemPackages;
            };
          expected = {
            forwarded = false;
            pkg = false;
          };
        };

        test-disabled-defines-nothing = {
          expr =
            let
              cfg = t.evalDarwin { modules = [ self.darwinModules.kanata ]; };
            in
            {
              pkg = t.hasPkg "kanata" cfg.environment.systemPackages;
              daemons = ourDaemons cfg;
            };
          expected = {
            pkg = false;
            daemons = [ ];
          };
        };

        # ADR-0022: with darwin.signing the daemons run a copy signed with a fixed
        # identity, made by a launchd job of its own (agenix decrypts in a launchd daemon,
        # not in activation), which signs the current package and restarts the daemons.
        test-darwin-signing-runs-a-signed-copy = {
          expr =
            let
              signed = darwinWith {
                darwin.signing = {
                  enable = true;
                  keyFile = "/run/agenix/neusisCodesignSystem";
                  certFile = ../_fixtures/placeholder.age;
                };
              };
              job = signed.launchd.daemons.kanata-sign;
              script = builtins.unsafeDiscardStringContext job.script;
              has = s: lib.hasInfix s script;
            in
            {
              runs = builtins.head (daemonArgs signed "kanata-default");
              unsigned = builtins.head (daemonArgs darwin "kanata-default");
              daemons = ourDaemons signed;
              label = job.serviceConfig.Label;
              runAtLoad = job.serviceConfig.RunAtLoad;
              oneShot = !(job.serviceConfig ? KeepAlive) || job.serviceConfig.KeepAlive == null;
              signsPackage = has "rcodesign sign" && has (builtins.unsafeDiscardStringContext (lib.getExe signed.neusis.services.kanata.package));
              identifier = has "--binary-identifier dev.leoank.kanata ";
              key = has "key=/run/agenix/neusisCodesignSystem";
              # reloads rather than kickstarts: a kickstart hangs on a daemon launchd
              # parked before the copy existed (2026-11-27)
              reloads =
                has "launchctl bootout system/org.nixos.kanata-default"
                && has "launchctl bootstrap system /Library/LaunchDaemons/org.nixos.kanata-default.plist";
              noKickstart = !has "kickstart";
              bounded = has "timeout 20 /bin/launchctl bootout";
              failed = t.failedAssertions signed;
            };
          expected = {
            runs = "/Library/Application Support/neusis/signed/dev.leoank.kanata/kanata";
            unsigned = "/run/current-system/sw/bin/kanata";
            daemons = [
              "Karabiner-DriverKit-VirtualHIDDevice-Daemon"
              "kanata-default"
              "kanata-logtrim"
              "kanata-sign"
            ];
            label = "org.neusis.kanata-sign";
            runAtLoad = true;
            oneShot = true;
            signsPackage = true;
            identifier = true;
            key = true;
            reloads = true;
            noKickstart = true;
            bounded = true;
            failed = [ ];
          };
        };
      };
    };
}
