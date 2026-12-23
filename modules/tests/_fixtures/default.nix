# Shared test fixtures. Imported by path from ../harness.nix (import-tree
# skips `_`-prefixed directories, so nothing here is a flake-parts module).
{
  self,
  lib,
  inputs,
  evalFleet,
}:
rec {
  # ---- Base modules: the minimum each evaluator needs to pass its own
  # assertions, mirroring what the real builders inject.

  hmBase =
    { pkgs, ... }:
    {
      home.username = "alice";
      home.homeDirectory = if pkgs.stdenv.hostPlatform.isDarwin then "/Users/alice" else "/home/alice";
      home.stateVersion = "25.11";
    };

  # No hostName here: the system builders set it with mkDefault and a
  # plain value in the base would shadow them.
  darwinBase = {
    system.stateVersion = 5;
    system.primaryUser = "alice";
  };

  nixosBase = {
    fileSystems."/" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "ext4";
    };
    boot.loader.grub.enable = false;
    system.stateVersion = "25.11";
  };

  # What a real NixOS host with login users carries: agenix (for the
  # initial-password secret), openssh (agenix's identity paths) and the
  # zsh program (users with a zsh login shell).
  loginServices = {
    imports = [ inputs.agenix.nixosModules.default ];
    services.openssh.enable = true;
    programs.zsh.enable = true;
  };

  nixosLogin = {
    imports = [
      nixosBase
      loginServices
    ];
  };

  # Base for a NixOS VM test node (no disk/bootloader bits — the test
  # framework provides those): login services plus the TEST-ONLY age
  # identity from ./vm, so agenix can really decrypt the VM secrets.
  vmNode = {
    imports = [ loginServices ];
    # Interpolated so the key becomes its own store path (with context)
    # inside the VM's closure; a bare `./vm/age_key` would render as a
    # subpath of the flake source, which the VM never has.
    age.identityPaths = [ "${./vm/age_key}" ];
  };

  # ---- One small fleet, written through the schema as a consumer writes his.

  aliceBundle =
    { pkgs, ... }:
    {
      home.packages = [ pkgs.hello ];
    };

  users = {
    alice = {
      fullName = "Alice Fixture";
      shell = "zsh";
      bundles.base = aliceBundle;
      homes = {
        fixture = [ aliceBundle ];
        fixture-darwin = [ aliceBundle ];
      };
    };
    bob.fullName = "Bob Fixture";
    carol.fullName = "Carol Locked";
  };

  # An agenix source that is only ever named, never decrypted.
  placeholder = ./placeholder.age;

  master = {
    identity = "/Users/alice/.ssh/id_ed25519";
    pubkey = hostPubkey;
  };

  # alice is admin, bob a regular user, carol's account is locked.
  lab = {
    users = {
      admins = [ "alice" ];
      regulars = [ "bob" ];
      locked = [ "carol" ];
    };
    secrets = {
      masterIdentities = [ master ];
      rekeyedDir = /tmp/consumer/rekeyed;
      initialHashedPassword = placeholder;
    };
    homeStateVersion = "25.11";
    machines = {
      fixture = {
        inherit hostPubkey;
        module = {
          imports = [ nixosBase ];
          services.openssh.enable = true;
          programs.zsh.enable = true;
        };
      };
      fixture-darwin = {
        system = "aarch64-darwin";
        computerName = "Fixture Mac";
        primaryUser = "alice";
        inherit hostPubkey;
        module.system.stateVersion = 5;
      };
    };
  };

  fleet = evalFleet {
    inherit users;
    labs.lab = lab;
  };

  # The fixture machine as a VM test node: the test framework gives it a disk and a platform,
  # and its password is really decrypted, with the TEST-ONLY key in ./vm: a plain agenix file
  # rather than one rekeyed for a host key.
  vmLab = lab // {
    machines.fixture = {
      inherit hostPubkey;
      module =
        { lib, ... }:
        {
          imports = [ vmNode ];
          age.secrets.commonInitialHashedPassword = {
            rekeyFile = lib.mkForce null;
            file = lib.mkForce ./vm/hashedInitialPassword.age;
          };
        };
    };
  };

  # Minimal enabled supercharged-git umbrella (home-manager). Tool tests
  # add `neusis.supercharged-git.tools.<x>.enable = true` on top.
  gitIdentity = {
    neusis.supercharged-git = {
      enable = true;
      userName = "Alice Fixture";
      userEmail = "alice@example.com";
    };
  };

  # Fake host key, used for `hostPubkey` fields.
  hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA fixture";

  # ---- Remote builders as `neusis.builds.client.builders` takes them.

  builders = [
    {
      hostName = "fixture";
      sshUser = "nixremote";
      systems = [ "x86_64-linux" ];
      maxJobs = 4;
      speedFactor = 1;
      supportedFeatures = [ "big-parallel" ];
      mandatoryFeatures = [ ];
      inherit hostPubkey;
    }
    {
      hostName = "other-builder";
      sshUser = "nixremote";
      systems = [ "aarch64-linux" ];
      maxJobs = 8;
      speedFactor = 2;
      supportedFeatures = [ "kvm" ];
      mandatoryFeatures = [ ];
      inherit hostPubkey;
    }
  ];
}
