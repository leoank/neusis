{
  lib,
  flake-parts-lib,
  ...
}:
let
  inherit (lib)
    mkOption
    types
    ;

  # Per-user metadata. Each `flake.neusis.users.<name>` matches this
  # shape. `name` from the submodule binder is the attribute key, used
  # as the default `username`.
  userType = types.submodule (
    { name, ... }:
    {
      options = {
        neusisOS = mkOption {
          description = "Neusis-managed user metadata.";
          default = { };
          type = types.submodule {
            options = {
              username = mkOption {
                type = types.str;
                default = name;
                description = "System username. Defaults to the parent attribute name.";
              };
              fullName = mkOption {
                type = types.str;
                description = "Human-readable full name.";
              };
              shell = mkOption {
                type = types.str;
                default = "bash";
                description = "Login shell (e.g. bash, zsh, fish).";
              };
              sshKeys = mkOption {
                type = types.listOf types.path;
                default = [ ];
                description = "Public SSH key files authorized for this user.";
              };
              machineToBundlesMap = mkOption {
                type = types.lazyAttrsOf (types.listOf types.deferredModule);
                default = { };
                example = lib.literalExpression ''
                  {
                    rogue = [ self.neusis.users.ank.hmBundles.darwin
                              self.neusis.users.ank.hmBundles.dev ];
                  }
                '';
                description = ''
                  Map from machine hostname to the list of home-manager
                  module fragments to apply for this user on that host.
                  Entries are typically references into the user's
                  `hmBundles`, but any deferred module works.

                  Bundle names are independent of machine names — the
                  resolver only walks this map; it does not look up a
                  bundle whose name happens to match the hostname.
                '';
              };
            };
          };
        };

        hmBundles = mkOption {
          type = types.lazyAttrsOf types.deferredModule;
          default = { };
          description = ''
            Named bundles of home-manager module fragments for this
            user. Bundle names are arbitrary — they need not match
            machine hostnames. Reference them from
            `neusisOS.machineToBundlesMap` to select which bundles
            apply on which machine.
          '';
        };
      };
    }
  );

  # Per-lab user grouping by role.
  #
  # Each role list holds *user metadata attrsets* (typically references
  # to a `flake.neusis.users.<name>.neusisOS` value carrying
  # `username`, `sshKeys`, `machineToBundlesMap`, …). The earlier
  # `listOf deferredModule` typing here was a bug: `deferredModule`'s
  # merge wraps each value as `{ imports = [orig]; }`, so `mkAdmin`
  # saw `adminConfig.username` as missing. `listOf attrs` passes the
  # values through verbatim.
  userRegistryType = types.submodule {
    options = {
      admins = mkOption {
        type = types.listOf types.attrs;
        default = [ ];
        description = "Admin users — wheel/sudo, networkmanager, libvirtd, docker, podman.";
      };
      regulars = mkOption {
        type = types.listOf types.attrs;
        default = [ ];
        description = "Regular users — libvirtd, docker, podman (no wheel/sudo).";
      };
      locked = mkOption {
        type = types.listOf types.attrs;
        default = [ ];
        description = ''
          Locked users — accounts exist with data preserved but cannot login.
          Shell is forced to nologin and password is locked.
        '';
      };
      guests = mkOption {
        type = types.listOf types.attrs;
        default = [ ];
        description = "Guest users — minimal privileges (input, podman, docker).";
      };
    };
  };

  # Per-machine definition. Each `flake.neusis.machines.<name>` matches
  # this shape. The attribute key defaults to `hostname`.
  machineType = types.submodule (
    { name, ... }:
    {
      options = {
        hostname = mkOption {
          type = types.str;
          default = name;
          description = ''
            System hostname. Maps to `networking.hostName` and defaults
            to the parent attribute name.
          '';
        };

        computerName = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = ''
            Darwin-only friendly machine name shown in
            Sharing/Finder. Maps to `networking.computerName` on
            nix-darwin hosts and is ignored on NixOS.
          '';
        };

        hostPubkey = mkOption {
          type = types.str;
          description = ''
            SSH host public key for this machine. Used by agenix-rekey
            to encrypt per-host secrets.
          '';
        };

        system = mkOption {
          type = types.str;
          default = "x86_64-linux";
          example = "aarch64-darwin";
          description = ''
            Target system architecture for this machine (e.g.
            "x86_64-linux", "aarch64-linux", "aarch64-darwin"). Sets
            `nixpkgs.hostPlatform` on the system build and picks the
            `pkgs` used for this host's home-manager configurations.
          '';
        };

        nixpkgs = mkOption {
          type = types.nullOr types.raw;
          default = null;
          example = lib.literalExpression "inputs.nixpkgs-unstable";
          description = ''
            Optional override of the nixpkgs flake input used to build
            this machine. When `null`, the flake-wide `inputs.nixpkgs`
            is used. When set, both the NixOS system build (via this
            nixpkgs's `lib.nixosSystem`) and the host's home-manager
            `pkgs` are sourced from the override.

            Only honoured for NixOS hosts: `mkNeusisDarwinOS` asserts
            that this is `null`. nix-darwin's nixpkgs is determined by
            the `darwin` input's `nixpkgs.follows`, so per-machine
            overrides on Darwin require declaring a separate `darwin`
            input rather than a per-machine setting here.
          '';
        };

        primaryUser = mkOption {
          type = types.nullOr types.str;
          default = null;
          example = "ank";
          description = ''
            Primary user for this machine. On Darwin hosts,
            `mkNeusisDarwinOS` wires this through to nix-darwin's
            `system.primaryUser` (used by homebrew, user-scoped
            activation scripts, …). On NixOS hosts the field is
            currently ignored — declare it freely if you want a
            consistent way to identify "the main user" on either
            platform.

            Read it from any module via `config.system.primaryUser`
            once it has been set by the builder.
          '';
        };

        modulesSpecialArgs = mkOption {
          type = types.lazyAttrsOf types.raw;
          default = { };
          description = ''
            Extra `specialArgs` to thread into this machine's modules.
            Merged on top of the `inputs`/`outputs` that the system
            builders inject automatically.
          '';
        };

        module = mkOption {
          type = types.deferredModule;
          default = { };
          description = ''
            Root NixOS/nix-darwin module for this machine. Passed to
            `mkNeusisOS`/`mkNeusisDarwinOS` as `userModule` (or pulled
            in via the per-lab `registry.machines` listing).
          '';
        };

        initialHashedPassword = mkOption {
          type = types.nullOr types.path;
          default = null;
          example = lib.literalExpression "../../secrets/common/hashedInitialPassword.age";
          description = ''
            Path to an agenix secret holding the hashed password seeded
            for every non-locked account on this host (wired to each
            account's `hashedPasswordFile`).

            There is intentionally no default: a hidden default would
            silently seed accounts from a secret the consumer cannot
            decrypt. `mkNeusisOS` requires this to be set precisely when
            the host has login (non-locked) users, and errors otherwise.

            NixOS-only — ignored on Darwin, which manages account
            passwords differently.
          '';
        };

        userRegistries = mkOption {
          type = types.listOf userRegistryType;
          default = [ ];
          description = ''
            User registries to install on this machine. Each entry is
            typically a `flake.neusis.registry.users.<lab>` value.
            Threaded into the system builders, which use it both to
            create system accounts (via `mkDynamicUsers`) and to wire
            up home-manager (via the `hm-system-init` module).
          '';
        };
      };
    }
  );

  # Per-lab machine grouping by platform. Each entry is a
  # `flake.neusis.machines.<name>` value (or any inline value matching
  # `machineType`). The system builders consume these lists to produce
  # the actual `nixosConfigurations` / `darwinConfigurations`.
  machineRegistryType = types.submodule {
    options = {
      nixos = mkOption {
        type = types.listOf machineType;
        default = [ ];
        description = ''
          Machines in this lab built as NixOS hosts. Each entry is
          typically a reference like `self.neusis.machines.<name>`.
        '';
      };
      darwin = mkOption {
        type = types.listOf machineType;
        default = [ ];
        description = ''
          Machines in this lab built as nix-darwin hosts. Each entry is
          typically a reference like `self.neusis.machines.<name>`.
        '';
      };
      homes = mkOption {
        type = types.listOf machineType;
        default = [ ];
        description = ''
          Machines in this lab where neusis manages only users' homes:
          no system configuration, only a standalone home-manager
          configuration `<user>@<host>` for each user with a
          `machineToBundlesMap.<host>` entry (machines without root,
          such as a shared cluster's nodes). `hostPubkey` is the
          machine's ssh host key, for the record; nothing is encrypted
          to it.
        '';
      };
    };
  };

  # One auto-update deploy group (docs/auto-update-spec.md §4.2). Its
  # members follow the `deploy/<group>` branch, which CI moves forward
  # once the group's gates pass. `name` is the group's attribute key.
  deployGroupType = types.submodule (
    { name, ... }:
    {
      options = {
        machines = mkOption {
          type = types.listOf machineType;
          default = [ ];
          description = ''
            Machines that follow this group's branch. Each entry is
            typically a reference like `self.neusis.machines.<name>`. A
            machine belongs to at most one group of a lab.
          '';
        };
        branch = mkOption {
          type = types.str;
          default = "deploy/${name}";
          readOnly = true;
          description = "Git branch the group's machines deploy from.";
        };
        after = mkOption {
          type = types.nullOr types.str;
          default = null;
          example = "canary";
          description = ''
            Name of the group this one trails: only commits that group
            has run for `soakHours` are promoted here. `null` promotes
            straight from a green `main`.
          '';
        };
        soakHours = mkOption {
          type = types.ints.unsigned;
          default = 0;
          description = "Hours a commit must have been the head of the `after` group before it is promoted here.";
        };
        pollPeriod = mkOption {
          type = types.ints.positive;
          default = 60;
          description = "Seconds between polls of the group's branch on each member (comin's poller period).";
        };
        ci = mkOption {
          type = types.bool;
          default = true;
          description = ''
            Whether CI gates this group's machines: builds them in the
            system matrix and evaluates their checks. `false` leaves them
            out of CI entirely (no `nixos-`/`darwin-`/`home-` checks, no
            matrix entry), so they never hold another group back; the
            group still moves with every green `main`, and its machines
            build the commit themselves.
          '';
        };
        notInCi = mkOption {
          type = types.listOf machineType;
          default = [ ];
          description = ''
            Members CI leaves out, as `ci = false` does for a whole group:
            no checks and no matrix entry, so the group moves without
            them and they build the commit themselves. Each must also be
            in `machines`.
          '';
        };
      };
    }
  );

  # One trusted commit signer: a line of an OpenSSH `allowed_signers`
  # file. `principal` is the signer's committer email (what
  # `git verify-commit` matches); `key` the SSH public key.
  signerType = types.submodule {
    options = {
      principal = mkOption {
        type = types.str;
        example = "ank@leoank.me";
        description = "Committer email the key signs for.";
      };
      key = mkOption {
        type = types.str;
        example = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA…";
        description = "SSH public key (`<type> <base64>`, no comment).";
      };
    };
  };

  # Per-target feature module collections. Each sub-attr is a flat map
  # of named module fragments scoped to where they're consumable.
  featuresType = types.submodule {
    options = {
      nixos = mkOption {
        type = types.lazyAttrsOf types.deferredModule;
        default = { };
        description = ''
          NixOS-only feature modules (e.g. `mesh`, networking
          features). Consumable from a NixOS host's module list.
        '';
      };
      darwin = mkOption {
        type = types.lazyAttrsOf types.deferredModule;
        default = { };
        description = ''
          nix-darwin-only feature modules (e.g. `system-defaults`,
          `nix-homebrew`). Consumable from a Darwin host's module
          list.
        '';
      };
      agnostic = mkOption {
        type = types.lazyAttrsOf types.deferredModule;
        default = { };
        description = ''
          Cross-platform feature modules (e.g. `nix-settings`,
          `nix-pkgs`). Safe to import from either a NixOS or Darwin
          host because they only touch options common to both.
        '';
      };
      hm = mkOption {
        type = types.lazyAttrsOf types.deferredModule;
        default = { };
        description = ''
          home-manager feature modules. Consumable from a user's
          home-manager configuration.
        '';
      };
      flake = mkOption {
        type = types.lazyAttrsOf types.deferredModule;
        default = { };
        description = ''
          Flake-level feature modules. These are flake-parts modules
          themselves (not NixOS/HM modules), wiring inputs, dev shells,
          checks, or other flake-wide concerns (e.g. `agenix-rekey`).
        '';
      };
    };
  };

  # The top-level shape of `flake.neusis`.
  neusisType = types.submodule {
    options = {
      users = mkOption {
        type = types.lazyAttrsOf userType;
        default = { };
        description = ''
          Registry of users known to this flake. Attributes merge
          across files — one file can set
          `flake.neusis.users.ank.neusisOS.fullName` while another
          sets `flake.neusis.users.ank.neusisOS.sshKeys`.
        '';
      };

      registry = mkOption {
        default = { };
        description = ''
          Lab/site groupings of users and machines. Used as the input
          to system builders and as the merge point for cross-lab
          aggregations.
        '';
        type = types.submodule {
          options = {
            users = mkOption {
              type = types.lazyAttrsOf userRegistryType;
              default = { };
              description = ''
                Per-lab user groupings (admins/regulars/locked/guests).
                The conventional `all` key holds the merged result
                across every lab.
              '';
            };
            machines = mkOption {
              type = types.lazyAttrsOf machineRegistryType;
              default = { };
              description = ''
                Per-lab machine registries holding instantiated
                `nixosConfigurations` and `darwinConfigurations`.
              '';
            };
            builders = mkOption {
              type = types.lazyAttrsOf (types.listOf types.attrs);
              default = { };
              description = ''
                Per-lab curated lists of remote build machines for nix
                distributed builds. Each entry describes a builder's
                SSH target and capabilities (`hostName`, `sshUser`,
                `systems`, `maxJobs`, `speedFactor`,
                `supportedFeatures`, `mandatoryFeatures`,
                `hostPubkey`). Consumed by
                `features.agnostic.build-client`, which drops the local
                host and turns the rest into `nix.buildMachines`.
              '';
            };
            deployGroups = mkOption {
              type = types.lazyAttrsOf (types.attrsOf deployGroupType);
              default = { };
              description = ''
                Per-lab auto-update deploy groups, keyed by group name.
                Consumed by `features.agnostic.auto-update` (which
                branch a host follows) and by CI (what to build and
                promote). Check with `lib.autoUpdate.checkGroups`.
              '';
            };
            signers = mkOption {
              type = types.lazyAttrsOf (types.listOf signerType);
              default = { };
              description = ''
                Per-lab trusted commit signers. Hosts deploy only
                commits signed by one of these keys, and CI promotes
                only such commits. Rendered with
                `lib.autoUpdate.allowedSigners`.
              '';
            };
          };
        };
      };

      lib = mkOption {
        type = types.lazyAttrsOf types.raw;
        default = { };
        description = ''
          Flake-level library namespaces. Each top-level key (e.g.
          `neusisOS`, `utils`) is an independent namespace holding
          helper functions and builders. Values are `raw` — no merging
          across files, so each namespace must come from one file
          (typically using `rec` for internal references).
        '';
      };

      machines = mkOption {
        type = types.lazyAttrsOf machineType;
        default = { };
        description = ''
          Per-machine definitions, keyed by hostname. Each entry holds
          identity metadata (`hostname`, `computerName`, `hostPubkey`),
          the per-machine `modulesSpecialArgs`, and the root `module`
          that the system builders import as `userModule`.
        '';
      };

      features = mkOption {
        type = featuresType;
        default = { };
        description = ''
          Reusable feature module library. Organised by consumption
          target (`nixos`, `darwin`, `agnostic`, `hm`, `flake`); each
          inner attr is a deferred module fragment that machine or
          user configurations can pull in by name, e.g.
          `self.neusis.features.darwin.defaults`.
        '';
      };

    };
  };
in
{
  options.flake = flake-parts-lib.mkSubmoduleOptions {
    neusis = mkOption {
      type = neusisType;
      default = { };
      description = ''
        Top-level neusis namespace. Holds the typed registry of users,
        per-lab groupings, and the neusisOS library.

        Consumers in flake-parts consumers see this once they import
        `inputs.neusis.flakeModules.default` (or `flakeModules.options`
        for just the schema without the lib implementation).
      '';
    };

    agnosticModules = mkOption {
      type = types.lazyAttrsOf types.deferredModule;
      default = { };
      description = ''
        System-agnostic neusis modules. Mirrors `flake.nixosModules`
        in shape, but the modules inside are expected to be portable
        across NixOS, nix-darwin, and home-manager — i.e. they only
        touch options that exist (or are shimmed) in every target.
      '';
    };

    terranixModules = mkOption {
      type = types.lazyAttrsOf types.deferredModule;
      default = { };
      description = ''
        Reusable terranix modules (`modules/terranixModules/`), consumed
        from a stack's `terranix.terranixConfigurations.<stack>.modules`
        list. Same shape as `nixosModules`, but evaluated by terranix
        into Terraform JSON rather than by NixOS.
      '';
    };

    # NOTE: `flake.homeModules` and `flake.darwinModules` are NOT
    # declared here. home-manager's and nix-darwin's own flake-parts
    # modules declare them when those inputs are loaded — declaring
    # them locally too triggers a duplicate-option error during
    # darwin/nixos eval. nixd completion picks them up transitively
    # because `.nvim.lua` targets `darwinConfigurations.rogue.options`
    # which pulls both flake-modules in.
  };
}
