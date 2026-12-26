# Tests for flake.homeModules.deskflow: deskflow-core as a background service, its layouts as
# named profiles under ~/.config/deskflow, switched at runtime, with TLS peers pinned.
{ self, ... }:
{
  tests =
    {
      t,
      lib,
      pkgs,
      ...
    }:
    let
      fp = c: "v2:sha256:" + lib.concatStrings (lib.replicate 64 c);
      # with more modules beside it (the home's signing key)
      deskflowWith =
        modules: extra:
        t.eval.home {
          modules = [
            self.homeModules.deskflow
            {
              neusis.deskflow = lib.recursiveUpdate {
                enable = true;
                role = "server";
                screenName = "desk";
                defaultProfile = "home";
                tls.trustedPeers = [ (fp "a") ];
                profiles = {
                  home = {
                    links = {
                      desk.right = "laptop";
                      laptop.left = "desk";
                    };
                    aliases.laptop = [ "laptop-win" ];
                    options.switchDelay = 250;
                  };
                  away.links.desk.left = "laptop";
                };
              } extra;
            }
          ]
          ++ modules;
        };
      deskflow = deskflowWith [ ];
      server = deskflow { };
      client = deskflow {
        role = "client";
        screenName = "laptop";
        profiles.home.server = "desk";
        profiles.away.server = "desk.example";
      };
      file = home: name: home.home.file.".config/deskflow/${name}".text;
      isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
    in
    {
      # Each profile is its own settings file; the server's names its layout file and its
      # screens (deskflow 1.27 reads them from the settings, not the layout).
      test-server-profiles = {
        expr = {
          files = builtins.filter (lib.hasInfix "deskflow/") (builtins.attrNames server.home.file);
          layoutFile = lib.hasInfix "externalConfigFile=${server.home.homeDirectory}/.config/deskflow/profiles/home/deskflow-server.conf" (
            file server "profiles/home/Deskflow.conf"
          );
          screens = lib.hasInfix "[computer_laptop]\naliases=laptop-win\nname=laptop" (
            file server "profiles/home/Deskflow.conf"
          );
          noScreensSection =
            !(lib.hasInfix "section: screens" (file server "profiles/home/deskflow-server.conf"));
          links = file server "profiles/home/deskflow-server.conf";
          tls = lib.hasInfix "certificate=${server.home.homeDirectory}/.config/deskflow/tls/deskflow.pem" (
            file server "profiles/home/Deskflow.conf"
          );
          trusted = file server "tls/trusted-clients";
          failed = t.failedAssertions server;
        };
        expected = {
          files = [
            ".config/deskflow/profiles/away/Deskflow.conf"
            ".config/deskflow/profiles/away/deskflow-server.conf"
            ".config/deskflow/profiles/home/Deskflow.conf"
            ".config/deskflow/profiles/home/deskflow-server.conf"
            ".config/deskflow/tls/trusted-clients"
          ];
          layoutFile = true;
          screens = true;
          noScreensSection = true;
          links = ''
            section: links
            	desk:
            		right = laptop
            	laptop:
            		left = desk
            end

            section: options
            	switchDelay = 250
            end
          '';
          tls = true;
          trusted = "${fp "a"}\n";
          failed = [ ];
        };
      };

      # A client's profiles name the server it reaches; no layout files, and it trusts
      # servers, not clients.
      test-client-profiles = {
        expr = {
          files = builtins.filter (lib.hasInfix "deskflow/") (builtins.attrNames client.home.file);
          remote = lib.hasInfix "[client]\nremoteHost=desk.example" (
            file client "profiles/away/Deskflow.conf"
          );
          noScreens = !(lib.hasInfix "computer_" (file client "profiles/home/Deskflow.conf"));
          failed = t.failedAssertions client;
        };
        expected = {
          files = [
            ".config/deskflow/profiles/away/Deskflow.conf"
            ".config/deskflow/profiles/home/Deskflow.conf"
            ".config/deskflow/tls/trusted-servers"
          ];
          remote = true;
          noScreens = true;
          failed = [ ];
        };
      };

      # The service runs deskflow-core on the active settings: from the Deskflow app on
      # macOS (a fixed path, so its Accessibility grant survives updates), in the graphical
      # session on Linux.
      test-service = {
        expr =
          if isDarwin then
            {
              args = server.launchd.agents.deskflow.config.ProgramArguments;
              keepAlive = server.launchd.agents.deskflow.config.KeepAlive;
            }
          else
            {
              exec = server.systemd.user.services.deskflow.Service.ExecStart;
              wantedBy = server.systemd.user.services.deskflow.Install.WantedBy;
              partOf = server.systemd.user.services.deskflow.Unit.PartOf;
            };
        expected =
          if isDarwin then
            {
              args = [
                "/Applications/Deskflow.app/Contents/MacOS/deskflow-core"
                "server"
                "-s"
                "${server.home.homeDirectory}/.config/deskflow/Deskflow.conf"
              ];
              keepAlive = true;
            }
          else
            {
              exec = [
                "${lib.getExe' server.neusis.deskflow.package "deskflow-core"} server -s ${server.home.homeDirectory}/.config/deskflow/Deskflow.conf"
              ];
              wantedBy = [ "graphical-session.target" ];
              partOf = [ "graphical-session.target" ];
            };
      };

      # On Linux deskflow is built against a libportal with the clipboard API (0.10.0+),
      # or its Wayland clipboard is compiled out; and the log level is one deskflow knows.
      test-linux-clipboard-and-log-level = {
        expr = {
          # macOS: deskflow does not use libportal
          libportal =
            isDarwin
            || (
              let
                lp = lib.findFirst (
                  p: (p.pname or "") == "libportal"
                ) null server.neusis.deskflow.package.buildInputs;
              in
              lp != null && !(lib.versionOlder lp.version "0.10.0")
            );
          level = lib.hasInfix "level=INFO" (file server "profiles/home/Deskflow.conf");
        };
        expected = {
          libportal = true;
          level = true;
        };
      };

      # A deskflow up to 1.27.0 carries upstream's fix for the deadlock on closing a TLS
      # connection (deskflow#10210), which left a server swallowing all input.
      test-tls-close-deadlock-is-patched = {
        expr =
          let
            package = server.neusis.deskflow.package;
          in
          lib.versionOlder "1.27.0" package.version
          || lib.any (p: (p.name or "") == "deskflow-tls-close-deadlock.patch") (package.patches or [ ]);
        expected = true;
      };

      # macOS with darwin.signing (ADR-0022): the agent starts a copy of nixpkgs' real
      # deskflow-core (not the Qt wrapper around it) itself, with the wrapper's plugin path:
      # macOS judges Accessibility on the program launchd starts, and through a launcher's
      # exec it was refused (2026-12-09). It registers that binary with the home's signing
      # job (ADR-0033, signing/home.nix), which signs each build with a fixed identity
      # and reloads the service. Linux ignores the option.
      test-darwin-signing-runs-a-signed-copy =
        let
          signed =
            deskflowWith
              [
                {
                  neusis.signing = {
                    keyFile = "/Users/alice/.config/neusis/codesign.pem";
                    certFile = ../testing/_fixtures/placeholder.age;
                  };
                }
              ]
              {
                darwin.signing.enable = true;
              };
          macos = builtins.unsafeDiscardStringContext "${signed.neusis.deskflow.package}/Deskflow.app/Contents/MacOS";
          agent = signed.launchd.agents.deskflow.config;
          registered = signed.neusis.signing.programs.deskflow-core;
        in
        {
          expr =
            if isDarwin then
              {
                program = builtins.head agent.ProgramArguments;
                qtPlugins = lib.hasInfix "qtbase" agent.EnvironmentVariables.QT_PLUGIN_PATH;
                namesBuild =
                  builtins.unsafeDiscardStringContext agent.EnvironmentVariables.NEUSIS_DESKFLOW_BUILD
                  == "${macos}/.deskflow-core-wrapped";
                signsRealBinary =
                  builtins.unsafeDiscardStringContext registered.program == "${macos}/.deskflow-core-wrapped";
                inherit (registered) identifier restart;
                signJob = signed.launchd.agents ? neusis-sign;
                failed = t.failedAssertions signed;
              }
            else
              {
                sameService =
                  signed.systemd.user.services.deskflow.Service.ExecStart
                  == server.systemd.user.services.deskflow.Service.ExecStart;
              };
          expected =
            if isDarwin then
              {
                program = "${signed.home.homeDirectory}/Library/Application Support/neusis/signed/org.neusis.deskflow/deskflow-core";
                qtPlugins = true;
                namesBuild = true;
                signsRealBinary = true;
                identifier = "org.neusis.deskflow";
                # reloaded, not kickstarted, which hangs on an agent parked for its copy
                restart = [ "org.nix-community.home.deskflow" ];
                signJob = true;
                failed = [ ];
              }
            else
              {
                sameService = true;
              };
        };

      # deskflow-switch is on PATH; the activation keeps the layout picked at runtime and
      # restarts deskflow only when that layout's files changed.
      test-switch-and-activation = {
        expr = {
          switch = t.hasPkg "deskflow-switch" server.home.packages;
          keepsActive = lib.hasInfix ''active=$(cat "$dir/active"'' server.home.activation.deskflow.data;
          fallsBack = lib.hasInfix "active=home" server.home.activation.deskflow.data;
          restartsOnChange = lib.hasInfix ''if [ "$deskflowWas" != "$deskflowNow" ]'' server.home.activation.deskflow.data;
          makesCert = lib.hasInfix "req -x509 -newkey rsa:2048" server.home.activation.deskflow.data;
        };
        expected = {
          switch = true;
          keepsActive = true;
          fallsBack = true;
          restartsOnChange = true;
          makesCert = true;
        };
      };

      # An existing certificate keeps its fingerprint; then none is made.
      test-existing-certificate = {
        expr =
          let
            home = deskflow { tls.certificate = "/keys/deskflow.pem"; };
          in
          {
            settings = lib.hasInfix "certificate=/keys/deskflow.pem" (file home "profiles/home/Deskflow.conf");
            checksIt = lib.hasInfix "cert=/keys/deskflow.pem" home.home.activation.deskflow.data;
          };
        expected = {
          settings = true;
          checksIt = true;
        };
      };

      # Home-manager throws on a failed assertion.
      test-default-profile-must-exist = {
        expr = t.failedAssertions (deskflow {
          defaultProfile = "nowhere";
        });
        expectedError = {
          type = "ThrownError";
          msg = "defaultProfile `nowhere` is not among the profiles";
        };
      };
      test-client-profiles-need-a-server = {
        expr = t.failedAssertions (deskflow {
          role = "client";
          profiles.home.server = "desk";
        });
        expectedError = {
          type = "ThrownError";
          msg = "a client's profiles each need `server`";
        };
      };
    };
}
