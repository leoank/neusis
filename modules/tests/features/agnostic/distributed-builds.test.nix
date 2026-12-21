# Tests for flake.neusis.features.agnostic.distributed-builds: build-server
# + build-client wired to the anklab builders registry and the
# remoteBuildKey secret. Composed with the secrets module the way the
# machines do. Darwin only here — build-server does not evaluate on NixOS
# (pinned in agnosticModules/build-server.test.nix).
{ self, inputs, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      f = t.fixtures;

      onHost =
        host:
        t.evalDarwin {
          modules = [
            inputs.agenix.darwinModules.default
            inputs.agenix-rekey.darwinModules.default
            self.darwinModules.secrets
            {
              networking.hostName = host;
              neusis.services.secrets = {
                enable = true;
                hostPubkey = f.hostPubkey;
                masterIdentities = [
                  {
                    identity = "/Users/alice/.ssh/id_ed25519";
                    pubkey = f.hostPubkey;
                  }
                ];
              };
            }
            self.neusis.features.agnostic.distributed-builds
          ];
        };

      rogue = onHost "rogue";
    in
    {
      tests.feature-distributed-builds = {
        test-rogue-serves-and-offloads-to-the-linux-builders = {
          expr = {
            server = rogue.neusis.services.build-server.enable;
            serverKeyFiles = map baseNameOf rogue.neusis.services.build-server.authorizedKeyFiles;
            buildUser = builtins.elem "nixremote" rogue.users.knownUsers;
            trusted = builtins.elem "nixremote" rogue.nix.settings.trusted-users;
            client = rogue.neusis.services.build-client.enable;
            # in the runtime file (`neusis builders`), seeded from the registry
            machines = map (m: m.hostName) (t.seededBuilders rogue);
            sshKey = lib.unique (map (m: m.sshKey) (t.seededBuilders rogue));
            runtimeFile = rogue.nix.settings.builders;
            # the feature names neusis's build key; the secrets module has no default
            buildKeyFile = baseNameOf rogue.age.secrets.remoteBuildKey.rekeyFile;
            knownHosts = builtins.attrNames (lib.filterAttrs (_: _: true) rogue.programs.ssh.knownHosts);
            failed = t.failedAssertions rogue;
          };
          expected = {
            server = true;
            serverKeyFiles = [ "remote-build.pub" ];
            buildUser = true;
            trusted = true;
            client = true;
            machines = [
              "spirit"
              "oppy"
              "sandhi-lgspark1.leoank.internal"
              "sandhi-lgspark3.leoank.internal"
              "sandhi-lgspark4.leoank.internal"
              "sandhi-lgspark5.leoank.internal"
              "ghost001"
            ];
            sshKey = [ "/etc/nix/remote-build-key" ];
            runtimeFile = "@/etc/nix/builders";
            buildKeyFile = "remote-build-key.age";
            knownHosts = [
              "ghost001"
              "oppy"
              "sandhi-lgspark1.leoank.internal"
              "sandhi-lgspark3.leoank.internal"
              "sandhi-lgspark4.leoank.internal"
              "sandhi-lgspark5.leoank.internal"
              "spirit"
            ];
            failed = [ ];
          };
        };

        # every builder open to any host: not the sparks, which name rogue as their only client
        test-unregistered-host-offers-every-builder = {
          expr = map (m: m.hostName) (t.seededBuilders (onHost "laptop"));
          expected = [
            "spirit"
            "oppy"
            "rogue"
            "ghost001"
          ];
        };
      };
    };
}
