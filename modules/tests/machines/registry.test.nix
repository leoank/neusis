# The registries tie machines, users and builders together; these pin
# their shape. (mkNeusisFlake over a fixture NixOS machine is covered in
# tests/lib/neusisOS.test.nix.)
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      r = self.neusis.registry;
      names = map (u: u.username);
    in
    {
      tests.machine-registry = {
        test-machines = {
          expr = {
            labs = builtins.attrNames r.machines;
            darwin = map (m: m.hostname) r.machines.anklab.darwin;
            nixos = map (m: m.hostname) r.machines.anklab.nixos;
            homes = map (m: m.hostname) r.machines.anklab.homes;
            declared = builtins.attrNames self.neusis.machines;
            outputs = builtins.attrNames self.darwinConfigurations;
            nixosOutputs = builtins.attrNames self.nixosConfigurations;
          };
          expected = {
            labs = [ "anklab" ];
            darwin = [ "rogue" ];
            nixos = [
              "ghost001"
              "curiosity"
            ];
            # ank's home only: the LMB sparks (ADR-0028) and the lab's servers
            homes = [
              "lgspark1"
              "lgspark3"
              "lgspark4"
              "lgspark5"
              "oppy"
              "spirit"
              "karkinos"
            ];
            declared = [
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
            outputs = [ "rogue" ];
            nixosOutputs = [
              "curiosity"
              "ghost001"
            ];
          };
        };

        test-users = {
          expr = {
            labs = builtins.attrNames r.users;
            anklab = names r.users.anklab.admins;
            cslab = names r.users.cslab.admins;
            cslab_karkinos = names r.users.cslab_karkinos.admins;
            declared = builtins.attrNames self.neusis.users;
          };
          expected = {
            labs = [
              "all"
              "anklab"
              "cslab"
              "cslab_karkinos"
            ];
            anklab = [ "ank" ];
            cslab = [ "ank" ];
            cslab_karkinos = [ "ank" ];
            declared = [ "ank" ];
          };
        };

        # `all` is the per-role merge of every lab (cslab, cslab_karkinos,
        # anklab — in that order).
        test-all-merges-every-lab = {
          expr = lib.mapAttrs (_: names) r.users.all;
          expected = {
            admins = [
              "ank"
              "ank"
              "ank"
            ];
            regulars = [ ];
            guests = [ ];
            locked = [ ];
          };
        };

        # spirit and oppy are dedicated x86_64 Linux builders (not neusis-managed
        # machines); the sparks are the aarch64-linux builders under their sandhi names
        # (ADR-0032), ahead of ghost001 (low priority); curiosity is none; rogue is offered to
        # its peers.
        test-builders-are-the-linux-builders-plus-rogue = {
          expr = {
            order = map (b: b.hostName) r.builders.anklab;
            linuxBuilders = lib.genAttrs [ "spirit" "oppy" ] (
              name:
              let
                b = lib.findFirst (b: b.hostName == name) null r.builders.anklab;
              in
              {
                inherit (b) sshUser systems maxJobs;
                vmCapable = builtins.elem "kvm" b.supportedFeatures && builtins.elem "nixos-test" b.supportedFeatures;
              }
            );
            rogueMirrored = lib.any (
              b:
              b.hostName == "rogue" && b.hostPubkey == self.neusis.machines.rogue.hostPubkey && b.systems == [ "aarch64-darwin" ]
            ) r.builders.anklab;
            sparks = map (
              name:
              let
                b = lib.findFirst (b: b.hostName == "sandhi-${name}.leoank.internal") null r.builders.anklab;
              in
              {
                inherit (b) sshUser systems maxJobs speedFactor clients;
                keyMirrored = b.hostPubkey == self.neusis.machines.${name}.hostPubkey;
              }
            ) [ "lgspark1" "lgspark3" "lgspark4" "lgspark5" ];
            ghost001 =
              let
                b = lib.findFirst (b: b.hostName == "ghost001") null r.builders.anklab;
              in
              {
                inherit (b) sshUser systems maxJobs speedFactor;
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
            sparks = map (_: {
              sshUser = "kumar";
              systems = [ "aarch64-linux" ];
              maxJobs = 6;
              speedFactor = 3;
              # rogue only (Ank, 2026-12-11)
              clients = [ "rogue" ];
              keyMirrored = true;
            }) [ 1 3 4 5 ];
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
            ank = builtins.attrNames self.neusis.users.ank.neusisOS.machineToBundlesMap;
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
