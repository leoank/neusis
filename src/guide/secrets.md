# Secrets

neusis manages secrets with
[agenix-rekey](https://github.com/oddlama/agenix-rekey). You encrypt each
secret once to your **master identity**. `agenix rekey` then re-encrypts it
for every machine that needs it, using the machine's `hostPubkey`, and you
commit the result. The rekeyed files can be decrypted only on that machine,
so builds stay pure and CI can build them.

## Set up

Declare how the lab keeps its secrets:

```nix
flake.neusis.labs.home.secrets = {
  masterIdentities = [
    {
      identity = "/home/alice/.ssh/id_ed25519";
      pubkey = "ssh-ed25519 AAAA… alice@example.org";
    }
  ];
  rekeyedDir = ./secrets/rekeyed;
};
```

Give the identity as a **string**, not a Nix path literal, so the private key
is read when you run `agenix rekey` and is never copied into the Nix store.

Every machine of a lab with `secrets` gets the
[`secrets`](../reference/system-modules/secrets.md) module, enabled, with
these values as its defaults. Each machine's `hostPubkey` must be its real
host key. A NixOS machine decrypts with that key, so it needs sshd on
(`neusis.remote-access.enable`) or `age.identityPaths` set.

For the `agenix` command, import the `agenix` flakeModule and put its package
in your dev shell:

```nix
{ inputs, ... }:
{
  imports = [ inputs.neusis.flakeModules.agenix ];

  perSystem = { config, pkgs, ... }: {
    devShells.default = pkgs.mkShell {
      packages = [ config.agenix-rekey.package ];
    };
  };
}
```

## Add a secret

Use it on a machine, in its `module`:

```nix
age.secrets.my-token.rekeyFile = ./secrets/my-token.age;
```

Then, in the dev shell:

```sh
agenix edit secrets/my-token.age
agenix rekey
git add secrets/
```

The rekeyed copies are in `<rekeyedDir>/<machine>/`. On the machine the
secret is at `config.age.secrets.my-token.path`.

## Initial passwords on NixOS

On NixOS, everyone who may `login` on a machine needs `sshKeys` or a
password, and an administrator needs a password unless
`security.sudo.wheelNeedsPassword` is off. For a password, give the lab the agenix source of a password hash
(`mkpasswd -m sha-512`), which each account that can log in then starts with:

```nix
flake.neusis.labs.home.secrets.initialHashedPassword = ./secrets/initial-password.age;
```

There is no default, since it would be a secret you can't decrypt. An
account with neither stops the build with a message that names it. nix-darwin
doesn't use the setting.

## Home-manager secrets

A home's secrets work the same way, encrypted to a key of the user's instead
of the machine's. The
[`homeModules.secrets`](../reference/home-modules/secrets.md) module is
imported by name:

```nix
{ inputs, ... }:
{
  flake.neusis.users.alice.bundles.secrets = {
    imports = [ inputs.neusis.homeModules.secrets ];
    neusis.secrets = {
      enable = true;
      userPubkey = "ssh-ed25519 AAAA… alice@example.org";
    };
    age.secrets.my-token.rekeyFile = ./secrets/my-token.age;
  };
}
```

The master identity comes from the lab of the machine the home is on. The
rekeyed copies are in `<rekeyedDir>/hm/<user>/`.
