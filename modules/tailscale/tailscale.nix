# Neusis tailscale system module — agnostic (NixOS + nix-darwin).
#
# Exported as `nixosModules.tailscale` and `darwinModules.tailscale`. Runs ONE system-wide tailscaled at a time, but lets
# you declare several named *profiles* (distinct tailnet logins) and switch
# between them at runtime. Exactly one profile is active at any moment — this
# is Tailscale's built-in "fast user switching" (`tailscale switch`), not
# multiple daemons. For genuinely concurrent tailnets, see the future tsnet
# application-proxy path (docs/history/tailmux-proxy-spec.md).
#
# A machine whose lab has `tailnets` only enables it: each is a profile, with its secrets.
# Outside a lab, configure via `neusis.tailscale`:
#
#   imports = [ self.darwinModules.tailscale ];
#   neusis.tailscale = {
#     enable = true;
#     defaultProfile = "work";
#     profiles.work = {
#       authKeyFile = config.age.secrets.tsAuthKeyWork.path;
#       hostName = "laptop";
#       forceHostName = true;
#       tailnetOrg = "example.github";
#       clientIdFile = config.age.secrets.tsClientId.path;
#       clientSecretFile = config.age.secrets.tsClientSecret.path;
#       disableKeyExpiry = true;
#     };
#     profiles.lab.authKeyFile = config.age.secrets.tsAuthKeyLab.path;
#   };
#
# Ported verbatim from the old `neusis.tailscale` (modules/nixos/tailscale.nix):
# persistent/ephemeral auth keys, custom `--hostname`, OAuth force-claim
# hostname, OAuth disable-key-expiry. The old `isUserSpace` flag was dead code
# (declared, never wired) and is intentionally dropped — a single system daemon
# uses the kernel tun; userspace networking belongs to the tsnet path.
#
# ONE MODULE FOR TWO PLATFORMS: the autoconnect daemon needs `launchd.daemons` on
# Darwin and `systemd.services` on NixOS, option keys that don't exist on the other
# platform. `lib.mkIf` still registers the option PATH (an error there), and a condition
# on `pkgs.stdenv` recurses, since deciding a top-level key forces nixpkgs. The `_class`
# module argument (`nixos`, `darwin`) is known before either, so `lib.optionalAttrs` on
# it leaves the foreign key out (ADR-0044). nix-darwin `services.tailscale`
# only runs `tailscaled` (no auth), so the Darwin branch adds a launchd
# bring-up; NixOS `services.tailscale` supplies the daemon + firewall and gets
# a systemd unit (kept uniform with Darwin rather than using nixpkgs'
# `authKeyFile` autoconnect, so the nickname / force-claim sequencing matches).
{ self, ... }:
let
  # OAuth helper scripts shipped next to this module (OS-agnostic curl/jq).
  forceClaimScript = ./force-claim.sh;
  disableExpiryScript = ./disable-key-expiry.sh;

  mkProfileType =
    lib:
    lib.types.submodule {
      options = {
        authKeyFile = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            Runtime path to a file holding this profile's tailscale auth key
            (typically an agenix secret `.path`). Passed to the CLI as
            `--auth-key file:<path>`, so it is read at connect time and never
            embedded in the store. `null` ⇒ interactive login.
          '';
        };
        hostName = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Device hostname advertised on this profile's tailnet (`--hostname`).";
        };
        acceptRoutes = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Accept the subnet routes other devices on this profile's tailnet
            advertise (`--accept-routes`). On Linux an accepted route wins
            over the local network, so one overlapping the machine's own LAN
            cuts it off. On NixOS this also needs `useRoutingFeatures`
            "client" or "both" (the default "client" does).
          '';
        };
        acceptDns = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Use the tailnet's DNS settings, MagicDNS included (`--accept-dns`).
          '';
        };
        extraUpFlags = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [
            "--ssh"
            "--accept-routes"
          ];
          description = "Extra flags applied via `tailscale up` while this profile is active.";
        };
        ephemeral = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Informational: documents that `authKeyFile` points at an ephemeral
            key (successor to the old `isPersistent` flag). The key file is
            authoritative; this changes no behaviour on its own.
          '';
        };
        forceHostName = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            After connecting, force-claim the exact `hostName` on this tailnet
            via the OAuth API: conflicting devices are renamed to
            `<name>-old-<timestamp>` (never deleted), then this device takes
            the exact name. Requires `hostName`, `tailnetOrg`, `clientIdFile`,
            `clientSecretFile`.
          '';
        };
        deleteOfflineConflicts = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            With `forceHostName`: delete a conflicting device that is offline
            instead of renaming it to `<name>-old-<timestamp>` (an online one
            is still renamed). For a machine that joins as a new device on
            every boot (a live disk), whose previous selves would otherwise
            pile up in the tailnet.
          '';
        };
        tailnetOrg = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "example.github";
          description = "Tailnet organisation, used by the force-claim / disable-key-expiry OAuth calls.";
        };
        clientIdFile = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Runtime path to the OAuth client-ID file.";
        };
        clientSecretFile = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = "Runtime path to the OAuth client-secret file.";
        };
        disableKeyExpiry = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            After connecting, mark this device's key non-expiring via the OAuth
            API. Requires `tailnetOrg`, `clientIdFile`, `clientSecretFile`.
          '';
        };
      };
    };

  # `neusis ts switch <name>`: make `<name>` the active system profile — creating it
  # from its auth key on first use — then apply its preferences and any OAuth
  # post-connect steps. Reused verbatim as the boot autoconnect for the
  # default profile.
  mkProfileScript =
    pkgs: lib: tsPackage: name: profile:
    let
      upFlags = [
        "--accept-routes=${lib.boolToString profile.acceptRoutes}"
        "--accept-dns=${lib.boolToString profile.acceptDns}"
      ]
      ++ profile.extraUpFlags
      ++ lib.optionals (profile.hostName != null) [
        "--hostname"
        profile.hostName
      ];
    in
    pkgs.writeShellApplication {
      name = "neusis-ts-${name}";
      runtimeInputs = [
        tsPackage
        pkgs.jq
        pkgs.curl
        pkgs.coreutils
        pkgs.bash
      ];
      text = ''
        # Make "${name}" the active system-wide tailscale profile.
        # Only one profile is active at a time (Tailscale fast switching).
        ${lib.optionalString (profile.forceHostName || profile.disableKeyExpiry) ''

          # The OAuth steps below read root-only agenix secrets: run as root
          # (the boot autoconnect already is).
          if [ "$(id -u)" -ne 0 ]; then exec sudo "$0" "$@"; fi
        ''}
        # Wait for tailscaled to become reachable (boot ordering is
        # best-effort, especially under Darwin launchd).
        n=0
        while [ "$n" -lt 60 ]; do
          if tailscale status --json >/dev/null 2>&1; then break; fi
          n=$((n + 1))
          sleep 1
        done

        if tailscale switch "${name}" >/dev/null 2>&1; then
          echo "[neusis-ts] switched to existing profile: ${name}"
        else
          echo "[neusis-ts] creating/authenticating profile: ${name}"
          # `login` is the add-account verb; with a different tailnet's key it
          # creates a fresh profile instead of re-auth'ing the current one.
          tailscale login ${
            lib.optionalString (profile.authKeyFile != null) "--auth-key file:${profile.authKeyFile}"
          } ${lib.optionalString (profile.hostName != null) "--hostname ${profile.hostName}"}
          # Stable nickname so future `tailscale switch ${name}` is instant.
          tailscale set --nickname "${name}" || true
        fi

        # Apply preferences (idempotent).
        tailscale up ${lib.escapeShellArgs upFlags}
        ${lib.optionalString profile.forceHostName ''

          # Force-claim the exact hostname on this tailnet (OAuth API).
          TS_CLIENT_ID_FILE=${profile.clientIdFile} \
          TS_CLIENT_SECRET_FILE=${profile.clientSecretFile} \
          TAILNET_ORG=${profile.tailnetOrg} \
          NODE_NAME=${profile.hostName} \
          DELETE_OFFLINE_CONFLICTS=${if profile.deleteOfflineConflicts then "1" else "0"} \
            bash ${forceClaimScript}
        ''}
        ${lib.optionalString profile.disableKeyExpiry ''

          # Disable key expiry for this device (OAuth API).
          TS_CLIENT_ID_FILE=${profile.clientIdFile} \
          TS_CLIENT_SECRET_FILE=${profile.clientSecretFile} \
            bash ${disableExpiryScript}
        ''}
      '';
    };
