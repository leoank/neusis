# Using modules

The builders import every neusis module into every machine and home, so you
don't import anything: you enable what you want. A module that isn't enabled
changes nothing.

## Home-manager modules

Enable them in a user's `homes.<machine>`, or in a bundle used there:

```nix
{ self, ... }:
{
  flake.neusis.users.alice = {
    bundles.terminal = {
      neusis.supercharged-shell.enable = true;
      neusis.terminal-velocity = {
        enable = true;
        tools.tmux.enable = true;
        tools.zellij.enable = true;
      };
    };

    homes.laptop = [ self.neusis.users.alice.bundles.terminal ];
  };
}
```

`supercharged-git`, `supercharged-shell` and `terminal-velocity` are
*umbrellas*: each has a set of tools with a `tools.<name>.enable` of their
own, off by default. The tools of `terminal-velocity` also need the
umbrella's `enable`; those of the other two work without it.

All modules: [Home Manager modules](../reference/home-modules/index.md).

## System modules

Enable them in a machine's `module`:

```nix
{
  flake.neusis.labs.home.machines.laptop.module = {
    neusis.nix.enable = true;
    neusis.tailscale.enable = true;
    neusis.kanata.enable = true;
  };
}
```

Most work on both NixOS and nix-darwin. Those for one platform only, such as
`cloudflare-tunnel` (NixOS) or `darwin-defaults`, say so on their page, and
so do single options.

Some take their defaults from the machine's lab. `neusis.tailscale` above
gets its profiles from the lab's
[`tailnets`](../reference/flake-schema.md#opt-flake-neusis-labs--name--tailnets);
in a lab without any, you set `neusis.tailscale.profiles` and
`defaultProfile` yourself.

All modules: [System modules](../reference/system-modules/index.md).

## Modules you import by name

A few act as soon as they are imported, so the builders leave them out:

| Module | What it is |
|---|---|
| `homeModules.secrets` | [secrets of a home](secrets.md#home-manager-secrets) |
| `homeModules.mac-app-util` | Spotlight and Launchpad entries for apps nix installs on a Mac |
| `nixosModules.oci-guest` | hardware profile for a NixOS guest on Oracle Cloud |

```nix
{ inputs, ... }:
{
  flake.neusis.users.alice.bundles.mac.imports = [
    inputs.neusis.homeModules.mac-app-util
  ];
}
```

The system `secrets` module is also separate, but the builders import and
enable it on every machine of a lab that has `secrets`.

## Your own modules

A module in `flake.neusis.modules.{nixos,darwin,home}` is imported beside
neusis's. See
[Capabilities of your own](library.md#capabilities-of-your-own).
