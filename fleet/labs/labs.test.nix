# Pins ank's three labs: which machines each has, what is built of them, and the builders
# anklab's machines use. (How a lab becomes machines is covered in core/.)
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      builders = self.neusis.lib.labs.builders "anklab";
    in
    {
      tests.labs = {
        test-machines = {
          expr = {
            labs = lib.mapAttrs (_: l: lib.attrNames l.machines) self.neusis.labs;
            homesOnly = lib.attrNames (lib.filterAttrs (_: m: m.manage == "homes") self.neusis.machines);
            darwin = builtins.attrNames self.darwinConfigurations;
            nixos = builtins.attrNames self.nixosConfigurations;
            problems = self.neusis.lib.labs.problems;
          };
          expected = {
            labs = {
              anklab = [
                "curiosity"
                "ghost001"
                "rogue"
              ];
              cslab = [
                "karkinos"
                "oppy"
                "spirit"
              ];
              lmb = [
                "lgspark1"
                "lgspark3"
                "lgspark4"
                "lgspark5"
              ];
            };
            # ank's home only: the LMB sparks (ADR-0028) and the lab's servers
            homesOnly = [
              "karkinos"
              "lgspark1"
              "lgspark3"
              "lgspark4"
              "lgspark5"
              "oppy"
              "spirit"
            ];
            darwin = [ "rogue" ];
            nixos = [
              "curiosity"
              "ghost001"
            ];
            problems = [ ];
          };
        };

        # ank administers every machine whose system is his, and has his account on the others
        test-access = {
          expr = {
            matrix = lib.unique (lib.attrValues self.neusis.lib.access.matrix);
            users = builtins.attrNames self.neusis.users;
          };
          expected = {
            matrix = [
              {
                ank = [
                  "login"
                  "sudo"
                  "input"
                  "network"
                ];
              }
            ];
            users = [ "ank" ];
          };
        };

        # spirit and oppy are dedicated x86_64 Linux builders (not neusis-managed
        # machines); the sparks are the aarch64-linux builders under their sandhi names
        # (ADR-0032), ahead of ghost001 (low priority); curiosity is none; rogue is offered to
        # its peers.
        test-builders-are-the-linux-builders-plus-rogue = {
          expr = {
            order = map (b: b.hostName) builders;
            linuxBuilders = lib.genAttrs [ "spirit" "oppy" ] (
              name:
              let
                b = lib.findFirst (b: b.hostName == name) null builders;
              in
              {
                inherit (b) sshUser systems maxJobs;
                vmCapable =
                  builtins.elem "kvm" b.supportedFeatures && builtins.elem "nixos-test" b.supportedFeatures;
              }
            );
            rogueMirrored = lib.any (
              b:
              b.hostName == "rogue"
              && b.hostPubkey == self.neusis.machines.rogue.hostPubkey
              && b.systems == [ "aarch64-darwin" ]
            ) builders;
            sparks =
              map
                (
                  name:
                  let
                    b = lib.findFirst (b: b.hostName == "sandhi-${name}.leoank.internal") null builders;
                  in
                  {
                    inherit (b)
                      sshUser
                      systems
                      maxJobs
                      speedFactor
                      clients
                      ;
                    keyMirrored = b.hostPubkey == self.neusis.machines.${name}.hostPubkey;
                  }
                )
                [
                  "lgspark1"
                  "lgspark3"
                  "lgspark4"
                  "lgspark5"
                ];
            ghost001 =
              let
                b = lib.findFirst (b: b.hostName == "ghost001") null builders;
              in
              {
                inherit (b)
                  sshUser
                  systems
                  maxJobs
                  speedFactor
                  ;
                keyMirrored = b.hostPubkey == self.neusis.machines.ghost001.hostPubkey;
              };
          };
          expected = {
            order = [
              "spirit"
              "oppy"
              "rogue"
              "sandhi-lgspark1.leoank.internal"
              "sandhi-lgspark3.leoank.internal"
              "sandhi-lgspark4.leoank.internal"
              "sandhi-lgspark5.leoank.internal"
              "ghost001"
            ];
            linuxBuilders = lib.genAttrs [ "spirit" "oppy" ] (_: {
              sshUser = "ank";
              systems = [ "x86_64-linux" ];
              # their daemons run cores = 0, so concurrency is capped here
              maxJobs = 12;
              vmCapable = true;
            });
            rogueMirrored = true;
            sparks =
              map
                (_: {
                  sshUser = "kumar";
                  systems = [ "aarch64-linux" ];
                  maxJobs = 6;
                  speedFactor = 3;
                  # rogue only (Ank, 2026-12-11)
                  clients = [ "rogue" ];
                  keyMirrored = true;
                })
                [
                  1
                  3
                  4
                  5
                ];
            ghost001 = {
              sshUser = "nixremote";
              systems = [ "aarch64-linux" ];
              maxJobs = 2;
              speedFactor = 1;
              keyMirrored = true;
            };
          };
        };

        test-every-user-has-bundles-for-their-hosts = {
          expr = {
            ank = builtins.attrNames self.neusis.users.ank.homes;
          };
          expected = {
            ank = [
              "curiosity"
              "ghost001"
              "karkinos"
              "lgspark1"
              "lgspark3"
              "lgspark4"
              "lgspark5"
              "oppy"
              "rogue"
              "spirit"
            ];
          };
        };
      };
    };
}
