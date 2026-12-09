# Neusis deskflow home-manager module: one keyboard and mouse across machines.
#
# Runs `deskflow-core` (Deskflow 1.27's headless core) as a background service: a launchd
# agent on macOS, a systemd user service in the graphical session on Linux. No GUI. A machine
# is the server (its keyboard and mouse are shared) or a client.
#
# Layouts are named profiles: where the screens sit (server) and which server to reach
# (client). Every profile is written out at build time; the active one is picked at runtime:
#
#   deskflow-switch                 the active layout and the others
#   deskflow-switch college         switch to `college` and restart deskflow
#   deskflow-switch fingerprint     this machine's TLS fingerprint, for the peers' trust
#
# No rebuild is involved, and a rebuild keeps the layout picked at runtime (it restarts
# deskflow only when that layout's files changed).
#
# Files, in `stateDir` (~/.config/deskflow):
#   profiles/<name>/Deskflow.conf          deskflow's settings for that layout (store links)
#   profiles/<name>/deskflow-server.conf   the server's links between the screens (the
#                                          screens themselves are in Deskflow.conf)
#   Deskflow.conf -> profiles/<active>/…   what the service runs; `active` names it
#   tls/deskflow.pem                       this machine's key and certificate, made on first
#                                          activation if missing (deskflow-core never makes one)
#   tls/trusted-clients, trusted-servers   the peers' fingerprints, from `tls.trustedPeers`
# Deskflow reads tls/ beside the settings file, and keeps state such as GNOME's portal
# restore token in a separate state file, so the settings can stay read-only.
#
# TLS stays on with every peer pinned: the server listens on every interface, so on a
# shared network anyone could otherwise join as a client and receive the keystrokes.
#
# macOS: deskflow-core comes from the Deskflow app (the `deskflow` cask), whose path does not
# change across updates, so its Accessibility grant survives them; grant it once in
# System Settings → Privacy & Security → Accessibility. Do not also run the Deskflow GUI's
# own core (it listens on the same port).
#
# Or, with `darwin.signing` (ADR-0022), from nixpkgs: a launchd agent signs the package's
# deskflow-core with a fixed identity into a fixed path outside the store and restarts the
# service, which runs that copy, so the grant survives rebuilds without the cask (whose
# unnotarized app Gatekeeper may refuse). Grant the copy, under
# ~/Library/Application Support/neusis/signed/<identifier>/, once.
{ self, ... }:
{
  flake.homeModules.deskflow =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.deskflow;
      inherit (pkgs.stdenv) isDarwin;
      dir = cfg.stateDir;
      relDir = lib.removePrefix "${config.home.homeDirectory}/" dir;
      certificate =
        if cfg.tls.certificate != null then cfg.tls.certificate else "${dir}/tls/deskflow.pem";
      label = "org.nix-community.home.deskflow";
      signing = cfg.darwin.signing;
      # macOS with signing: nixpkgs' app wraps the real deskflow-core in a launcher that sets
      # QT_PLUGIN_PATH. macOS keys the grant on the program launchd starts (through a
      # launcher's exec it was refused, 2026-12-09), so the real binary is signed and the
      # agent starts the copy itself, with the plugin path the wrapper would set.
      macos = "${cfg.package}/Deskflow.app/Contents/MacOS";
      signedCore = "${config.home.homeDirectory}/Library/Application Support/neusis/signed/${signing.identifier}/deskflow-core";
      qtPluginPath = lib.makeSearchPath pkgs.qt6.qtbase.qtPluginPrefix [
        pkgs.qt6.qtbase
        pkgs.qt6.qttools
      ];
      core =
        if isDarwin && signing.enable then
          signedCore
        else if isDarwin then
          "${cfg.darwinApp}/Contents/MacOS/deskflow-core"
        else
          lib.getExe' cfg.package "deskflow-core";
      # Deskflow's clipboard under Wayland goes through the RemoteDesktop portal's clipboard,
      # which libportal has from 0.10.0; built against an older one (nixpkgs has 0.9.1),
      # deskflow leaves it out: input works, the clipboard silently does not (curiosity,
      # 2026-12-02). Until nixpkgs catches up, deskflow is built against 0.11.0, whose own
      # code already carries nixpkgs' qt6.9 patch.
      deskflowPackage =
        if !isDarwin && lib.versionOlder pkgs.libportal.version "0.10.0" then
          pkgs.deskflow.override {
            libportal = pkgs.libportal.overrideAttrs {
              version = "0.11.0";
              src = pkgs.fetchFromGitHub {
                owner = "flatpak";
                repo = "libportal";
                rev = "0.11.0";
                hash = "sha256-9p1YniRgPxHGaV8hRwIyYaIrXDcXboq3kKHZ6xrJn70=";
              };
              patches = [ ];
            };
          }
        else
          pkgs.deskflow;
      openssl = lib.getExe pkgs.openssl;

      # Every screen a layout names: the links' sources and targets.
      screensOf =
        p: lib.unique (lib.attrNames p.links ++ lib.concatMap lib.attrValues (lib.attrValues p.links));

      layoutFile =
        p:
        let
          lines = section: body: [ "section: ${section}" ] ++ body ++ [ "end" ];
        in
        lib.concatStringsSep "\n" (
          lines "links" (
            lib.concatLists (
              lib.mapAttrsToList (
                s: dirs: [ "\t${s}:" ] ++ lib.mapAttrsToList (d: t: "\t\t${d} = ${t}") dirs
              ) p.links
            )
          )
          ++ [ "" ]
          ++ lines "options" (lib.mapAttrsToList (k: v: "\t${k} = ${toString v}") p.options)
        )
        + "\n";

      settingsFile =
        name: p:
        lib.generators.toINI { } (
          lib.recursiveUpdate (
            {
              core = {
                computerName = cfg.screenName;
                inherit (cfg) port;
              };
              security = {
                tlsEnabled = cfg.tls.enable;
                inherit certificate;
                checkPeerFingerprints = true;
              };
              log = {
                level = cfg.logLevel;
                toFile = false;
              };
            }
            // lib.optionalAttrs (cfg.role == "server") {
              server = {
                externalConfig = true;
                externalConfigFile = "${dir}/profiles/${name}/deskflow-server.conf";
              };
            }
            // lib.optionalAttrs (cfg.role == "client") {
              client.remoteHost = p.server;
            }
            # Deskflow 1.27 takes the screens from the settings, one group each (a `screens`
            # section in the layout file is ignored), with the screen's other names.
            // lib.optionalAttrs (cfg.role == "server") (
              lib.listToAttrs (
                map (
                  screen:
                  lib.nameValuePair "computer_${screen}" (
                    {
                      name = screen;
                    }
                    // lib.optionalAttrs (p.aliases ? ${screen}) {
                      aliases = lib.concatStringsSep ", " p.aliases.${screen};
                    }
                  )
                ) (screensOf p)
              )
            )
          ) p.settings
        );

      peersFile = lib.concatMapStrings (f: "${f}\n") cfg.tls.trustedPeers;

      # Point Deskflow.conf at the active layout (kept across rebuilds, `default` if it is
      # gone), and make the certificate if there is none. Used by the activation and by
      # deskflow-switch.
      select = ''
        dir=${lib.escapeShellArg dir}
        active=$(cat "$dir/active" 2>/dev/null || true)
        if [ -z "$active" ] || [ ! -e "$dir/profiles/$active/Deskflow.conf" ]; then
          active=${lib.escapeShellArg cfg.defaultProfile}
        fi
        printf '%s\n' "$active" > "$dir/active"
        ln -sfn "profiles/$active/Deskflow.conf" "$dir/Deskflow.conf"
      '';
      makeCert = lib.optionalString cfg.tls.enable ''
        cert=${lib.escapeShellArg certificate}
        if [ ! -e "$cert" ]; then
          mkdir -p "$(dirname "$cert")"
          tmp=$(mktemp -d)
          ${openssl} req -x509 -newkey rsa:2048 -nodes -sha256 -days 3650 -subj /CN=Deskflow \
            -keyout "$tmp/key.pem" -out "$tmp/cert.pem" 2>/dev/null
          cat "$tmp/key.pem" "$tmp/cert.pem" > "$cert"
          chmod 600 "$cert"
          rm -rf "$tmp"
          echo "deskflow: made a TLS certificate; give the peers its fingerprint (deskflow-switch fingerprint)"
        fi
      '';
      # macOS: stop the server and let launchd start it again (KeepAlive), rather than
      # `launchctl kickstart -k`: a server kickstarted from comin's deploy came up connected
      # but never saw the pointer reach an edge (rogue, 2026-12-02 18:07), while one launchd
      # restarted itself, or one kickstarted from the login session, did.
      restart =
        if isDarwin then
          ''/bin/launchctl kill SIGTERM "gui/$(id -u)/${label}" 2>/dev/null || true''
        else
          "${pkgs.systemd}/bin/systemctl --user try-restart deskflow.service 2>/dev/null || true";

      deskflowSwitch = pkgs.writeShellApplication {
        name = "deskflow-switch";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          dir=${lib.escapeShellArg dir}
          list() {
            active=$(cat "$dir/active" 2>/dev/null || true)
            shopt -s nullglob
            found=
            for p in "$dir"/profiles/*/; do
              found=1
              p=$(basename "$p")
              if [ "$p" = "$active" ]; then echo "* $p"; else echo "  $p"; fi
            done
            [ -n "$found" ] || echo "  (none yet: activate the home that enables neusis.deskflow)"
          }
          case "''${1:-}" in
            "" | status | list)
              echo "deskflow ${cfg.role} as ${cfg.screenName}; layouts (* = active):"
              list
              ;;
            fingerprint)
              ${openssl} x509 -in ${lib.escapeShellArg certificate} -outform der \
                | sha256sum | cut -d' ' -f1 | sed 's/^/v2:sha256:/'
              ;;
            -h | --help | help)
              echo "usage: deskflow-switch [status | <layout> | fingerprint]"
              ;;
            *)
              if [ ! -e "$dir/profiles/$1/Deskflow.conf" ]; then
                echo "deskflow-switch: no layout '$1'; there are:" >&2
                list >&2
                exit 1
              fi
              printf '%s\n' "$1" > "$dir/active"
              ${select}
              ${restart}
              echo "deskflow: layout $1"
              ;;
          esac
        '';
      };

      profileType = lib.types.submodule {
        options = {
          server = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            example = "rogue";
            description = "Client: the server to connect to (a host name or address).";
          };
          links = lib.mkOption {
            type = lib.types.attrsOf (lib.types.attrsOf lib.types.str);
            default = { };
            example = {
              rogue.right = "curiosity";
              curiosity.left = "rogue";
            };
            description = ''
              Server: the screen layout, per screen the neighbour in each direction (`left`,
              `right`, `up`, `down`). Each direction is one-way, so give both.
            '';
          };
          aliases = lib.mkOption {
            type = lib.types.attrsOf (lib.types.listOf lib.types.str);
            default = { };
            example = {
              curiosity = [ "bbaum-pc-7" ];
            };
            description = "Server: other names a screen connects under (another OS on the same machine).";
          };
          options = lib.mkOption {
            type = lib.types.attrsOf (
              lib.types.oneOf [
                lib.types.str
                lib.types.int
                lib.types.bool
              ]
            );
            default = { };
            description = "Server: the layout's `options` section (switchDelay, …).";
          };
          settings = lib.mkOption {
            type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
            default = { };
            description = "Extra Deskflow.conf settings for this layout, by section.";
          };
        };
      };
    in
    {
      options.neusis.deskflow = {
        enable = lib.mkEnableOption "Deskflow keyboard and mouse sharing as a background service";
        role = lib.mkOption {
          type = lib.types.enum [
            "server"
            "client"
          ];
          description = "server: share this machine's keyboard and mouse; client: be controlled.";
        };
        screenName = lib.mkOption {
          type = lib.types.str;
          description = "This machine's name in the layouts.";
        };
        port = lib.mkOption {
          type = lib.types.port;
          default = 24800;
        };
        defaultProfile = lib.mkOption {
          type = lib.types.str;
          description = "The layout used until another is picked with deskflow-switch.";
        };
        profiles = lib.mkOption {
          type = lib.types.attrsOf profileType;
          description = "Named layouts, switched at runtime with deskflow-switch.";
        };
        tls = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "TLS with every peer's fingerprint pinned.";
          };
          certificate = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = ''
              This machine's key and certificate (one PEM). Default tls/deskflow.pem in
              `stateDir`, made on first activation. Point it at an existing one to keep its
              fingerprint, which the peers already trust.
            '';
          };
          trustedPeers = lib.mkOption {
            type = lib.types.listOf (lib.types.strMatching "v2:sha256:[0-9a-f]{64}");
            default = [ ];
            description = ''
              The peers' fingerprints (`deskflow-switch fingerprint` on each): the clients a
              server accepts, or the servers a client accepts.
            '';
          };
        };
        logLevel = lib.mkOption {
          # The levels deskflow 1.27 knows; it takes anything else as INFO, silently.
          type = lib.types.enum [
            "FATAL"
            "ERROR"
            "WARNING"
            "INFO"
            "DEBUG"
            "VERBOSE"
          ];
          default = "INFO";
        };
        stateDir = lib.mkOption {
          type = lib.types.str;
          default = "${config.xdg.configHome}/deskflow";
          defaultText = lib.literalExpression ''"''${config.xdg.configHome}/deskflow"'';
          description = "Where the layouts, the active one and tls/ live.";
        };
        darwinApp = lib.mkOption {
          type = lib.types.str;
          default = "/Applications/Deskflow.app";
          description = "macOS without `darwin.signing`: the Deskflow app whose deskflow-core runs (the cask's).";
        };
        package = lib.mkOption {
          type = lib.types.package;
          default = deskflowPackage;
          defaultText = lib.literalExpression "pkgs.deskflow, on Linux built against libportal 0.11.0 while nixpkgs' is older than 0.10.0";
          description = "The Deskflow package whose deskflow-core runs (Linux, and macOS with `darwin.signing`).";
        };
        darwin.signing = {
          enable = lib.mkEnableOption ''
            running deskflow-core from the package, as a copy signed with a fixed identity
            (macOS only, ADR-0022), so its Accessibility grant survives rebuilds'';
          keyFile = lib.mkOption {
            type = lib.types.str;
            example = "/Users/ank/.config/neusis/codesign-ank.pem";
            description = "Runtime path to the PEM private key (a home secret's fixed path). Never a store path.";
          };
          certFile = lib.mkOption {
            type = lib.types.path;
            description = "The identity's PEM certificate (public).";
          };
          identifier = lib.mkOption {
            type = lib.types.str;
            default = "dev.leoank.deskflow";
            description = "The code-signing identifier; changing it costs a re-grant.";
          };
        };
      };

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          {
            assertions = [
              {
                assertion = cfg.profiles ? ${cfg.defaultProfile};
                message = "neusis.deskflow.defaultProfile `${cfg.defaultProfile}` is not among the profiles.";
              }
              {
                assertion = cfg.role != "client" || lib.all (p: p.server != null) (lib.attrValues cfg.profiles);
                message = "neusis.deskflow: a client's profiles each need `server`.";
              }
              {
                assertion = lib.hasPrefix "${config.home.homeDirectory}/" dir;
                message = "neusis.deskflow.stateDir must be under the home directory.";
              }
            ];

            home.packages = [ deskflowSwitch ];

            home.file = lib.mkMerge (
              lib.mapAttrsToList (
                name: p:
                {
                  "${relDir}/profiles/${name}/Deskflow.conf".text = settingsFile name p;
                }
                // lib.optionalAttrs (cfg.role == "server") {
                  "${relDir}/profiles/${name}/deskflow-server.conf".text = layoutFile p;
                }
              ) cfg.profiles
              ++ [
                (lib.optionalAttrs cfg.tls.enable {
                  "${relDir}/tls/${if cfg.role == "server" then "trusted-clients" else "trusted-servers"}".text =
                    peersFile;
                })
              ]
            );

            # Before the files change: what the active layout resolves to; after: point
            # Deskflow.conf at it again, make the certificate, and restart deskflow only if
            # the layout's files changed.
            home.activation.deskflowBefore = lib.hm.dag.entryBefore [ "writeBoundary" ] ''
              deskflowWas=$(cat ${lib.escapeShellArg dir}/Deskflow.conf ${lib.escapeShellArg dir}/profiles/"$(cat ${lib.escapeShellArg dir}/active 2>/dev/null)"/deskflow-server.conf 2>/dev/null | sha256sum || true)
            '';
            home.activation.deskflow = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
              run mkdir -p ${lib.escapeShellArg dir}
              ${select}
              ${makeCert}
              deskflowNow=$(cat "$dir/Deskflow.conf" "$dir/profiles/$active/deskflow-server.conf" 2>/dev/null | sha256sum || true)
              if [ "$deskflowWas" != "$deskflowNow" ]; then
                ${restart}
              fi
            '';
          }

          # A job of its own, not activation: the key is a home secret, decrypted by agenix's
          # own agent at login and beside activation. Its program names the build, so an
          # update reloads (and so reruns) it.
          (lib.mkIf (isDarwin && signing.enable) {
            launchd.agents.deskflow-sign = {
              enable = true;
              config = {
                ProgramArguments = [
                  "${pkgs.bash}/bin/bash"
                  "-c"
                  (self.neusis.lib.darwinSigning.mkSignScript {
                    inherit pkgs;
                    inherit (signing) identifier keyFile certFile;
                    name = "deskflow-core";
                    program = "${macos}/.deskflow-core-wrapped";
                    dir = builtins.dirOf signedCore;
                    # a reload, not `kickstart -k`: before the first signing launchd parks
                    # the agent waiting for the copy, and a kickstart hangs (kanata, 2026-11-27)
                    onChange = ''
                      ${pkgs.coreutils}/bin/timeout 20 /bin/launchctl bootout "gui/$(id -u)/${label}" || true
                      ${pkgs.coreutils}/bin/timeout 20 /bin/launchctl bootstrap "gui/$(id -u)" \
                        ${lib.escapeShellArg "${config.home.homeDirectory}/Library/LaunchAgents/${label}.plist"} \
                        || warn "could not reload deskflow"
                    '';
                  })
                ];
                RunAtLoad = true;
                StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/deskflow-sign.log";
              };
            };
          })

          (lib.mkIf isDarwin {
            launchd.agents.deskflow = {
              enable = true;
              config = {
                ProgramArguments = [
                  core
                  cfg.role
                  "-s"
                  "${dir}/Deskflow.conf"
                ];
                RunAtLoad = true;
                KeepAlive = true;
                ProcessType = "Interactive";
                EnvironmentVariables = lib.mkIf signing.enable {
                  QT_PLUGIN_PATH = qtPluginPath;
                  # the build the copy should be, so an update changes the plist
                  NEUSIS_DESKFLOW_BUILD = "${macos}/.deskflow-core-wrapped";
                };
                StandardOutPath = "${config.home.homeDirectory}/Library/Logs/deskflow.log";
                StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/deskflow.log";
              };
            };
          })

          (lib.mkIf (!isDarwin) {
            systemd.user.services.deskflow = {
              Unit = {
                Description = "Deskflow ${cfg.role} (${cfg.screenName})";
                After = [ "graphical-session.target" ];
                PartOf = [ "graphical-session.target" ];
              };
              Service = {
                ExecStart = "${core} ${cfg.role} -s ${dir}/Deskflow.conf";
                Restart = "on-failure";
                RestartSec = 3;
              };
              Install.WantedBy = [ "graphical-session.target" ];
            };
          })
        ]
      );
    };
}
