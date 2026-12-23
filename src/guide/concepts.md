# Concepts

Everything you declare is data under `flake.neusis`: **users**, and **labs**
that own machines and say who may do what on them. neusis builds the
configurations from it.

## Labs

A **lab** owns its machines and everything they share: access, secrets,
deploy groups, tailnets, trusted signers, the repository they update from.

```nix
flake.neusis.labs.home = {
  homeStateVersion = "26.11";   # home.stateVersion of homes that set none

  access = { … };               # see Access
  secrets = { … };              # see Secrets
  machines.laptop = { … };      # see Machines
};
```

Most of a lab's wiring reaches a module as **option defaults**. A machine in
a lab with `tailnets` that sets `neusis.tailscale.enable = true` gets those
tailnets as profiles; one in a lab with builders gets them from
`neusis.builds.client.enable`. A module reads its lab as
`config.neusis.lab` and its machine's entry as `config.neusis.host`.

A flake can declare several labs, and a lab can be written from several
files. Hostnames are unique across labs. All fields are in the
[`flake.neusis.labs`](../reference/flake-schema.md#flakeneusislabs)
reference.

## Machines

```nix
flake.neusis.labs.home.machines.laptop = {
  system = "aarch64-darwin";               # NixOS or nix-darwin follows from it
  hostPubkey = "ssh-ed25519 AAAA…";        # the machine's secrets are encrypted to it
  primaryUser = "alice";                   # system.primaryUser on nix-darwin
  module = {                               # the machine's NixOS / nix-darwin config
    neusis.darwin-defaults.enable = true;
    neusis.nix.enable = true;
    system.stateVersion = 6;
  };
};
```

`module` is a normal NixOS or nix-darwin module, for which every neusis
module is already imported. `manage = "homes"` marks a machine whose system
is someone else's: only users' homes are built for it.

`flake.neusis.machines` is derived: every lab's machines by hostname, each
with its `name` and `lab`.

## Users

A user belongs to no lab:

```nix
flake.neusis.users.alice = {
  fullName = "Alice Example";
  shell = "zsh";
  sshKeys = [ ./keys/alice.pub ];

  # Home-manager modules, by any name, to pick from below.
  bundles.dev = { … };
  bundles.desktop = { … };

  # What alice's home has on each machine, by the machine's name.
  homes = with self.neusis.users.alice.bundles; {
    laptop = [ dev desktop ];
    server = [ dev ];
  };
};
```

`bundles` is optional: `homes.<machine>` takes any home-manager module. A
NixOS machine must also enable a login shell other than bash, here with
`programs.zsh.enable = true`.

## Access

A lab's `access` says who has an account where, and what they may do there:

```nix
access = {
  roles.admin = [ "login" "sudo" ];
  roles.guest = [ "login" ];

  bindings = [
    { users = [ "alice" ]; role = "admin"; }                          # every machine
    { users = [ "bob" ]; role = "guest"; machines = [ "server" ]; }
  ];

  # Wins over every binding.
  forbids = [
    { users = [ "bob" ]; permission = "sudo"; }
  ];
};
```

A **role** is a list of permissions. A **binding** gives users a role on some
machines of the lab, or on all of them. A user has an account wherever a
binding names them. Without the `login` permission the account is closed, but
kept with its data.

`login`, `sudo`, `input` and `network` come with neusis, and a capability can
add its own: `neusis.nix` adds `nix-trusted`. What each one means on a
machine, such as its Linux groups, is in
[`neusis.access.permissions`](../reference/system-modules/accounts.md). On
nix-darwin no groups are managed.

Every machine needs someone who may both `login` and `sudo` on it. On NixOS,
everyone who may `login` needs a way in: `sshKeys`, or the lab's
[initial password](secrets.md#initial-passwords-on-nixos). Where `sudo` asks
for a password, as it does by default, an administrator needs one.

Taking `login` away closes the account: its keys go and, on NixOS, it
expires. NixOS never clears an expiry, so after giving `login` back run
`chage -E -1 <user>` on the machine once. On a Mac only the keys go.

## From data to configurations

There is nothing to wire. `flakeModules.default` sets these outputs from the
declared labs and users:

| Output | One per |
|---|---|
| `nixosConfigurations.<machine>`, `darwinConfigurations.<machine>` | machine whose system the lab manages |
| `homeConfigurations."<user>@<machine>"` | entry in a user's `homes` |
| `checks.<system>.{nixos,darwin}-<machine>`, `checks.<system>.home-<user>@<machine>` | each of those that CI builds |

A machine's system is made of every neusis module, your flake's own modules,
the machine's `module`, the accounts from `access`, and the homes of the
users who have an account there. A standalone home has the same modules
without the system. The functions behind this are in
[`neusis.lib.modules`](../reference/lib/modules.md) and
[`neusis.lib.build`](../reference/lib/build.md).

## Modules

A neusis module covers one **capability**. Its options are under
`neusis.<capability>`, it is exported under the same name as
`homeModules.<name>` or as `nixosModules.<name>` / `darwinModules.<name>`,
and it changes nothing until it is enabled. The builders import all of them,
so machines and homes only enable things and set data. See
[Using modules](using-modules.md).

A capability of your own goes in `flake.neusis.modules.{nixos,darwin,home}`
and is imported beside them.

## The dendritic layout

neusis itself follows the *dendritic* pattern, and so do the repos its CLI
scaffolds. Yours doesn't have to:
[examples/minimal](https://github.com/leoank/neusis/tree/main/examples/minimal)
is plain flake-parts and lists its files in `imports`.

- **Every `.nix` file is a flake-parts module.**
  [`import-tree`](https://github.com/denful/import-tree) imports all of
  them, so file and directory names are just for organising. Files and
  directories whose names start with `_` are skipped. Use that for shared
  snippets and data.
- **`flake.nix` is generated.** Each module declares the inputs it needs in
  `flake-file.inputs = { … }`, and `nix run .#write-flake` writes them into
  `flake.nix`. Run it whenever you change an input, then
  `nix flake update <input>`.
- **A module closes over its own flake.** It reaches packages, inputs and
  other modules through the `self` and `inputs` of the file it is written in.
  The builders pass neither as a module argument.
