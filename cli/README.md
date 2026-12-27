# neusis CLI

`neusis` is a core and its extensions (ADR-0049). The core has the `repo` group, which scaffolds
and checks a fleet's repository, and runs `neusis <name>` as the executable `neusis-<name>` on
`PATH`. `neusis` alone, or `neusis --help`, lists what a machine has.

The Nix package completes for bash, fish and zsh, the extensions as well: an extension made with
cobra is asked, and for any other the lines of its `--help` that begin with `neusis <name> ` say
what can follow (`neusis ts devices <tailnet> list|prune|rename`).

## Install

The core, on Linux and macOS, without Nix:

```bash
curl -fsSL https://raw.githubusercontent.com/leoank/neusis/main/cli/install.sh | sh
```

`NEUSIS_VERSION` and `NEUSIS_INSTALL_DIR` override what and where. With Nix:

```bash
nix run github:leoank/neusis#neusis -- repo init
```

On a machine neusis configures, `neusis.cli.enable` installs it, and each capability with an
extension brings its own. A scaffolded repository's `nix develop` has it with `neusis machine`,
`neusis access` and `neusis test`.

## The repo group

```bash
neusis repo init [dir]        # a new fleet, with a first lab
neusis repo add machine       # a machine of a lab
neusis repo add user          # a person, their key, and their role in a lab
neusis repo add lab           # another lab
neusis repo add module        # a module of your own, with its test (system, nixos, darwin, home)
neusis repo add package       # a package
neusis repo add secrets       # agenix-rekey, for every lab
neusis repo doctor [dir]      # what is wrong with it
neusis repo update            # the newest templates, without a new release
```

Each asks for what it needs when run by hand, and takes flags with `--yes`. They only write files,
and never over one that is there without `--force`. `git` and `nix` are used when they are
installed and needed by none but `doctor`, which evaluates the fleet.

## Development

```
core/       the dispatcher and the repo group    -> neusis
machine/    install, bootstrap, deploy           -> neusis-machine
builders/   a machine's remote builders          -> neusis-builders
music/      a player's card, tags and covers     -> neusis-music
photos/     a camera's card into events          -> neusis-photos
internal/   shared; ext/ finds the extensions, tmpl/ and schema/ are what repo writes and says
```

```bash
cd cli && go test ./...
.github/scripts/scaffold.sh dendritic      # scaffold a fleet with every `add`, and evaluate it
```

- **Templates** are in `internal/tmpl/v2/`. A released binary fetches newer ones from `main` and
  fills them with its own data, so a template may change its text freely; when what it is given or
  where its result goes changes, the directory gets a new name (`generation` in `tmpl.go`) and the
  CLI is released with it.
- **The wizard's explanations** are the schema's descriptions, in `internal/schema/v2/schema.json`.
  A test fails when they are not those of `modules/core/schema.nix`:

  ```bash
  nix eval --json .#neusis.lib.cli.schema > cli/internal/schema/v2/schema.json
  ```
- **Releases** are cut by tagging `v*`: goreleaser (`.goreleaser.yaml`) builds the core for each OS
  and architecture.
