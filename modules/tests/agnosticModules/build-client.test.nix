# Tests for flake.agnosticModules.build-client: builder specs become
# nix.buildMachines entries (minus the local host) with pinned host keys.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      f = t.fixtures;

      client = extra: {
        neusis.services.build-client = {
          enable = true;
          builders = f.builders;
        }
        // extra;
      };

      # The local host is called `fixture`, matching the first builder.
      darwinWith =
        extra:
        t.evalDarwin {
          modules = [
            self.darwinModules.build-client
            { networking.hostName = "fixture"; }
            (client extra)
          ];
        };
      nixosWith =
        extra:
        t.evalNixos {
          modules = [
            self.nixosModules.build-client
            { networking.hostName = "fixture"; }
            (client extra)
          ];
        };

      darwin = darwinWith { };
      nixos = nixosWith { };

      summary = cfg: {
        distributed = cfg.nix.distributedBuilds;
        substitutes = cfg.nix.settings.builders-use-substitutes;
        machines = map (m: {
          inherit (m)
            hostName
            sshUser
            systems
            maxJobs
            speedFactor
            supportedFeatures
            protocol
            sshKey
            ;
        }) cfg.nix.buildMachines;
        knownHosts = lib.mapAttrs (_: h: h.publicKey) cfg.programs.ssh.knownHosts;
        failed = t.failedAssertions cfg;
      };

      expectedSummary = {
        distributed = true;
        substitutes = true;
        # `fixture` is us and is dropped
        machines = [
          {
            hostName = "other-builder";
            sshUser = "nixremote";
            systems = [ "aarch64-linux" ];
            maxJobs = 8;
            speedFactor = 2;
            supportedFeatures = [ "kvm" ];
            protocol = "ssh-ng";
            sshKey = "/etc/nix/remote-build-key";
          }
        ];
        knownHosts.other-builder = f.hostPubkey;
        failed = [ ];
      };
    in
    {
      tests.agnostic-build-client = {
        test-darwin-offers-remote-builders-minus-self = {
          expr = summary darwin;
          expected = expectedSummary;
        };

        test-nixos-offers-remote-builders-minus-self = {
          expr = summary nixos;
          expected = expectedSummary;
        };

        test-exclude-localhost-off-keeps-self = {
          expr = map (m: m.hostName) (darwinWith { excludeLocalhost = false; }).nix.buildMachines;
          expected = [
            "fixture"
            "other-builder"
          ];
        };

        test-protocol-and-key-overrides = {
          expr =
            let
              cfg = nixosWith {
                protocol = "ssh";
                sshKey = "/root/.ssh/builder";
                useSubstitutes = false;
                builders = f.builders ++ [
                  (builtins.head f.builders // {
                    hostName = "keyed";
                    sshKey = "/root/.ssh/special";
                  })
                ];
              };
            in
            {
              keys = map (m: "${m.hostName}:${m.protocol}:${m.sshKey}") cfg.nix.buildMachines;
              substitutes = cfg.nix.settings.builders-use-substitutes;
            };
          expected = {
            keys = [
              "other-builder:ssh:/root/.ssh/builder"
              "keyed:ssh:/root/.ssh/special"
            ];
            substitutes = false;
          };
        };

        # An unreachable builder is skipped after the connect timeout instead of the TCP
        # one; the block lists the remote builders only, on both platforms.
        test-builders-get-a-short-ssh-connect-timeout = {
          expr = {
            darwin = darwin.programs.ssh.extraConfig;
            nixos = nixos.programs.ssh.extraConfig;
            custom = lib.hasInfix "ConnectTimeout 3" (darwinWith { connectTimeout = 3; }).programs.ssh.extraConfig;
            off = (nixosWith { connectTimeout = null; }).programs.ssh.extraConfig;
          };
          expected = {
            darwin = ''
              Host other-builder
                ConnectTimeout 10
                ServerAliveInterval 15
                ServerAliveCountMax 4
            '';
            nixos = ''
              Host other-builder
                ConnectTimeout 10
                ServerAliveInterval 15
                ServerAliveCountMax 4
            '';
            custom = true;
            off = "";
          };
        };

        # runtimeFile: the builders go to a file Nix reads on every build, seeded once from
        # the list (kept as builders.default for `neusis builders reset`), and the daemon's
        # ssh gets the connect timeout for any host, since builders added later are unnamed.
        test-runtime-file-holds-the-builders = {
          expr =
            let
              summary = cfg: {
                machines = cfg.nix.buildMachines;
                builders = cfg.nix.settings.builders;
                seeded = cfg.environment.etc."nix/builders.default".text;
                knownHosts = builtins.attrNames cfg.programs.ssh.knownHosts;
                failed = t.failedAssertions cfg;
              };
              darwinCfg = darwinWith { runtimeFile = "/etc/nix/builders"; };
              nixosCfg = nixosWith { runtimeFile = "/etc/nix/builders"; };
            in
            {
              darwin = summary darwinCfg;
              nixos = summary nixosCfg;
              darwinSeeds = lib.hasInfix "install -m 0644 \"$systemConfig/etc/nix/builders.default\" /etc/nix/builders" darwinCfg.system.activationScripts.postActivation.text;
              nixosSeeds = nixosCfg.system.activationScripts.neusis-builders.deps;
              darwinSshOpts = darwinCfg.launchd.daemons.nix-daemon.serviceConfig.EnvironmentVariables.NIX_SSHOPTS;
              nixosSshOpts = nixosCfg.systemd.services.nix-daemon.environment.NIX_SSHOPTS;
            };
          expected =
            let
              summary = {
                machines = [ ];
                builders = "@/etc/nix/builders";
                seeded = "ssh-ng://nixremote@other-builder aarch64-linux /etc/nix/remote-build-key 8 2 kvm - -\n";
                knownHosts = [ "other-builder" ];
                failed = [ ];
              };
              opts = "-o ConnectTimeout=10 -o ServerAliveInterval=15 -o ServerAliveCountMax=4";
            in
            {
              darwin = summary;
              nixos = summary;
              darwinSeeds = true;
              nixosSeeds = [ "etc" ];
              darwinSshOpts = opts;
              nixosSshOpts = opts;
            };
        };

        test-no-runtime-file-by-default = {
          expr = {
            seeded = darwin.environment.etc ? "nix/builders.default";
            nixosActivation = nixos.system.activationScripts ? neusis-builders;
            sshOpts = nixos.systemd.services.nix-daemon.environment ? NIX_SSHOPTS;
          };
          expected = {
            seeded = false;
            nixosActivation = false;
            sshOpts = false;
          };
        };

        test-disabled-adds-no-builders = {
          expr =
            let
              cfg = t.evalDarwin { modules = [ self.darwinModules.build-client ]; };
            in
            {
              machines = cfg.nix.buildMachines;
              distributed = cfg.nix.distributedBuilds;
            };
          expected = {
            machines = [ ];
            distributed = false;
          };
        };
      };
    };
}