in
{
  flake.systemModules.tailscale =
    {
      config,
      _class,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.tailscale;

      # The lab's tailnets, each a profile of its name, and their secrets, named after their
      # files. A machine in no lab, or without agenix, declares its own profiles.
      tailnets = if config.neusis.lab == null then { } else config.neusis.lab.tailnets;
      secretName = file: lib.removeSuffix ".age" (baseNameOf file);
      # each secret's name and the files that claim it
      secretsByName = lib.mapAttrs (_: lib.unique) (
        lib.groupBy secretName (
          lib.concatMap (
            t:
            map toString [
              t.authKeyFile
              t.clientIdFile
              t.clientSecretFile
            ]
          ) (lib.attrValues tailnets)
        )
      );
      secretPath = file: config.age.secrets.${secretName file}.path;

      isDarwin = _class == "darwin";
      isLinux = _class == "nixos";

      scriptFor = name: profile: mkProfileScript pkgs lib cfg.package name profile;
      defaultScript =
        mkProfileScript pkgs lib cfg.package cfg.defaultProfile
          cfg.profiles.${cfg.defaultProfile};
    in
    {
      imports = [
        self.systemModules.context
        self.systemModules.cli
      ];

      options.neusis.tailscale = {
        enable = lib.mkEnableOption "neusis-managed system tailscale (single active tailnet, switchable profiles)";

        package = lib.mkOption {
          type = lib.types.package;
          default = pkgs.tailscale;
          defaultText = lib.literalExpression "pkgs.tailscale";
          description = "The tailscale package providing the daemon + CLI.";
        };

        profiles = lib.mkOption {
          type = lib.types.attrsOf (mkProfileType lib);
          default = { };
          description = ''
            Named tailnet profiles. Each is a distinct login (its own
            account/tailnet); only one is active system-wide at a time, and each
            is switched to with `neusis ts switch <name>`.
          '';
        };

        defaultProfile = lib.mkOption {
          type = lib.types.str;
          description = ''
            Name of the profile brought up automatically at boot (must be a key
            of `profiles`). Switch away at runtime with `neusis ts switch <other>` /
            `tailscale switch <other>`.
          '';
        };

        autoConnect = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Bring up `defaultProfile` automatically at boot.";
        };

        openFirewall = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "NixOS only: open the tailscale UDP port in the firewall.";
        };

        useRoutingFeatures = lib.mkOption {
          type = lib.types.enum [
            "none"
            "client"
            "server"
            "both"
          ];
          default = "client";
          description = ''
            NixOS only: forwarded to nixpkgs `services.tailscale.useRoutingFeatures`
            (reverse-path / IP-forward sysctls for exit-node & subnet-router use).
          '';
        };

        overrideLocalDns = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Darwin only: forwarded to nix-darwin `services.tailscale.overrideLocalDns`
            (pins 100.100.100.100 as the sole resolver).
          '';
        };
      };

      config = lib.mkMerge [
        # The lab's tailnets: joined under the machine's own name, claimed if another device has
        # it, with a key that does not expire.
        (lib.mkIf cfg.enable (
          {
            neusis.tailscale.profiles = lib.mapAttrs (_: t: {
              authKeyFile = secretPath t.authKeyFile;
              hostName = config.networking.hostName;
              forceHostName = true;
              tailnetOrg = t.org;
              clientIdFile = secretPath t.clientIdFile;
              clientSecretFile = secretPath t.clientSecretFile;
              disableKeyExpiry = true;
              acceptRoutes = lib.mkDefault t.acceptRoutes;
            }) tailnets;
            neusis.tailscale.defaultProfile = lib.mkMerge (
              lib.mapAttrsToList (name: t: lib.mkIf t.default (lib.mkDefault name)) tailnets
            );
          }
          // lib.optionalAttrs (options ? age) {
            age.secrets = lib.listToAttrs (
              lib.concatMap (
                t:
                map (f: lib.nameValuePair (secretName f) { rekeyFile = f; }) [
                  t.authKeyFile
                  t.clientIdFile
                  t.clientSecretFile
                ]
              ) (lib.attrValues tailnets)
            );
          }
        ))

        # Cross-platform core (all keys exist on both). `services.tailscale`
        # exists on both platforms; its platform-only SUB-options are gated
        # deep (a value-level `optionalAttrs`, safe because the `services` key
        # is present unconditionally).
        (lib.mkIf cfg.enable {
          assertions =
            lib.mapAttrsToList (name: files: {
              assertion = lib.length files == 1;
              message = "neusis.tailscale: the lab's tailnets have ${toString (lib.length files)} secrets called `${name}`: ${lib.concatStringsSep ", " files}. A secret goes by its file's name, so give each a name of its own";
            }) secretsByName
            ++ [
              {
                assertion = (!cfg.autoConnect) || (cfg.profiles ? ${cfg.defaultProfile});
                message = "neusis.tailscale.defaultProfile '${cfg.defaultProfile}' is not defined in profiles.";
              }
            ];
          neusis.cli.enable = true;
          environment.systemPackages = [
            cfg.package
            self.packages.${pkgs.stdenv.hostPlatform.system}.neusis-ts
          ];
          # where neusis-ts finds them (cli.nix)
          environment.etc = lib.mapAttrs' (
            name: profile: lib.nameValuePair "neusis/ts/${name}" { source = scriptFor name profile; }
          ) cfg.profiles;

          services.tailscale = {
            enable = true;
            package = cfg.package;
          }
          // lib.optionalAttrs isLinux {
            openFirewall = cfg.openFirewall;
            useRoutingFeatures = cfg.useRoutingFeatures;
          }
          // lib.optionalAttrs isDarwin {
            overrideLocalDns = cfg.overrideLocalDns;
          };
        })

        # NixOS autoconnect: a systemd unit after tailscaled. `optionalAttrs
        # isLinux` omits `systemd` entirely on Darwin.
        (lib.optionalAttrs isLinux {
          systemd.services.neusis-tailscale-autoconnect = lib.mkIf (cfg.enable && cfg.autoConnect) {
            description = "Bring up the default neusis tailscale profile (${cfg.defaultProfile})";
            after = [
              "tailscaled.service"
              "network-online.target"
            ];
            wants = [
              "tailscaled.service"
              "network-online.target"
            ];
            wantedBy = [ "multi-user.target" ];
            serviceConfig = {
              # Started once the script runs, not once it is done: a login waits as long as
              # there is no network, and a oneshot held up the boot and every switch with it.
              # Not a time limit, which would cut off a login that is only slow.
              Type = "exec";
              RemainAfterExit = true;
              ExecStart = lib.getExe defaultScript;
            };
          };
        })

        # Darwin autoconnect: launchd daemon (nix-darwin never `up`s). KeepAlive
        # SuccessfulExit=false ⇒ retry until it connects, then stop.
        # `optionalAttrs isDarwin` omits `launchd` entirely on NixOS.
        (lib.optionalAttrs isDarwin {
          # nix-darwin's tailscale module owns /etc/resolver/ts.net and replaces it
          # only when tailscaled's copy matches a hash it knows. tailscaled (1.104)
          # now writes an IPv6 nameserver line as well, a copy nix-darwin doesn't know,
          # so every activation after tailscaled rewrote the file stopped with
          # "Unexpected files in /etc" (2026-11-19).
          # The condition is on the entry: on its value alone, the entry would exist
          # with the module imported and not enabled.
          environment.etc."resolver/ts.net" = lib.mkIf cfg.enable {
            knownSha256Hashes = [
              # "# Added by tailscaled\nnameserver 100.100.100.100\nnameserver fd7a:115c:a1e0::53\n"
              "57960503f4bd6e8afe1c6543597386a5af61efdec1bb5b8b0f42960670c1b352"
            ];
          };

          launchd.daemons.neusis-tailscale-autoconnect = lib.mkIf (cfg.enable && cfg.autoConnect) {
            serviceConfig = {
              Label = "org.neusis.tailscale-autoconnect";
              # At boot launchd starts it before the store is mounted, and gives up on it.
              ProgramArguments = [
                "/bin/sh"
                "-c"
                ''/bin/wait4path /nix/store && exec "$0"''
                (lib.getExe defaultScript)
              ];
              RunAtLoad = true;
              KeepAlive = {
                SuccessfulExit = false;
              };
            };
          };
        })
      ];
    };
}
