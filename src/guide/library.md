# Using neusis without the CLI

A neusis fleet is an ordinary flake-parts flake. This page follows
[examples/minimal](https://github.com/leoank/neusis/tree/main/examples/minimal),
a small fleet that neusis's CI evaluates and tests. Copy that directory to
start one.

## The flake

```nix
{
  # The pins a fleet owns. Everything else neusis's modules need, it brings with it.
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    neusis = {
      url = "github:leoank/neusis";
      # so that a module tested there is tested on the packages it runs with here
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
  };

  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" "aarch64-darwin" ];
      imports = [
        inputs.neusis.flakeModules.default
        inputs.neusis.flakeModules.testing
        ./modules/lab.nix
      ];
    };
}
```

`nixpkgs` and `home-manager` are read by those names. A fleet with Macs also
needs nix-darwin, as an input named `darwin`:

```nix
darwin = {
  url = "github:LnL7/nix-darwin/nix-darwin-26.11";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

| Import | You get |
|---|---|
| `neusis.flakeModules.default` | the schema, the lib, and the configurations and checks built from your labs |
| `neusis.flakeModules.testing` | the test harness: `tests` and `neusis test` (`nix run .#neusis-test`) |
| `neusis.flakeModules.agenix` | `agenix edit` and `agenix rekey` for your machines, see [Secrets](secrets.md) |
| `neusis.flakeModules.terranix` | [terranix](https://terranix.org) stacks with neusis's defaults |

Details: [flakeModules](../reference/flake-modules.md).

## A lab, a machine, a user

```nix
# modules/lab.nix
{
  flake.neusis.users.alice = {
    fullName = "Alice Example";
    sshKeys = [ ./alice.pub ];
    homes.box = [
      (
        { pkgs, ... }:
        {
          home.packages = [ pkgs.ripgrep ];
          neusis.supercharged-git = {
            enable = true;
            userName = "Alice Example";
            userEmail = "alice@example.org";
          };
        }
      )
    ];
  };

  flake.neusis.labs.example = {
    homeStateVersion = "26.11";

    access = {
      roles.admin = [ "login" "sudo" ];
      bindings = [
        {
          users = [ "alice" ];
          role = "admin";
        }
      ];
    };

    machines.box = {
      # the machine's ssh host key: `ssh-keyscan -t ed25519 box`
      hostPubkey = "ssh-ed25519 AAAA…";
      module = {
        neusis.nix.enable = true;
        neusis.remote-access.enable = true;

        fileSystems."/" = {
          device = "/dev/disk/by-label/nixos";
          fsType = "ext4";
        };
        boot.loader.systemd-boot.enable = true;
        # alice logs in with her key and has no password for sudo to ask for
        security.sudo.wheelNeedsPassword = false;
        system.stateVersion = "26.11";
      };
    };
  };
}
```

That gives you `nixosConfigurations.box`, `homeConfigurations."alice@box"`
and a check for each. A machine is `x86_64-linux` unless it sets `system`.
[Concepts](concepts.md) explains the parts.

```sh
nix flake lock
nix flake check --no-build
sudo nixos-rebuild switch --flake .#box
```

## Capabilities of your own

A module listed in `flake.neusis.modules.{nixos,darwin,home}` is imported
into every machine or home of that class. Give it an `enable`, as neusis's
own have:

```nix
{
  flake.neusis.modules.nixos.nightly-reboot =
    { config, lib, ... }:
    let
      cfg = config.neusis.nightly-reboot;
    in
    {
      options.neusis.nightly-reboot.enable = lib.mkEnableOption "a reboot every night";

      config = lib.mkIf cfg.enable {
        systemd.services.nightly-reboot = {
          startAt = "04:00";
          serviceConfig.Type = "oneshot";
          script = "systemctl --no-block reboot";
        };
      };
    };
}
```

With `flakeModules.testing`, `neusis test` (`nix run .#neusis-test`) checks that every module
you list changes nothing until it is enabled. Cases of your own go in a
flake-parts module that sets `tests`; the example has
[one](https://github.com/leoank/neusis/blob/main/examples/minimal/modules/nightly-reboot/nightly-reboot.test.nix),
and [Testing](../upstream/testing.md) describes the harness.

## Calling the builders directly

[`neusis.lib.build`](../reference/lib/build.md) also takes a machine that is
in no lab, such as an image. It needs at least a `name` and a `system`, and
has no accounts, homes or secrets:

```nix
{ self, inputs, ... }:
{
  flake.packages.x86_64-linux.installer =
    (self.neusis.lib.build.nixos {
      name = "installer";
      system = "x86_64-linux";
      module = "${inputs.nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix";
    }).config.system.build.isoImage;
}
```

## Modules without the schema

Any home-manager, NixOS or nix-darwin configuration can import
`inputs.neusis.homeModules.<name>`, `inputs.neusis.nixosModules.<name>` or
`inputs.neusis.darwinModules.<name>`, or `default` for nearly all of them.
There is then no lab to take defaults from, so you set what a lab would have
given.
