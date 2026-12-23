# Distributed builds — CONSUMER side (agnostic module).
#
# Part of `nixosModules.builds` and `darwinModules.builds`. Import it on any machine that should
# offload builds. In a lab with builders `neusis.builds.client.enable` is enough; outside one:
#
#   imports = [ self.darwinModules.builds ];
#   neusis.builds.client = {
#     enable   = true;
#     builders = config.neusis.lab.builders;   # or any list
#     sshKey   = config.age.secrets.remoteBuildKey.path;
#   };
#
# It turns each builder EXCEPT the local host (matched by hostName) into a
# `nix.buildMachines` entry, enables distributed builds, pins each
# builder's SSH host key via `programs.ssh.knownHosts`, and gives the
# builders a short SSH connect timeout so an unreachable one is skipped in
# seconds rather than stalling the build. Self-contained —
# the builder list is passed in, so the module is reusable on its own.
#
# Each builder entry is an attrset:
#   { hostName; sshUser; systems; maxJobs; speedFactor;
#     supportedFeatures; mandatoryFeatures; hostPubkey;
#     sshKey ? <module default>; clients ? <every host>; }
# `clients`, when present, lists the only hosts (by networking.hostName) offered that builder.
#
# With `runtimeFile` set, the builders live in that root-owned file instead of
# `nix.buildMachines` (`builders = @<file>`, which Nix reads on every build:
# EXP-20261218-g76ptd), so they can be added and removed without a switch
# (`neusis builders`). The first activation seeds it from `builders`, kept as
# `/etc/nix/builders.default` for `neusis builders reset`; later switches leave it alone.
{ self, ... }:
{
  flake.systemModules.builds =
    {
      config,
      lib,
      pkgs,
      _class,
      ...
    }:
    let
      cfg = config.neusis.builds.client;
      lab = config.neusis.lab;
      host = config.networking.hostName;
      keep =
        b:
        !(cfg.excludeLocalhost && b.hostName == host)
        && ((b.clients or null) == null || builtins.elem host b.clients);
      active = builtins.filter keep cfg.builders;
      machines = map (b: {
        inherit (b)
          hostName
          sshUser
          systems
          maxJobs
          speedFactor
          supportedFeatures
          mandatoryFeatures
          ;
        protocol = cfg.protocol;
        sshKey = b.sshKey or cfg.sshKey;
      }) active;
      # nix's machines format; the host-key column stays empty since the keys are pinned in
      # known_hosts below (the CLI writes it for builders added at runtime)
      list = l: if l == [ ] then "-" else lib.concatStringsSep "," l;
      line =
        m:
        lib.concatStringsSep " " [
          "${m.protocol}://${m.sshUser}@${m.hostName}"
          (list m.systems)
          m.sshKey
          (toString m.maxJobs)
          (toString m.speedFactor)
          (list m.supportedFeatures)
          (list m.mandatoryFeatures)
          "-"
        ];
      sshOpts = "-o ConnectTimeout=${toString cfg.connectTimeout} -o ServerAliveInterval=15 -o ServerAliveCountMax=4";
      # from the system being activated, not /etc: on darwin a comin switch that adds an /etc
      # file reloads activate-system, which relinks /etc to the boot profile's (still the old)
      # system mid-activation (2026-12-21)
      seed = ''
        if [ ! -e ${cfg.runtimeFile} ]; then
          install -m 0644 "$systemConfig/etc/nix/builders.default" ${cfg.runtimeFile}
        fi
      '';
    in
    {
      imports = [
        self.systemModules.context
        self.systemModules.cli
      ];

      options.neusis.builds.client = {
        enable = lib.mkEnableOption "nix distributed-builds consumer side";

        builders = lib.mkOption {
          type = lib.types.listOf lib.types.attrs;
          default = if lab == null then [ ] else lab.builders;
          defaultText = lib.literalMD "the builders of the labs in the lab's `builds.from`";
          description = ''
            Builder specs to offer as `nix.buildMachines`. Each entry:
            `{ hostName; sshUser; systems; maxJobs; speedFactor;
            supportedFeatures; mandatoryFeatures; hostPubkey; sshKey?; clients?; }`.
            The entry whose `hostName` matches this host is dropped (see
            `excludeLocalhost`), and so is one whose `clients` does not name it.
          '';
        };

        sshKey = lib.mkOption {
          type = lib.types.str;
          default =
            if lab != null && lab.builds.keyFile != null then
              config.age.secrets.remoteBuildKey.path
            else
              "/etc/nix/remote-build-key";
          defaultText = lib.literalMD "the lab's `builds.keyFile`, decrypted, else `/etc/nix/remote-build-key`";
          description = ''
            Default path to the private key used to reach builders. A
            builder entry may override it with its own `sshKey`.
          '';
        };

        protocol = lib.mkOption {
          type = lib.types.enum [
            "ssh"
            "ssh-ng"
          ];
          default = "ssh-ng";
          description = "SSH store protocol used to talk to builders.";
        };

        useSubstitutes = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Let builders fetch dependencies from substituters directly
            rather than copying every input over SSH (nix
            `builders-use-substitutes`).
          '';
        };

        connectTimeout = lib.mkOption {
          type = lib.types.nullOr lib.types.ints.positive;
          default = 10;
          description = ''
            Seconds SSH waits to connect to a builder (`ConnectTimeout`) before Nix
            gives up on it and tries the next builder, or builds locally when this
            host can. Without it an unreachable builder holds each derivation for the
            system's TCP timeout. Keepalives also drop a builder that vanishes
            mid-build within about a minute. `null` leaves SSH's defaults.
          '';
        };

        runtimeFile = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "/etc/nix/builders";
          description = ''
            Keep the builders in this root-owned file, editable at runtime
            (`neusis builders list|add|rm|reset`), instead of `nix.buildMachines`.
            Seeded from `builders` when missing; a switch never overwrites it.
          '';
        };

        excludeLocalhost = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Drop the builder whose `hostName` equals this host's name.";
        };
      };

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          {
            nix.distributedBuilds = true;
            nix.settings.builders-use-substitutes = cfg.useSubstitutes;

            nix.buildMachines = lib.mkIf (cfg.runtimeFile == null) machines;

            # Pin builder host keys for SSH verification (used by nix's ssh
            # transport in place of a base64 publicHostKey).
            programs.ssh.knownHosts = builtins.listToAttrs (
              map (b: lib.nameValuePair b.hostName { publicKey = b.hostPubkey; }) active
            );

            # nix-daemon runs ssh as root, which reads the system ssh_config.
            programs.ssh.extraConfig = lib.mkIf (cfg.connectTimeout != null && active != [ ]) ''
              Host ${lib.concatMapStringsSep " " (b: b.hostName) active}
                ConnectTimeout ${toString cfg.connectTimeout}
                ServerAliveInterval 15
                ServerAliveCountMax 4
            '';
          }

          (lib.mkIf (cfg.runtimeFile != null) (
            {
              environment.etc."nix/builders.default".text = lib.concatMapStrings (m: line m + "\n") machines;
              nix.settings.builders = "@${cfg.runtimeFile}";
              neusis.cli.enable = true;
              environment.systemPackages = [
                self.packages.${pkgs.stdenv.hostPlatform.system}.neusis-builders
              ];
            }
            # ssh options for builders added at runtime too, which the Host block above can't name
            // lib.optionalAttrs (_class == "nixos") {
              system.activationScripts.neusis-builders = {
                deps = [ "etc" ];
                text = seed;
              };
              systemd.services.nix-daemon.environment = lib.mkIf (cfg.connectTimeout != null) {
                NIX_SSHOPTS = sshOpts;
              };
            }
            // lib.optionalAttrs (_class == "darwin") {
              system.activationScripts.postActivation.text = lib.mkAfter seed;
              launchd.daemons.nix-daemon.serviceConfig.EnvironmentVariables =
                lib.mkIf (cfg.connectTimeout != null)
                  {
                    NIX_SSHOPTS = sshOpts;
                  };
            }
          ))
        ]
      );
    };
}
