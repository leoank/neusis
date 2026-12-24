# The `flake.neusis` schema: users, labs, and what is derived from them.
#
# A flake writes it from as many files as it likes, in neusis's own tree and in a
# consumer's alike. Values are data; `deferredModule` is used only where a value is a
# module, since it wraps what it is given in `{ imports = [ … ]; }`.
{
  lib,
  flake-parts-lib,
  ...
}:
let
  inherit (lib) mkOption types;

  # A person, belonging to no lab: `flake.neusis.users.<name>`. Labs give access by name.
  userType = types.submodule (
    { name, ... }:
    {
      options = {
        username = mkOption {
          type = types.str;
          default = name;
          description = "System username. Defaults to the attribute name.";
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
        bundles = mkOption {
          type = types.lazyAttrsOf types.deferredModule;
          default = { };
          description = ''
            Home-manager modules of this user, by any name, to pick from in `homes`.
          '';
        };
        homes = mkOption {
          type = types.lazyAttrsOf (types.listOf types.deferredModule);
          default = { };
          example = lib.literalExpression ''
            {
              laptop = with self.neusis.users.alice.bundles; [ darwin dev ];
            }
          '';
          description = ''
            The home-manager modules this user's home has on each machine, by the machine's
            name. Usually the user's own `bundles`, but any module works.
          '';
        };
      };
    }
  );

  # One trusted commit signer: a line of an OpenSSH `allowed_signers` file.
  signerType = types.submodule {
    options = {
      principal = mkOption {
        type = types.str;
        example = "alice@example.org";
        description = "Committer email the key signs for (what `git verify-commit` matches).";
      };
      key = mkOption {
        type = types.str;
        example = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAA…";
        description = "SSH public key (`<type> <base64>`, no comment).";
      };
    };
  };

  # A machine that builds for others.
  builderType =
    name: system:
    types.submodule {
      options = {
        hostName = mkOption {
          type = types.str;
          default = name;
          description = "The name its clients reach it by. Defaults to the machine's.";
        };
        sshUser = mkOption {
          type = types.str;
          default = "nixremote";
          description = "Who clients log in as: the build user of `neusis.builds.server` by default.";
        };
        systems = mkOption {
          type = types.listOf types.str;
          default = [ system ];
          description = "What it builds for.";
        };
        maxJobs = mkOption {
          type = types.ints.positive;
          default = 1;
          description = "Builds it takes at once from one client.";
        };
        speedFactor = mkOption {
          type = types.ints.positive;
          default = 1;
          description = "How fast it is beside the other builders; Nix prefers the faster.";
        };
        supportedFeatures = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = "Features a derivation may ask for there (`kvm`, `big-parallel`, …).";
        };
        mandatoryFeatures = mkOption {
          type = types.listOf types.str;
          default = [ ];
          description = "Features a derivation must ask for to be built there.";
        };
        clients = mkOption {
          type = types.nullOr (types.listOf types.str);
          default = null;
          description = "The only machines offered this builder, by name. `null` offers it to all.";
        };
        order = mkOption {
          type = types.int;
          default = 100;
          description = ''
            Its place in a client's list, lowest first: among builders equally fast and equally
            free, Nix takes the first.
          '';
        };
      };
    };

  machineType = types.submodule (
    { name, config, ... }:
    {
      options = {
        system = mkOption {
          type = types.str;
          default = "x86_64-linux";
          example = "aarch64-darwin";
          description = "Platform. A machine is NixOS or nix-darwin by it.";
        };
        manage = mkOption {
          type = types.enum [
            "system"
            "homes"
          ];
          default = "system";
          description = ''
            `homes`: the machine's system is someone else's (no root, or another repository's),
            and only users' homes are built for it.
          '';
        };
        hostPubkey = mkOption {
          type = types.str;
          description = "The machine's SSH host public key. Its secrets are encrypted to it.";
        };
        computerName = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = "Darwin only: the friendly name shown in Sharing and Finder.";
        };
        primaryUser = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = "The machine's main user; `system.primaryUser` on nix-darwin.";
        };
        nixpkgs = mkOption {
          type = types.nullOr types.raw;
          default = null;
          description = ''
            A nixpkgs flake input to build this NixOS machine and its homes from, instead of the
            flake's `nixpkgs`. Not on nix-darwin, whose nixpkgs is the `darwin` input's.
          '';
        };
        deployGroup = mkOption {
          type = types.nullOr types.str;
          default = null;
          example = "stable";
          description = "The lab's deploy group this machine follows, if it updates itself.";
        };
        ci = mkOption {
          type = types.bool;
          default = true;
          description = ''
            Whether CI builds this machine and its deploy group waits for it. `false` leaves it
            without checks and out of the build matrix: it builds each commit itself.
          '';
        };
        builder = mkOption {
          type = types.nullOr (builderType name config.system);
          default = null;
          description = "What this machine offers as a remote builder. `null`: nothing.";
        };
        module = mkOption {
          type = types.deferredModule;
          default = { };
          description = "The machine's own NixOS or nix-darwin module.";
        };
        specialArgs = mkOption {
          type = types.lazyAttrsOf types.raw;
          default = { };
          description = ''
            `specialArgs` for this machine's modules, for data an `imports` depends on. The
            builders add none: a module closes over the `self` and `inputs` of its own flake.
          '';
        };
      };
    }
  );

  deployGroupType =
    lab:
    types.submodule (
      { name, ... }:
      {
        options = {
          branch = mkOption {
            type = types.str;
            default = "deploy/${lab}/${name}";
            defaultText = lib.literalExpression ''"deploy/<lab>/<group>"'';
            description = "Git branch the group's machines deploy from.";
          };
          after = mkOption {
            type = types.nullOr types.str;
            default = null;
            example = "canary";
            description = ''
              Name of the group this one trails: only commits that group has run for `soakHours`
              are promoted here. `null` promotes straight from a green `main`.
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
            description = "Seconds between polls of the group's branch on each member.";
          };
          ci = mkOption {
            type = types.bool;
            default = true;
            description = ''
              Whether CI gates this group's machines. `false` leaves them all out, as a machine's
              own `ci = false` does; the group still moves with every green `main`.
            '';
          };
        };
      }
    );

  # A tailnet the lab's machines can join.
  tailnetType = types.submodule {
    options = {
      authKeyFile = mkOption {
        type = types.path;
        description = "agenix-rekey source of the auth key machines join with.";
      };
      clientIdFile = mkOption {
        type = types.path;
        description = "agenix-rekey source of the id of an OAuth client that may change devices.";
      };
      clientSecretFile = mkOption {
        type = types.path;
        description = "agenix-rekey source of that client's secret, or of an API access token.";
      };
      org = mkOption {
        type = types.str;
        default = "-";
        description = "The tailnet, for Tailscale's API. `-` is the OAuth client's own.";
      };
      default = mkOption {
        type = types.bool;
        default = false;
        description = "The tailnet a machine is on unless it says otherwise. One per lab.";
      };
      acceptRoutes = mkOption {
        type = types.bool;
        default = false;
        description = "Whether machines accept the subnet routes advertised on this tailnet.";
      };
    };
  };

  # Both kinds of statement in a lab's `access` name users and machines.
  usersOption = mkOption {
    type = types.listOf types.str;
    description = "Users, by their name in `flake.neusis.users`.";
  };
  machinesOption = mkOption {
    type = types.either (types.enum [ "*" ]) (types.listOf types.str);
    default = "*";
    description = "Machines of the lab, by name, or `\"*\"` for all of them.";
  };

  labType = types.submodule (
    { name, ... }: {
      options = {
        repo.url = mkOption {
          type = types.nullOr types.str;
          default = null;
          example = "https://github.com/example/fleet.git";
          description = "The repository this lab's machines and homes update themselves from.";
        };
        repo.deployKeyFile = mkOption {
          type = types.nullOr types.path;
          default = null;
          example = lib.literalExpression "./secrets/deployKey.age";
          description = ''
            For a private repository, with an ssh `url`: the agenix source of an ssh private key
            that may read it and nothing else (on GitHub a deploy key without write access). What
            updates itself from the repository gets it as a secret.
          '';
        };
        repo.knownHosts = mkOption {
          type = types.lines;
          # api.github.com/meta, `ssh_keys`
          default = ''
            github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl
            github.com ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg=
          '';
          defaultText = lib.literalMD "GitHub's host keys";
          description = "The host keys of `url`'s server, as in ssh's `known_hosts`, checked when it is reached with `deployKeyFile`.";
        };

        access = {
          roles = mkOption {
            type = types.attrsOf (types.listOf types.str);
            default = { };
            example = {
              admin = [
                "login"
                "sudo"
              ];
              guest = [ "login" ];
            };
            description = "Roles, each a list of permissions (`neusis.access.permissions` on a machine).";
          };
          bindings = mkOption {
            type = types.listOf (
              types.submodule {
                options = {
                  users = usersOption;
                  role = mkOption {
                    type = types.str;
                    description = "The role they have there.";
                  };
                  machines = machinesOption;
                };
              }
            );
            default = [ ];
            description = "Who has which role where. Several bindings for one user add up.";
          };
          forbids = mkOption {
            type = types.listOf (
              types.submodule {
                options = {
                  users = usersOption;
                  permission = mkOption {
                    type = types.str;
                    description = "What is taken from them.";
                  };
                  machines = machinesOption;
                };
              }
            );
            default = [ ];
            description = ''
              Permissions taken away, whatever the bindings say. Without `login` an account is
              closed and its data kept. When `login` is given back, a NixOS machine still has the
              account expired: run `chage -E -1 <user>` there once.
            '';
          };
        };

        secrets = mkOption {
          default = null;
          description = "How the lab's secrets are kept (agenix-rekey). `null`: it has none.";
          type = types.nullOr (
            types.submodule {
              options = {
                masterIdentities = mkOption {
                  type = types.listOf types.raw;
                  description = "The keys that decrypt the sources and re-encrypt them per host.";
                };
                rekeyedDir = mkOption {
                  type = types.path;
                  description = "Where each host's and home's re-encrypted secrets are kept.";
                };
                initialHashedPassword = mkOption {
                  type = types.nullOr types.path;
                  default = null;
                  description = ''
                    Source of the hashed password every account that can log in starts with, on
                    NixOS. Needed as soon as the lab has such an account without `sshKeys`.
                  '';
                };
              };
            }
          );
        };

        signers = mkOption {
          type = types.listOf signerType;
          default = [ ];
          description = ''
            Trusted commit signers. Machines and homes deploy only commits signed by one of
            them, and CI promotes only those.
          '';
        };

        deployGroups = mkOption {
          type = types.attrsOf (deployGroupType name);
          default = { };
          description = "Deploy groups; a machine names the one it follows.";
        };

        notify = {
          environmentFile = mkOption {
            type = types.nullOr types.path;
            default = null;
            description = ''
              agenix-rekey source of the credentials alerts are sent with (`POSTMARK_API_KEY`,
              `NTFY_TOPIC`, optional `NTFY_TOKEN`).
            '';
          };
          emailFrom = mkOption {
            type = types.nullOr types.str;
            default = null;
            description = "Sender of alert emails.";
          };
          emailTo = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "Recipients of alert emails.";
          };
          ntfyUrl = mkOption {
            type = types.str;
            default = "https://ntfy.sh";
            description = "ntfy server.";
          };
          onSuccess = mkOption {
            type = types.bool;
            default = false;
            description = "Whether successful deployments are announced too (ntfy only).";
          };
        };

        builds = {
          keyFile = mkOption {
            type = types.nullOr types.path;
            default = null;
            description = "agenix-rekey source of the SSH key the lab's machines reach builders with.";
          };
          publicKeyFile = mkOption {
            type = types.nullOr types.path;
            default = null;
            description = "Its public half, which the lab's builders let in.";
          };
          from = mkOption {
            type = types.listOf types.str;
            default = [ ];
            description = "The labs whose builders this lab's machines use, itself included when named.";
          };
        };

        tailnets = mkOption {
          type = types.attrsOf tailnetType;
          default = { };
          description = "The tailnets the lab's machines can join, by the name of their profile.";
        };

        homeStateVersion = mkOption {
          type = types.str;
          example = "25.11";
          description = ''
            `home.stateVersion` of the lab's homes that set none: the release they were created
            under. Not to be raised with nixpkgs.
          '';
        };

        machines = mkOption {
          type = types.lazyAttrsOf machineType;
          default = { };
          description = "The lab's machines, by hostname.";
        };
      };
    }
  );

  # A lib namespace is raw: functions and data, no merging inside a value.
  neusisType = types.submodule (
    { config, ... }:
    {
      options = {
        users = mkOption {
          type = types.lazyAttrsOf userType;
          default = { };
          description = "People, by name.";
        };

        labs = mkOption {
          type = types.lazyAttrsOf labType;
          default = { };
          description = "Labs, by name. A lab owns its machines and everything they share.";
        };

        machines = mkOption {
          type = types.lazyAttrsOf types.raw;
          readOnly = true;
          description = ''
            Every lab's machines by hostname, each with its `name` and its `lab`'s name.
            Hostnames are unique across labs.
          '';
          default =
            let
              entries = lib.concatLists (
                lib.mapAttrsToList (
                  lab: l: lib.mapAttrsToList (name: m: m // { inherit name lab; }) l.machines
                ) config.labs
              );
            in
            lib.mapAttrs (
              name: ms:
              if lib.length ms == 1 then
                lib.head ms
              else
                throw "neusis: machine `${name}` is in more than one lab: ${
                  lib.concatMapStringsSep ", " (m: m.lab) ms
                }"
            ) (lib.groupBy (m: m.name) entries);
          defaultText = lib.literalMD "the machines of every lab";
        };

        doctor = mkOption {
          type = types.listOf types.raw;
          readOnly = true;
          description = ''
            What is wrong with the above, each `{ severity; where; message; }`. An `error` stops
            the configurations from being built; a `warning` is shown by `neusis repo doctor`.
          '';
        };

        modules = lib.genAttrs [ "nixos" "darwin" "home" ] (
          class:
          mkOption {
            type = types.lazyAttrsOf types.deferredModule;
            default = { };
            description = ''
              This flake's own ${class} modules, by name, which the builders import into every
              ${if class == "home" then "home" else "${class} system"} beside neusis's: for a
              capability kept here, under an `enable`, rather than in a machine file.
            '';
          }
        );

        lib = mkOption {
          type = types.lazyAttrsOf (types.lazyAttrsOf types.raw);
          default = { };
          description = ''
            Library functions, by namespace. A namespace can be written from several files, so
            a capability's helpers live with it.
          '';
        };
      };
    }
  );
in
{
  options.flake = flake-parts-lib.mkSubmoduleOptions {
    neusis = mkOption {
      type = neusisType;
      default = { };
      description = "Users, labs and what neusis derives from them.";
    };

    terranixModules = mkOption {
      type = types.lazyAttrsOf types.deferredModule;
      default = { };
      description = ''
        Reusable terranix modules, consumed from a stack's
        `terranix.terranixConfigurations.<stack>.modules` list. Same shape as `nixosModules`,
        but evaluated by terranix into Terraform JSON rather than by NixOS.
      '';
    };

    # NOTE: `flake.homeModules` and `flake.darwinModules` are NOT declared here:
    # home-manager's and nix-darwin's own flake-parts modules declare them.
    # `flake.systemModules` is declared in core/system-modules.nix, which needs the
    # flake's `self`; this file is also imported alone, by the CLI's schema extraction and
    # the docs site.
  };
}
