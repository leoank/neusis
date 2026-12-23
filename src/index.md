# neusis

> In geometry, the neusis (νεῦσις; from Ancient Greek νεύειν, *incline
> towards*) is a geometric construction method that was used in antiquity
> by Greek mathematicians. — Wikipedia

**neusis** is a flake-based configuration library for
[NixOS](https://nixos.org), [nix-darwin](https://github.com/nix-darwin/nix-darwin)
and [home-manager](https://github.com/nix-community/home-manager). You
describe your fleet — machines, the people who log into them, and which
home-manager setup each person gets on each machine — as typed data. neusis
turns that into `nixosConfigurations`, `darwinConfigurations` and
`homeConfigurations`.

It ships:

- **A schema and builders.** You declare `flake.neusis.users` and
  `flake.neusis.labs`; every system and home configuration, and a check for
  each, is built from them.
- **A module library.** Home-manager modules (`supercharged-git`,
  `supercharged-shell`, `terminal-velocity`, `agent-harness`, …) and system
  modules, most of them for both NixOS and nix-darwin (`tailscale`, `kanata`,
  `secrets`, `builds`, …). The builders import them all, and each changes
  nothing until you enable it.
- **A test harness**, the one neusis uses for itself.
- **The `neusis` CLI**, a wizard that scaffolds a fleet repo and adds
  machines, users, labs and secrets to it. Its current release still writes
  an [older schema](guide/quickstart.md).

neusis is also its author's own fleet config. The same flake that exports
the library builds those machines.

## Where to start

| You want to… | Read |
|---|---|
| set up a new fleet repo, or add neusis to a flake | [Using neusis without the CLI](guide/library.md) |
| use the CLI | [Installation](guide/installation.md), then [Quickstart](guide/quickstart.md) |
| understand labs, machines, users and access | [Concepts](guide/concepts.md) |
| turn on a module such as `supercharged-git` | [Using modules](guide/using-modules.md) and its tutorial |
| look up an option, function or CLI flag | [Reference](reference/index.md) |
